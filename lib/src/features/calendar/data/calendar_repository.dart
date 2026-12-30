import 'dart:convert';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../calendar_providers/calendar_colors.dart';
import '../../../calendar_providers/calendar_create_identity.dart';
import '../../../calendar_providers/calendar_description.dart';
import '../../../calendar_providers/calendar_mutation.dart';
import '../../../calendar_providers/calendar_sync_dto.dart';
import '../../../dav/ical/dav_native_export.dart';
import '../../../dav/ical/ical_semantics.dart';
import '../../../dav/mutation/dav_collection_administration.dart';
import '../../../dav/mutation/dav_pending_operations.dart';
import '../../../dav/mutation/dav_projection_mutations.dart';
import '../../../dav/nextcloud/nextcloud_collection_service.dart';
import '../../../db/app_database.dart';
import '../../../db/creation_receipt_store.dart';
import '../../../google_calendar/google_calendar_mapper.dart';
import '../../../microsoft_calendar/microsoft_calendar_mapper.dart';
import '../../../microsoft_calendar/microsoft_shared_calendar_address.dart';
import '../../maps/data/location_resolution_repository.dart';
import '../../maps/domain/location_result.dart';
import '../../notifications/notification_schedule_service.dart';
import '../../recurrence/domain/series_timing_change.dart';
import '../domain/event_editor_draft.dart';
import '../domain/event_timing_policy.dart';
import '../domain/google_status_event.dart';
import 'calendar_event_detail.dart';
import 'calendar_event_mover.dart';
import 'calendar_event_projection.dart';
import 'calendar_identity.dart';
import 'calendar_json.dart';
import 'calendar_series_timing.dart';
import 'calendar_source.dart';
import 'calendar_source_store.dart';
import 'calendar_sync_store.dart';
import 'cloud_series_projection.dart';
import 'dav_event_store.dart';

export 'calendar_source.dart';

typedef CalendarEventRecoveryFetcher = Future<CalendarEventDto> Function({
  required String calendarId,
  required String eventId,
});

final class ImportedEventException {
  const ImportedEventException({
    required this.originalStart,
    required this.cancelled,
    required this.fields,
  });

  /// The original recurrence position, not the moved start time.
  final String originalStart;
  final bool cancelled;
  final Map<String, Object?> fields;
}

class CalendarRepository {
  CalendarRepository({
    required AppDatabase database,
    NextcloudCollectionService Function(String accountId)? nextcloudCollections,
    DavCollectionAdministration Function(String accountId)? genericCollections,
    DateTime Function()? now,
    String? localTimeZone,
    Future<void> Function()? onNotificationScheduleChanged,
  }) : _database = database,
       _sources = CalendarSourceStore(
         database,
         now ?? DateTime.now,
         nextcloudCollections,
         genericCollections,
         onNotificationScheduleChanged,
       ),
       _now = now ?? DateTime.now,
       _localTimeZone = localTimeZone,
       _onNotificationScheduleChanged = onNotificationScheduleChanged;

  final AppDatabase _database;
  final CalendarSourceStore _sources;
  final DateTime Function() _now;
  final String? _localTimeZone;
  final Future<void> Function()? _onNotificationScheduleChanged;

  late final _dav = DavEventStore(
    _database,
    _now,
    _localTimeZone,
    loadEventDetail: loadEventDetail,
    refreshNotifications: _rebuildEventNotificationsFor,
  );
  late final _moves = CalendarEventMover(
    _database,
    _now,
    _localTimeZone,
    _sources,
    _dav,
    _series,
    createCopy: (draft, policy) => createLocalEvent(
      draft,
      guestUpdatePolicy: policy,
      rebuildNotifications: false,
    ),
  );
  late final _series = CloudSeriesProjection(_database, _now);
  late final _sync = CalendarSyncStore(_database, _now);

  static const syncStateId = CalendarIdentity.syncStateId;
  static const sourceId = CalendarIdentity.sourceId;
  static const eventId = CalendarIdentity.eventId;
  Stream<List<CalendarSourceEntity>> watchSourcesForAccounts(
    List<String> accountIds,
  ) => _sources.watchSourcesForAccounts(accountIds);

  Future<List<CalendarSourceEntity>> listVisibleSources(
    List<String> accountIds,
  ) => _sources.listVisibleSources(accountIds);

  Future<void> setSourceSelected(String sourceId, bool selected) =>
      _sources.setSourceSelected(sourceId, selected);

  Future<void> setSourceRemindersEnabled(String sourceId, bool enabled) =>
      _sources.setSourceRemindersEnabled(sourceId, enabled);

  Future<void> setSourceProviderHidden(String sourceId, bool hidden) =>
      _sources.setSourceProviderHidden(sourceId, hidden);

  Future<String> createLocalSource({
    required String accountId,
    required String summary,
  }) => _sources.createLocalSource(accountId: accountId, summary: summary);

  Future<void> renameLocalSource(String sourceId, String summary) =>
      _sources.renameLocalSource(sourceId, summary);

  Future<void> setSourceColor(String sourceId, CalendarColorChoice choice) =>
      _sources.setSourceColor(sourceId, choice);

  Future<void> deleteLocalSource(String sourceId) =>
      _sources.deleteLocalSource(sourceId);

  Future<void> upsertSource({
    required String accountId,
    required CalendarSourceDto source,
    bool reopenLocallyRemovedOwner = false,
  }) => _sources.upsertSource(
    accountId: accountId,
    source: source,
    reopenLocallyRemovedOwner: reopenLocallyRemovedOwner,
  );

  Future<void> reconcileProviderSourceSnapshot({
    required String accountId,
    required BusyProvider provider,
    required Set<String> activeProviderCalendarIds,
  }) => _sources.reconcileProviderSourceSnapshot(
    accountId: accountId,
    provider: provider,
    activeProviderCalendarIds: activeProviderCalendarIds,
  );

  Future<void> restoreSourceAfterRemovalFailure(PendingOp op) =>
      _sources.restoreSourceAfterRemovalFailure(op);

  Future<void> discardPendingCalendarCreation(PendingOp op) =>
      _sources.discardPendingCalendarCreation(op);

  Future<void> restoreSourceAfterPatchDiscard(PendingOp op) =>
      _sources.restoreSourceAfterPatchDiscard(op);

  Future<void> saveSyncState({
    required String accountId,
    required BusyProvider provider,
    required String syncKind,
    String? calendarSourceId,
    String? rangeStart,
    String? rangeEnd,
    required String cursorKind,
    required String cursorValue,
    bool full = false,
    String? lastError,
    String? stateJson,
  }) => _sync.saveSyncState(
    accountId: accountId,
    provider: provider,
    syncKind: syncKind,
    calendarSourceId: calendarSourceId,
    rangeStart: rangeStart,
    rangeEnd: rangeEnd,
    cursorKind: cursorKind,
    cursorValue: cursorValue,
    full: full,
    lastError: lastError,
    stateJson: stateJson,
  );

  Future<void> commitEventSync({
    required String accountId,
    required BusyProvider provider,
    required String providerCalendarId,
    required String syncKind,
    required DateTime rangeStart,
    required DateTime rangeEnd,
    required Set<String>? returnedLocalEventIds,
    required String cursorKind,
    required String cursorValue,
    String? stateJson,
  }) => _sync.commitEventSync(
    accountId: accountId,
    provider: provider,
    providerCalendarId: providerCalendarId,
    syncKind: syncKind,
    rangeStart: rangeStart,
    rangeEnd: rangeEnd,
    returnedLocalEventIds: returnedLocalEventIds,
    cursorKind: cursorKind,
    cursorValue: cursorValue,
    stateJson: stateJson,
  );

  Future<String?> markMicrosoftRemovedEventDeleted({
    required String accountId,
    required String providerCalendarId,
    required String providerEventId,
  }) => _sync.markMicrosoftRemovedEventDeleted(
    accountId: accountId,
    providerCalendarId: providerCalendarId,
    providerEventId: providerEventId,
  );

  Future<String?> markGoogleRemovedEventDeleted({
    required String accountId,
    required String providerCalendarId,
    required String providerEventId,
  }) => _sync.markGoogleRemovedEventDeleted(
    accountId: accountId,
    providerCalendarId: providerCalendarId,
    providerEventId: providerEventId,
  );

  Future<void> markExpandedRecurringMastersDeleted({
    required String accountId,
    required BusyProvider provider,
    required String providerCalendarId,
    required Set<String> providerRecurringEventIds,
  }) => _sync.markExpandedRecurringMastersDeleted(
    accountId: accountId,
    provider: provider,
    providerCalendarId: providerCalendarId,
    providerRecurringEventIds: providerRecurringEventIds,
  );

  Future<SyncCursor?> syncState({
    required String accountId,
    required BusyProvider provider,
    required String syncKind,
    String? calendarSourceId,
  }) => _sync.syncState(
    accountId: accountId,
    provider: provider,
    syncKind: syncKind,
    calendarSourceId: calendarSourceId,
  );

  Future<CalendarEventDetail?> loadEventDetail(String eventId) async {
    final row = await (_database.select(
      _database.calendarEvents,
    )..where((event) => event.id.equals(eventId))).getSingleOrNull();
    return row == null ? null : CalendarEventDetail.fromRow(row);
  }

  Future<CalendarEventDetail?> changeNextcloudUriAttachmentReference({
    required String accountId,
    required String eventId,
    String? addUrl,
    String? removeUrl,
  }) => _dav.changeNextcloudUriAttachmentReference(
    accountId: accountId,
    eventId: eventId,
    addUrl: addUrl,
    removeUrl: removeUrl,
  );

  Future<String?> nativeEventExport(
    String eventId, {
    bool forDisplay = false,
    bool singleOccurrence = false,
  }) async {
    final detail = await loadEventDetail(eventId);
    if (detail == null) throw StateError('The event is no longer available.');
    if (detail.davCollectionId == null) return null;
    final queue = DavPendingOperationQueue(
      database: _database,
      nowUtc: () => _now().toUtc(),
    );
    final read = forDisplay
        ? queue.visibleRawIcsForObject
        : queue.exportRawIcsForObject;
    final document = detail.davObjectId == null
        ? await loadEventTimeZoneDocument(detail)
        : await read(
            accountId: detail.accountId,
            collectionId: detail.davCollectionId!,
            objectId: detail.davObjectId!,
          );
    if (document == null) {
      throw StateError('The authoritative calendar resource is unavailable.');
    }
    if (!singleOccurrence) return document;

    final key = detail.occurrenceKey;
    final storedStart = detail.allDay ? detail.startDate : detail.startDateTime;
    final zone = detail.startTimeZone;
    if (key == null || storedStart == null) {
      throw StateError('The calendar occurrence is no longer available.');
    }
    final utc = storedStart.endsWith('Z');
    final wallTime = DateTime.parse(
      detail.allDay
          ? '${storedStart}T00:00:00Z'
          : utc
          ? storedStart
          : '${storedStart}Z',
    );
    return exportDavEventOccurrence(
      document,
      occurrenceKey: key,
      projectedStart: IcalTemporalValue(
        rawValue: storedStart,
        kind: switch ((detail.allDay, zone)) {
          (true, _) => IcalTemporalKind.date,
          (_, _) when utc => IcalTemporalKind.utcDateTime,
          (_, null) => IcalTemporalKind.floatingDateTime,
          _ => IcalTemporalKind.tzidDateTime,
        },
        localValue: wallTime,
        timeZoneId: zone,
      ),
      standaloneUid: '$eventId@busymax',
    );
  }

  /// Uses the editable document, including queued local changes and its
  /// embedded VTIMEZONE rules, rather than a provider or machine-zone guess.
  Future<String?> loadEventTimeZoneDocument(CalendarEventDetail detail) async {
    final collectionId = detail.davCollectionId;
    if (collectionId == null) return null;
    if (detail.davObjectId == null) {
      final create = await _dav.pendingCreateForProjection(detail.id);
      return create == null ? null : pendingCreateRawIcs(create);
    }
    return DavPendingOperationQueue(
      database: _database,
      nowUtc: () => _now().toUtc(),
    ).editableRawIcsForObject(
      accountId: detail.accountId,
      collectionId: collectionId,
      objectId: detail.davObjectId!,
    );
  }

  Future<void> discardPendingEventCreation(PendingOp op) async {
    if (calendarOperationType(op) != 'event.create') return;
    final eventId = op.eventId;
    if (eventId == null) return;
    final accountOperations = await (_database.select(
      _database.pendingOps,
    )..where((row) => row.accountId.equals(op.accountId))).get();
    final discardedIds = <String>{op.id};
    var changed = true;
    while (changed) {
      changed = false;
      for (final operation in accountOperations) {
        if (discardedIds.contains(operation.id) ||
            (operation.eventId != eventId &&
                !discardedIds.contains(operation.dependsOnOpId))) {
          continue;
        }
        discardedIds.add(operation.id);
        changed = true;
      }
    }
    final createdEventIds = {
      for (final operation in accountOperations)
        if (discardedIds.contains(operation.id) &&
            calendarOperationType(operation) == 'event.create' &&
            operation.eventId != null)
          operation.eventId!,
    };
    await _database.transaction(() async {
      for (final operation in accountOperations) {
        if (!discardedIds.contains(operation.id) ||
            operation.entityType != 'event' ||
            operation.eventId == null ||
            createdEventIds.contains(operation.eventId)) {
          continue;
        }
        await _restoreEventProjectionAfterDiscard(
          operation,
          ignoredOperationIds: discardedIds,
        );
      }
      await (_database.delete(
        _database.pendingOps,
      )..where((row) => row.id.isIn(discardedIds))).go();
      await (_database.delete(_database.calendarEvents)..where(
            (row) =>
                row.accountId.equals(op.accountId) &
                row.id.isIn(createdEventIds),
          ))
          .go();
    });
    await _rebuildEventNotificationsFor({op.accountId});
  }

  Future<void> restoreEventAfterMutationDiscard(
    PendingOp op, {
    CalendarEventRecoveryFetcher? fetchProviderEvent,
  }) async {
    if (op.entityType != 'event' ||
        calendarOperationType(op) == 'event.create') {
      return;
    }
    final request = calendarJsonMap(op.requestJson);
    final seriesTiming = request[calendarEventSeriesTimingKey] is Map;
    if (seriesTiming && request[calendarEventSeriesCheckedMasterKey] is Map) {
      // A master update can reset exceptions. Retain their durable snapshots
      // until replay has restored them, including when the HTTP response was
      // lost. An unchanged checked revision proves that no write was accepted.
      final checked = calendarJsonObject(
        request[calendarEventSeriesCheckedMasterKey],
      );
      final masterId = request[calendarEventTargetProviderIdKey]?.toString();
      final checkedRevision = checked['etag'] ?? checked['changeKey'];
      final providerMaster =
          fetchProviderEvent != null &&
              masterId != null &&
              checkedRevision != null
          ? await fetchProviderEvent(
              calendarId: op.providerCalendarId!,
              eventId: masterId,
            )
          : null;
      if (providerMaster == null ||
          providerMaster.etagOrChangeKey != checkedRevision ||
          request[calendarEventSeriesAppliedMasterKey] is Map) {
        throw StateError(
          'The provider may have accepted part of this series edit. Retry must '
          'finish preserving its exceptions before this recovery record can be discarded.',
        );
      }
    }
    final eventId = op.eventId;
    if (eventId == null) {
      throw StateError('The event recovery identity is unavailable.');
    }
    final target = await (_database.select(
      _database.calendarEvents,
    )..where((row) => row.id.equals(eventId))).getSingleOrNull();
    if (target == null) return;
    final provider = BusyProviderCodec.requireStorageValue(target.provider);
    CalendarEventDto? providerSnapshot;
    final operationBaseline = seriesTiming
        ? const <String, Object?>{}
        : calendarJsonMap(op.baselineRawJson);
    final recoveryBaseline = operationBaseline.isNotEmpty
        ? operationBaseline
        : calendarJsonMap(target.baselineRawJson);
    if (!seriesTiming &&
        !_isCompleteProviderEventBaseline(provider, recoveryBaseline)) {
      if (fetchProviderEvent == null) {
        throw StateError('The provider event recovery client is unavailable.');
      }
      providerSnapshot = await fetchProviderEvent(
        calendarId: target.providerCalendarId,
        eventId: target.providerEventId,
      );
    }
    await _database.transaction(
      () => _restoreEventProjectionAfterDiscard(
        op,
        ignoredOperationIds: {op.id},
        providerSnapshot: providerSnapshot,
      ),
    );
    await _rebuildEventNotificationsFor({op.accountId});
  }

  Future<void> _restoreEventProjectionAfterDiscard(
    PendingOp op, {
    required Set<String> ignoredOperationIds,
    CalendarEventDto? providerSnapshot,
  }) async {
    final eventId = op.eventId;
    if (eventId == null) return;
    final target = await (_database.select(
      _database.calendarEvents,
    )..where((row) => row.id.equals(eventId))).getSingleOrNull();
    if (target == null) return;
    final request = calendarJsonMap(op.requestJson);
    final seriesTiming = request[calendarEventSeriesTimingKey];
    final seriesProviderEventId = request[calendarEventTargetProviderIdKey]
        ?.toString();
    final affectedEvents = seriesProviderEventId == null
        ? [target]
        : await (_database.select(_database.calendarEvents)..where(
                (row) =>
                    row.accountId.equals(target.accountId) &
                    row.provider.equals(target.provider) &
                    row.providerCalendarId.equals(target.providerCalendarId) &
                    (row.id.equals(target.id) |
                        row.providerEventId.equals(seriesProviderEventId) |
                        row.providerRecurringEventId.equals(
                          seriesProviderEventId,
                        )),
              ))
              .get();
    final affectedIds = {for (final event in affectedEvents) event.id};
    final remainingOperations =
        await (_database.select(_database.pendingOps)..where(
              (row) =>
                  row.accountId.equals(op.accountId) &
                  row.entityType.equals('event') &
                  row.id.isNotIn(ignoredOperationIds) &
                  row.eventId.isIn(affectedIds),
            ))
            .get();
    if (remainingOperations.isNotEmpty) {
      if (seriesTiming is Map) {
        throw StateError(
          'This series edit has dependent edits. Resolve those edits before '
          'discarding their recurrence identities.',
        );
      }
      return;
    }

    for (final event in affectedEvents) {
      if (seriesTiming is Map) {
        final projection = calendarJsonMap(
          event.rawJson,
        )['_seriesTimingProjection'];
        if (event.providerEventId.startsWith('local:series:') &&
            projection is Map &&
            projection['signature'] == seriesTiming['signature']) {
          await (_database.delete(
            _database.calendarEvents,
          )..where((row) => row.id.equals(event.id))).go();
          continue;
        }
        // Provider cancellation markers can contain only identity. They were
        // never optimistically edited and need no complete event baseline.
        if (event.syncStatus == 'synced' &&
            (event.isCancelled || event.isDeleted)) {
          continue;
        }
      }
      final provider = BusyProviderCodec.requireStorageValue(event.provider);
      final operationBaseline = event.id == eventId && seriesTiming is! Map
          ? calendarJsonMap(op.baselineRawJson)
          : const <String, Object?>{};
      final restored = event.id == eventId && providerSnapshot != null
          ? providerSnapshot
          : _eventFromRecoveryBaseline(
              event,
              provider,
              operationBaseline.isNotEmpty
                  ? operationBaseline
                  : calendarJsonMap(event.baselineRawJson),
            );
      final restoredId = CalendarRepository.eventId(
        accountId: event.accountId,
        provider: provider,
        providerCalendarId: restored.providerCalendarId,
        providerEventId: restored.providerEventId,
        providerOriginalStartKey: restored.providerOriginalStartKey,
      );
      if (restoredId != event.id) {
        throw StateError('The event recovery baseline identity changed.');
      }
      await upsertEvent(accountId: event.accountId, event: restored);
    }
  }

  CalendarEventDto _eventFromRecoveryBaseline(
    CalendarEvent event,
    BusyProvider provider,
    Map<String, Object?> baseline,
  ) {
    if (!_isCompleteProviderEventBaseline(provider, baseline)) {
      throw StateError('A complete event recovery baseline is unavailable.');
    }
    baseline.putIfAbsent('id', () => event.providerEventId);
    // Preserve the original-start component of the local row identity for
    // legacy occurrence rows, but never manufacture a series identity. The
    // provider baseline alone decides whether the restored event is recurring.
    switch (provider) {
      case BusyProvider.google:
        if (event.providerOriginalStartKey case final originalStart?) {
          baseline.putIfAbsent(
            'originalStartTime',
            () => originalStart.length == 10
                ? {'date': originalStart}
                : {'dateTime': originalStart},
          );
        }
      case BusyProvider.microsoft:
        if (event.providerOriginalStartKey case final originalStart?) {
          baseline.putIfAbsent('originalStart', () => originalStart);
        }
      case BusyProvider.appleICloud ||
          BusyProvider.nextcloud ||
          BusyProvider.caldav ||
          BusyProvider.deviceCalendars ||
          BusyProvider.webCal:
        break;
    }
    return switch (provider) {
      BusyProvider.google => googleCalendarEventFromJson(
        event.providerCalendarId,
        baseline,
      ),
      BusyProvider.microsoft => microsoftCalendarEventFromJson(
        event.providerCalendarId,
        baseline,
      ),
      BusyProvider.appleICloud ||
      BusyProvider.nextcloud ||
      BusyProvider.caldav ||
      BusyProvider.deviceCalendars ||
      BusyProvider.webCal => throw StateError(
        'Provider event recovery is unavailable for ${provider.storageValue}.',
      ),
    };
  }

  bool _isCompleteProviderEventBaseline(
    BusyProvider provider,
    Map<String, Object?> baseline,
  ) {
    if (baseline.isEmpty ||
        baseline.containsKey(calendarEventSemanticBaselineKey)) {
      return false;
    }
    final start = calendarJsonObject(baseline['start']);
    final end = calendarJsonObject(baseline['end']);
    return switch (provider) {
      BusyProvider.google =>
        _hasNonEmptyValue(start, 'date', 'dateTime') &&
            _hasNonEmptyValue(end, 'date', 'dateTime'),
      BusyProvider.microsoft =>
        _hasNonEmptyValue(start, 'dateTime') &&
            _hasNonEmptyValue(end, 'dateTime'),
      BusyProvider.appleICloud ||
      BusyProvider.nextcloud ||
      BusyProvider.caldav ||
      BusyProvider.deviceCalendars ||
      BusyProvider.webCal => false,
    };
  }

  bool _hasNonEmptyValue(
    Map<String, Object?> values,
    String key, [
    String? alternativeKey,
  ]) {
    final value = values[key]?.toString().trim();
    if (value != null && value.isNotEmpty) return true;
    final alternative = alternativeKey == null
        ? null
        : values[alternativeKey]?.toString().trim();
    return alternative != null && alternative.isNotEmpty;
  }

  /// Stores a provider event.
  ///
  /// Pull syncs must preserve local optimistic state while an event is dirty or
  /// has an outstanding mutation. Mutation acknowledgements remain
  /// authoritative so they can transition the row back to `synced`.
  Future<void> upsertEvent({
    required String accountId,
    required CalendarEventDto event,
    bool preservePendingLocalChanges = false,
  }) async {
    final now = _now().millisecondsSinceEpoch;
    final calendarSourceId = sourceId(
      accountId: accountId,
      provider: event.provider,
      providerCalendarId: event.providerCalendarId,
    );
    final id = eventId(
      accountId: accountId,
      provider: event.provider,
      providerCalendarId: event.providerCalendarId,
      providerEventId: event.providerEventId,
      providerOriginalStartKey: event.providerOriginalStartKey,
    );
    final eventRow = CalendarEventsCompanion.insert(
      id: id,
      accountId: accountId,
      calendarSourceId: calendarSourceId,
      provider: event.provider.storageValue,
      providerCalendarId: event.providerCalendarId,
      providerEventId: event.providerEventId,
      providerRecurringEventId: Value(event.providerRecurringEventId),
      providerOriginalStartKey: Value(event.providerOriginalStartKey),
      etagOrChangeKey: Value(event.etagOrChangeKey),
      status: Value(event.status),
      title: event.title,
      description: Value(event.description),
      location: Value(event.location),
      locationLatitude: Value(event.locationPoint?.latitude),
      locationLongitude: Value(event.locationPoint?.longitude),
      allDay: Value(event.allDay),
      startDate: Value(event.startDate),
      startDateTime: Value(event.startDateTime),
      startTimeZone: Value(event.startTimeZone),
      endDate: Value(event.endDate),
      endDateTime: Value(event.endDateTime),
      endTimeZone: Value(event.endTimeZone),
      recurrenceJson: Value(encodeCalendarField(event.recurrenceJson)),
      remindersJson: Value(encodeCalendarField(event.remindersJson)),
      attendeesJson: Value(encodeCalendarField(event.attendeesJson)),
      categoriesJson: Value(encodeCalendarField(event.categoriesJson)),
      organizerJson: Value(encodeCalendarField(event.organizerJson)),
      creatorJson: Value(encodeCalendarField(event.creatorJson)),
      colorId: Value(event.colorId),
      colorHex: Value(event.colorHex),
      visibility: Value(event.visibility),
      transparencyOrShowAs: Value(event.transparencyOrShowAs),
      eventType: Value(event.eventType),
      webLink: Value(event.webLink),
      conferenceJson: Value(encodeCalendarField(event.conferenceJson)),
      attachmentsJson: Value(encodeCalendarField(event.attachmentsJson)),
      isCancelled: Value(event.isCancelled),
      isDeleted: Value(event.isDeleted),
      rawJson: Value(jsonEncode(event.rawJson)),
      createdAtServer: Value(event.createdAtServer),
      updatedAtServer: Value(event.updatedAtServer),
      createdAtLocal: now,
      updatedAtLocal: now,
      syncStatus: const Value('synced'),
      baselineRawJson: Value(jsonEncode(event.rawJson)),
    );
    if (!preservePendingLocalChanges) {
      await _database
          .into(_database.calendarEvents)
          .insertOnConflictUpdate(eventRow);
      await _reconcileGoogleSeriesMaster(id, event);
      return;
    }

    var stored = false;
    await _database.transaction(() async {
      final seriesEdits =
          await (_database.select(_database.pendingOps)..where(
                (row) =>
                    row.accountId.equals(accountId) &
                    row.provider.equals(event.provider.storageValue) &
                    row.providerCalendarId.equals(event.providerCalendarId) &
                    row.entityType.equals('event'),
              ))
              .get();
      for (final edit in seriesEdits) {
        final request = calendarJsonMap(edit.requestJson);
        if (request[calendarEventSeriesTimingKey] is! Map) continue;
        final target = request[calendarEventTargetProviderIdKey];
        final applied = request[calendarEventSeriesAppliedMasterKey];
        final split =
            event.provider == BusyProvider.google &&
                request[calendarEventRecurringScopeKey] == 'thisAndFuture'
            ? edit.id.replaceAll('-', '').toLowerCase()
            : null;
        final identities = {
          target,
          if (applied is Map) applied['id'],
          if (split != null) split,
        };
        if (identities.contains(event.providerEventId) ||
            (event.providerRecurringEventId != null &&
                identities.contains(event.providerRecurringEventId))) {
          return;
        }
      }
      final localEvent = await (_database.select(
        _database.calendarEvents,
      )..where((row) => row.id.equals(id))).getSingleOrNull();
      if (localEvent != null) {
        if (localEvent.syncStatus != 'synced') {
          return;
        }
        final pendingMutation =
            await (_database.select(_database.pendingOps)
                  ..where(
                    (row) =>
                        row.accountId.equals(accountId) &
                        row.entityType.equals('event') &
                        row.eventId.equals(id),
                  )
                  ..limit(1))
                .getSingleOrNull();
        if (pendingMutation != null) {
          return;
        }
      }
      await _database
          .into(_database.calendarEvents)
          .insertOnConflictUpdate(eventRow);
      stored = true;
    });
    if (stored) await _reconcileGoogleSeriesMaster(id, event);
  }

  Future<void> _reconcileGoogleSeriesMaster(
    String eventId,
    CalendarEventDto event,
  ) async {
    if (event.provider != BusyProvider.google ||
        event.providerRecurringEventId != null) {
      return;
    }
    final row = await (_database.select(
      _database.calendarEvents,
    )..where((candidate) => candidate.id.equals(eventId))).getSingleOrNull();
    if (row != null) {
      await LocationResolutionRepository(_database)
          .reconcileGoogleSeriesMaster(row);
    }
  }

  Future<String> createLocalEvent(
    EventEditorDraft draft, {
    CalendarGuestUpdatePolicy guestUpdatePolicy =
        CalendarGuestUpdatePolicy.send,
    bool rebuildNotifications = true,
    String? creationId,
  }) async {
    Future<String> create() => _createLocalEvent(
      draft,
      guestUpdatePolicy: guestUpdatePolicy,
      rebuildNotifications: false,
    );
    final result = creationId == null
        ? (resultId: await create(), created: true)
        : await CreationReceiptStore(_database).createOnce(
            kind: CreationKind.event,
            id: creationId,
            create: create,
          );
    if (result.created && rebuildNotifications) {
      await _refreshCommittedEventNotifications({draft.accountId});
    }
    return result.resultId;
  }

  Future<String> _createLocalEvent(
    EventEditorDraft draft, {
    CalendarGuestUpdatePolicy guestUpdatePolicy =
        CalendarGuestUpdatePolicy.send,
    bool rebuildNotifications = true,
  }) async {
    final source = await (_database.select(
      _database.calendarSources,
    )..where((row) => row.id.equals(draft.sourceId))).getSingle();
    await requireWritableCalendarSource(
      source,
      database: _database,
      operation: CalendarMutationOperation.createEvent,
    );
    if (source.accountId != draft.accountId ||
        source.providerCalendarId != draft.providerCalendarId) {
      throw CalendarMutationNotAllowed(
        operation: CalendarMutationOperation.createEvent,
        sourceId: source.id,
      );
    }
    if (source.davCollectionId != null) {
      return _dav.create(
        source,
        draft,
        rebuildNotifications: rebuildNotifications,
      );
    }
    if (draft.urlChanged || (draft.attachments?.isNotEmpty ?? false)) {
      throw UnsupportedError(
        'Choose a CalDAV calendar to save the URL and attachments.',
      );
    }
    if (draft.participants != null) {
      throw UnsupportedError('Choose a CalDAV calendar to save participants.');
    }
    final calendarCreateOp = await _sources.pendingCalendarCreate(source.id);
    final now = _now().millisecondsSinceEpoch;
    final provider = BusyProviderCodec.requireStorageValue(source.provider);
    if (provider == BusyProvider.google) {
      validateGoogleStatusEvent(
        primaryCalendar: source.primaryCalendar,
        eventType: draft.eventType,
        originalEventType: null,
        allDay: draft.allDay,
        start: draft.start,
        end: draft.end,
        visibility: draft.visibilityOrSensitivity,
        transparency: draft.showAs,
        properties: draft.googleStatusProperties,
      );
    }
    final conferenceRequest = buildConferenceRequest(draft, provider);
    final localEventId = 'local:${const Uuid().v4()}';
    final operationId = const Uuid().v4();
    final startTimeZone = effectiveStartTimeZone(
      draft,
      source.timeZone,
      _localTimeZone,
    );
    final endTimeZone = effectiveEndTimeZone(
      draft,
      source.timeZone,
      startTimeZone,
      _localTimeZone,
    );
    final id = eventId(
      accountId: draft.accountId,
      provider: provider,
      providerCalendarId: draft.providerCalendarId,
      providerEventId: localEventId,
    );
    final request = eventRequest(
      draft,
      provider,
      isCreate: true,
      startTimeZone: startTimeZone,
      endTimeZone: endTimeZone,
      conference: conferenceRequest,
      guestUpdatePolicy: guestUpdatePolicy,
    );
    switch (provider) {
      case BusyProvider.google:
        request[calendarEventGoogleCreateIdKey] = googleCalendarCreateEventId(
          operationId,
        );
      case BusyProvider.microsoft:
        request[calendarEventMicrosoftTransactionIdKey] =
            microsoftCalendarCreateTransactionId(operationId);
      case BusyProvider.appleICloud:
      case BusyProvider.nextcloud:
      case BusyProvider.caldav:
      case BusyProvider.deviceCalendars:
      case BusyProvider.webCal:
        break;
    }
    final requestJson = jsonEncode(request);
    await _database.transaction(() async {
      await _database
          .into(_database.calendarEvents)
          .insert(
            CalendarEventsCompanion.insert(
              id: id,
              accountId: draft.accountId,
              calendarSourceId: draft.sourceId,
              provider: source.provider,
              providerCalendarId: draft.providerCalendarId,
              providerEventId: localEventId,
              title: draft.title.trim(),
              description: Value(draft.description),
              location: Value(draft.location),
              locationLatitude: Value(
                provider == BusyProvider.microsoft
                    ? draft.effectiveLocationPoint?.latitude
                    : null,
              ),
              locationLongitude: Value(
                provider == BusyProvider.microsoft
                    ? draft.effectiveLocationPoint?.longitude
                    : null,
              ),
              allDay: Value(draft.allDay),
              startDate: Value(draft.allDay ? calendarDate(draft.start) : null),
              startDateTime: Value(
                draft.allDay
                    ? null
                    : eventDateTimeWireValue(draft.start, startTimeZone),
              ),
              startTimeZone: Value(startTimeZone),
              endDate: Value(draft.allDay ? calendarDate(draft.end) : null),
              endDateTime: Value(
                draft.allDay
                    ? null
                    : eventDateTimeWireValue(draft.end, endTimeZone),
              ),
              endTimeZone: Value(endTimeZone),
              recurrenceJson: Value(encodeCalendarField(draft.recurrence)),
              remindersJson: Value(encodeCalendarField(draft.reminders)),
              attendeesJson: Value(
                encodeCalendarField(localAttendeesJson(draft, provider)),
              ),
              categoriesJson: Value(
                encodeCalendarField(categoriesJson(draft, provider)),
              ),
              organizerJson: Value(
                encodeCalendarField(optimisticOrganizer(draft, provider)),
              ),
              colorId: Value(draft.colorId),
              eventType: Value(draft.eventType),
              visibility: Value(draft.visibilityOrSensitivity),
              transparencyOrShowAs: Value(draft.showAs),
              conferenceJson: Value(
                encodeCalendarField(conferenceRequest ?? draft.conference),
              ),
              createdAtLocal: now,
              updatedAtLocal: now,
              syncStatus: const Value('pending'),
              rawJson: Value(jsonEncode(optimisticEventRaw(draft, provider))),
              baselineRawJson: const Value('{}'),
            ),
          );
      await _database
          .into(_database.pendingOps)
          .insert(
            PendingOpsCompanion.insert(
              id: operationId,
              accountId: draft.accountId,
              provider: Value(source.provider),
              entityType: 'event',
              operation: 'create',
              operationType: const Value('event.create'),
              calendarSourceId: Value(draft.sourceId),
              providerCalendarId: Value(draft.providerCalendarId),
              eventId: Value(id),
              localTempId: Value(localEventId),
              dependsOnOpId: Value(calendarCreateOp?.id),
              requestJson: requestJson,
              createdAtUtc: DateTime.now().toUtc().toIso8601String(),
              updatedAtUtc: DateTime.now().toUtc().toIso8601String(),
            ),
          );
      final selection = draft.locationChange.selection;
      if (provider == BusyProvider.google && selection != null) {
        await LocationResolutionRepository(_database).apply(
          LocationItemIdentity(
            kind: LocationItemKind.event,
            accountId: draft.accountId,
            sourceId: draft.sourceId,
            itemId: id,
          ),
          draft.location ?? '',
          LocationChange.replace(selection),
        );
      }
    });
    if (rebuildNotifications) {
      await _rebuildEventNotificationsFor({draft.accountId});
    }
    return operationId;
  }

  Future<List<String>> createImportedEventsBatch({
    required CalendarSourceEntity destination,
    required List<
      ({
        String icalUid,
        EventEditorDraft draft,
        List<ImportedEventException> exceptions,
      })
    >
    events,
  }) async {
    if (events.isEmpty) return const [];
    if (events.any(
      (event) =>
          event.draft.accountId != destination.accountId ||
          event.draft.sourceId != destination.id ||
          event.draft.providerCalendarId != destination.providerCalendarId ||
          event.draft.attendees.isNotEmpty ||
          event.draft.createConference ||
          event.draft.conference != null,
    )) {
      throw ArgumentError('The import batch contains an unsafe event draft.');
    }
    final operationIds = <String>[];
    await _database.transaction(() async {
      for (final event in events) {
        final operationId = await createLocalEvent(
          event.draft,
          guestUpdatePolicy: CalendarGuestUpdatePolicy.doNotSend,
          rebuildNotifications: false,
        );
        operationIds.add(operationId);
        final masterOp = await (_database.select(
          _database.pendingOps,
        )..where((row) => row.id.equals(operationId))).getSingle();
        if (destination.provider == BusyProvider.google) {
          final request = calendarJsonMap(masterOp.requestJson);
          request[calendarEventImportIcalUidKey] = event.icalUid;
          await (_database.update(
            _database.pendingOps,
          )..where((row) => row.id.equals(operationId))).write(
            PendingOpsCompanion(requestJson: Value(jsonEncode(request))),
          );
        }
        for (final exception in event.exceptions) {
          await _database
              .into(_database.pendingOps)
              .insert(
                PendingOpsCompanion.insert(
                  id: const Uuid().v4(),
                  accountId: destination.accountId,
                  provider: Value(destination.provider.storageValue),
                  entityType: 'event',
                  operation: 'importException',
                  operationType: const Value('event.importException'),
                  calendarSourceId: Value(destination.id),
                  providerCalendarId: Value(destination.providerCalendarId),
                  eventId: Value(masterOp.eventId),
                  dependsOnOpId: Value(operationId),
                  requestJson: jsonEncode({
                    'originalStart': exception.originalStart,
                    'cancelled': exception.cancelled,
                    ...exception.fields,
                  }),
                  createdAtUtc: _now().toUtc().toIso8601String(),
                  updatedAtUtc: _now().toUtc().toIso8601String(),
                ),
              );
        }
        await _database
            .into(_database.icalImportReceipts)
            .insert(
              IcalImportReceiptsCompanion.insert(
                calendarSourceId: destination.id,
                icalUid: event.icalUid,
                eventId: const Value(null),
                importedAtUtc: _now().toUtc().toIso8601String(),
              ),
            );
      }
    });
    await _rebuildEventNotificationsFor({destination.accountId});
    return operationIds;
  }

  Future<void> updateLocalEvent(
    EventEditorDraft draft, {
    CalendarGuestUpdatePolicy guestUpdatePolicy =
        CalendarGuestUpdatePolicy.send,
    EventTimingBaseline? timingBaseline,
  }) async {
    if (timingBaseline == null) {
      final notificationAccounts = {draft.accountId};
      final eventChanged = await _database.transaction(() {
        return _updateLocalEvent(
          draft,
          guestUpdatePolicy: guestUpdatePolicy,
          deferNotifications: true,
          notificationAccounts: notificationAccounts,
        );
      });
      if (eventChanged) {
        await _refreshCommittedEventNotifications(notificationAccounts);
      }
      return;
    }
    // Compare and change timing in the same transaction. Rebase unrelated
    // fields on the latest detail, including provider-only and HTML content.
    await _database.transaction(() async {
      final latest = draft.eventId == null
          ? null
          : await loadEventDetail(draft.eventId!);
      if (latest == null || !timingBaseline.matches(latest)) {
        throw const StaleEventTiming();
      }
      if (!detailAllowsTimingEdit(latest) ||
          latest.accountId != draft.accountId ||
          latest.sourceId != draft.sourceId ||
          latest.allDay != draft.allDay ||
          latest.providerCalendarId != draft.providerCalendarId) {
        throw CalendarMutationNotAllowed(
          operation: CalendarMutationOperation.editEvent,
          sourceId: draft.sourceId,
        );
      }
      if (draft.start == null ||
          draft.end == null ||
          !draft.end!.isAfter(draft.start!)) {
        throw ArgumentError('An event interval must be positive.');
      }
      await _updateLocalEvent(
        EventEditorDraft.fromEventDetail(latest).copyWith(
          start: draft.start,
          end: draft.end,
          recurringMutationScope: draft.recurringMutationScope,
          seriesTimingApproval: draft.seriesTimingApproval,
        ),
        guestUpdatePolicy: guestUpdatePolicy,
        timingOnly: true,
      );
    });
    await _refreshCommittedEventNotifications({draft.accountId});
  }

  Future<void> _refreshCommittedEventNotifications(Set<String> accounts) async {
    try {
      await _rebuildEventNotificationsFor(accounts);
    } on Object catch (error) {
      throw EventNotificationRefreshFailure(error);
    }
  }

  /// Returns the exact pattern proposal for the editor's confirmation step.
  /// Saving recomputes it, so approval cannot cover a subsequently changed edit.
  Future<SeriesTimingChange?> prepareSeriesTimingChange(
    EventEditorDraft draft, {
    bool timingOnly = false,
  }) async {
    final id = draft.eventId;
    if (id == null ||
        draft.start == null ||
        draft.end == null ||
        (draft.recurringMutationScope !=
                RecurringEventMutationScope.entireSeries &&
            draft.recurringMutationScope !=
                RecurringEventMutationScope.thisAndFuture)) {
      return null;
    }
    final existing = await (_database.select(
      _database.calendarEvents,
    )..where((row) => row.id.equals(id))).getSingle();
    if (!eventRequiresRecurringScope(existing) ||
        existing.calendarSourceId != draft.sourceId) {
      return null;
    }
    if (existing.davObjectId != null) {
      if (draft.recurringMutationScope !=
          RecurringEventMutationScope.entireSeries) {
        return null;
      }
      final source = await (_database.select(
        _database.calendarSources,
      )..where((row) => row.id.equals(existing.calendarSourceId))).getSingle();
      final raw = await DavPendingOperationQueue(database: _database)
          .editableRawIcsForObject(
            accountId: existing.accountId,
            collectionId: source.davCollectionId!,
            objectId: existing.davObjectId!,
          );
      final change = davSeriesTimingChange(
        raw,
        existing,
        draft.start!,
        draft.end!,
        draft.allDay,
        draft.startTimeZone,
      );
      if (change != null) {
        davSeriesTimingExceptionOperations(
          baselineRawIcs: raw,
          uid: existing.icalUid!,
          change: change,
        );
      }
      return change;
    }
    return cloudSeriesTimingChange(
      existing,
      await _series.masterBaseline(existing),
      draft,
      shiftExceptions: timingOnly,
    );
  }

  Future<bool> _updateLocalEvent(
    EventEditorDraft draft, {
    CalendarGuestUpdatePolicy guestUpdatePolicy =
        CalendarGuestUpdatePolicy.send,
    bool timingOnly = false,
    bool deferNotifications = false,
    Set<String>? notificationAccounts,
  }) async {
    if (draft.descriptionEditUnsafe) {
      throw const MicrosoftMeetingBodyEditUnsafe();
    }
    final eventId = draft.eventId;
    if (eventId == null) {
      await createLocalEvent(
        draft,
        guestUpdatePolicy: guestUpdatePolicy,
        rebuildNotifications: false,
      );
      return true;
    }
    final source = await (_database.select(
      _database.calendarSources,
    )..where((row) => row.id.equals(draft.sourceId))).getSingle();
    final existing = await (_database.select(
      _database.calendarEvents,
    )..where((row) => row.id.equals(eventId))).getSingle();
    final originalSource = await (_database.select(
      _database.calendarSources,
    )..where((row) => row.id.equals(existing.calendarSourceId))).getSingle();
    _requireMicrosoftSharedPrivateAccess(
      originalSource,
      existing,
      operation: CalendarMutationOperation.editEvent,
    );
    _requireFullEventEditingAllowed(existing);
    _requireAttendeeManagementAllowed(existing, draft);
    final editBaseline = eventEditBaseline(draft, existing);
    await requireWritableCalendarSource(
      source,
      database: _database,
      operation: CalendarMutationOperation.editEvent,
    );
    if (source.accountId != draft.accountId ||
        source.providerCalendarId != draft.providerCalendarId) {
      throw CalendarMutationNotAllowed(
        operation: CalendarMutationOperation.editEvent,
        sourceId: source.id,
      );
    }
    final sourceChanged =
        draft.accountId != existing.accountId ||
        draft.sourceId != existing.calendarSourceId ||
        draft.providerCalendarId != existing.providerCalendarId;
    if (sourceChanged && existing.eventType == 'fromGmail') {
      throw CalendarMutationNotAllowed(
        operation: CalendarMutationOperation.moveEvent,
        sourceId: existing.calendarSourceId,
      );
    }
    if (sourceChanged) {
      notificationAccounts?.add(existing.accountId);
      await requireWritableCalendarSource(
        originalSource,
        database: _database,
        operation: CalendarMutationOperation.deleteEvent,
      );
      await _moves.move(
        originalSource: originalSource,
        destinationSource: source,
        existing: existing,
        draft: draft,
        guestUpdatePolicy: guestUpdatePolicy,
      );
      return true;
    }
    if (source.provider != existing.provider ||
        source.accountId != existing.accountId ||
        source.providerCalendarId != existing.providerCalendarId) {
      throw CalendarMutationNotAllowed(
        operation: CalendarMutationOperation.editEvent,
        sourceId: source.id,
      );
    }
    if (source.davCollectionId != null) {
      await _dav.update(
        source,
        existing,
        draft,
        timingOnly: timingOnly,
        deferNotifications: deferNotifications,
      );
      return true;
    }
    if (draft.participants != null) {
      throw UnsupportedError('Choose a CalDAV calendar to save participants.');
    }
    final provider = BusyProviderCodec.requireStorageValue(source.provider);
    if (provider == BusyProvider.google) {
      validateGoogleStatusEvent(
        primaryCalendar: source.primaryCalendar,
        eventType: draft.eventType,
        originalEventType: existing.eventType ?? 'default',
        allDay: draft.allDay,
        start: draft.start,
        end: draft.end,
        visibility: draft.visibilityOrSensitivity,
        transparency: draft.showAs,
        properties: draft.googleStatusProperties,
      );
    }
    final recurringOccurrence = eventRequiresRecurringScope(existing);
    final recurringScope = draft.recurringMutationScope;
    if (recurringOccurrence && recurringScope == null) {
      throw UnsupportedError('A recurring-event editing scope is required.');
    }
    if (recurringScope == RecurringEventMutationScope.thisAndFuture &&
        provider != BusyProvider.google) {
      throw UnsupportedError(
        '${provider.displayName} does not expose a documented '
        'this-and-following mutation through this API.',
      );
    }
    if (recurringScope == RecurringEventMutationScope.thisAndFuture &&
        !storedGoogleEventCanSplit(existing)) {
      throw UnsupportedError(
        'This Google series contains event-type or conference data that '
        'cannot be split safely.',
      );
    }
    if (draft.recurrenceChanged && recurringOccurrence) {
      throw UnsupportedError(
        'Editing a recurring series from an individual occurrence is not '
        'supported.',
      );
    }
    final now = _now().millisecondsSinceEpoch;
    final conferenceRequest = buildConferenceRequest(draft, provider);
    final startTimeZone = effectiveStartTimeZone(
      draft,
      source.timeZone,
      _localTimeZone,
    );
    final endTimeZone = effectiveEndTimeZone(
      draft,
      source.timeZone,
      startTimeZone,
      _localTimeZone,
    );
    final seriesMutation =
        recurringOccurrence &&
        (recurringScope == RecurringEventMutationScope.entireSeries ||
            recurringScope == RecurringEventMutationScope.thisAndFuture);
    final seriesBaseline = seriesMutation
        ? await _series.masterBaseline(existing)
        : null;
    final seriesTiming = seriesMutation
        ? cloudSeriesTimingChange(
            existing,
            seriesBaseline!,
            draft,
            shiftExceptions: timingOnly,
          )
        : null;
    requireSeriesTimingApproval(draft, seriesTiming);
    final request = eventDeltaRequest(
      draft,
      editBaseline,
      provider,
      startTimeZone: startTimeZone,
      endTimeZone: endTimeZone,
      conference: conferenceRequest,
      guestUpdatePolicy: guestUpdatePolicy,
    );
    if (timingOnly) {
      request.removeWhere(
        (key, _) => !{
          'allDay',
          'start',
          'end',
          'startTimeZone',
          'endTimeZone',
          calendarEventGuestUpdatePolicyKey,
        }.contains(key),
      );
      // TZDateTime emits compact offsets; provider wire timestamps use RFC3339.
      for (final key in ['start', 'end']) {
        final value = request[key];
        if (value is String) {
          request[key] = value.replaceFirstMapped(
            RegExp(r'([+-]\d{2})(\d{2})$'),
            (match) => '${match[1]}:${match[2]}',
          );
        }
      }
    }
    if (provider == BusyProvider.google && existing.eventType == 'fromGmail') {
      const allowed = {
        'colorId',
        'remindersJson',
        'visibility',
        'transparencyOrShowAs',
        calendarEventAttendeesField,
        calendarEventGuestUpdatePolicyKey,
      };
      final cleared = request[calendarEventClearFieldsKey];
      final clearsOnlyAttendees =
          cleared is List &&
          cleared.length == 1 &&
          cleared.single == calendarEventAttendeesField;
      if (request.keys.any(
        (field) =>
            !allowed.contains(field) &&
            !(field == calendarEventClearFieldsKey && clearsOnlyAttendees),
      )) {
        throw CalendarMutationNotAllowed(
          operation: CalendarMutationOperation.editEvent,
          sourceId: source.id,
        );
      }
    }
    if (!eventRequestHasMutation(request)) {
      return false;
    }
    if (request.containsKey('allDay') &&
        !detailAllowsTimingEdit(CalendarEventDetail.fromRow(existing))) {
      throw CalendarMutationNotAllowed(
        operation: CalendarMutationOperation.editEvent,
        sourceId: source.id,
      );
    }
    if (recurringOccurrence) {
      request[calendarEventRecurringScopeKey] = recurringScope!.name;
      if (seriesMutation) {
        request[calendarEventTargetProviderIdKey] =
            existing.providerRecurringEventId;
        request[calendarEventOriginalStartKey] =
            existing.providerOriginalStartKey ?? storedEventStart(existing);
        request[calendarEventOriginalEndKey] = storedEventEnd(existing);
        request[calendarEventTimingBaselineKey] = storedEventTimingBaseline(
          existing,
        );
        if (seriesTiming != null) {
          request[calendarEventSeriesTimingKey] = seriesTiming.toJson();
          request[calendarEventRecurrenceField] = seriesTiming.encode(
            decodeStoredJson(seriesBaseline!.recurrenceJson)!,
          );
        }
      }
    }
    final requestJson = jsonEncode(request);
    await _database.transaction(() async {
      final predecessor = await _latestPendingEventMutation(
        accountId: draft.accountId,
        eventId: eventId,
        seriesEvent: existing.providerRecurringEventId == null
            ? null
            : existing,
        onlySeriesPredecessors: !seriesMutation,
      );
      final projection = eventPatchProjection(
        draft: draft,
        existing: existing,
        provider: provider,
        request: request,
        startTimeZone: startTimeZone,
        endTimeZone: endTimeZone,
        conference: conferenceRequest,
        now: now,
      );
      if (seriesMutation) {
        await _series.write(
          existing: existing,
          draft: draft,
          scope: recurringScope!,
          provider: provider,
          conference: conferenceRequest,
          startTimeZone: startTimeZone,
          endTimeZone: endTimeZone,
          now: now,
          timingOnly: timingOnly,
          seriesTiming: seriesTiming,
          seriesRequest: request,
        );
      } else {
        await (_database.update(
          _database.calendarEvents,
        )..where((row) => row.id.equals(eventId))).write(projection);
      }
      await _database
          .into(_database.pendingOps)
          .insert(
            PendingOpsCompanion.insert(
              id: const Uuid().v4(),
              accountId: draft.accountId,
              provider: Value(source.provider),
              entityType: 'event',
              operation: 'patch',
              operationType: const Value('event.patch'),
              calendarSourceId: Value(draft.sourceId),
              providerCalendarId: Value(draft.providerCalendarId),
              eventId: Value(eventId),
              dependsOnOpId: Value(predecessor?.id),
              requestJson: requestJson,
              baselineUpdatedUtc: Value(
                seriesBaseline?.updatedAtServer ?? editBaseline.updatedAtServer,
              ),
              baselineRawJson: Value(
                (seriesBaseline == null
                        ? null
                        : seriesBaseline.baselineRawJson ??
                              seriesBaseline.rawJson) ??
                    eventDetailBaselineRawJson(editBaseline),
              ),
              createdAtUtc: DateTime.now().toUtc().toIso8601String(),
              updatedAtUtc: DateTime.now().toUtc().toIso8601String(),
            ),
          );
    });
    if (timingOnly || deferNotifications) {
      return true;
    }
    await _rebuildEventNotificationsFor({draft.accountId});
    return true;
  }

  Future<void> _rebuildEventNotificationsFor(Set<String> accountIds) async {
    for (final accountId in accountIds) {
      await _notificationScheduleService().rebuildUpcomingEventNotifications(
        accountId,
      );
    }
    await _onNotificationScheduleChanged?.call();
  }

  Future<PendingOp?> _latestPendingEventMutation({
    required String accountId,
    required String eventId,
    CalendarEvent? seriesEvent,
    bool onlySeriesPredecessors = false,
  }) async {
    final eventIds = {eventId};
    if (seriesEvent != null) {
      final rows =
          await (_database.select(_database.calendarEvents)..where(
                (row) =>
                    row.accountId.equals(accountId) &
                    row.provider.equals(seriesEvent.provider) &
                    row.providerCalendarId.equals(
                      seriesEvent.providerCalendarId,
                    ) &
                    (row.providerRecurringEventId.equals(
                          seriesEvent.providerRecurringEventId!,
                        ) |
                        row.providerEventId.equals(
                          seriesEvent.providerRecurringEventId!,
                        )),
              ))
              .get();
      eventIds.addAll(rows.map((row) => row.id));
    }
    final query = _database.select(_database.pendingOps)
      ..where(
        (row) =>
            row.accountId.equals(accountId) &
            row.entityType.equals('event') &
            row.eventId.isIn(eventIds) &
            (row.operationType.isIn(const [
                  'event.create',
                  'event.patch',
                  'event.move',
                  'event.respond',
                ]) |
                (row.operationType.isNull() &
                    row.operation.isIn(const [
                      'create',
                      'patch',
                      'move',
                      'respond',
                    ]))),
      )
      ..orderBy([
        (row) => OrderingTerm.desc(row.createdAtUtc),
        (row) => OrderingTerm.desc(row.updatedAtUtc),
      ]);
    final edits = (await query.get())
        .where(
          (operation) =>
              !onlySeriesPredecessors ||
              operation.eventId == eventId ||
              calendarJsonMap(
                    operation.requestJson,
                  )[calendarEventTargetProviderIdKey] ==
                  seriesEvent?.providerRecurringEventId,
        )
        .toList();
    final predecessorIds = {
      for (final edit in edits)
        if (edit.dependsOnOpId != null) edit.dependsOnOpId!,
    };
    for (final edit in edits) {
      if (!predecessorIds.contains(edit.id)) {
        return edit;
      }
    }
    return edits.isEmpty ? null : edits.first;
  }

  Future<String> deleteLocalEvent(
    String eventId, {
    RecurringEventMutationScope? recurringScope,
    CalendarGuestUpdatePolicy guestUpdatePolicy =
        CalendarGuestUpdatePolicy.send,
  }) async {
    final existing = await (_database.select(
      _database.calendarEvents,
    )..where((row) => row.id.equals(eventId))).getSingle();
    final source = await (_database.select(
      _database.calendarSources,
    )..where((row) => row.id.equals(existing.calendarSourceId))).getSingle();
    _requireMicrosoftSharedPrivateAccess(
      source,
      existing,
      operation: CalendarMutationOperation.deleteEvent,
    );
    await requireWritableCalendarSource(
      source,
      database: _database,
      operation: CalendarMutationOperation.deleteEvent,
    );
    if (source.davCollectionId != null) {
      return _dav.delete(source, existing, recurringScope: recurringScope);
    }
    final provider = BusyProviderCodec.requireStorageValue(existing.provider);
    final recurringOccurrence = eventRequiresRecurringScope(existing);
    if (recurringOccurrence && recurringScope == null) {
      throw UnsupportedError('A recurring-event deletion scope is required.');
    }
    if (recurringScope == RecurringEventMutationScope.thisAndFuture &&
        provider != BusyProvider.google) {
      throw UnsupportedError(
        '${provider.displayName} does not expose a documented '
        'this-and-following mutation through this API.',
      );
    }
    final seriesMutation =
        recurringOccurrence &&
        (recurringScope == RecurringEventMutationScope.entireSeries ||
            recurringScope == RecurringEventMutationScope.thisAndFuture);
    final seriesBaseline = seriesMutation
        ? await _series.masterBaseline(existing)
        : null;
    final request = <String, Object?>{
      calendarEventGuestUpdatePolicyKey: guestUpdatePolicy.name,
      if (recurringScope != null)
        calendarEventRecurringScopeKey: recurringScope.name,
      if (seriesMutation) ...{
        calendarEventTargetProviderIdKey: existing.providerRecurringEventId,
        calendarEventOriginalStartKey:
            existing.providerOriginalStartKey ?? storedEventStart(existing),
        calendarEventOriginalEndKey: storedEventEnd(existing),
      },
    };
    final now = _now().millisecondsSinceEpoch;
    await _database.transaction(() async {
      final predecessor = await _latestPendingEventMutation(
        accountId: existing.accountId,
        eventId: existing.id,
        seriesEvent: seriesMutation ? existing : null,
      );
      if (seriesMutation) {
        await _series.markDeleted(
          existing: existing,
          scope: recurringScope!,
          now: now,
        );
      } else {
        await (_database.update(
          _database.calendarEvents,
        )..where((row) => row.id.equals(eventId))).write(
          CalendarEventsCompanion(
            isDeleted: const Value(true),
            syncStatus: const Value('pending'),
            updatedAtLocal: Value(now),
          ),
        );
      }
      await _database
          .into(_database.pendingOps)
          .insert(
            PendingOpsCompanion.insert(
              id: const Uuid().v4(),
              accountId: existing.accountId,
              provider: Value(existing.provider),
              entityType: 'event',
              operation: 'delete',
              operationType: const Value('event.delete'),
              calendarSourceId: Value(existing.calendarSourceId),
              providerCalendarId: Value(existing.providerCalendarId),
              eventId: Value(existing.id),
              dependsOnOpId: Value(predecessor?.id),
              requestJson: jsonEncode(request),
              baselineUpdatedUtc: Value(
                seriesBaseline?.updatedAtServer ?? existing.updatedAtServer,
              ),
              baselineRawJson: Value(
                (seriesBaseline == null
                        ? null
                        : seriesBaseline.baselineRawJson ??
                              seriesBaseline.rawJson) ??
                    existing.baselineRawJson,
              ),
              createdAtUtc: DateTime.now().toUtc().toIso8601String(),
              updatedAtUtc: DateTime.now().toUtc().toIso8601String(),
            ),
          );
    });
    await _rebuildEventNotificationsFor({existing.accountId});
    return existing.accountId;
  }

  Future<String> respondToLocalEvent(
    String eventId,
    CalendarInvitationResponse response, {
    bool sendResponse = true,
    RecurringEventMutationScope? recurringScope,
  }) async {
    final existing = await (_database.select(
      _database.calendarEvents,
    )..where((row) => row.id.equals(eventId))).getSingle();
    final provider = BusyProviderCodec.requireStorageValue(existing.provider);
    if (provider == BusyProvider.nextcloud || provider == BusyProvider.caldav) {
      if (!sendResponse) {
        throw UnsupportedError('CalDAV replies use server scheduling.');
      }
      return _dav.respond(existing, response, recurringScope: recurringScope);
    }
    if (provider != BusyProvider.google && provider != BusyProvider.microsoft) {
      throw UnsupportedError(
        '${provider.displayName} invitation responses are not supported.',
      );
    }
    if (existing.isDeleted || existing.isCancelled) {
      throw StateError('A deleted or cancelled event cannot be answered.');
    }

    final attendees = jsonMapList(existing.attendeesJson);
    final attendeeEmail = provider == BusyProvider.google
        ? googleSelfAttendeeEmail(attendees)
        : null;
    if (provider == BusyProvider.google && attendeeEmail == null) {
      throw StateError(
        'The Google event does not identify the signed-in attendee.',
      );
    }

    final now = _now().millisecondsSinceEpoch;
    final raw = calendarJsonMap(existing.rawJson);
    final updatedAttendees = provider == BusyProvider.google
        ? withGoogleSelfResponse(attendees, response)
        : attendees;
    final updatedRaw = provider == BusyProvider.microsoft
        ? withMicrosoftResponse(raw, response)
        : raw;
    final predecessor = await _latestPendingEventMutation(
      accountId: existing.accountId,
      eventId: eventId,
    );
    await _database.transaction(() async {
      await (_database.delete(_database.pendingOps)..where(
            (row) =>
                row.accountId.equals(existing.accountId) &
                row.eventId.equals(eventId) &
                row.operationType.equals('event.respond'),
          ))
          .go();
      await (_database.update(
        _database.calendarEvents,
      )..where((row) => row.id.equals(eventId))).write(
        CalendarEventsCompanion(
          attendeesJson: provider == BusyProvider.google
              ? Value(jsonEncode(updatedAttendees))
              : const Value.absent(),
          rawJson: provider == BusyProvider.microsoft
              ? Value(jsonEncode(updatedRaw))
              : const Value.absent(),
          updatedAtLocal: Value(now),
          syncStatus: const Value('pending'),
        ),
      );
      await _database
          .into(_database.pendingOps)
          .insert(
            PendingOpsCompanion.insert(
              id: const Uuid().v4(),
              accountId: existing.accountId,
              provider: Value(existing.provider),
              entityType: 'event',
              operation: 'respond',
              operationType: const Value('event.respond'),
              calendarSourceId: Value(existing.calendarSourceId),
              providerCalendarId: Value(existing.providerCalendarId),
              eventId: Value(existing.id),
              dependsOnOpId: Value(predecessor?.id),
              requestJson: jsonEncode({
                'response': response.name,
                if (attendeeEmail != null) 'attendeeEmail': attendeeEmail,
                'sendResponse': sendResponse,
              }),
              createdAtUtc: DateTime.now().toUtc().toIso8601String(),
              updatedAtUtc: DateTime.now().toUtc().toIso8601String(),
            ),
          );
    });
    return existing.accountId;
  }

  NotificationScheduleService _notificationScheduleService() {
    return NotificationScheduleService(
      database: _database,
      nowUtc: () => _now().toUtc(),
    );
  }
}

void _requireFullEventEditingAllowed(CalendarEvent event) {
  final provider = BusyProviderCodec.requireStorageValue(event.provider);
  if (provider != BusyProvider.google) return;
  final raw = calendarJsonMap(event.rawJson);
  final organizer = calendarJsonMap(event.organizerJson);
  final allowed =
      raw['locked'] != true &&
      (organizer['self'] == true || raw['guestsCanModify'] == true);
  if (allowed) return;
  throw CalendarMutationNotAllowed(
    operation: CalendarMutationOperation.editEvent,
    sourceId: event.calendarSourceId,
  );
}

void _requireMicrosoftSharedPrivateAccess(
  CalendarSource source,
  CalendarEvent event, {
  required CalendarMutationOperation operation,
}) {
  if (MicrosoftSharedPrimaryCalendarAddress.parse(source.providerCalendarId) ==
          null ||
      event.visibility?.toLowerCase() != 'private') {
    return;
  }
  final metadata = calendarJsonMap(source.rawJson);
  if (metadata['canViewPrivateItems'] == true) return;
  throw CalendarMutationNotAllowed(operation: operation, sourceId: source.id);
}

void _requireAttendeeManagementAllowed(
  CalendarEvent event,
  EventEditorDraft draft,
) {
  if (!draft.attendeesChanged) return;
  final provider = BusyProviderCodec.requireStorageValue(event.provider);
  if (provider != BusyProvider.google) return;
  final raw = calendarJsonMap(event.rawJson);
  final organizer = calendarJsonMap(event.organizerJson);
  final allowed =
      organizer['self'] == true || raw['guestsCanInviteOthers'] != false;
  if (allowed) return;
  throw CalendarMutationNotAllowed(
    operation: CalendarMutationOperation.editEvent,
    sourceId: event.calendarSourceId,
  );
}
