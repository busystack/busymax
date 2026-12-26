import 'dart:convert';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../calendar_providers/calendar_mutation.dart';
import '../../../core/time/provider_date_time.dart';
import '../../../dav/ical/ical_document.dart';
import '../../../dav/ical/ical_semantics.dart';
import '../../../dav/mutation/dav_mutation_patch.dart';
import '../../../dav/mutation/dav_pending_operations.dart';
import '../../../dav/mutation/dav_projection_mutations.dart';
import '../../../dav/nextcloud/nextcloud_meeting_mutations.dart';
import '../../../dav/nextcloud/nextcloud_scheduling_policy.dart';
import '../../../dav/storage/dav_object_repository.dart';
import '../../../db/app_database.dart';
import '../domain/event_editor_draft.dart';
import 'calendar_event_detail.dart';
import 'calendar_event_projection.dart';
import 'calendar_json.dart';
import 'calendar_series_timing.dart';
import 'calendar_source.dart';
import 'calendar_source_store.dart';

/// Persists DAV edits and keeps pending resources and projected events together.
final class DavEventStore {
  const DavEventStore(
    this._database,
    this._now,
    this._localTimeZone, {
    required this.loadEventDetail,
    required this.refreshNotifications,
  });

  final AppDatabase _database;
  final DateTime Function() _now;
  final String? _localTimeZone;
  final Future<CalendarEventDetail?> Function(String) loadEventDetail;
  final Future<void> Function(Set<String>) refreshNotifications;

  Future<String> respond(
    CalendarEvent existing,
    CalendarInvitationResponse response, {
    RecurringEventMutationScope? recurringScope,
  }) async {
    if (existing.isDeleted || existing.isCancelled) {
      throw StateError('The meeting is no longer available.');
    }
    final source =
        await (_database.select(_database.calendarSources)..where(
              (r) =>
                  r.id.equals(existing.calendarSourceId) &
                  r.accountId.equals(existing.accountId),
            ))
            .getSingle();
    await requireWritableCalendarSource(
      source,
      database: _database,
      operation: CalendarMutationOperation.editEvent,
    );
    final policy = await schedulingPolicy(source);
    final objectId = existing.davObjectId;
    final uid = existing.icalUid;
    if (policy == null ||
        objectId == null ||
        uid == null ||
        source.davCollectionId == null) {
      throw schedulingDenied('DavAttendeeResponseUnavailable');
    }
    final recurring = eventRequiresRecurringScope(existing);
    if (recurring &&
        (recurringScope == null ||
            recurringScope == RecurringEventMutationScope.thisAndFuture)) {
      throw UnsupportedError(
        'Choose this occurrence or the entire series for a reply.',
      );
    }
    final queue = DavPendingOperationQueue(
      database: _database,
      nowUtc: () => _now().toUtc(),
    );
    await _database.transaction(() async {
      final baseline = await queue.editableRawIcsForObject(
        accountId: existing.accountId,
        collectionId: source.davCollectionId!,
        objectId: objectId,
      );
      final DavMutationPatch patch;
      try {
        patch = buildNextcloudResponsePatch(
          baselineRawIcs: baseline,
          uid: uid,
          policy: policy,
          participationStatus: switch (response) {
            CalendarInvitationResponse.accept => 'ACCEPTED',
            CalendarInvitationResponse.tentative => 'TENTATIVE',
            CalendarInvitationResponse.decline => 'DECLINED',
          },
          nowUtc: _now().toUtc(),
          occurrenceKey: recurring ? existing.occurrenceKey : null,
          clearRsvp: source.provider == 'nextcloud',
          entireSeries:
              recurringScope == RecurringEventMutationScope.entireSeries,
        );
      } on NextcloudResponseUnchanged {
        return;
      }
      await queue.enqueueUpdate(
        accountId: existing.accountId,
        collectionId: source.davCollectionId!,
        objectId: objectId,
        patch: patch,
      );
      await DavObjectRepository(database: _database)
          .projectLocalMutationCandidate(
            accountId: existing.accountId,
            collectionId: source.davCollectionId!,
            provider: BusyProviderCodec.requireStorageValue(source.provider),
            objectId: objectId,
            candidateRawIcs: patch.applyTo(baseline, nowUtc: _now().toUtc()),
            projectedAtUtc: _now().toUtc(),
          );
    });
    await refreshNotifications({existing.accountId});
    return existing.accountId;
  }

  Future<String> create(
    CalendarSource source,
    EventEditorDraft draft, {
    required bool rebuildNotifications,
  }) async {
    final scheduling = await schedulingPolicy(source);
    requireDavSchedulingUnchanged(
      draft,
      creating: true,
      scheduling: scheduling,
    );
    final start = draft.start;
    final end = draft.end;
    final collectionId = source.davCollectionId;
    if (start == null ||
        end == null ||
        collectionId == null ||
        !draft.canSave) {
      throw ArgumentError(
        'A valid DAV event range and collection are required.',
      );
    }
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
    final object = buildDavEventObject(
      davEventInput(
        draft,
        start: start,
        end: end,
        startTimeZone: startTimeZone,
        endTimeZone: endTimeZone,
        scheduling: scheduling,
        nowUtc: _now().toUtc(),
      ),
      nowUtc: () => _now().toUtc(),
    );
    final projectionId = 'dav-local-event-${const Uuid().v4()}';
    final now = _now();
    final nowMillis = now.millisecondsSinceEpoch;
    final native = IcalSemanticDocument.parse(object.rawIcs).components.single;
    final participants = [
      for (final raw in native.attendees)
        scheduling == null
            ? raw
            : nextcloudParticipantProjection(raw, scheduling),
    ];
    final organizer = native.organizers.firstOrNull;
    final projectedOrganizer = organizer == null || scheduling == null
        ? organizer
        : nextcloudParticipantProjection(organizer, scheduling);
    final projectionJson = jsonEncode({
      'transport': 'caldav',
      'uid': object.uid,
      'localPendingCreate': true,
      if (scheduling != null) ...{
        'isOrganizer': projectedOrganizer == null
            ? null
            : projectedOrganizer['self'],
        'canManageAttendees': scheduling.canInvite,
        'attendees': participants,
        'organizer': projectedOrganizer,
      },
    });
    late final String operationId;
    await _database.transaction(() async {
      await _database
          .into(_database.calendarEvents)
          .insert(
            CalendarEventsCompanion.insert(
              id: projectionId,
              accountId: draft.accountId,
              calendarSourceId: source.id,
              provider: source.provider,
              providerCalendarId: source.providerCalendarId,
              providerEventId: object.uid,
              davCollectionId: Value(collectionId),
              icalUid: Value(object.uid),
              occurrenceKey: Value(object.uid),
              providerRecurringEventId: Value(
                hasDavRecurrence(draft.recurrence) ? object.uid : null,
              ),
              title: draft.title.trim(),
              description: Value(draft.description),
              webLink: Value(native.url),
              location: Value(draft.location),
              locationLatitude: Value(draft.effectiveLocationPoint?.latitude),
              locationLongitude: Value(draft.effectiveLocationPoint?.longitude),
              allDay: Value(draft.allDay),
              startDate: Value(draft.allDay ? calendarDate(start) : null),
              startDateTime: Value(
                draft.allDay ? null : start.toIso8601String(),
              ),
              startTimeZone: Value(startTimeZone),
              endDate: Value(draft.allDay ? calendarDate(end) : null),
              endDateTime: Value(draft.allDay ? null : end.toIso8601String()),
              endTimeZone: Value(endTimeZone),
              recurrenceJson: Value(encodeCalendarField(draft.recurrence)),
              remindersJson: Value(encodeCalendarField(draft.reminders)),
              attendeesJson: Value(
                participants.isEmpty ? null : jsonEncode(participants),
              ),
              organizerJson: Value(
                projectedOrganizer == null
                    ? null
                    : jsonEncode(projectedOrganizer),
              ),
              categoriesJson: Value(encodeCalendarField(draft.categories)),
              visibility: Value(draft.visibilityOrSensitivity),
              transparencyOrShowAs: Value(draft.showAs),
              isDeleted: const Value(false),
              rawJson: Value(projectionJson),
              baselineRawJson: Value(projectionJson),
              createdAtLocal: nowMillis,
              updatedAtLocal: nowMillis,
              syncStatus: const Value('pending'),
            ),
          );
      operationId =
          await DavPendingOperationQueue(
            database: _database,
            nowUtc: () => _now().toUtc(),
          ).enqueueCreate(
            accountId: draft.accountId,
            collectionId: collectionId,
            object: object,
            allowScheduling:
                scheduling?.canInvite == true && draft.attendees.isNotEmpty,
            localProjectionId: projectionId,
          );
    });
    if (rebuildNotifications) {
      await refreshNotifications({draft.accountId});
    }
    return operationId;
  }

  Future<void> update(
    CalendarSource source,
    CalendarEvent existing,
    EventEditorDraft draft, {
    bool timingOnly = false,
    bool deferNotifications = false,
  }) async {
    final scheduling = await schedulingPolicy(source);
    requireDavSchedulingUnchanged(
      draft,
      creating: false,
      scheduling: scheduling,
    );
    final collectionId = source.davCollectionId;
    final uid = existing.icalUid;
    final start = draft.start;
    final end = draft.end;
    if (collectionId == null || uid == null || start == null || end == null) {
      throw StateError('The DAV event projection is incomplete.');
    }
    final recurring = eventRequiresRecurringScope(existing);
    final recurringScope = draft.recurringMutationScope;
    if (recurring && recurringScope == null) {
      throw UnsupportedError(
        'A supported recurring-event editing scope is required.',
      );
    }
    // A missing zone on an existing DAV event means floating time. Creation
    // defaults must not turn an unrelated edit into a temporal conversion.
    final startTimeZone = timingOnly
        ? existing.startTimeZone
        : draft.allDay
        ? null
        : draft.startTimeZone;
    final endTimeZone = timingOnly
        ? existing.endTimeZone
        : draft.allDay
        ? null
        : draft.endTimeZone;
    var input = davEventInput(
      draft,
      start: start,
      end: end,
      startTimeZone: startTimeZone,
      endTimeZone: endTimeZone,
      scheduling: scheduling,
      nowUtc: _now().toUtc(),
    );
    final target = IcalComponentKey(
      componentType: 'VEVENT',
      uid: uid,
      recurrenceIdKey: existing.recurrenceIdKey,
    );
    final queue = DavPendingOperationQueue(
      database: _database,
      nowUtc: () => _now().toUtc(),
    );
    DavMutationPatch? patch;
    late final String baselineRawIcs;
    final objectId = existing.davObjectId;
    if (objectId == null) {
      final create = await pendingCreateForProjection(existing.id);
      if (create == null) {
        throw StateError('The pending DAV event create is unavailable.');
      }
      baselineRawIcs = pendingCreateRawIcs(create);
    } else {
      baselineRawIcs = await queue.editableRawIcsForObject(
        accountId: existing.accountId,
        collectionId: collectionId,
        objectId: objectId,
      );
    }
    if (recurringScope == RecurringEventMutationScope.entireSeries) {
      final seriesTiming = davSeriesTimingChange(
        baselineRawIcs,
        existing,
        input.start,
        input.end,
        input.allDay,
        draft.startTimeZone,
      );
      requireSeriesTimingApproval(draft, seriesTiming);
      final semantic = IcalSemanticDocument.parse(baselineRawIcs);
      final master = semantic.components.singleWhere(
        (component) => component.uid == uid && component.recurrenceId == null,
      );
      final preserveDuration =
          seriesTiming != null &&
          master.duration != null &&
          draft.allDay == existing.allDay &&
          draft.startTimeZone == existing.startTimeZone &&
          draft.endTimeZone == existing.endTimeZone &&
          providerCivilDateTime(input.start).difference(
                providerCivilDateTime(storedEventStartDateTime(existing)!),
              ) ==
              providerCivilDateTime(input.end).difference(
                providerCivilDateTime(storedEventEndDateTime(existing)!),
              );
      input = seriesDavEventInput(
        baselineRawIcs: baselineRawIcs,
        uid: uid,
        existing: existing,
        desired: input,
        seriesTiming: seriesTiming,
      );
      patch = buildDavEventUpdatePatch(
        target: IcalComponentKey(componentType: 'VEVENT', uid: uid),
        baselineRawIcs: baselineRawIcs,
        input: input,
        timingOnly: timingOnly,
      );
      if (patch != null && seriesTiming != null) {
        patch = reanchorDavSeriesExceptions(
          patch: patch,
          baselineRawIcs: baselineRawIcs,
          change: seriesTiming,
          preserveDuration: preserveDuration,
        );
      }
    } else if (recurringScope == RecurringEventMutationScope.thisAndFuture ||
        (recurringScope == RecurringEventMutationScope.singleOccurrence &&
            existing.recurrenceIdKey == null)) {
      final occurrenceKey = existing.occurrenceKey;
      if (occurrenceKey == null || objectId == null) {
        throw UnsupportedError(
          'Occurrence editing requires a synchronized occurrence.',
        );
      }
      patch = buildDavEventOccurrenceExceptionPatch(
        uid: uid,
        occurrenceKey: occurrenceKey,
        baselineRawIcs: baselineRawIcs,
        input: input,
        timingOnly: timingOnly,
        thisAndFuture:
            recurringScope == RecurringEventMutationScope.thisAndFuture,
        nowUtc: () => _now().toUtc(),
      );
    } else {
      patch = buildDavEventUpdatePatch(
        target: target,
        baselineRawIcs: baselineRawIcs,
        input: input,
        timingOnly: timingOnly,
      );
    }
    if (patch == null) return;
    if (scheduling != null &&
        input.attendeesChanged &&
        (recurringScope == RecurringEventMutationScope.entireSeries ||
            recurringScope == RecurringEventMutationScope.thisAndFuture)) {
      patch = nextcloudSeriesGuestPatch(
        initial: patch,
        baselineRawIcs: baselineRawIcs,
        attendees: input.attendees,
        nowUtc: _now().toUtc(),
        entireSeries:
            recurringScope == RecurringEventMutationScope.entireSeries,
        fromRecurrenceKey: patch.target.recurrenceIdKey,
      );
    }
    final candidate = patch.applyTo(baselineRawIcs, nowUtc: _now().toUtc());

    await _database.transaction(() async {
      if (objectId == null) {
        final updated = await queue.updateUnsentCreate(
          accountId: existing.accountId,
          collectionId: collectionId,
          localProjectionId: existing.id,
          patch: patch!,
          allowScheduling:
              scheduling?.canInvite == true &&
              draft.attendeesChanged &&
              draft.attendees.isNotEmpty,
        );
        if (!updated) {
          throw StateError(
            'The pending DAV event create is no longer editable.',
          );
        }
      } else {
        await queue.enqueueUpdate(
          accountId: existing.accountId,
          collectionId: collectionId,
          objectId: objectId,
          patch: patch!,
        );
      }
      if (objectId == null) {
        await _writeDavEventProjection(
          existing.id,
          draft,
          startTimeZone: startTimeZone,
          endTimeZone: endTimeZone,
        );
      } else {
        await DavObjectRepository(database: _database)
            .projectLocalMutationCandidate(
              accountId: existing.accountId,
              collectionId: collectionId,
              provider: BusyProviderCodec.requireStorageValue(source.provider),
              objectId: objectId,
              candidateRawIcs: candidate,
              projectedAtUtc: _now().toUtc(),
            );
      }
    });
    if (timingOnly || deferNotifications) return;
    await refreshNotifications({existing.accountId});
  }

  /// Queues a lossless URI ATTACH change through the existing DAV conditional
  /// mutation path. Binary and unrecognized ATTACH properties are untouched.
  Future<CalendarEventDetail?> changeNextcloudUriAttachmentReference({
    required String accountId,
    required String eventId,
    String? addUrl,
    String? removeUrl,
  }) async {
    final existing =
        await (_database.select(_database.calendarEvents)..where(
              (row) =>
                  row.id.equals(eventId) &
                  row.accountId.equals(accountId) &
                  row.isDeleted.equals(false),
            ))
            .getSingleOrNull();
    if (existing == null || existing.provider != 'nextcloud') {
      throw UnsupportedError('This is not an editable Nextcloud event.');
    }
    final source =
        await (_database.select(_database.calendarSources)..where(
              (row) =>
                  row.id.equals(existing.calendarSourceId) &
                  row.accountId.equals(accountId) &
                  row.isDeleted.equals(false),
            ))
            .getSingleOrNull();
    final collectionId = source?.davCollectionId;
    final uid = existing.icalUid;
    if (collectionId == null || uid == null) {
      throw StateError('The DAV event identity is unavailable.');
    }
    if (existing.providerRecurringEventId != null &&
        existing.occurrenceKey != null &&
        existing.recurrenceIdKey == null) {
      throw UnsupportedError(
        'A virtual occurrence cannot change attachment references.',
      );
    }
    final queue = DavPendingOperationQueue(
      database: _database,
      nowUtc: () => _now().toUtc(),
    );
    final objectId = existing.davObjectId;
    final baselineRawIcs = objectId == null
        ? pendingCreateRawIcs(
            await pendingCreateForProjection(existing.id) ??
                (throw StateError('The pending DAV create is unavailable.')),
          )
        : await queue.editableRawIcsForObject(
            accountId: accountId,
            collectionId: collectionId,
            objectId: objectId,
          );
    final target = IcalComponentKey(
      componentType: 'VEVENT',
      uid: uid,
      recurrenceIdKey: existing.recurrenceIdKey,
    );
    final patch = buildDavUriAttachmentPatch(
      baselineRawIcs: baselineRawIcs,
      target: target,
      addUrl: addUrl,
      removeUrl: removeUrl,
    );
    if (patch == null) return loadEventDetail(eventId);
    final candidate = patch.applyTo(baselineRawIcs, nowUtc: _now().toUtc());
    await _database.transaction(() async {
      if (objectId == null) {
        final updated = await queue.updateUnsentCreate(
          accountId: accountId,
          collectionId: collectionId,
          localProjectionId: existing.id,
          patch: patch,
        );
        if (!updated) {
          throw StateError('The pending DAV create is no longer editable.');
        }
        final component = IcalDocumentPatcher(IcalDocument.parse(candidate))
            .requireComponent(target);
        await (_database.update(
          _database.calendarEvents,
        )..where((row) => row.id.equals(existing.id))).write(
          CalendarEventsCompanion(
            attachmentsJson: Value(
              jsonEncode([
                for (final property in component.propertiesNamed('ATTACH'))
                  property.rawValue,
              ]),
            ),
            syncStatus: const Value('pending'),
            updatedAtLocal: Value(_now().millisecondsSinceEpoch),
          ),
        );
      } else {
        await queue.enqueueUpdate(
          accountId: accountId,
          collectionId: collectionId,
          objectId: objectId,
          patch: patch,
        );
        await DavObjectRepository(database: _database)
            .projectLocalMutationCandidate(
              accountId: accountId,
              collectionId: collectionId,
              provider: BusyProvider.nextcloud,
              objectId: objectId,
              candidateRawIcs: candidate,
              projectedAtUtc: _now().toUtc(),
            );
      }
    });
    return loadEventDetail(eventId);
  }

  Future<String> delete(
    CalendarSource source,
    CalendarEvent existing, {
    RecurringEventMutationScope? recurringScope,
  }) async {
    final collectionId = source.davCollectionId;
    final uid = existing.icalUid;
    if (collectionId == null || uid == null) {
      throw StateError('The DAV event projection is incomplete.');
    }
    final recurring = eventRequiresRecurringScope(existing);
    final scheduling = await schedulingPolicy(source);
    if (recurringScope == RecurringEventMutationScope.singleOccurrence &&
        scheduling?.canReply == true &&
        calendarJsonMap(existing.rawJson)['isOrganizer'] == false) {
      return respond(
        existing,
        CalendarInvitationResponse.decline,
        recurringScope: recurringScope,
      );
    }
    if (recurring && recurringScope == null) {
      throw UnsupportedError(
        'A supported recurring-event deletion scope is required.',
      );
    }
    final queue = DavPendingOperationQueue(
      database: _database,
      nowUtc: () => _now().toUtc(),
    );
    final objectId = existing.davObjectId;
    await _database.transaction(() async {
      if (objectId == null) {
        if (recurringScope == RecurringEventMutationScope.singleOccurrence ||
            recurringScope == RecurringEventMutationScope.thisAndFuture) {
          throw UnsupportedError(
            'Occurrence deletion requires a synchronized occurrence.',
          );
        }
        final cancelled = await queue.cancelUnsentCreate(
          accountId: existing.accountId,
          collectionId: collectionId,
          localProjectionId: existing.id,
        );
        if (!cancelled) {
          throw StateError(
            'The DAV event create may already be in progress and cannot be '
            'cancelled locally.',
          );
        }
        await (_database.delete(
          _database.calendarEvents,
        )..where((row) => row.id.equals(existing.id))).go();
        return;
      }

      final object = await (_database.select(
        _database.davObjects,
      )..where((row) => row.id.equals(objectId))).getSingleOrNull();
      if (object == null || object.collectionId != collectionId) {
        throw StateError('The DAV event baseline is unavailable.');
      }
      final provider = BusyProviderCodec.requireStorageValue(source.provider);
      if (recurringScope == RecurringEventMutationScope.singleOccurrence ||
          recurringScope == RecurringEventMutationScope.thisAndFuture) {
        final occurrenceKey = existing.occurrenceKey;
        if (occurrenceKey == null) {
          throw StateError('The DAV occurrence identity is unavailable.');
        }
        final editableRawIcs = await queue.editableRawIcsForObject(
          accountId: existing.accountId,
          collectionId: collectionId,
          objectId: objectId,
        );
        final patch = buildDavEventOccurrenceCancellationPatch(
          uid: uid,
          occurrenceKey: occurrenceKey,
          baselineRawIcs: editableRawIcs,
          schedulingOrganizer:
              scheduling?.canInvite == true &&
              calendarJsonMap(existing.rawJson)['isOrganizer'] == true,
          thisAndFuture:
              recurringScope == RecurringEventMutationScope.thisAndFuture,
          nowUtc: () => _now().toUtc(),
        );
        final candidate = patch.applyTo(editableRawIcs, nowUtc: _now().toUtc());
        await queue.enqueueUpdate(
          accountId: existing.accountId,
          collectionId: collectionId,
          objectId: objectId,
          patch: patch,
        );
        await DavObjectRepository(database: _database)
            .projectLocalMutationCandidate(
              accountId: existing.accountId,
              collectionId: collectionId,
              provider: provider,
              objectId: objectId,
              candidateRawIcs: candidate,
              projectedAtUtc: _now().toUtc(),
            );
        return;
      }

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
      final targetIdentities = targets.map(icalComponentIdentity).toSet();
      final targetDocumentComponents = {
        for (final component in semantic.components)
          if (targetIdentities.contains(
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
      final hasUntargetedCalendarComponent = semantic
          .document
          .calendarComponents
          .any(
            (component) =>
                component.name != 'VTIMEZONE' &&
                !targetDocumentComponents.contains(component),
          );
      if (!hasUntargetedCalendarComponent) {
        await queue.enqueueDelete(
          accountId: existing.accountId,
          collectionId: collectionId,
          objectId: objectId,
          target: targets.first,
          scope: recurring
              ? DavMutationScope.recurrenceMaster
              : DavMutationScope.object,
        );
        await (_database.update(
          _database.calendarEvents,
        )..where((row) => row.davObjectId.equals(objectId))).write(
          CalendarEventsCompanion(
            isDeleted: const Value(true),
            syncStatus: const Value('pending'),
            updatedAtLocal: Value(_now().millisecondsSinceEpoch),
          ),
        );
        return;
      }
      final patch = buildDavComponentRemovalPatch(
        targets: targets,
        scope: recurring
            ? DavMutationScope.recurrenceMaster
            : DavMutationScope.object,
      );
      final candidate = patch.applyTo(
        object.rawIcsBody,
        nowUtc: _now().toUtc(),
      );
      await queue.enqueueUpdate(
        accountId: existing.accountId,
        collectionId: collectionId,
        objectId: objectId,
        patch: patch,
      );
      await DavObjectRepository(database: _database)
          .projectLocalMutationCandidate(
            accountId: existing.accountId,
            collectionId: collectionId,
            provider: provider,
            objectId: objectId,
            candidateRawIcs: candidate,
            projectedAtUtc: _now().toUtc(),
          );
    });
    await refreshNotifications({existing.accountId});
    return existing.accountId;
  }

  Future<NextcloudSchedulingPolicy?> schedulingPolicy(
    CalendarSource source,
  ) async {
    final provider = BusyProviderCodec.requireStorageValue(source.provider);
    if ((provider != BusyProvider.nextcloud &&
            provider != BusyProvider.caldav) ||
        source.davCollectionId == null) {
      return null;
    }
    final collection =
        await (_database.select(_database.davCollections)..where(
              (r) =>
                  r.id.equals(source.davCollectionId!) &
                  r.accountId.equals(source.accountId),
            ))
            .getSingle();
    return NextcloudSchedulingPolicy.loadForProvider(
      _database,
      collection,
      provider,
    );
  }

  Future<PendingOp?> pendingCreateForProjection(String projectionId) {
    return (_database.select(_database.pendingOps)
          ..where(
            (row) =>
                row.eventId.equals(projectionId) &
                row.operationType.equals('dav.create') &
                row.state.equals('pending') &
                row.attemptCount.equals(0),
          )
          ..limit(1))
        .getSingleOrNull();
  }

  Future<void> _writeDavEventProjection(
    String eventId,
    EventEditorDraft draft, {
    required String? startTimeZone,
    required String? endTimeZone,
  }) {
    return (_database.update(
      _database.calendarEvents,
    )..where((row) => row.id.equals(eventId))).write(
      CalendarEventsCompanion(
        title: Value(draft.title.trim()),
        description: Value(draft.description),
        webLink: draft.urlChanged
            ? Value(draft.url.trim().isEmpty ? null : draft.url.trim())
            : const Value.absent(),
        location: Value(draft.location),
        locationLatitude: draft.locationChange.changed
            ? Value(draft.effectiveLocationPoint?.latitude)
            : const Value.absent(),
        locationLongitude: draft.locationChange.changed
            ? Value(draft.effectiveLocationPoint?.longitude)
            : const Value.absent(),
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
          draft.allDay ? null : eventDateTimeWireValue(draft.end, endTimeZone),
        ),
        endTimeZone: Value(endTimeZone),
        recurrenceJson: draft.recurrenceChanged
            ? Value(encodeCalendarField(draft.recurrence))
            : const Value.absent(),
        remindersJson: Value(encodeCalendarField(draft.reminders)),
        attendeesJson: draft.attendeesChanged
            ? Value(
                encodeCalendarField([
                  for (final attendee in draft.attendees)
                    attendee.toGoogleJson(),
                ]),
              )
            : const Value.absent(),
        categoriesJson: draft.categoriesChanged
            ? Value(encodeCalendarField(draft.categories))
            : const Value.absent(),
        visibility: Value(draft.visibilityOrSensitivity),
        transparencyOrShowAs: Value(draft.showAs),
        updatedAtLocal: Value(_now().millisecondsSinceEpoch),
        syncStatus: const Value('pending'),
      ),
    );
  }
}
