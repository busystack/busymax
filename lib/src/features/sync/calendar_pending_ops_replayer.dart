import 'dart:math';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:drift/drift.dart';

import '../../calendar_providers/calendar_mutation.dart';
import '../../calendar_providers/cloud_calendar_client.dart';
import '../../core/http/request_dispatch_exception.dart';
import '../../db/app_database.dart';
import '../../google_calendar/google_calendar_errors.dart';
import '../../microsoft_calendar/microsoft_calendar_errors.dart';
import '../calendar/data/calendar_repository.dart';
import 'calendar_collection_replay.dart';
import 'calendar_event_replay.dart';
import 'calendar_event_replay_store.dart';
import 'calendar_replay_operation.dart';
import 'collection_id_replacement.dart';
import 'domain_sync_schedule.dart';
import 'pending_ops_replay_coordinator.dart';
import 'pending_replay_retry.dart';
import 'scoped_pending_replay.dart';
import 'sync_request.dart';

class CalendarPendingOpsReplayer {
  CalendarPendingOpsReplayer({
    required AppDatabase database,
    required CloudCalendarClient client,
    required String accountId,
    DateTime Function()? nowUtc,
    Future<void> Function(String summary)? onConflictBlocked,
    CollectionIdReplacement? onCalendarSourceIdReplaced,
    Random? random,
  }) : _database = database,
       _client = client,
       _accountId = accountId,
       _nowUtc = nowUtc ?? (() => DateTime.now().toUtc()),
       _onConflictBlocked = onConflictBlocked,
       _onCalendarSourceIdReplaced = onCalendarSourceIdReplaced,
       _random = random ?? Random.secure(),
       _repository = CalendarRepository(database: database, now: nowUtc);

  final AppDatabase _database;
  final CloudCalendarClient _client;
  final String _accountId;
  final DateTime Function() _nowUtc;
  final Future<void> Function(String summary)? _onConflictBlocked;
  final CollectionIdReplacement? _onCalendarSourceIdReplaced;
  final Random _random;
  final CalendarRepository _repository;

  late final _collections = CalendarCollectionReplay(
    database: _database,
    repository: _repository,
    client: _client,
    accountId: _accountId,
    nowUtc: _nowUtc,
    onCalendarSourceIdReplaced: _onCalendarSourceIdReplaced,
  );
  late final _eventStore = CalendarEventReplayStore(
    database: _database,
    repository: _repository,
    accountId: _accountId,
    nowUtc: _nowUtc,
    provider: _client.provider,
  );
  late final _events = CalendarEventReplay(_client, _eventStore);

  Future<void> _applyDeleteSideEffect(PendingOp op) => op.eventId == null
      ? _collections.markRemoved(op)
      : _eventStore.markDeleted(op);

  Future<int> replayDueOps({
    String? sourceId,
    String? providerCalendarId,
    Future<void> Function(PendingOp, Future<void> Function())? trackOperation,
  }) {
    return serializePendingOpsReplay(
      database: _database,
      accountId: _accountId,
      replay: () => _replayDueOps(sourceId, providerCalendarId, trackOperation),
    );
  }

  Future<int> _replayDueOps(
    String? sourceId,
    String? providerCalendarId,
    Future<void> Function(PendingOp, Future<void> Function())? trackOperation,
  ) async {
    final allowed = sourceId == null
        ? null
        : await scopedReplayIds(
            _database,
            _accountId,
            (op) =>
                _isCalendarOp(op) &&
                (op.calendarSourceId == sourceId ||
                    (providerCalendarId != null &&
                        (op.providerCalendarId == providerCalendarId ||
                            pendingReplayPayload(op)['destinationCalendarId'] ==
                                providerCalendarId))),
            followsSelectedCopy: (op) =>
                pendingReplayPayload(
                  op,
                )[calendarEventCopyConfirmationRequiredKey] ==
                true,
          );
    final policy = DomainSyncPolicy(_database, nowUtc: _nowUtc);
    await policy.checkCooldown(_accountId, SyncDomain.calendar);
    final dueOps = await _database.pendingOpsDao.pendingOpsForReplay(
      _accountId,
      _nowUtc(),
    );
    final ops = [
      ...dueOps,
      ...await _recoverableBlockedOps(dueOps.map((op) => op.id).toSet()),
    ];
    var applied = 0;

    for (final originalOp in ops) {
      if (allowed != null && !allowed.contains(originalOp.id)) continue;
      await policy.checkCooldown(_accountId, SyncDomain.calendar);
      var op = await _readOp(originalOp.id);
      if (op == null || !_isCalendarOp(op)) {
        continue;
      }
      if (op.dependsOnOpId != null && await _opExists(op.dependsOnOpId!)) {
        continue;
      }
      if (_isCalendarCreation(op)) {
        if (op.state == 'in_progress') {
          await _blockUnknownCalendarCreation(
            op,
            'The app stopped before the creation response was recorded.',
          );
          continue;
        }
        if (op.state == 'recovery_required') continue;
        if (!await _claimCalendarCreation(op)) continue;
        op = await _readOp(op.id);
        if (op == null) continue;
      }
      if (_copyConfirmationMissing(op)) {
        await _blockOp(
          op,
          'event_copy_not_confirmed',
          'The destination event was not confirmed, so the original was kept.',
        );
        continue;
      }

      try {
        final current = op;
        Future<void> apply() async {
          await _replay(current);
          await _acknowledge(current);
        }

        if (trackOperation == null) {
          await apply();
        } else {
          await trackOperation(current, apply);
        }
        applied += 1;
      } on RequestNotDispatchedException catch (error) {
        await _scheduleRetry(
          op,
          error.code,
          'The calendar creation request was not sent and can be retried.',
        );
        if (await policy.recordFailureCooldown(
          _accountId,
          SyncDomain.calendar,
          error,
        )) {
          rethrow;
        }
      } on GoogleCalendarApiError catch (error) {
        if (_isSuccessfulMissingDelete(op, error.statusCode)) {
          await _applyDeleteSideEffect(op);
          await _database.pendingOpsDao.deleteOp(op.id);
          applied += 1;
        } else if (error.statusCode == 412 &&
            (op.calendarOperationType == 'event.patch' ||
                op.calendarOperationType == 'event.delete')) {
          const message =
              'The remote event changed before the pending write was applied.';
          if (await _blockOp(op, 'conflict', message)) {
            await _onConflictBlocked?.call(message);
          }
        } else if (_isCalendarCreation(op) &&
            (error.statusCode == 408 || error.statusCode >= 500)) {
          await _blockUnknownCalendarCreation(op, error.message);
        } else if (error.isRateLimited ||
            isRetryableReplayStatus(error.statusCode)) {
          await _scheduleRetry(
            op,
            error.code,
            error.message,
            retryAfter: error.retryAfter,
          );
        } else {
          await _blockOp(op, error.code, error.message);
        }
        if (await policy.recordFailureCooldown(
          _accountId,
          SyncDomain.calendar,
          error,
        )) {
          rethrow;
        }
      } on MicrosoftCalendarApiError catch (error) {
        if (_isSuccessfulMissingDelete(op, error.statusCode)) {
          await _applyDeleteSideEffect(op);
          await _database.pendingOpsDao.deleteOp(op.id);
          applied += 1;
        } else if (_isCalendarCreation(op) &&
            (error.statusCode == 408 || error.statusCode >= 500)) {
          await _blockUnknownCalendarCreation(op, error.message);
        } else if (error.isRateLimited ||
            isRetryableReplayStatus(error.statusCode)) {
          await _scheduleRetry(
            op,
            error.code,
            error.message,
            retryAfter: error.retryAfter,
          );
        } else {
          await _blockOp(op, error.code, error.message);
        }
        if (await policy.recordFailureCooldown(
          _accountId,
          SyncDomain.calendar,
          error,
        )) {
          rethrow;
        }
      } on CalendarOperationRejected catch (error) {
        final blocked = await _blockOp(op, error.code, error.message);
        if (blocked && error.code == 'conflict') {
          await _onConflictBlocked?.call(error.message);
        }
      } on Object catch (error) {
        if (_isCalendarCreation(op)) {
          await _blockUnknownCalendarCreation(op, error.toString());
        } else {
          await _scheduleRetry(
            op,
            error.runtimeType.toString(),
            error.toString(),
          );
        }
      }
    }

    if (allowed != null && await hasScopedPendingReplay(_database, allowed)) {
      throw const ScopedSyncDeferred();
    }
    return applied;
  }

  Future<void> _replay(PendingOp op) async {
    switch (op.calendarOperationType) {
      case 'event.create':
        await _events.createEvent(op);
      case 'event.importException':
        await _events.importEventException(op);
      case 'event.patch':
        await _events.patchEvent(op);
      case 'event.delete':
        await _events.deleteEvent(op);
      case 'event.respond':
        await _events.respondToEvent(op);
      case 'event.move':
        await _events.moveEvent(op);
      case 'calendar.patch':
        await _collections.patchCalendar(op);
      case 'calendar.delete':
        await _collections.deleteCalendar(op);
      case 'calendar.remove':
        await _collections.removeCalendar(op);
      case 'calendar.create':
        await _collections.createCalendar(op);
      default:
        throw CalendarOperationRejected(
          'unknown_calendar_operation',
          op.calendarOperationType,
        );
    }
  }

  Future<List<PendingOp>> _recoverableBlockedOps(Set<String> excludeIds) async {
    final query = _database.select(_database.pendingOps)
      ..where(
        (row) =>
            row.accountId.equals(_accountId) &
            row.nextAttemptAtUtc.isBiggerOrEqualValue('9999-12-31'),
      )
      ..orderBy([(row) => OrderingTerm.asc(row.createdAtUtc)]);
    final rows = await query.get();
    return rows
        .where(
          (op) =>
              !excludeIds.contains(op.id) &&
              (_wasBlockedByTaskReplay(op) ||
                  _isMissingTimeZoneCreateFailure(op)),
        )
        .toList();
  }

  bool _wasBlockedByTaskReplay(PendingOp op) {
    return _isCalendarOp(op) && op.lastErrorCode == 'unknown_operation';
  }

  bool _isMissingTimeZoneCreateFailure(PendingOp op) {
    return op.provider == BusyProvider.google.storageValue &&
        op.entityType == 'event' &&
        op.operationType == 'event.create' &&
        op.lastErrorCode == 'GoogleCalendarApiError' &&
        (op.lastErrorMessage?.startsWith('Missing time zone definition') ??
            false);
  }

  bool _isCalendarOp(PendingOp op) {
    final type = op.operationType;
    return op.entityType == 'event' ||
        op.entityType == 'calendar' ||
        (type != null &&
            (type.startsWith('event.') || type.startsWith('calendar.')));
  }

  bool _isSuccessfulMissingDelete(PendingOp op, int statusCode) {
    return statusCode == 404 &&
        (op.calendarOperationType == 'event.delete' ||
            op.calendarOperationType == 'calendar.delete' ||
            op.calendarOperationType == 'calendar.remove');
  }

  bool _isCalendarCreation(PendingOp op) =>
      op.calendarOperationType == 'calendar.create';

  Future<bool> _claimCalendarCreation(PendingOp op) async {
    final query = _database.update(_database.pendingOps)
      ..where(
        (row) =>
            row.id.equals(op.id) &
            row.state.equals(op.state) &
            row.attemptCount.equals(op.attemptCount) &
            row.requestJson.equals(op.requestJson) &
            row.updatedAtUtc.equals(op.updatedAtUtc),
      );
    return await query.write(
          const PendingOpsCompanion(state: Value('in_progress')),
        ) ==
        1;
  }

  Future<void> _blockUnknownCalendarCreation(PendingOp op, String detail) {
    return _database.pendingOpsDao.updateAttempt(
      id: op.id,
      attemptCount: op.attemptCount + 1,
      nextAttemptAtUtc: DateTime.utc(9999, 12, 31),
      lastErrorCode: 'calendar_creation_outcome_unknown',
      lastErrorMessage:
          'The provider may already have created this calendar. Automatic '
          'replay was stopped to avoid a duplicate. $detail',
      state: 'recovery_required',
    );
  }

  Future<void> _scheduleRetry(
    PendingOp op,
    String errorCode,
    String errorMessage, {
    Duration? retryAfter,
  }) async {
    final nextAttempt = nextReplayAttempt(
      nowUtc: _nowUtc(),
      attemptCount: op.attemptCount,
      random: _random,
      retryAfter: retryAfter,
    );
    if (_requiresRevisionMatch(op)) {
      await _database.pendingOpsDao.updateAttemptIfUnchanged(
        snapshot: op,
        attemptCount: op.attemptCount + 1,
        nextAttemptAtUtc: nextAttempt,
        lastErrorCode: errorCode,
        lastErrorMessage: errorMessage,
      );
      return;
    }
    await _database.pendingOpsDao.updateAttempt(
      id: op.id,
      attemptCount: op.attemptCount + 1,
      nextAttemptAtUtc: nextAttempt,
      lastErrorCode: errorCode,
      lastErrorMessage: errorMessage,
      state: _isCalendarCreation(op) ? 'retry' : null,
    );
  }

  Future<bool> _blockOp(
    PendingOp op,
    String errorCode,
    String errorMessage,
  ) async {
    final blockedUntil = DateTime.utc(9999, 12, 31);
    final updated = _requiresRevisionMatch(op)
        ? await _database.pendingOpsDao.updateAttemptIfUnchanged(
            snapshot: op,
            attemptCount: op.attemptCount + 1,
            nextAttemptAtUtc: blockedUntil,
            lastErrorCode: errorCode,
            lastErrorMessage: errorMessage,
          )
        : await _updateAttempt(
            op,
            nextAttemptAtUtc: blockedUntil,
            errorCode: errorCode,
            errorMessage: errorMessage,
          );
    if (!updated) return false;
    await _repository.restoreSourceAfterRemovalFailure(op);
    return true;
  }

  Future<bool> _updateAttempt(
    PendingOp op, {
    required DateTime nextAttemptAtUtc,
    required String errorCode,
    required String errorMessage,
  }) async {
    await _database.pendingOpsDao.updateAttempt(
      id: op.id,
      attemptCount: op.attemptCount + 1,
      nextAttemptAtUtc: nextAttemptAtUtc,
      lastErrorCode: errorCode,
      lastErrorMessage: errorMessage,
      state: _isCalendarCreation(op) ? 'failed' : null,
    );
    return true;
  }

  Future<void> _acknowledge(PendingOp op) async {
    if (_requiresRevisionMatch(op)) {
      await _database.pendingOpsDao.deleteOpIfUnchanged(op);
      return;
    }
    await _database.pendingOpsDao.deleteOp(op.id);
  }

  bool _requiresRevisionMatch(PendingOp op) {
    return op.calendarOperationType == 'calendar.patch';
  }

  Future<bool> _opExists(String id) async {
    return _readOp(id).then((op) => op != null);
  }

  bool _copyConfirmationMissing(PendingOp op) {
    final request = op.calendarRequest;
    return request[calendarEventCopyConfirmationRequiredKey] == true &&
        request[calendarEventCopyConfirmedKey] != true;
  }

  Future<PendingOp?> _readOp(String id) async {
    return (_database.select(
      _database.pendingOps,
    )..where((row) => row.id.equals(id))).getSingleOrNull();
  }
}
