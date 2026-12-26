import 'dart:convert';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../calendar_providers/calendar_mutation.dart';
import '../../../dav/ical/ical_document.dart';
import '../../../dav/ical/ical_semantics.dart';
import '../../../dav/mutation/dav_conditional_mutation_service.dart';
import '../../../dav/mutation/dav_event_move_policy.dart';
import '../../../dav/mutation/dav_mutation_patch.dart';
import '../../../dav/mutation/dav_pending_operations.dart';
import '../../../dav/mutation/dav_projection_mutations.dart';
import '../../../dav/nextcloud/nextcloud_scheduling_policy.dart';
import '../../../dav/storage/dav_object_repository.dart';
import '../../../db/app_database.dart';
import '../../maps/data/location_resolution_repository.dart';
import '../../maps/domain/geographic_point.dart';
import '../../maps/domain/location_result.dart';
import '../../recurrence/domain/event_recurrence_codec.dart';
import '../domain/event_editor_draft.dart';
import '../domain/event_move_policy.dart';
import '../domain/event_property_policy.dart';
import 'calendar_event_projection.dart';
import 'calendar_json.dart';
import 'calendar_series_timing.dart';
import 'calendar_source.dart';
import 'calendar_source_store.dart';
import 'cloud_series_projection.dart';
import 'dav_event_store.dart';

/// Coordinates provider-native movement and the copy-then-delete fallback.
/// The destination creation must queue before its dependent source deletion.
final class CalendarEventMover {
  const CalendarEventMover(
    this._database,
    this._now,
    this._localTimeZone,
    this._sources,
    this._dav,
    this._series, {
    required this.createCopy,
  });

  final AppDatabase _database;
  final DateTime Function() _now;
  final String? _localTimeZone;
  final CalendarSourceStore _sources;
  final DavEventStore _dav;
  final CloudSeriesProjection _series;
  final Future<String> Function(EventEditorDraft, CalendarGuestUpdatePolicy)
  createCopy;

  Future<void> move({
    required CalendarSource originalSource,
    required CalendarSource destinationSource,
    required CalendarEvent existing,
    required EventEditorDraft draft,
    required CalendarGuestUpdatePolicy guestUpdatePolicy,
  }) async {
    if (await _sources.pendingCalendarCreate(destinationSource.id) != null) {
      throw CalendarMutationNotAllowed(
        operation: CalendarMutationOperation.moveEvent,
        sourceId: destinationSource.id,
        reason: CalendarMutationDenialReason.destinationPendingCreate,
      );
    }
    final sourceProvider = BusyProviderCodec.requireStorageValue(
      originalSource.provider,
    );
    final destinationProvider = BusyProviderCodec.requireStorageValue(
      destinationSource.provider,
    );
    final recurring = eventRequiresRecurringScope(existing);
    final scope = draft.recurringMutationScope;
    if (recurring && scope == null) {
      throw UnsupportedError('A recurring-event movement scope is required.');
    }
    if (scope == RecurringEventMutationScope.thisAndFuture) {
      throw UnsupportedError(
        'This and following events cannot be moved safely. Move this event or '
        'the entire series.',
      );
    }
    await _requireEventReadyToMove(existing);

    var strategy = calendarEventMoveStrategy(
      sourceAccountId: originalSource.accountId,
      sourceId: originalSource.id,
      sourceProviderCalendarId: originalSource.providerCalendarId,
      sourceProvider: sourceProvider,
      sourceDavCollectionId: originalSource.davCollectionId,
      destinationAccountId: destinationSource.accountId,
      destinationId: destinationSource.id,
      destinationProviderCalendarId: destinationSource.providerCalendarId,
      destinationProvider: destinationProvider,
      destinationDavCollectionId: destinationSource.davCollectionId,
      eventType: existing.eventType,
      recurring: recurring,
      recurringScope: scope,
    );
    if (sourceProvider.isDav &&
        destinationProvider.isDav &&
        originalSource.davCollectionId != null &&
        destinationSource.davCollectionId != null &&
        (!recurring || scope == RecurringEventMutationScope.entireSeries)) {
      final sourceCollection =
          await (_database.select(_database.davCollections)
                ..where((r) => r.id.equals(originalSource.davCollectionId!)))
              .getSingle();
      final destinationCollection =
          await (_database.select(_database.davCollections)
                ..where((r) => r.id.equals(destinationSource.davCollectionId!)))
              .getSingle();
      if (await sameDavSchedulingIdentity(
        _database,
        sourceCollection,
        destinationCollection,
      )) {
        // A duplicate account record does not change the server-side operation.
        // The source credential must authorize the atomic MOVE at the server.
        strategy = CalendarEventMoveStrategy.davNative;
      }
    }
    switch (strategy) {
      case CalendarEventMoveStrategy.none:
        throw StateError('The destination calendar is unchanged.');
      case CalendarEventMoveStrategy.googleNative:
        await _moveLocalGoogleEvent(
          originalSource: originalSource,
          destinationSource: destinationSource,
          existing: existing,
          draft: draft,
          guestUpdatePolicy: guestUpdatePolicy,
        );
        return;
      case CalendarEventMoveStrategy.davNative:
        await _moveLocalDavEvent(
          originalSource: originalSource,
          destinationSource: destinationSource,
          existing: existing,
          draft: draft,
        );
        return;
      case CalendarEventMoveStrategy.copyThenDelete:
        await _copyThenDeleteLocalEvent(
          originalSource: originalSource,
          destinationSource: destinationSource,
          existing: existing,
          draft: draft,
          sourceProvider: sourceProvider,
          destinationProvider: destinationProvider,
          guestUpdatePolicy: guestUpdatePolicy,
        );
        return;
    }
  }

  Future<void> _requireEventReadyToMove(CalendarEvent existing) async {
    final pending =
        await (_database.select(_database.pendingOps)
              ..where(
                (row) =>
                    row.entityType.equals('event') &
                    row.eventId.equals(existing.id),
              )
              ..limit(1))
            .getSingleOrNull();
    if (existing.syncStatus != 'synced' || pending != null) {
      throw StateError(
        'Wait for this event to finish synchronizing before moving it.',
      );
    }
  }

  Future<void> _moveLocalGoogleEvent({
    required CalendarSource originalSource,
    required CalendarSource destinationSource,
    required CalendarEvent existing,
    required EventEditorDraft draft,
    required CalendarGuestUpdatePolicy guestUpdatePolicy,
  }) async {
    final recurring = eventRequiresRecurringScope(existing);
    final scope = draft.recurringMutationScope;
    final provider = BusyProvider.google;
    final startTimeZone = effectiveStartTimeZone(
      draft,
      destinationSource.timeZone,
      _localTimeZone,
    );
    final endTimeZone = effectiveEndTimeZone(
      draft,
      destinationSource.timeZone,
      startTimeZone,
      _localTimeZone,
    );
    final conferenceRequest = buildConferenceRequest(draft, provider);
    final seriesMutation =
        recurring && scope == RecurringEventMutationScope.entireSeries;
    final patchRequest = eventDeltaRequest(
      draft,
      eventEditBaseline(draft, existing),
      provider,
      startTimeZone: startTimeZone,
      endTimeZone: endTimeZone,
      conference: conferenceRequest,
      guestUpdatePolicy: guestUpdatePolicy,
    );
    final targetProviderEventId = seriesMutation
        ? existing.providerRecurringEventId!
        : existing.providerEventId;
    if (seriesMutation) {
      patchRequest[calendarEventRecurringScopeKey] = scope!.name;
      patchRequest[calendarEventTargetProviderIdKey] = targetProviderEventId;
      patchRequest[calendarEventOriginalStartKey] =
          existing.providerOriginalStartKey ?? storedEventStart(existing);
      patchRequest[calendarEventOriginalEndKey] = storedEventEnd(existing);
      patchRequest[calendarEventTimingBaselineKey] = storedEventTimingBaseline(
        existing,
      );
    }
    final moveOperationId = const Uuid().v4();
    final patchOperationId = const Uuid().v4();
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    final patchCreatedAtUtc = DateTime.parse(nowUtc)
        .add(const Duration(microseconds: 1))
        .toIso8601String();
    final now = _now().millisecondsSinceEpoch;
    await _database.transaction(() async {
      if (seriesMutation && eventRequestHasMutation(patchRequest)) {
        await _series.write(
          existing: existing,
          draft: draft,
          scope: scope!,
          provider: provider,
          conference: conferenceRequest,
          startTimeZone: startTimeZone,
          endTimeZone: endTimeZone,
          now: now,
        );
      } else {
        await (_database.update(
          _database.calendarEvents,
        )..where((row) => row.id.equals(existing.id))).write(
          eventPatchProjection(
            draft: draft,
            existing: existing,
            provider: provider,
            request: patchRequest,
            startTimeZone: startTimeZone,
            endTimeZone: endTimeZone,
            conference: conferenceRequest,
            now: now,
          ),
        );
        if (provider == BusyProvider.google &&
            existing.providerRecurringEventId == null &&
            existing.recurrenceJson != null) {
          await LocationResolutionRepository(_database)
              .removeGoogleSeriesSource(
                accountId: existing.accountId,
                sourceId: existing.calendarSourceId,
                providerSeriesId: existing.providerEventId,
              );
        }
      }
      await _database
          .into(_database.pendingOps)
          .insert(
            PendingOpsCompanion.insert(
              id: moveOperationId,
              accountId: existing.accountId,
              provider: Value(existing.provider),
              entityType: 'event',
              operation: 'move',
              operationType: const Value('event.move'),
              calendarSourceId: Value(originalSource.id),
              providerCalendarId: Value(originalSource.providerCalendarId),
              eventId: Value(existing.id),
              requestJson: jsonEncode({
                calendarEventDestinationCalendarIdKey:
                    destinationSource.providerCalendarId,
                calendarEventDestinationSourceIdKey: destinationSource.id,
                calendarEventTargetProviderIdKey: targetProviderEventId,
                calendarEventGuestUpdatePolicyKey: guestUpdatePolicy.name,
                if (seriesMutation)
                  calendarEventRecurringScopeKey:
                      RecurringEventMutationScope.entireSeries.name,
              }),
              baselineUpdatedUtc: seriesMutation
                  ? const Value(null)
                  : Value(existing.updatedAtServer),
              baselineRawJson: seriesMutation
                  ? const Value(null)
                  : Value(existing.baselineRawJson),
              createdAtUtc: nowUtc,
              updatedAtUtc: nowUtc,
            ),
          );
      if (eventRequestHasMutation(patchRequest)) {
        await _database
            .into(_database.pendingOps)
            .insert(
              PendingOpsCompanion.insert(
                id: patchOperationId,
                accountId: existing.accountId,
                provider: Value(destinationSource.provider),
                entityType: 'event',
                operation: 'patch',
                operationType: const Value('event.patch'),
                calendarSourceId: Value(destinationSource.id),
                providerCalendarId: Value(destinationSource.providerCalendarId),
                eventId: Value(existing.id),
                dependsOnOpId: Value(moveOperationId),
                requestJson: jsonEncode(patchRequest),
                createdAtUtc: patchCreatedAtUtc,
                updatedAtUtc: patchCreatedAtUtc,
              ),
            );
      }
    });
  }

  Future<void> _moveLocalDavEvent({
    required CalendarSource originalSource,
    required CalendarSource destinationSource,
    required CalendarEvent existing,
    required EventEditorDraft draft,
  }) async {
    final sourceCollectionId = originalSource.davCollectionId;
    final destinationCollectionId = destinationSource.davCollectionId;
    final objectId = existing.davObjectId;
    final uid = existing.icalUid;
    final start = draft.start;
    final end = draft.end;
    if (sourceCollectionId == null ||
        destinationCollectionId == null ||
        objectId == null ||
        uid == null ||
        start == null ||
        end == null) {
      throw StateError('The DAV event is not ready to move.');
    }
    final mutation = await _davEventMoveCandidate(
      originalSource: originalSource,
      destinationSource: destinationSource,
      existing: existing,
      draft: draft,
    );
    final queue = mutation.queue;
    final target = mutation.target;
    final patch = mutation.patch;
    final candidate = mutation.candidate;
    await _database.transaction(() async {
      await queue.enqueueMove(
        accountId: existing.accountId,
        sourceCollectionId: sourceCollectionId,
        destinationCollectionId: destinationCollectionId,
        destinationAccountId: destinationSource.accountId,
        objectId: objectId,
        target: target,
        localProjectionId: existing.id,
        postMovePatch: patch,
      );
      await DavObjectRepository(database: _database)
          .projectLocalMutationCandidate(
            accountId: existing.accountId,
            collectionId: sourceCollectionId,
            provider: BusyProviderCodec.requireStorageValue(
              originalSource.provider,
            ),
            objectId: objectId,
            candidateRawIcs: candidate,
            projectedAtUtc: _now().toUtc(),
          );
      await (_database.update(_database.calendarEvents)..where(
            (row) =>
                row.accountId.equals(existing.accountId) &
                row.davObjectId.equals(objectId),
          ))
          .write(
            CalendarEventsCompanion(
              calendarSourceId:
                  originalSource.accountId == destinationSource.accountId
                  ? Value(destinationSource.id)
                  : const Value.absent(),
              providerCalendarId:
                  originalSource.accountId == destinationSource.accountId
                  ? Value(destinationSource.providerCalendarId)
                  : const Value.absent(),
              davCollectionId:
                  originalSource.accountId == destinationSource.accountId
                  ? Value(destinationCollectionId)
                  : const Value.absent(),
              syncStatus: const Value('pending'),
              updatedAtLocal: Value(_now().millisecondsSinceEpoch),
            ),
          );
    });
  }

  Future<
    ({
      DavPendingOperationQueue queue,
      String baseline,
      IcalComponentKey target,
      DavMutationPatch? patch,
      String candidate,
    })
  >
  _davEventMoveCandidate({
    required CalendarSource originalSource,
    required CalendarSource destinationSource,
    required CalendarEvent existing,
    required EventEditorDraft draft,
  }) async {
    final scheduling = await _dav.schedulingPolicy(originalSource);
    requireDavSchedulingUnchanged(
      draft,
      creating: false,
      scheduling: scheduling,
    );
    final sourceCollectionId = originalSource.davCollectionId!;
    final objectId = existing.davObjectId!;
    final uid = existing.icalUid!;
    final start = draft.start!;
    final end = draft.end!;
    final queue = DavPendingOperationQueue(
      database: _database,
      nowUtc: () => _now().toUtc(),
    );
    var baselineRawIcs = await queue.editableRawIcsForObject(
      accountId: existing.accountId,
      collectionId: sourceCollectionId,
      objectId: objectId,
    );
    final recurring = eventRequiresRecurringScope(existing);
    final singleOccurrence =
        recurring &&
        draft.recurringMutationScope ==
            RecurringEventMutationScope.singleOccurrence;
    if (singleOccurrence) {
      final component = detachedDavEventOccurrence(
        baselineRawIcs: baselineRawIcs,
        uid: uid,
        occurrenceKey: existing.occurrenceKey!,
      );
      component.children.removeWhere(
        (node) => node is IcalProperty && node.name == 'RECURRENCE-ID',
      );
      final document = IcalDocument.parse(baselineRawIcs);
      document.root.children.removeWhere(
        (node) => node is IcalComponent && node.name == 'VEVENT',
      );
      document.root.children.add(component);
      document.root.structurallyDirty = true;
      baselineRawIcs = document.serialize();
    }
    final target = IcalComponentKey(
      componentType: 'VEVENT',
      uid: uid,
      recurrenceIdKey: recurring ? null : existing.recurrenceIdKey,
    );
    final startTimeZone = effectiveStartTimeZone(
      draft,
      destinationSource.timeZone,
      _localTimeZone,
    );
    final endTimeZone = effectiveEndTimeZone(
      draft,
      destinationSource.timeZone,
      startTimeZone,
      _localTimeZone,
    );
    var input = davEventInput(
      draft,
      start: start,
      end: end,
      startTimeZone: startTimeZone,
      endTimeZone: endTimeZone,
      scheduling: scheduling,
      nowUtc: _now().toUtc(),
    );
    if (recurring && !singleOccurrence) {
      input = seriesDavEventInput(
        baselineRawIcs: baselineRawIcs,
        uid: uid,
        existing: existing,
        desired: input,
      );
    }
    final patch = buildDavEventUpdatePatch(
      target: target,
      baselineRawIcs: baselineRawIcs,
      input: input,
    );
    final candidate =
        patch?.applyTo(baselineRawIcs, nowUtc: _now().toUtc()) ??
        baselineRawIcs;
    return (
      queue: queue,
      baseline: baselineRawIcs,
      target: target,
      patch: patch,
      candidate: candidate,
    );
  }

  Future<void> _copyThenDeleteLocalEvent({
    required CalendarSource originalSource,
    required CalendarSource destinationSource,
    required CalendarEvent existing,
    required EventEditorDraft draft,
    required BusyProvider sourceProvider,
    required BusyProvider destinationProvider,
    required CalendarGuestUpdatePolicy guestUpdatePolicy,
  }) async {
    String? nativeSource;
    if (sourceProvider.isDav && existing.davObjectId == null) {
      final create = await _dav.pendingCreateForProjection(existing.id);
      if (create != null) nativeSource = pendingCreateRawIcs(create);
    } else if (sourceProvider.isDav) {
      nativeSource = await DavPendingOperationQueue(database: _database)
          .editableRawIcsForObject(
            accountId: existing.accountId,
            collectionId: originalSource.davCollectionId!,
            objectId: existing.davObjectId!,
          );
    }
    if ((sourceProvider.isDav || destinationProvider.isDav) &&
        ((nativeSource != null &&
                davResourceHasSchedulingIdentity(nativeSource)) ||
            jsonMapList(existing.attendeesJson).isNotEmpty ||
            draft.attendees.isNotEmpty)) {
      throw schedulingDenied('DavMeetingCopyDeleteUnsupported');
    }
    if (nativeSource != null &&
        existing.davObjectId != null &&
        (destinationProvider == BusyProvider.caldav ||
            destinationProvider == BusyProvider.nextcloud)) {
      await _transferDavEventResource(
        originalSource: originalSource,
        destinationSource: destinationSource,
        existing: existing,
        draft: draft,
      );
      return;
    }
    final containsNativeDetails =
        nativeSource != null &&
        IcalSemanticDocument.parse(nativeSource).components.any(
          (component) =>
              component.documentComponent.properties.any(
                (property) =>
                    property.name == 'URL' || property.name == 'ATTACH',
              ) ||
              component.documentComponent
                  .componentsNamed('PARTICIPANT')
                  .isNotEmpty,
        );
    if ((sourceProvider == BusyProvider.caldav && nativeSource != null) ||
        containsNativeDetails ||
        (!destinationProvider.isDav &&
            (draft.urlChanged ||
                draft.attachments != null ||
                draft.participants != null))) {
      throw UnsupportedError(
        'This destination cannot preserve the complete event. Choose a CalDAV calendar.',
      );
    }
    final effectiveSelection = await _eventMoveLocationSelection(
      draft,
      existing,
    );
    final copyDraft = _eventCopyDraft(
      draft,
      existing: existing,
      sourceProvider: sourceProvider,
      destinationProvider: destinationProvider,
      effectiveSelection: effectiveSelection,
    );
    final createOperationId = await createCopy(copyDraft, guestUpdatePolicy);
    try {
      if (originalSource.davCollectionId != null) {
        await _queueDavEventDeletionAfterCopy(
          source: originalSource,
          existing: existing,
          recurringScope: draft.recurringMutationScope,
          dependsOnOperationId: createOperationId,
        );
      } else {
        await _queueCloudEventDeletionAfterCopy(
          existing: existing,
          recurringScope: draft.recurringMutationScope,
          guestUpdatePolicy: guestUpdatePolicy,
          dependsOnOperationId: createOperationId,
        );
      }
    } on Object {
      await _discardQueuedEventCreate(createOperationId);
      rethrow;
    }
    await (_database.update(
      _database.calendarEvents,
    )..where((row) => row.id.equals(existing.id))).write(
      CalendarEventsCompanion(
        syncStatus: const Value('pending'),
        updatedAtLocal: Value(_now().millisecondsSinceEpoch),
      ),
    );
  }

  Future<void> _transferDavEventResource({
    required CalendarSource originalSource,
    required CalendarSource destinationSource,
    required CalendarEvent existing,
    required EventEditorDraft draft,
  }) async {
    final mutation = await _davEventMoveCandidate(
      originalSource: originalSource,
      destinationSource: destinationSource,
      existing: existing,
      draft: draft,
    );
    final memberName = '${const Uuid().v4()}.ics';
    final collection =
        await (_database.select(_database.davCollections)
              ..where((r) => r.id.equals(destinationSource.davCollectionId!)))
            .getSingle();
    final destinationUri = Uri.parse(
      collection.requestUri.endsWith('/')
          ? collection.requestUri
          : '${collection.requestUri}/',
    ).resolve(memberName);
    final object = DavNewObject(
      uid: existing.icalUid!,
      initialMemberName: memberName,
      rawIcs: mutation.candidate,
      componentType: 'VEVENT',
    );
    await _database.transaction(() async {
      final localObjectId = await DavObjectRepository(database: _database)
          .projectPendingImport(
            accountId: destinationSource.accountId,
            collectionId: collection.id,
            object: DavPreparedObject.parse(
              hrefKey: destinationUri.path,
              requestUri: destinationUri,
              etag: null,
              contentType: 'text/calendar',
              rawIcsBody: object.rawIcs,
            ),
            nowUtc: _now().toUtc(),
          );
      final createOperationId = await mutation.queue.enqueueCreate(
        accountId: destinationSource.accountId,
        collectionId: collection.id,
        object: object,
        localObjectId: localObjectId,
      );
      await _queueDavEventDeletionAfterCopy(
        source: originalSource,
        existing: existing,
        recurringScope: draft.recurringMutationScope,
        dependsOnOperationId: createOperationId,
      );
      await (_database.update(_database.calendarEvents)
            ..where((r) => r.davObjectId.equals(existing.davObjectId!)))
          .write(const CalendarEventsCompanion(syncStatus: Value('pending')));
    });
  }

  EventEditorDraft _eventCopyDraft(
    EventEditorDraft draft, {
    required CalendarEvent existing,
    required BusyProvider sourceProvider,
    required BusyProvider destinationProvider,
    required LocationResult? effectiveSelection,
  }) {
    final recurring = eventRequiresRecurringScope(existing);
    final scope = draft.recurringMutationScope;
    Object? recurrence = draft.recurrence;
    if (recurring && scope == RecurringEventMutationScope.singleOccurrence) {
      recurrence = null;
    } else if (recurrence != null && sourceProvider != destinationProvider) {
      final sourceRule = EventRecurrenceCodec.decode(
        sourceProvider,
        recurrence,
        baseDate: draft.start,
      );
      if (sourceRule.isSupported && sourceRule.repeats) {
        if (!EventRecurrenceCodec.canEncode(destinationProvider, sourceRule)) {
          throw UnsupportedError(
            '${destinationProvider.displayName} cannot represent this '
            'recurrence rule.',
          );
        }
        recurrence = EventRecurrenceCodec.encode(
          destinationProvider,
          sourceRule,
          baseDate: draft.start ?? DateTime.now(),
          allDay: draft.allDay,
          timeZone: draft.startTimeZone,
        );
      } else {
        final destinationRule = EventRecurrenceCodec.decode(
          destinationProvider,
          recurrence,
          baseDate: draft.start,
        );
        if (!destinationRule.isSupported || !destinationRule.repeats) {
          throw UnsupportedError(
            '${destinationProvider.displayName} cannot represent this '
            'recurrence rule.',
          );
        }
      }
    }
    if (recurring && scope == RecurringEventMutationScope.entireSeries) {
      final rule = EventRecurrenceCodec.decode(
        destinationProvider,
        recurrence,
        baseDate: draft.start,
      );
      if (!rule.isSupported || !rule.repeats) {
        throw UnsupportedError(
          'The recurrence rule is unavailable. Move one occurrence instead.',
        );
      }
    }
    final attendees =
        destinationProvider == BusyProvider.appleICloud ||
            destinationProvider == BusyProvider.nextcloud
        ? const <EventAttendeeDraft>[]
        : [
            for (final attendee in draft.attendees)
              if (!attendee.self && !attendee.organizer)
                EventAttendeeDraft(
                  email: attendee.email,
                  displayName: attendee.displayName,
                  optional: attendee.optional,
                ),
          ];
    final sameProviderAccount =
        sourceProvider == destinationProvider &&
        existing.accountId == draft.accountId;
    return EventEditorDraft(
      accountId: draft.accountId,
      sourceId: draft.sourceId,
      providerCalendarId: draft.providerCalendarId,
      title: draft.title,
      allDay: draft.allDay,
      start: draft.start,
      end: draft.end,
      startTimeZone: draft.startTimeZone,
      endTimeZone: draft.endTimeZone,
      location: draft.location,
      locationPoint: effectiveSelection?.point,
      locationChange: draft.locationChange.changed
          ? draft.locationChange
          : effectiveSelection == null
          ? const LocationChange.unchanged()
          : LocationChange.replace(effectiveSelection),
      description: draft.description,
      descriptionContentType: destinationProvider == BusyProvider.microsoft
          ? draft.descriptionContentType
          : null,
      descriptionHtml: destinationProvider == BusyProvider.microsoft
          ? draft.descriptionHtml
          : null,
      recurrence: recurrence,
      recurrenceChanged: true,
      reminders: sourceProvider == destinationProvider
          ? draft.reminders
          : eventRemindersForProvider(draft.reminders, destinationProvider),
      remindersChanged: true,
      attendees: attendees,
      attendeesChanged: true,
      importance: destinationProvider == BusyProvider.microsoft
          ? draft.importance
          : null,
      showAs: eventShowAsForProvider(draft.showAs, destinationProvider),
      visibilityOrSensitivity: eventVisibilityForProvider(
        draft.visibilityOrSensitivity,
        destinationProvider,
      ),
      colorId: sameProviderAccount ? draft.colorId : null,
      // Google labels are scoped to one calendar, not merely one account.
      eventLabelId: null,
      categories: destinationProvider == BusyProvider.google
          ? const []
          : draft.categories,
      categoriesChanged: true,
      responseRequested: destinationProvider == BusyProvider.microsoft
          ? draft.responseRequested
          : null,
      hideAttendees:
          destinationProvider == BusyProvider.google ||
              destinationProvider == BusyProvider.microsoft
          ? draft.hideAttendees
          : null,
      allowNewTimeProposals: destinationProvider == BusyProvider.microsoft
          ? draft.allowNewTimeProposals
          : null,
      isOrganizer: true,
    );
  }

  Future<LocationResult?> _eventMoveLocationSelection(
    EventEditorDraft draft,
    CalendarEvent existing,
  ) async {
    if (draft.locationChange.changed) {
      return draft.locationChange.selection;
    }
    final point =
        draft.locationPoint ??
        GeographicPoint.tryParse(
          latitude: existing.locationLatitude,
          longitude: existing.locationLongitude,
        );
    if (point != null) {
      final address = draft.originalDetail?.locationAddress;
      return LocationResult(
        label: (draft.location ?? '').trim().isEmpty
            ? point.directionsValue
            : draft.location!.trim(),
        point: point,
        address: address == null
            ? const {}
            : {
                for (final entry in address.entries)
                  if (entry.value case final String value when value.isNotEmpty)
                    entry.key: value,
              },
        source: 'provider',
        attribution: '',
      );
    }
    return LocationResolutionRepository(_database).load(
      LocationItemIdentity(
        kind: LocationItemKind.event,
        accountId: existing.accountId,
        sourceId: existing.calendarSourceId,
        itemId: existing.id,
      ),
      existing.location ?? '',
    );
  }

  Future<void> _queueCloudEventDeletionAfterCopy({
    required CalendarEvent existing,
    required RecurringEventMutationScope? recurringScope,
    required CalendarGuestUpdatePolicy guestUpdatePolicy,
    required String dependsOnOperationId,
  }) async {
    final series = recurringScope == RecurringEventMutationScope.entireSeries;
    final seriesBaseline = series
        ? await _series.masterBaseline(existing)
        : null;
    final request = <String, Object?>{
      calendarEventGuestUpdatePolicyKey: guestUpdatePolicy.name,
      calendarEventCopyConfirmationRequiredKey: true,
      if (recurringScope != null)
        calendarEventRecurringScopeKey: recurringScope.name,
      if (series) ...{
        calendarEventTargetProviderIdKey: existing.providerRecurringEventId,
        calendarEventOriginalStartKey:
            existing.providerOriginalStartKey ?? storedEventStart(existing),
        calendarEventOriginalEndKey: storedEventEnd(existing),
      },
    };
    final now = DateTime.now().toUtc().toIso8601String();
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
            dependsOnOpId: Value(dependsOnOperationId),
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
            createdAtUtc: now,
            updatedAtUtc: now,
          ),
        );
  }

  Future<void> _queueDavEventDeletionAfterCopy({
    required CalendarSource source,
    required CalendarEvent existing,
    required RecurringEventMutationScope? recurringScope,
    required String dependsOnOperationId,
  }) async {
    final collectionId = source.davCollectionId;
    final objectId = existing.davObjectId;
    final uid = existing.icalUid;
    if (collectionId == null || objectId == null || uid == null) {
      throw StateError('The DAV event baseline is unavailable.');
    }
    final queue = DavPendingOperationQueue(
      database: _database,
      nowUtc: () => _now().toUtc(),
    );
    if (recurringScope == RecurringEventMutationScope.singleOccurrence) {
      final occurrenceKey = existing.occurrenceKey;
      if (occurrenceKey == null) {
        throw StateError('The DAV occurrence identity is unavailable.');
      }
      final raw = await queue.editableRawIcsForObject(
        accountId: existing.accountId,
        collectionId: collectionId,
        objectId: objectId,
      );
      final operationId = await queue.enqueueUpdate(
        accountId: existing.accountId,
        collectionId: collectionId,
        objectId: objectId,
        patch: buildDavEventOccurrenceCancellationPatch(
          uid: uid,
          occurrenceKey: occurrenceKey,
          baselineRawIcs: raw,
          thisAndFuture: false,
          nowUtc: () => _now().toUtc(),
        ),
        dependsOnOperationId: dependsOnOperationId,
      );
      await _requireCopyConfirmation(operationId);
      return;
    }
    final object = await (_database.select(
      _database.davObjects,
    )..where((row) => row.id.equals(objectId))).getSingle();
    final semantic = IcalSemanticDocument.parse(object.rawIcsBody);
    final targets = <IcalComponentKey>[
      for (final component in semantic.components)
        if (component.componentType == 'VEVENT' &&
            component.uid == uid &&
            (recurringScope == RecurringEventMutationScope.entireSeries ||
                component.recurrenceIdKey == existing.recurrenceIdKey))
          IcalComponentKey(
            componentType: component.componentType,
            uid: uid,
            recurrenceIdKey: component.recurrenceIdKey,
          ),
    ];
    if (targets.isEmpty) {
      throw StateError('The DAV event component is unavailable.');
    }
    final identities = targets.map(icalComponentIdentity).toSet();
    final documents = {
      for (final component in semantic.components)
        if (identities.contains(
          icalComponentIdentity(
            IcalComponentKey(
              componentType: component.componentType,
              uid: component.uid!,
              recurrenceIdKey: component.recurrenceIdKey,
            ),
          ),
        ))
          component.documentComponent,
    };
    final hasOtherComponent = semantic.document.calendarComponents.any(
      (component) =>
          component.name != 'VTIMEZONE' && !documents.contains(component),
    );
    if (!hasOtherComponent) {
      final operationId = await queue.enqueueDelete(
        accountId: existing.accountId,
        collectionId: collectionId,
        objectId: objectId,
        target: targets.first,
        scope: recurringScope == RecurringEventMutationScope.entireSeries
            ? DavMutationScope.recurrenceMaster
            : DavMutationScope.object,
        dependsOnOperationId: dependsOnOperationId,
      );
      await _requireCopyConfirmation(operationId);
      return;
    }
    final operationId = await queue.enqueueUpdate(
      accountId: existing.accountId,
      collectionId: collectionId,
      objectId: objectId,
      patch: buildDavComponentRemovalPatch(
        targets: targets,
        scope: recurringScope == RecurringEventMutationScope.entireSeries
            ? DavMutationScope.recurrenceMaster
            : DavMutationScope.object,
      ),
      dependsOnOperationId: dependsOnOperationId,
    );
    await _requireCopyConfirmation(operationId);
  }

  Future<void> _requireCopyConfirmation(String operationId) async {
    final operation = await (_database.select(
      _database.pendingOps,
    )..where((row) => row.id.equals(operationId))).getSingle();
    final request = calendarJsonMap(operation.requestJson)
      ..[calendarEventCopyConfirmationRequiredKey] = true;
    await (_database.update(_database.pendingOps)
          ..where((row) => row.id.equals(operationId)))
        .write(PendingOpsCompanion(requestJson: Value(jsonEncode(request))));
  }

  Future<void> _discardQueuedEventCreate(String operationId) async {
    final operation = await (_database.select(
      _database.pendingOps,
    )..where((row) => row.id.equals(operationId))).getSingleOrNull();
    if (operation == null || operation.attemptCount != 0) return;
    await _database.transaction(() async {
      await _database.pendingOpsDao.deleteOp(operationId);
      final eventId = operation.eventId;
      if (eventId != null) {
        await (_database.delete(
          _database.calendarEvents,
        )..where((row) => row.id.equals(eventId))).go();
      }
    });
  }
}
