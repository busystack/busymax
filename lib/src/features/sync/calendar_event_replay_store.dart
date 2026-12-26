import 'dart:convert';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:drift/drift.dart';

import '../../calendar_providers/calendar_mutation.dart';
import '../../calendar_providers/calendar_sync_dto.dart';
import '../../db/app_database.dart';
import '../calendar/data/calendar_repository.dart';
import '../maps/data/location_resolution_repository.dart';
import '../maps/domain/location_result.dart';
import 'calendar_event_replay_codec.dart' as replay;
import 'calendar_replay_operation.dart';

String? _googleSeriesId(CalendarEvent event) {
  if (event.provider != BusyProvider.google.storageValue) return null;
  return event.providerRecurringEventId ??
      (event.recurrenceJson == null ? null : event.providerEventId);
}

/// Persists replay progress, dependent edits, projections and server IDs.
/// No network calls are made while applying these changes.
final class CalendarEventReplayStore {
  const CalendarEventReplayStore({
    required AppDatabase database,
    required this.repository,
    required this.accountId,
    required this.nowUtc,
    required BusyProvider provider,
  }) : _database = database,
       _provider = provider;

  final AppDatabase _database;
  final CalendarRepository repository;
  final String accountId;
  final DateTime Function() nowUtc;
  final BusyProvider _provider;

  LocationResolutionRepository get locations =>
      LocationResolutionRepository(_database);

  Future<void> upsertSource(CalendarSourceDto source) =>
      repository.upsertSource(accountId: accountId, source: source);

  Future<void> upsertEvent(CalendarEventDto event) =>
      repository.upsertEvent(accountId: accountId, event: event);

  Future<void> saveRequestIdentity(
    PendingOp op,
    Map<String, Object?> request,
  ) async {
    await (_database.update(_database.pendingOps)
          ..where((row) => row.id.equals(op.id)))
        .write(PendingOpsCompanion(requestJson: Value(jsonEncode(request))));
  }

  Future<void> applyEdit(PendingOp op, CalendarEventDto event) =>
      _database.transaction(() async {
        if (!await _rebaseDependentEventEdits(op, event)) {
          await upsertEvent(event);
        }
      });

  Future<bool> hasOtherEdits(PendingOp op, String eventId) async {
    final pending = _database.pendingOps;
    return (await (_database.selectOnly(pending)
              ..addColumns([pending.id])
              ..where(
                pending.accountId.equals(accountId) &
                    pending.eventId.equals(eventId) &
                    pending.id.equals(op.id).not(),
              )
              ..limit(1))
            .getSingleOrNull()) !=
        null;
  }

  Future<void> confirmResponse(PendingOp op, CalendarEvent local) async {
    if (await hasOtherEdits(op, local.id)) return;
    await (_database.update(
      _database.calendarEvents,
    )..where((row) => row.id.equals(local.id))).write(
      CalendarEventsCompanion(
        syncStatus: const Value('synced'),
        updatedAtLocal: Value(nowUtc().millisecondsSinceEpoch),
      ),
    );
  }

  Future<List<CalendarEvent>> cachedOccurrences(
    PendingOp op,
    CalendarEventDto master,
  ) =>
      (_database.select(_database.calendarEvents)..where(
            (row) =>
                row.accountId.equals(accountId) &
                row.provider.equals(_provider.storageValue) &
                row.providerCalendarId.equals(op.providerCalendarId!) &
                row.providerRecurringEventId.equals(master.providerEventId),
          ))
          .get();

  Future<void> markOccurrenceRemoved(String eventId) async {
    await (_database.update(_database.calendarEvents)..where(
          (row) => row.accountId.equals(accountId) & row.id.equals(eventId),
        ))
        .write(
          const CalendarEventsCompanion(
            isDeleted: Value(true),
            syncStatus: Value('synced'),
          ),
        );
  }

  Future<String?> fallbackTimeZone(PendingOp op, {CalendarEvent? local}) async {
    final sourceId = op.calendarSourceId;
    if (sourceId != null) {
      final source = await (_database.select(
        _database.calendarSources,
      )..where((row) => row.id.equals(sourceId))).getSingleOrNull();
      final sourceTimeZone = replay.nonBlank(source?.timeZone);
      if (sourceTimeZone != null) {
        return sourceTimeZone;
      }
    }
    final event =
        local ??
        (op.eventId == null
            ? null
            : await (_database.select(
                _database.calendarEvents,
              )..where((row) => row.id.equals(op.eventId!))).getSingleOrNull());
    return replay.nonBlank(event?.startTimeZone) ??
        replay.nonBlank(event?.endTimeZone);
  }

  Future<CalendarEvent> localEvent(PendingOp op) async {
    final eventId = requireCalendarValue(op.eventId, 'eventId');
    final local = await (_database.select(
      _database.calendarEvents,
    )..where((row) => row.id.equals(eventId))).getSingleOrNull();
    if (local == null) {
      throw CalendarOperationRejected('missing_local_event', eventId);
    }
    return local;
  }

  Future<void> saveSeriesRequest(
    PendingOp op,
    Map<String, Object?> request,
  ) async {
    await (_database.update(
      _database.pendingOps,
    )..where((row) => row.id.equals(op.id))).write(
      PendingOpsCompanion(
        requestJson: Value(jsonEncode(request)),
        updatedAtUtc: Value(nowUtc().toIso8601String()),
      ),
    );
  }

  Future<void> storeSeriesMaster(
    PendingOp operation,
    CalendarEventDto master,
  ) async {
    final id = CalendarRepository.eventId(
      accountId: accountId,
      provider: master.provider,
      providerCalendarId: master.providerCalendarId,
      providerEventId: master.providerEventId,
    );
    await _database.transaction(() async {
      final local = await (_database.select(
        _database.calendarEvents,
      )..where((row) => row.id.equals(id))).getSingleOrNull();
      final pending =
          await (_database.select(_database.pendingOps)..where(
                (row) =>
                    row.accountId.equals(accountId) &
                    row.providerCalendarId.equals(master.providerCalendarId) &
                    row.entityType.equals('event') &
                    row.id.equals(operation.id).not(),
              ))
              .get();
      if (local != null &&
          (local.syncStatus != 'synced' ||
              pending.any(
                (edit) =>
                    edit.calendarRequest[calendarEventTargetProviderIdKey] ==
                    master.providerEventId,
              ))) {
        return;
      }
      await repository.upsertEvent(accountId: accountId, event: master);
    });
  }

  Future<void> replaceSeriesOccurrence(
    PendingOp completed,
    String oldId,
    CalendarEventDto event, {
    required Map<String, Object?> request,
    required List positions,
    required int index,
    required Map<String, Object?> position,
  }) async {
    await _database.transaction(() async {
      final old =
          await (_database.select(_database.calendarEvents)..where(
                (row) =>
                    row.id.equals(oldId) &
                    row.accountId.equals(accountId) &
                    row.providerCalendarId.equals(
                      completed.providerCalendarId!,
                    ),
              ))
              .getSingleOrNull();
      final nextId = CalendarRepository.eventId(
        accountId: accountId,
        provider: event.provider,
        providerCalendarId: event.providerCalendarId,
        providerEventId: event.providerEventId,
        providerOriginalStartKey: event.providerOriginalStartKey,
      );
      final dependent =
          await (_database.select(_database.pendingOps)..where(
                (row) =>
                    row.accountId.equals(accountId) &
                    row.eventId.equals(oldId) &
                    row.id.equals(completed.id).not(),
              ))
              .get();
      final laterSeries =
          await (_database.select(_database.pendingOps)..where(
                (row) =>
                    row.accountId.equals(accountId) &
                    row.providerCalendarId.equals(
                      completed.providerCalendarId!,
                    ) &
                    row.entityType.equals('event') &
                    row.id.equals(completed.id).not(),
              ))
              .get();
      final seriesProjectionPending =
          old != null &&
          laterSeries.any(
            (operation) =>
                operation.calendarRequest[calendarEventTargetProviderIdKey] ==
                old.providerRecurringEventId,
          );
      await repository.upsertEvent(accountId: accountId, event: event);
      if (old != null) {
        if (dependent.isNotEmpty || seriesProjectionPending) {
          await (_database.update(_database.calendarEvents)
                ..where((row) => row.id.equals(nextId)))
              .write(_pendingLocalEventProjection(old));
        }
        await locations.transfer(
          LocationItemIdentity(
            kind: LocationItemKind.event,
            accountId: accountId,
            sourceId: old.calendarSourceId,
            itemId: oldId,
          ),
          LocationItemIdentity(
            kind: LocationItemKind.event,
            accountId: accountId,
            sourceId: old.calendarSourceId,
            itemId: nextId,
          ),
        );
      }
      for (final pending in dependent) {
        final next = pending.calendarRequest;
        if (next.containsKey(calendarEventOriginalStartKey)) {
          next[calendarEventOriginalStartKey] = event.providerOriginalStartKey;
        }
        if (next.containsKey(calendarEventTargetProviderIdKey)) {
          next[calendarEventTargetProviderIdKey] =
              event.providerRecurringEventId;
        }
        await (_database.update(
          _database.pendingOps,
        )..where((row) => row.id.equals(pending.id))).write(
          PendingOpsCompanion(
            eventId: Value(nextId),
            requestJson: Value(jsonEncode(next)),
          ),
        );
      }
      await _rebaseDependentEventEdits(completed, event);
      await (_database.update(_database.pendingOps)..where(
            (row) =>
                row.id.equals(completed.id) &
                row.accountId.equals(accountId) &
                row.eventId.equals(oldId),
          ))
          .write(PendingOpsCompanion(eventId: Value(nextId)));
      if (oldId != nextId) {
        await (_database.delete(
          _database.calendarEvents,
        )..where((row) => row.id.equals(oldId))).go();
      }
      position['done'] = true;
      positions[index] = position;
      await saveSeriesRequest(completed, request);
    });
  }

  Future<bool> _rebaseDependentEventEdits(
    PendingOp completedOp,
    CalendarEventDto serverEvent,
  ) async {
    final descendants = await eventMutationDescendants(completedOp);
    if (descendants.isEmpty) {
      return false;
    }

    final acknowledgedFields = replay.eventMutationFields(
      completedOp.calendarRequest,
      _provider,
    );
    if (_provider == BusyProvider.microsoft &&
        acknowledgedFields.contains(replay.microsoftLocationStateField)) {
      acknowledgedFields.add('location');
    }
    final serverSnapshot = replay.semanticSnapshot(
      _provider,
      serverEvent.rawJson,
    );
    for (final descendant in descendants) {
      final descendantResourceId = await _pendingEventResourceId(descendant);
      if (descendant.providerCalendarId != serverEvent.providerCalendarId ||
          descendantResourceId != serverEvent.providerEventId) {
        // This is only an execution dependency. An occurrence response must
        // never become the acknowledged baseline for its recurring master (or
        // vice versa).
        continue;
      }
      final wholeEventBoundary =
          descendant.calendarOperationType == 'event.delete';
      final baseline = replay.eventBaselineSnapshot(
        _provider,
        descendant.baselineRawJson ?? '{}',
      );
      // Keep the original timestamp and untouched fields so a provider edit to
      // a different field is still detected by the dependent operation.
      for (final field in acknowledgedFields) {
        baseline[field] = serverSnapshot[field];
      }
      await (_database.update(
        _database.pendingOps,
      )..where((row) => row.id.equals(descendant.id))).write(
        PendingOpsCompanion(
          baselineRawJson: Value(
            jsonEncode({calendarEventSemanticBaselineKey: baseline}),
          ),
          baselineUpdatedUtc: wholeEventBoundary
              ? Value(serverEvent.updatedAtServer)
              : const Value.absent(),
          updatedAtUtc: Value(nowUtc().toIso8601String()),
        ),
      );
    }
    return true;
  }

  Future<List<PendingOp>> eventMutationDescendants(PendingOp ancestor) async {
    final operations =
        await (_database.select(_database.pendingOps)..where(
              (row) =>
                  row.accountId.equals(accountId) &
                  row.entityType.equals('event'),
            ))
            .get();
    final descendantIds = <String>{ancestor.id};
    var expanded = true;
    while (expanded) {
      expanded = false;
      for (final operation in operations) {
        if (descendantIds.contains(operation.id) ||
            !descendantIds.contains(operation.dependsOnOpId)) {
          continue;
        }
        descendantIds.add(operation.id);
        expanded = true;
      }
    }
    return operations
        .where(
          (operation) =>
              operation.id != ancestor.id &&
              descendantIds.contains(operation.id),
        )
        .toList(growable: false);
  }

  Future<String?> _pendingEventResourceId(PendingOp operation) async {
    final target = operation.calendarRequest[calendarEventTargetProviderIdKey]
        ?.toString()
        .trim();
    if (target != null && target.isNotEmpty) return target;
    final eventId = operation.eventId;
    if (eventId == null) return operation.localTempId;
    final local = await (_database.select(
      _database.calendarEvents,
    )..where((row) => row.id.equals(eventId))).getSingleOrNull();
    return local?.providerEventId ?? operation.localTempId;
  }

  Future<void> markRecurringRowsSynced(
    PendingOp completedOp,
    CalendarEvent local,
  ) async {
    await _database.transaction(() async {
      final recurringEventId = local.providerRecurringEventId;
      if (recurringEventId == null) return;
      final remaining =
          await (_database.select(_database.pendingOps)..where(
                (row) =>
                    row.accountId.equals(local.accountId) &
                    row.provider.equals(local.provider) &
                    row.providerCalendarId.equals(local.providerCalendarId) &
                    row.entityType.equals('event') &
                    row.id.equals(completedOp.id).not(),
              ))
              .get();
      // A later series edit owns the optimistic projection until it is acknowledged.
      if (remaining.any(
        (op) =>
            op.calendarRequest[calendarEventTargetProviderIdKey] ==
            recurringEventId,
      )) {
        return;
      }
      final pendingEventIds = remaining
          .map((op) => op.eventId)
          .whereType<String>()
          .toSet();
      await (_database.update(_database.calendarEvents)..where(
            (row) =>
                row.accountId.equals(local.accountId) &
                row.provider.equals(local.provider) &
                row.providerCalendarId.equals(local.providerCalendarId) &
                row.providerRecurringEventId.equals(recurringEventId) &
                row.syncStatus.equals('pending') &
                row.id.isNotIn(pendingEventIds),
          ))
          .write(
            CalendarEventsCompanion(
              syncStatus: const Value('synced'),
              updatedAtLocal: Value(nowUtc().millisecondsSinceEpoch),
            ),
          );
    });
  }

  Future<void> replaceLocalEvent(
    PendingOp op,
    CalendarEventDto serverEvent,
  ) async {
    final tempEventId = op.eventId;
    final tempProviderEventId = op.localTempId;
    final serverEventId = CalendarRepository.eventId(
      accountId: accountId,
      provider: serverEvent.provider,
      providerCalendarId: serverEvent.providerCalendarId,
      providerEventId: serverEvent.providerEventId,
      providerOriginalStartKey: serverEvent.providerOriginalStartKey,
    );

    await _database.transaction(() async {
      final descendants = await _sameEventMutationDescendants(
        creation: op,
        temporaryEventId: tempEventId,
        temporaryProviderEventId: tempProviderEventId,
        serverEvent: serverEvent,
      );
      for (final descendant in descendants) {
        await (_database.update(
          _database.pendingOps,
        )..where((row) => row.id.equals(descendant.id))).write(
          PendingOpsCompanion(
            baselineUpdatedUtc: Value(serverEvent.updatedAtServer),
            baselineRawJson: Value(jsonEncode(serverEvent.rawJson)),
            updatedAtUtc: Value(nowUtc().toIso8601String()),
          ),
        );
      }
      if (tempEventId != null) {
        final old = await (_database.select(
          _database.calendarEvents,
        )..where((r) => r.id.equals(tempEventId))).getSingleOrNull();
        await repository.upsertEvent(accountId: accountId, event: serverEvent);
        final replacement = await (_database.select(
          _database.calendarEvents,
        )..where((r) => r.id.equals(serverEventId))).getSingle();
        if (old != null) {
          final resolutions = LocationResolutionRepository(_database);
          await resolutions.transfer(
            LocationItemIdentity(
              kind: LocationItemKind.event,
              accountId: old.accountId,
              sourceId: old.calendarSourceId,
              itemId: old.id,
            ),
            LocationItemIdentity(
              kind: LocationItemKind.event,
              accountId: replacement.accountId,
              sourceId: replacement.calendarSourceId,
              itemId: replacement.id,
            ),
          );
          final oldSeriesId = _googleSeriesId(old);
          final replacementSeriesId = _googleSeriesId(replacement);
          if (oldSeriesId != null && replacementSeriesId != null) {
            await resolutions.transferGoogleSeriesSource(
              fromAccountId: old.accountId,
              fromSourceId: old.calendarSourceId,
              fromProviderSeriesId: oldSeriesId,
              toAccountId: replacement.accountId,
              toSourceId: replacement.calendarSourceId,
              toProviderSeriesId: replacementSeriesId,
            );
          }
          if (op.calendarOperationType == 'event.create' ||
              old.providerRecurringEventId == null) {
            await resolutions.reconcileGoogleSeriesMaster(replacement);
          }
          if (descendants.isNotEmpty) {
            await (_database.update(_database.calendarEvents)
                  ..where((row) => row.id.equals(serverEventId)))
                .write(_pendingLocalEventProjection(old));
          }
        }
      } else {
        await repository.upsertEvent(accountId: accountId, event: serverEvent);
      }
      await _removeMovedSeriesSourceRows(op);
      await _confirmDependentCopyDeletes(op, serverEventId);
      if (tempEventId != null && tempEventId != serverEventId) {
        await (_database.delete(
          _database.calendarEvents,
        )..where((row) => row.id.equals(tempEventId))).go();
        await _database.customStatement(
          'UPDATE pending_ops SET event_id = ? WHERE account_id = ? '
          'AND event_id = ?',
          [serverEventId, accountId, tempEventId],
        );
      }
      if (tempProviderEventId != null &&
          tempProviderEventId != serverEvent.providerEventId) {
        await _database.customStatement(
          'UPDATE pending_ops SET local_temp_id = ? WHERE account_id = ? '
          'AND local_temp_id = ?',
          [serverEvent.providerEventId, accountId, tempProviderEventId],
        );
      }
    });
  }

  Future<List<PendingOp>> _sameEventMutationDescendants({
    required PendingOp creation,
    required String? temporaryEventId,
    required String? temporaryProviderEventId,
    required CalendarEventDto serverEvent,
  }) async {
    if (temporaryEventId == null) return const [];
    return (await eventMutationDescendants(creation))
        .where((operation) {
          if (operation.eventId != temporaryEventId) {
            return false;
          }
          final target = operation
              .calendarRequest[calendarEventTargetProviderIdKey]
              ?.toString()
              .trim();
          return target == null ||
              target.isEmpty ||
              target == temporaryProviderEventId ||
              target == serverEvent.providerEventId;
        })
        .toList(growable: false);
  }

  CalendarEventsCompanion _pendingLocalEventProjection(CalendarEvent local) {
    return CalendarEventsCompanion(
      title: Value(local.title),
      description: Value(local.description),
      location: Value(local.location),
      locationLatitude: Value(local.locationLatitude),
      locationLongitude: Value(local.locationLongitude),
      allDay: Value(local.allDay),
      startDate: Value(local.startDate),
      startDateTime: Value(local.startDateTime),
      startTimeZone: Value(local.startTimeZone),
      endDate: Value(local.endDate),
      endDateTime: Value(local.endDateTime),
      endTimeZone: Value(local.endTimeZone),
      recurrenceJson: Value(local.recurrenceJson),
      remindersJson: Value(local.remindersJson),
      attendeesJson: Value(local.attendeesJson),
      categoriesJson: Value(local.categoriesJson),
      organizerJson: Value(local.organizerJson),
      creatorJson: Value(local.creatorJson),
      colorId: Value(local.colorId),
      colorHex: Value(local.colorHex),
      visibility: Value(local.visibility),
      transparencyOrShowAs: Value(local.transparencyOrShowAs),
      conferenceJson: Value(local.conferenceJson),
      attachmentsJson: Value(local.attachmentsJson),
      isCancelled: Value(local.isCancelled),
      isDeleted: Value(local.isDeleted),
      rawJson: Value(local.rawJson),
      createdAtLocal: Value(local.createdAtLocal),
      updatedAtLocal: Value(local.updatedAtLocal),
      syncStatus: const Value('pending'),
    );
  }

  Future<void> _removeMovedSeriesSourceRows(PendingOp op) async {
    if (op.calendarOperationType != 'event.move') return;
    final request = op.calendarRequest;
    if (request[calendarEventRecurringScopeKey]?.toString() != 'entireSeries') {
      return;
    }
    final recurringEventId = request[calendarEventTargetProviderIdKey]
        ?.toString()
        .trim();
    final sourceCalendarId = op.providerCalendarId;
    if (recurringEventId == null ||
        recurringEventId.isEmpty ||
        sourceCalendarId == null) {
      return;
    }
    await (_database.delete(_database.calendarEvents)..where(
          (row) =>
              row.accountId.equals(accountId) &
              row.provider.equals(op.provider ?? _provider.storageValue) &
              row.providerCalendarId.equals(sourceCalendarId) &
              (row.providerEventId.equals(recurringEventId) |
                  row.providerRecurringEventId.equals(recurringEventId)),
        ))
        .go();
  }

  Future<void> _confirmDependentCopyDeletes(
    PendingOp completedCreate,
    String destinationEventId,
  ) async {
    if (completedCreate.calendarOperationType != 'event.create') return;
    final dependents = await (_database.select(
      _database.pendingOps,
    )..where((row) => row.dependsOnOpId.equals(completedCreate.id))).get();
    for (final dependent in dependents) {
      final request = dependent.calendarRequest;
      if (request[calendarEventCopyConfirmationRequiredKey] != true) continue;
      request[calendarEventCopyConfirmedKey] = true;
      request[calendarEventCopyDestinationEventIdKey] = destinationEventId;
      await (_database.update(_database.pendingOps)
            ..where((row) => row.id.equals(dependent.id)))
          .write(PendingOpsCompanion(requestJson: Value(jsonEncode(request))));
    }
  }

  Future<void> markDeleted(PendingOp op) async {
    final eventId = op.eventId;
    if (eventId == null) {
      return;
    }
    final request = op.calendarRequest;
    final scope = request[calendarEventRecurringScopeKey]?.toString();
    if (scope == 'entireSeries' || scope == 'thisAndFuture') {
      final local = await (_database.select(
        _database.calendarEvents,
      )..where((row) => row.id.equals(eventId))).getSingleOrNull();
      final recurringEventId = local?.providerRecurringEventId;
      if (local != null && recurringEventId != null) {
        if (scope == 'entireSeries') {
          await locations.removeGoogleSeriesSource(
            accountId: local.accountId,
            sourceId: local.calendarSourceId,
            providerSeriesId: recurringEventId,
          );
        }
        await (_database.update(_database.calendarEvents)..where((row) {
              var predicate =
                  row.accountId.equals(local.accountId) &
                  row.provider.equals(local.provider) &
                  row.providerCalendarId.equals(local.providerCalendarId) &
                  (row.providerRecurringEventId.equals(recurringEventId) |
                      (scope == 'entireSeries'
                          ? row.providerEventId.equals(recurringEventId)
                          : const Constant(false)));
              if (scope == 'thisAndFuture') {
                predicate &= row.isDeleted.equals(true);
              }
              return predicate;
            }))
            .write(
              CalendarEventsCompanion(
                isDeleted: const Value(true),
                syncStatus: const Value('synced'),
                updatedAtLocal: Value(nowUtc().millisecondsSinceEpoch),
              ),
            );
        return;
      }
    }
    final local = await (_database.select(
      _database.calendarEvents,
    )..where((row) => row.id.equals(eventId))).getSingleOrNull();
    if (local != null &&
        local.provider == BusyProvider.google.storageValue &&
        local.providerRecurringEventId == null &&
        local.recurrenceJson != null) {
      await locations.removeGoogleSeriesSource(
        accountId: local.accountId,
        sourceId: local.calendarSourceId,
        providerSeriesId: local.providerEventId,
      );
    }
    await (_database.update(
      _database.calendarEvents,
    )..where((row) => row.id.equals(eventId))).write(
      CalendarEventsCompanion(
        isDeleted: const Value(true),
        syncStatus: const Value('synced'),
        updatedAtLocal: Value(nowUtc().millisecondsSinceEpoch),
      ),
    );
  }
}
