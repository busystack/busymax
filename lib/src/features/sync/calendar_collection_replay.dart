import 'dart:convert';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:drift/drift.dart';

import '../../calendar_providers/calendar_mutation.dart';
import '../../calendar_providers/calendar_sync_dto.dart';
import '../../calendar_providers/cloud_calendar_client.dart';
import '../../db/app_database.dart';
import '../calendar/data/calendar_repository.dart';
import '../maps/data/location_resolution_repository.dart';
import 'calendar_replay_operation.dart';
import 'collection_id_replacement.dart';

/// Applies operations on a calendar or its list entry. A server-assigned
/// identity and all dependent references are committed in one transaction.
final class CalendarCollectionReplay {
  const CalendarCollectionReplay({
    required AppDatabase database,
    required CalendarRepository repository,
    required CloudCalendarClient client,
    required String accountId,
    required DateTime Function() nowUtc,
    required CollectionIdReplacement? onCalendarSourceIdReplaced,
  }) : _database = database,
       _repository = repository,
       _client = client,
       _accountId = accountId,
       _nowUtc = nowUtc,
       _onCalendarSourceIdReplaced = onCalendarSourceIdReplaced;

  final AppDatabase _database;
  final CalendarRepository _repository;
  final CloudCalendarClient _client;
  final String _accountId;
  final DateTime Function() _nowUtc;
  final CollectionIdReplacement? _onCalendarSourceIdReplaced;

  Future<void> patchCalendar(PendingOp op) async {
    final providerCalendarId = requireCalendarValue(
      op.providerCalendarId,
      'calendarId',
    );
    final request = op.calendarRequest;
    final personal =
        request[calendarMutationScopeKey] == calendarMutationScopePersonal ||
        (_client.provider == BusyProvider.google &&
            request[calendarMutationScopeKey] == null &&
            request['summary'] == null &&
            (request['backgroundColor'] != null ||
                request['foregroundColor'] != null ||
                request['colorId'] != null ||
                request['hidden'] is bool));
    await _requireCalendarPatchAllowed(op, personal: personal);
    final mutation = _calendarMutation(request);
    final source = personal
        ? await _updateCalendarListEntry(op, providerCalendarId, mutation)
        : await _client.updateCalendar(providerCalendarId, mutation);
    await _repository.upsertSource(accountId: _accountId, source: source);
  }

  Future<CalendarSourceDto> _updateCalendarListEntry(
    PendingOp op,
    String providerCalendarId,
    CalendarMutation mutation,
  ) async {
    final client = _client;
    if (client is CalendarListManagementClient) {
      return (client as CalendarListManagementClient).updateCalendarListEntry(
        providerCalendarId,
        mutation,
      );
    }
    throw const CalendarOperationRejected(
      'unsupported_calendar_operation',
      'The provider does not support personal calendar-list updates.',
    );
  }

  Future<void> createCalendar(PendingOp op) async {
    if (!_client.capabilities.supportsCreateCalendar) {
      throw CalendarOperationRejected(
        'unsupported_calendar_operation',
        op.calendarOperationType,
      );
    }
    final request = op.calendarRequest;
    final source = await _client.createCalendar(_calendarMutation(request));
    final followUp = _client.provider == BusyProvider.google
        ? <String, Object?>{
            if (request['backgroundColor'] != null)
              'backgroundColor': request['backgroundColor'],
            if (request['foregroundColor'] != null)
              'foregroundColor': request['foregroundColor'],
            if (request['colorId'] != null) 'colorId': request['colorId'],
            calendarMutationScopeKey: calendarMutationScopePersonal,
          }
        : const <String, Object?>{};
    await _replaceLocalCalendar(
      op,
      source,
      followUpRequest: followUp.length > 1 ? followUp : null,
    );
  }

  Future<void> deleteCalendar(PendingOp op) async {
    final providerCalendarId = requireCalendarValue(
      op.providerCalendarId,
      'calendarId',
    );
    await _requireCalendarRemovalAllowed(op, removeFromList: false);
    await _client.deleteCalendar(providerCalendarId);
    await markRemoved(op);
  }

  Future<void> removeCalendar(PendingOp op) async {
    final providerCalendarId = requireCalendarValue(
      op.providerCalendarId,
      'calendarId',
    );
    await _requireCalendarRemovalAllowed(op, removeFromList: true);
    final client = _client;
    if (client is! CalendarListManagementClient) {
      throw const CalendarOperationRejected(
        'unsupported_calendar_operation',
        'The provider does not support removing calendar-list entries.',
      );
    }
    await (client as CalendarListManagementClient).deleteCalendarListEntry(
      providerCalendarId,
    );
    await markRemoved(op);
  }

  Future<void> _requireCalendarPatchAllowed(
    PendingOp op, {
    required bool personal,
  }) async {
    final source = await _calendarSourceForOperation(op);
    final provider = BusyProviderCodec.requireStorageValue(source.provider);
    var allowed = false;
    if (personal) {
      allowed = provider == BusyProvider.google && !source.isDeleted;
    } else if (provider == BusyProvider.google) {
      allowed =
          !source.isDeleted &&
          (source.primaryCalendar ||
              await _googleDataOwnerMatchesAccount(source));
    } else if (provider == BusyProvider.microsoft) {
      allowed = !source.readOnly && !source.isDeleted;
    }
    if (allowed) return;
    throw const CalendarOperationRejected(
      'calendar_permission_changed',
      'Calendar update permission is no longer available.',
    );
  }

  Future<void> _requireCalendarRemovalAllowed(
    PendingOp op, {
    required bool removeFromList,
  }) async {
    final source = await _calendarSourceForOperation(op);
    final provider = BusyProviderCodec.requireStorageValue(source.provider);
    final googleIdentity = provider == BusyProvider.google
        ? await _googleAccountIdentity(source)
        : null;
    final googleOwner = source.dataOwner?.trim().toLowerCase();
    final ownsGoogleCalendar =
        googleIdentity != null &&
        googleOwner != null &&
        googleOwner.isNotEmpty &&
        googleIdentity == googleOwner;
    final allowed = removeFromList
        ? provider == BusyProvider.google &&
              !source.primaryCalendar &&
              googleIdentity != null &&
              source.dataOwner?.trim().isNotEmpty == true &&
              !ownsGoogleCalendar
        : !source.primaryCalendar &&
              ((provider == BusyProvider.google && ownsGoogleCalendar) ||
                  (provider == BusyProvider.microsoft &&
                      source.isRemovable == true));
    if (allowed) return;
    throw CalendarOperationRejected(
      'calendar_permission_changed',
      removeFromList
          ? 'This calendar can no longer be removed from the account.'
          : 'This calendar can no longer be deleted.',
    );
  }

  Future<CalendarSource> _calendarSourceForOperation(PendingOp op) async {
    final sourceId = requireCalendarValue(
      op.calendarSourceId,
      'calendarSourceId',
    );
    final source = await (_database.select(
      _database.calendarSources,
    )..where((row) => row.id.equals(sourceId))).getSingleOrNull();
    if (source != null) return source;
    throw const CalendarOperationRejected(
      'calendar_not_found',
      'The local calendar record is unavailable.',
    );
  }

  Future<bool> _googleDataOwnerMatchesAccount(CalendarSource source) async {
    final owner = source.dataOwner?.trim().toLowerCase();
    if (owner == null || owner.isEmpty) return false;
    final identity = await _googleAccountIdentity(source);
    return identity != null && identity == owner;
  }

  Future<String?> _googleAccountIdentity(CalendarSource source) async {
    final account = await (_database.select(
      _database.accounts,
    )..where((row) => row.id.equals(source.accountId))).getSingleOrNull();
    final identity = account?.email?.trim().toLowerCase();
    return identity == null || identity.isEmpty ? null : identity;
  }

  Future<void> _replaceLocalCalendar(
    PendingOp op,
    CalendarSourceDto serverSource, {
    Map<String, Object?>? followUpRequest,
  }) async {
    final temporarySourceId = op.calendarSourceId;
    final temporaryProviderCalendarId = op.localTempId ?? op.providerCalendarId;
    final localSource = temporarySourceId == null
        ? null
        : await (_database.select(_database.calendarSources)
                ..where((row) => row.id.equals(temporarySourceId)))
              .getSingleOrNull();
    final serverSourceId = CalendarRepository.sourceId(
      accountId: _accountId,
      provider: serverSource.provider,
      providerCalendarId: serverSource.providerCalendarId,
    );

    await _database.transaction(() async {
      await _repository.upsertSource(
        accountId: _accountId,
        source: serverSource,
      );
      if (localSource != null) {
        await (_database.update(
          _database.calendarSources,
        )..where((row) => row.id.equals(serverSourceId))).write(
          CalendarSourcesCompanion(
            selected: Value(localSource.selected),
            remindersEnabled: Value(localSource.remindersEnabled),
            hidden: Value(localSource.hidden),
            backgroundColor: Value(localSource.backgroundColor),
            foregroundColor: Value(localSource.foregroundColor),
            colorId: Value(localSource.colorId),
            createdAtLocal: Value(localSource.createdAtLocal),
            updatedAtLocal: Value(_nowUtc().millisecondsSinceEpoch),
          ),
        );
      }
      if (temporarySourceId != null && temporarySourceId != serverSourceId) {
        await _database.customStatement(
          'UPDATE calendar_events SET calendar_source_id = ?, '
          'provider_calendar_id = ? WHERE account_id = ? '
          'AND calendar_source_id = ?',
          [
            serverSourceId,
            serverSource.providerCalendarId,
            _accountId,
            temporarySourceId,
          ],
        );
        await _database.customStatement(
          'UPDATE pending_ops SET calendar_source_id = ?, '
          'provider_calendar_id = ? WHERE account_id = ? '
          'AND calendar_source_id = ?',
          [
            serverSourceId,
            serverSource.providerCalendarId,
            _accountId,
            temporarySourceId,
          ],
        );
      }
      if (temporaryProviderCalendarId != null &&
          temporaryProviderCalendarId != serverSource.providerCalendarId) {
        await _database.customStatement(
          'UPDATE pending_ops SET provider_calendar_id = ? '
          'WHERE account_id = ? AND provider_calendar_id = ?',
          [
            serverSource.providerCalendarId,
            _accountId,
            temporaryProviderCalendarId,
          ],
        );
        await _database.customStatement(
          'UPDATE pending_ops SET local_temp_id = ? '
          'WHERE account_id = ? AND local_temp_id = ?',
          [
            serverSource.providerCalendarId,
            _accountId,
            temporaryProviderCalendarId,
          ],
        );
      }
      await _rewriteCalendarPendingReferences(
        oldSourceId: temporarySourceId,
        newSourceId: serverSourceId,
        oldProviderCalendarId: temporaryProviderCalendarId,
        newProviderCalendarId: serverSource.providerCalendarId,
      );
      if (followUpRequest != null) {
        await _queueCalendarCreationFollowUp(
          completedCreate: op,
          serverSourceId: serverSourceId,
          serverSource: serverSource,
          request: followUpRequest,
        );
      }
      // Identity persistence and creation acknowledgement are one commit. A
      // crash after this point cannot replay the creation POST.
      await _database.pendingOpsDao.deleteOp(op.id);
      if (temporarySourceId != null && temporarySourceId != serverSourceId) {
        await (_database.delete(
          _database.calendarSources,
        )..where((row) => row.id.equals(temporarySourceId))).go();
      }
    });
    if (temporarySourceId != null) {
      await notifyCollectionIdReplacement(
        _onCalendarSourceIdReplaced,
        temporarySourceId,
        serverSourceId,
      );
    }
  }

  Future<void> _queueCalendarCreationFollowUp({
    required PendingOp completedCreate,
    required String serverSourceId,
    required CalendarSourceDto serverSource,
    required Map<String, Object?> request,
  }) async {
    final existing =
        await (_database.select(_database.pendingOps)..where(
              (row) =>
                  row.accountId.equals(_accountId) &
                  row.calendarSourceId.equals(serverSourceId) &
                  row.operationType.equals('calendar.patch'),
            ))
            .get();
    for (final operation in existing) {
      final current = operation.calendarRequest;
      if (current[calendarMutationScopeKey] != calendarMutationScopePersonal) {
        continue;
      }
      await (_database.update(
        _database.pendingOps,
      )..where((row) => row.id.equals(operation.id))).write(
        PendingOpsCompanion(
          requestJson: Value(jsonEncode({...current, ...request})),
          dependsOnOpId: const Value(null),
          updatedAtUtc: Value(_nowUtc().toIso8601String()),
        ),
      );
      return;
    }
    final now = _nowUtc().toIso8601String();
    await _database.pendingOpsDao.enqueue(
      PendingOpsCompanion.insert(
        id: '${completedCreate.id}:calendar-list-follow-up',
        accountId: _accountId,
        provider: Value(serverSource.provider.storageValue),
        entityType: 'calendar',
        operation: 'patch',
        operationType: const Value('calendar.patch'),
        calendarSourceId: Value(serverSourceId),
        providerCalendarId: Value(serverSource.providerCalendarId),
        requestJson: jsonEncode(request),
        baselineRawJson: Value(jsonEncode(serverSource.rawJson)),
        createdAtUtc: now,
        updatedAtUtc: now,
      ),
    );
  }

  Future<void> _rewriteCalendarPendingReferences({
    required String? oldSourceId,
    required String newSourceId,
    required String? oldProviderCalendarId,
    required String newProviderCalendarId,
  }) async {
    final ops = await (_database.select(
      _database.pendingOps,
    )..where((row) => row.accountId.equals(_accountId))).get();
    for (final pending in ops) {
      Object? rewritten = pending.calendarRequest;
      if (oldSourceId != null && oldSourceId != newSourceId) {
        rewritten = _replaceCalendarReference(
          rewritten,
          oldSourceId,
          newSourceId,
        );
      }
      if (oldProviderCalendarId != null &&
          oldProviderCalendarId != newProviderCalendarId) {
        rewritten = _replaceCalendarReference(
          rewritten,
          oldProviderCalendarId,
          newProviderCalendarId,
        );
      }
      final requestJson = jsonEncode(rewritten);
      if (requestJson == pending.requestJson) continue;
      await (_database.update(_database.pendingOps)
            ..where((row) => row.id.equals(pending.id)))
          .write(PendingOpsCompanion(requestJson: Value(requestJson)));
    }
  }

  CalendarMutation _calendarMutation(Map<String, Object?> request) {
    return CalendarMutation(
      summary: request['summary']?.toString(),
      description: request['description']?.toString(),
      timeZone: request['timeZone']?.toString(),
      backgroundColor: request['backgroundColor']?.toString(),
      foregroundColor: request['foregroundColor']?.toString(),
      colorId: request['colorId']?.toString(),
      hidden: request['hidden'] is bool ? request['hidden']! as bool : null,
    );
  }

  Future<void> markRemoved(PendingOp op) async {
    final sourceId = op.calendarSourceId;
    if ((op.calendarOperationType == 'calendar.delete' ||
            op.calendarOperationType == 'calendar.remove') &&
        sourceId != null) {
      await LocationResolutionRepository(_database)
          .removeGoogleSeriesSourcesForCalendar(
            accountId: op.accountId,
            sourceId: sourceId,
          );
      await (_database.update(
        _database.calendarSources,
      )..where((row) => row.id.equals(sourceId))).write(
        CalendarSourcesCompanion(
          isDeleted: const Value(true),
          hidden: const Value(true),
          updatedAtLocal: Value(_nowUtc().millisecondsSinceEpoch),
        ),
      );
    }
  }
}

Object? _replaceCalendarReference(
  Object? value,
  String oldValue,
  String newValue,
) {
  if (value is String) {
    return value == oldValue ? newValue : value;
  }
  if (value is List) {
    return [
      for (final item in value)
        _replaceCalendarReference(item, oldValue, newValue),
    ];
  }
  if (value is Map) {
    return {
      for (final entry in value.entries)
        entry.key.toString(): _replaceCalendarReference(
          entry.value,
          oldValue,
          newValue,
        ),
    };
  }
  return value;
}
