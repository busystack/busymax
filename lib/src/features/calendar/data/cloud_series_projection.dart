import 'dart:convert';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:drift/drift.dart';

import '../../../calendar_providers/calendar_mutation.dart';
import '../../../core/time/provider_date_time.dart';
import '../../../dav/ical/ical_recurrence.dart';
import '../../../dav/ical/ical_semantics.dart';
import '../../../dav/mutation/dav_projection_mutations.dart';
import '../../../db/app_database.dart';
import '../../maps/data/location_resolution_repository.dart';
import '../../recurrence/domain/recurrence_rule.dart';
import '../../recurrence/domain/series_timing_change.dart';
import '../domain/event_editor_draft.dart';
import 'calendar_event_projection.dart';
import 'calendar_identity.dart';
import 'calendar_json.dart';
import 'calendar_series_timing.dart';

final class CloudSeriesProjection {
  const CloudSeriesProjection(this._database, this._now);
  final AppDatabase _database;
  final DateTime Function() _now;

  Future<void> write({
    required CalendarEvent existing,
    required EventEditorDraft draft,
    required RecurringEventMutationScope scope,
    required BusyProvider provider,
    required Object? conference,
    required String? startTimeZone,
    required String? endTimeZone,
    required int now,
    bool timingOnly = false,
    SeriesTimingChange? seriesTiming,
    Map<String, Object?>? seriesRequest,
  }) async {
    final recurringEventId = existing.providerRecurringEventId;
    if (recurringEventId == null) {
      throw StateError('The recurring event identifier is unavailable.');
    }
    final rows =
        await (_database.select(_database.calendarEvents)..where(
              (row) =>
                  row.accountId.equals(existing.accountId) &
                  row.provider.equals(existing.provider) &
                  row.providerCalendarId.equals(existing.providerCalendarId) &
                  row.providerRecurringEventId.equals(recurringEventId) &
                  row.isDeleted.equals(false),
            ))
            .get();
    DateTime? wall(DateTime? value) =>
        value == null ? null : providerCivilDateTime(value);
    final existingStart = wall(storedEventStartDateTime(existing));
    final existingEnd = wall(storedEventEndDateTime(existing));
    final startChanged =
        draft.allDay != existing.allDay || wall(draft.start) != existingStart;
    final endChanged =
        draft.allDay != existing.allDay || wall(draft.end) != existingEnd;
    final startDelta =
        startChanged && draft.start != null && existingStart != null
        ? wall(draft.start)!.difference(existingStart)
        : Duration.zero;
    final endDelta = endChanged && draft.end != null && existingEnd != null
        ? wall(draft.end)!.difference(existingEnd)
        : Duration.zero;
    final raw = calendarJsonMap(existing.rawJson);
    final existingBody = calendarJsonObject(raw['body']);
    final descriptionChanged =
        (draft.description ?? '') != (existing.description ?? '') ||
        (provider == BusyProvider.microsoft &&
            (draft.descriptionContentType?.toLowerCase() !=
                    existingBody['contentType']?.toString().toLowerCase() ||
                (draft.descriptionHtml != null &&
                    draft.descriptionHtml != existingBody['content'])));
    final locationChanged =
        (draft.location ?? '') != (existing.location ?? '') ||
        (provider == BusyProvider.microsoft && draft.locationChange.changed);
    final remindersChanged = !sameJsonValue(
      decodeStoredJson(existing.remindersJson),
      draft.reminders,
    );
    final colorChanged = draft.colorId != existing.colorId;
    final visibilityChanged =
        draft.visibilityOrSensitivity != existing.visibility;
    final showAsChanged = draft.showAs != existing.transparencyOrShowAs;
    final importanceChanged = draft.importance != raw['importance']?.toString();
    final responseRequestedChanged =
        draft.responseRequested != raw['responseRequested'];
    final hideAttendeesChanged = provider == BusyProvider.google
        ? draft.hideAttendees !=
              (raw['guestsCanSeeOtherGuests'] is bool
                  ? !(raw['guestsCanSeeOtherGuests'] as bool)
                  : null)
        : draft.hideAttendees != raw['hideAttendees'];
    final newTimeProposalsChanged =
        draft.allowNewTimeProposals != raw['allowNewTimeProposals'];
    final rawChanged =
        (provider == BusyProvider.microsoft &&
            (draft.locationChange.changed || descriptionChanged)) ||
        importanceChanged ||
        responseRequestedChanged ||
        hideAttendeesChanged ||
        newTimeProposalsChanged;

    final pending = seriesTiming == null
        ? const <PendingOp>[]
        : await (_database.select(_database.pendingOps)..where(
                (row) =>
                    row.accountId.equals(existing.accountId) &
                    row.providerCalendarId.equals(existing.providerCalendarId) &
                    row.entityType.equals('event'),
              ))
              .get();
    final individuallyEdited = <String>{
      for (final operation in pending)
        if (operation.eventId != null &&
            (calendarJsonMap(
                  operation.requestJson,
                )[calendarEventRecurringScopeKey] ==
                'singleOccurrence') &&
            (calendarJsonMap(operation.requestJson).containsKey('start') ||
                calendarJsonMap(operation.requestJson).containsKey('end')))
          operation.eventId!,
    };
    final masterRaw = seriesTiming == null
        ? const <String, Object?>{}
        : calendarJsonMap((await masterBaseline(existing)).rawJson);
    final masterServerStart = rawSeriesWall(
      masterRaw,
      'start',
      existing.startTimeZone,
    );
    final masterServerEnd = rawSeriesWall(
      masterRaw,
      'end',
      existing.startTimeZone,
    );

    for (final row in rows) {
      if (!seriesRowInScope(row, existing, scope)) continue;
      final rowStart = wall(storedEventStartDateTime(row));
      final rowEnd = wall(storedEventEndDateTime(row));
      final originalStart = providerDateTimeAsCivilTime(
        row.providerOriginalStartKey,
        row.startTimeZone,
      );
      final rowRaw = calendarJsonMap(row.rawJson);
      final previousProjection = calendarJsonObject(
        rowRaw['_seriesTimingProjection'],
      );
      final previousPosition = DateTime.tryParse(
        previousProjection['mapped']?.toString() ?? '',
      );
      final projectionStart = previousPosition ?? originalStart ?? rowStart;
      final projectedPosition = projectionStart == null
          ? null
          : seriesTiming?.mapOccurrence(projectionStart);
      final projection = projectedPosition == null
          ? null
          : {
              'signature': seriesTiming!.signature,
              'mapped': projectedPosition.toIso8601String(),
              // Earlier queued changes still own their intermediate identities.
              'positions': {
                ...calendarJsonObject(previousProjection['positions']),
                if (previousProjection['signature'] case final String signature)
                  signature: previousProjection['mapped'],
                seriesTiming.signature: projectedPosition.toIso8601String(),
              },
            };
      final serverStart = rawSeriesWall(
        rowRaw,
        'start',
        existing.startTimeZone,
      );
      final serverEnd = rawSeriesWall(rowRaw, 'end', existing.startTimeZone);
      final resolved =
          seriesTiming != null && rowStart != null && rowEnd != null
          ? seriesTiming.occurrenceTiming(
              originalStart: originalStart ?? rowStart,
              start: rowStart,
              end: rowEnd,
              baselineStart: serverStart,
              baselineEnd: serverEnd,
              masterDuration:
                  masterServerStart == null || masterServerEnd == null
                  ? null
                  : masterServerEnd.difference(masterServerStart),
              endDelta: endDelta,
              pendingTimingEdit: individuallyEdited.contains(row.id),
              startChanged: startChanged,
              endChanged: endChanged,
            )
          : null;
      final rescheduled = resolved?.preserved == true;
      final applyStart = startChanged && !rescheduled;
      final applyEnd = endChanged && !rescheduled;
      final mapped = resolved?.start;
      if (applyStart && seriesTiming != null && mapped == null) {
        if (rowStart != null &&
            seriesTiming.removesOrdinaryOccurrence(rowStart)) {
          await (_database.update(
            _database.calendarEvents,
          )..where((table) => table.id.equals(row.id))).write(
            CalendarEventsCompanion(
              isDeleted: const Value(true),
              syncStatus: const Value('pending'),
              updatedAtLocal: Value(now),
            ),
          );
          continue;
        }
        throw const SeriesTimingDecisionRequired(
          'An occurrence cannot be associated with the new pattern safely.',
        );
      }
      final shiftedStart = applyStart && rowStart != null
          ? mapped ?? rowStart.add(startDelta)
          : rowStart;
      final shiftedEnd =
          resolved?.end ??
          (applyEnd && rowEnd != null
              ? shiftedStart != null && rowStart != null
                    ? shiftedStart.add(
                        rowEnd.difference(rowStart) + endDelta - startDelta,
                      )
                    : rowEnd.add(endDelta)
              : rowEnd);
      final companion = CalendarEventsCompanion(
        title: draft.title.trim() != existing.title
            ? Value(draft.title.trim())
            : const Value.absent(),
        description: descriptionChanged
            ? Value(draft.description)
            : const Value.absent(),
        location: locationChanged
            ? Value(draft.location)
            : const Value.absent(),
        locationLatitude: locationChanged && provider == BusyProvider.microsoft
            ? Value(draft.effectiveLocationPoint?.latitude)
            : const Value.absent(),
        locationLongitude: locationChanged && provider == BusyProvider.microsoft
            ? Value(draft.effectiveLocationPoint?.longitude)
            : const Value.absent(),
        allDay: applyStart || applyEnd
            ? Value(draft.allDay)
            : const Value.absent(),
        startDate: applyStart
            ? Value(draft.allDay ? calendarDate(shiftedStart) : null)
            : const Value.absent(),
        startDateTime: applyStart
            ? Value(
                draft.allDay || shiftedStart == null
                    ? null
                    : providerWallTimeIso8601String(shiftedStart),
              )
            : const Value.absent(),
        startTimeZone:
            !rescheduled &&
                (startChanged || draft.startTimeZone != existing.startTimeZone)
            ? Value(draft.allDay ? null : startTimeZone)
            : const Value.absent(),
        endDate: applyEnd
            ? Value(draft.allDay ? calendarDate(shiftedEnd) : null)
            : const Value.absent(),
        endDateTime: applyEnd
            ? Value(
                draft.allDay || shiftedEnd == null
                    ? null
                    : providerWallTimeIso8601String(shiftedEnd),
              )
            : const Value.absent(),
        endTimeZone:
            !rescheduled &&
                (endChanged || draft.endTimeZone != existing.endTimeZone)
            ? Value(draft.allDay ? null : endTimeZone)
            : const Value.absent(),
        remindersJson: remindersChanged
            ? Value(encodeCalendarField(draft.reminders))
            : const Value.absent(),
        attendeesJson: draft.attendeesChanged
            ? Value(encodeCalendarField(localAttendeesJson(draft, provider)))
            : const Value.absent(),
        categoriesJson: draft.categoriesChanged
            ? Value(encodeCalendarField(categoriesJson(draft, provider)))
            : const Value.absent(),
        colorId: colorChanged ? Value(draft.colorId) : const Value.absent(),
        visibility: visibilityChanged
            ? Value(draft.visibilityOrSensitivity)
            : const Value.absent(),
        transparencyOrShowAs: showAsChanged
            ? Value(draft.showAs)
            : const Value.absent(),
        conferenceJson: conference != null
            ? Value(encodeCalendarField(conference))
            : const Value.absent(),
        rawJson: rawChanged || projection != null
            ? Value(
                jsonEncode({
                  ...(rawChanged
                      ? optimisticEventRaw(
                          draft,
                          provider,
                          existingJson: row.rawJson,
                          descriptionChanged: descriptionChanged,
                        )
                      : rowRaw),
                  if (projection != null) '_seriesTimingProjection': projection,
                }),
              )
            : const Value.absent(),
        updatedAtLocal: Value(now),
        syncStatus: const Value('pending'),
      );
      await (_database.update(
        _database.calendarEvents,
      )..where((table) => table.id.equals(row.id))).write(
        timingOnly
            ? CalendarEventsCompanion(
                allDay: companion.allDay,
                startDate: companion.startDate,
                startDateTime: companion.startDateTime,
                startTimeZone: companion.startTimeZone,
                endDate: companion.endDate,
                endDateTime: companion.endDateTime,
                endTimeZone: companion.endTimeZone,
                rawJson: companion.rawJson,
                updatedAtLocal: companion.updatedAtLocal,
                syncStatus: companion.syncStatus,
              )
            : companion,
      );
    }
    if (seriesTiming != null &&
        scope == RecurringEventMutationScope.entireSeries) {
      final master = await masterBaseline(existing);
      final masterStart = wall(storedEventStartDateTime(master))!;
      final masterEnd = wall(storedEventEndDateTime(master))!;
      final start = seriesTiming.masterStart;
      final end = start.add(
        masterEnd.difference(masterStart) + endDelta - startDelta,
      );
      await (_database.update(
        _database.calendarEvents,
      )..where((row) => row.id.equals(master.id))).write(
        CalendarEventsCompanion(
          allDay: Value(draft.allDay),
          startDate: Value(draft.allDay ? calendarDate(start) : null),
          startDateTime: Value(
            draft.allDay ? null : providerWallTimeIso8601String(start),
          ),
          startTimeZone: Value(draft.allDay ? null : startTimeZone),
          endDate: Value(draft.allDay ? calendarDate(end) : null),
          endDateTime: Value(
            draft.allDay ? null : providerWallTimeIso8601String(end),
          ),
          endTimeZone: Value(draft.allDay ? null : endTimeZone),
          recurrenceJson: Value(
            jsonEncode(
              seriesTiming.encode(decodeStoredJson(master.recurrenceJson)!),
            ),
          ),
          syncStatus: const Value('pending'),
          updatedAtLocal: Value(now),
        ),
      );
    }
    if (seriesTiming != null &&
        seriesTiming.rule.isSupported &&
        {
          RecurrenceFrequency.monthly,
          RecurrenceFrequency.yearly,
        }.contains(seriesTiming.rule.frequency)) {
      await complete(existing, draft, scope, seriesTiming, now, seriesRequest!);
    }
    if (provider == BusyProvider.google &&
        locationChanged &&
        scope == RecurringEventMutationScope.entireSeries) {
      await LocationResolutionRepository(_database).removeGoogleSeriesSource(
        accountId: existing.accountId,
        sourceId: existing.calendarSourceId,
        providerSeriesId: recurringEventId,
      );
    }
  }

  Future<void> complete(
    CalendarEvent existing,
    EventEditorDraft draft,
    RecurringEventMutationScope scope,
    SeriesTimingChange change,
    int now,
    Map<String, Object?> seriesRequest,
  ) async {
    final rows =
        await (_database.select(_database.calendarEvents)..where(
              (row) =>
                  row.accountId.equals(existing.accountId) &
                  row.provider.equals(existing.provider) &
                  row.providerCalendarId.equals(existing.providerCalendarId) &
                  row.providerRecurringEventId.equals(
                    existing.providerRecurringEventId!,
                  ),
            ))
            .get();
    final represented = <String>{};
    for (final row in rows) {
      if (!seriesRowInScope(row, existing, scope)) continue;
      final original = providerDateTimeAsCivilTime(
        row.providerOriginalStartKey,
        existing.startTimeZone,
      );
      if (original == null) continue;
      final projection = calendarJsonObject(
        calendarJsonMap(row.rawJson)['_seriesTimingProjection'],
      );
      final mapped = projection['signature'] == change.signature
          ? DateTime.tryParse(projection['mapped']?.toString() ?? '')
          : change.mapOccurrence(original);
      if (mapped == null) continue;
      represented.add(providerWallTimeIso8601String(mapped));
      if (!change.containsNewOccurrence(mapped) &&
          !row.isCancelled &&
          !row.isDeleted) {
        await (_database.update(
          _database.calendarEvents,
        )..where((table) => table.id.equals(row.id))).write(
          const CalendarEventsCompanion(
            isDeleted: Value(true),
            syncStatus: Value('pending'),
          ),
        );
      }
    }
    final master = await masterBaseline(existing);
    final provider = BusyProviderCodec.requireStorageValue(existing.provider);
    final template = master.copyWithCompanion(
      eventPatchProjection(
        draft: draft,
        existing: master,
        provider: provider,
        request: seriesRequest,
        startTimeZone: change.timeZone,
        endTimeZone: draft.endTimeZone ?? change.timeZone,
        conference: null,
        now: now,
      ),
    );
    final duration = providerCivilDateTime(draft.end!)
        .difference(providerCivilDateTime(draft.start!));
    final object = buildDavEventObject(
      DavEventMutationInput(
        title: draft.title,
        allDay: draft.allDay,
        start: providerCivilDateTime(change.masterStart),
        end: providerCivilDateTime(change.masterStart).add(duration),
        startTimeZone: change.timeZone,
        endTimeZone: draft.endTimeZone ?? change.timeZone,
        recurrence: {
          'rules': [change.rule.toRrule()],
        },
      ),
      idFactory: () => 'series-projection',
      nowUtc: () => _now().toUtc(),
    );
    final document = IcalSemanticDocument.parse(object.rawIcs);
    final ranges =
        await (_database.select(_database.syncCursors)..where(
              (row) =>
                  row.accountId.equals(existing.accountId) &
                  row.projectionSourceId.equals(existing.calendarSourceId) &
                  row.lastCompleteSyncAt.isNotNull() &
                  row.rangeStart.isNotNull() &
                  row.rangeEnd.isNotNull(),
            ))
            .get();
    final windows = <(DateTime, DateTime)>[
      for (final range in ranges)
        (DateTime.parse(range.rangeStart!), DateTime.parse(range.rangeEnd!)),
    ];
    if (windows.isEmpty) {
      // Without a persisted coverage claim, project only the cached months.
      final months = <DateTime>{
        DateTime.utc(draft.start!.year, draft.start!.month),
        for (final row in rows)
          if (storedEventStartDateTime(row) case final start?)
            DateTime.utc(start.year, start.month),
      };
      windows.addAll(
        months.map(
          (month) => (month, DateTime.utc(month.year, month.month + 1)),
        ),
      );
    }
    for (final window in windows) {
      for (final occurrence in IcalRecurrenceExpander().expand(
        document,
        rangeStartUtc: window.$1,
        rangeEndUtc: window.$2,
      )) {
        final start = occurrence.start.localValue;
        if (scope == RecurringEventMutationScope.thisAndFuture &&
            start.isBefore(change.desiredStart)) {
          continue;
        }
        if (!represented.add(providerWallTimeIso8601String(start))) continue;
        final end = occurrence.end!.localValue;
        final key = draft.allDay
            ? calendarDate(start)!
            : providerWallTimeToInstant(
                start,
                change.timeZone,
              ).toIso8601String();
        final providerId =
            'local:series:${existing.providerRecurringEventId}:$key';
        final raw = {
          ...calendarJsonMap(template.rawJson),
          'id': providerId,
          if (existing.provider == 'google') ...{
            'recurringEventId': existing.providerRecurringEventId,
            'originalStartTime': {draft.allDay ? 'date' : 'dateTime': key},
          } else ...{
            'seriesMasterId': existing.providerRecurringEventId,
            'originalStart': key,
            'type': 'occurrence',
          },
          'start': {
            draft.allDay ? 'date' : 'dateTime': draft.allDay
                ? calendarDate(start)
                : providerWallTimeIso8601String(start),
            if (!draft.allDay) 'timeZone': change.timeZone,
          },
          'end': {
            draft.allDay ? 'date' : 'dateTime': draft.allDay
                ? calendarDate(end)
                : providerWallTimeIso8601String(end),
            if (!draft.allDay) 'timeZone': draft.endTimeZone ?? change.timeZone,
          },
          '_seriesTimingProjection': {
            'signature': change.signature,
            'mapped': start.toIso8601String(),
          },
        }..remove('recurrence');
        await _database
            .into(_database.calendarEvents)
            .insert(
              template.copyWith(
                id: CalendarIdentity.eventId(
                  accountId: existing.accountId,
                  provider: BusyProviderCodec.requireStorageValue(
                    existing.provider,
                  ),
                  providerCalendarId: existing.providerCalendarId,
                  providerEventId: providerId,
                  providerOriginalStartKey: key,
                ),
                providerEventId: providerId,
                providerOriginalStartKey: Value(key),
                providerRecurringEventId: Value(
                  existing.providerRecurringEventId,
                ),
                isDeleted: false,
                isCancelled: false,
                allDay: draft.allDay,
                startDate: Value(draft.allDay ? calendarDate(start) : null),
                startDateTime: Value(
                  draft.allDay ? null : providerWallTimeIso8601String(start),
                ),
                startTimeZone: Value(draft.allDay ? null : change.timeZone),
                endDate: Value(draft.allDay ? calendarDate(end) : null),
                endDateTime: Value(
                  draft.allDay ? null : providerWallTimeIso8601String(end),
                ),
                endTimeZone: Value(
                  draft.allDay ? null : draft.endTimeZone ?? change.timeZone,
                ),
                recurrenceJson: const Value(null),
                etagOrChangeKey: const Value(null),
                rawJson: Value(jsonEncode(raw)),
                baselineRawJson: const Value(null),
                syncStatus: 'pending',
                updatedAtLocal: now,
              ),
            );
      }
    }
  }

  Future<void> markDeleted({
    required CalendarEvent existing,
    required RecurringEventMutationScope scope,
    required int now,
  }) async {
    final recurringEventId = existing.providerRecurringEventId;
    if (recurringEventId == null) {
      throw StateError('The recurring event identifier is unavailable.');
    }
    final rows =
        await (_database.select(_database.calendarEvents)..where(
              (row) =>
                  row.accountId.equals(existing.accountId) &
                  row.provider.equals(existing.provider) &
                  row.providerCalendarId.equals(existing.providerCalendarId) &
                  row.providerRecurringEventId.equals(recurringEventId) &
                  row.isDeleted.equals(false),
            ))
            .get();
    for (final row in rows) {
      if (!seriesRowInScope(row, existing, scope)) continue;
      await (_database.update(
        _database.calendarEvents,
      )..where((table) => table.id.equals(row.id))).write(
        CalendarEventsCompanion(
          isDeleted: const Value(true),
          syncStatus: const Value('pending'),
          updatedAtLocal: Value(now),
        ),
      );
    }
    if (existing.provider == BusyProvider.google.storageValue &&
        scope == RecurringEventMutationScope.entireSeries) {
      await LocationResolutionRepository(_database).removeGoogleSeriesSource(
        accountId: existing.accountId,
        sourceId: existing.calendarSourceId,
        providerSeriesId: recurringEventId,
      );
    }
  }

  Future<CalendarEvent> masterBaseline(CalendarEvent occurrence) async {
    final seriesId = occurrence.providerRecurringEventId;
    if (seriesId == null || seriesId.isEmpty) {
      throw StateError(
        'The recurring series master identifier is unavailable.',
      );
    }
    final master =
        await (_database.select(_database.calendarEvents)..where(
              (row) =>
                  row.accountId.equals(occurrence.accountId) &
                  row.provider.equals(occurrence.provider) &
                  row.providerCalendarId.equals(occurrence.providerCalendarId) &
                  row.providerEventId.equals(seriesId) &
                  row.providerRecurringEventId.isNull(),
            ))
            .getSingleOrNull();
    if (master == null) {
      throw StateError('The recurring series master baseline is unavailable.');
    }
    return master;
  }
}
