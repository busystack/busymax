import 'dart:convert';

import 'package:busymax/src/providers/busy_provider.dart';

import '../../../core/time/provider_date_time.dart';
import '../../../dav/ical/ical_document.dart';
import '../../../dav/ical/ical_recurrence.dart';
import '../../../dav/ical/ical_semantics.dart';
import '../../../dav/ical/ical_timezone.dart';
import '../../../dav/mutation/dav_projection_mutations.dart';
import '../../../dav/nextcloud/nextcloud_scheduling_policy.dart';
import '../../../db/app_database.dart';
import '../../recurrence/domain/series_timing_change.dart';
import '../domain/event_editor_draft.dart';
import 'calendar_event_projection.dart';
import 'calendar_json.dart';

void requireDavSchedulingUnchanged(
  EventEditorDraft draft, {
  required bool creating,
  NextcloudSchedulingPolicy? scheduling,
}) {
  final changesAttendees = creating
      ? draft.attendees.isNotEmpty
      : draft.attendeesChanged;
  if ((changesAttendees &&
          (scheduling?.canInvite != true ||
              scheduling?.organizerAddress == null ||
              draft.isOrganizer == false)) ||
      draft.createConference ||
      (creating && draft.conference != null)) {
    throw UnsupportedError(
      'This DAV calendar does not authorize the requested attendee changes '
      'or support creating conferencing data.',
    );
  }
}

DavEventMutationInput davEventInput(
  EventEditorDraft draft, {
  required DateTime start,
  required DateTime end,
  required String? startTimeZone,
  required String? endTimeZone,
  NextcloudSchedulingPolicy? scheduling,
  DateTime? nowUtc,
}) {
  return DavEventMutationInput(
    attendees: draft.attendees,
    attendeesChanged: draft.attendeesChanged,
    organizerAddress: scheduling?.organizerAddress,
    schedulingOrganizer:
        scheduling?.canInvite == true && draft.isOrganizer != false,
    mutationAtUtc: nowUtc,
    title: draft.title,
    allDay: draft.allDay,
    start: start,
    end: end,
    startTimeZone: startTimeZone,
    endTimeZone: endTimeZone,
    description: draft.description,
    url: draft.url,
    urlChanged: draft.urlChanged,
    observedUrl: draft.originalDetail == null ? null : draft.observedUrl,
    attachments: draft.attachments,
    attachmentsBaseline: draft.attachmentsBaseline,
    participants: draft.participants,
    location: draft.location,
    locationPoint: draft.effectiveLocationPoint,
    locationChanged: draft.locationChange.changed,
    recurrence: draft.recurrence,
    recurrenceChanged: draft.recurrenceChanged,
    reminders: draft.reminders,
    remindersChanged: draft.remindersChanged,
    categories: draft.categories,
    categoriesChanged: draft.categoriesChanged,
    classification: draft.visibilityOrSensitivity,
    transparency: draft.showAs,
  );
}

DateTime? rawSeriesWall(
  Map<String, Object?> raw,
  String field,
  String? seriesZone,
) {
  final temporal = calendarJsonObject(raw[field]);
  final date = temporal['date']?.toString();
  if (date != null) return providerCivilDateTime(DateTime.parse(date));
  final instant = providerDateTimeAsUtcInstant(
    temporal['dateTime']?.toString(),
    temporal['timeZone']?.toString() ?? seriesZone,
  );
  return instant == null
      ? null
      : providerCivilDateTime(providerInstantInTimeZone(instant, seriesZone));
}

SeriesTimingChange? cloudSeriesTimingChange(
  CalendarEvent existing,
  CalendarEvent master,
  EventEditorDraft draft, {
  bool shiftExceptions = false,
}) {
  final before = storedEventStartDateTime(existing);
  final after = draft.start;
  if (before == null ||
      after == null ||
      (providerCivilDateTime(before) == providerCivilDateTime(after) &&
          draft.allDay == existing.allDay &&
          draft.startTimeZone == existing.startTimeZone &&
          draft.end != null &&
          storedEventEndDateTime(existing) != null &&
          providerCivilDateTime(draft.end!) ==
              providerCivilDateTime(storedEventEndDateTime(existing)!))) {
    return null;
  }
  final recurrence = decodeStoredJson(master.recurrenceJson);
  final masterStart = storedEventStartDateTime(master);
  if (recurrence == null || masterStart == null) {
    throw StateError('The recurrence master is incomplete.');
  }
  return SeriesTimingChange.plan(
    provider: BusyProviderCodec.requireStorageValue(existing.provider),
    original: recurrence,
    masterStart: masterStart,
    occurrenceStart: before,
    desiredStart: after,
    allDay: draft.allDay,
    originalTimeZone: master.startTimeZone,
    timeZone: draft.startTimeZone ?? master.startTimeZone,
    shiftExceptions: shiftExceptions,
  );
}

SeriesTimingChange? davSeriesTimingChange(
  String raw,
  CalendarEvent existing,
  DateTime desiredStart,
  DateTime desiredEnd,
  bool allDay,
  String? timeZone,
) {
  final before = storedEventStartDateTime(existing);
  if (before == null ||
      (providerCivilDateTime(before) == providerCivilDateTime(desiredStart) &&
          allDay == existing.allDay &&
          timeZone == existing.startTimeZone &&
          storedEventEndDateTime(existing) != null &&
          providerCivilDateTime(desiredEnd) ==
              providerCivilDateTime(storedEventEndDateTime(existing)!))) {
    return null;
  }
  final document = IcalSemanticDocument.parse(raw);
  final master = document.components.singleWhere(
    (component) =>
        component.componentType == 'VEVENT' &&
        component.uid == existing.icalUid &&
        component.recurrenceId == null,
  );
  final resolver = IcalTimeZoneResolver.fromDocument(document);
  final masterZone = _icalTimeZone(master.start!);
  final destinationZone = timeZone ?? masterZone;
  return SeriesTimingChange.plan(
    provider: BusyProviderCodec.requireStorageValue(existing.provider),
    original: {
      'rules': master.recurrenceRules,
      'dates': master.recurrenceDates,
      'excludedDates': master.exceptionDates,
    },
    masterStart: master.start!.localValue,
    occurrenceStart: before,
    desiredStart: desiredStart,
    allDay: allDay,
    originalTimeZone: masterZone,
    timeZone: destinationZone,
    civilToUtc: (wall) => resolver.toUtc(
      IcalTemporalValue(
        rawValue: '',
        kind: destinationZone != null
            ? IcalTemporalKind.tzidDateTime
            : master.start!.kind,
        localValue: wall,
        timeZoneId: destinationZone,
      ),
    ),
    originalCivilToUtc: (wall) => resolver.toUtc(
      IcalTemporalValue(
        rawValue: '',
        kind: master.start!.kind,
        localValue: wall,
        timeZoneId: masterZone,
      ),
    ),
    utcToCivil: (instant) =>
        masterZone == null ? instant : resolver.fromUtc(instant, masterZone),
  );
}

void requireSeriesTimingApproval(
  EventEditorDraft draft,
  SeriesTimingChange? change,
) {
  if (change != null &&
      change.requiresConfirmation &&
      draft.seriesTimingApproval != change.signature) {
    throw SeriesTimingConfirmationRequired(change);
  }
}

DavEventMutationInput seriesDavEventInput({
  required String baselineRawIcs,
  required String uid,
  required CalendarEvent existing,
  required DavEventMutationInput desired,
  SeriesTimingChange? seriesTiming,
}) {
  final semantic = IcalSemanticDocument.parse(baselineRawIcs);
  final masters = semantic.components.where(
    (component) =>
        component.componentType == 'VEVENT' &&
        component.uid == uid &&
        component.recurrenceIdKey == null,
  );
  if (masters.length != 1 || masters.single.start == null) {
    throw StateError('The DAV recurrence master is unavailable.');
  }
  final master = masters.single;
  final resolver = IcalTimeZoneResolver.fromDocument(semantic);
  final masterStart = _editableIcalTemporal(master.start!);
  final masterEnd = master.end == null
      ? seriesTiming != null && master.duration != null
            ? _editableIcalTemporal(
                addIcalDuration(
                  master.start!,
                  master.duration!,
                  resolver: resolver,
                ),
              )
            : masterStart.add(
                master.duration?.duration ?? const Duration(hours: 1),
              )
      : _editableIcalTemporal(master.end!);
  // DAV projections without an inline offset already contain civil fields.
  // In particular, embedded custom TZIDs cannot be resolved through the host's
  // timezone database. Only convert an explicitly stored instant here.
  DateTime? projectedWall(String? value, String? zone) {
    if (value == null) return null;
    if (!existing.allDay &&
        zone != null &&
        RegExp(r'(?:[zZ]|[+-]\d{2}:?\d{2})$').hasMatch(value)) {
      final instant = DateTime.tryParse(value)?.toUtc();
      return instant == null ? null : resolver.fromUtc(instant, zone);
    }
    return providerDateTimeAsCivilTime(value, zone);
  }

  final projectedStart = projectedWall(
    existing.allDay ? existing.startDate ?? '' : existing.startDateTime ?? '',
    existing.startTimeZone,
  );
  final projectedEnd = projectedWall(
    existing.allDay ? existing.endDate ?? '' : existing.endDateTime ?? '',
    existing.endTimeZone,
  );
  if (projectedStart == null || projectedEnd == null) {
    throw StateError('The DAV occurrence projection is incomplete.');
  }
  final startDelta = providerCivilDateTime(desired.start)
      .difference(providerCivilDateTime(projectedStart));
  final endDelta = providerCivilDateTime(desired.end)
      .difference(providerCivilDateTime(projectedEnd));
  final startChanged = startDelta != Duration.zero;
  final endChanged = endDelta != Duration.zero;
  final allDayChanged = desired.allDay != existing.allDay;
  final seriesStart = seriesTiming != null
      ? providerCivilDateTime(seriesTiming.masterStart)
      : startChanged
      ? providerCivilDateTime(masterStart).add(startDelta)
      : masterStart;
  final seriesEnd = seriesTiming != null
      ? seriesStart.add(
          providerCivilDateTime(masterEnd)
                  .difference(providerCivilDateTime(masterStart)) +
              endDelta -
              startDelta,
        )
      : endChanged
      ? providerCivilDateTime(masterEnd).add(endDelta)
      : masterEnd;
  final masterTimeZone = _icalTimeZone(master.start!);
  final masterEndTimeZone = master.end == null
      ? masterTimeZone
      : _icalTimeZone(master.end!);
  return DavEventMutationInput(
    title: desired.title != existing.title
        ? desired.title
        : master.summary ?? '',
    allDay: allDayChanged ? desired.allDay : master.start!.isDate,
    start: seriesStart,
    end: seriesEnd,
    startTimeZone: seriesTiming != null
        ? seriesTiming.timeZone
        : startChanged || allDayChanged
        ? desired.startTimeZone
        : masterTimeZone,
    endTimeZone: seriesTiming != null && masterEndTimeZone == masterTimeZone
        ? seriesTiming.timeZone
        : endChanged || allDayChanged
        ? desired.endTimeZone
        : masterEndTimeZone,
    description: (desired.description ?? '') != (existing.description ?? '')
        ? desired.description
        : master.description,
    location: (desired.location ?? '') != (existing.location ?? '')
        ? desired.location
        : master.location,
    url: desired.url,
    urlChanged: desired.urlChanged,
    observedUrl: desired.observedUrl,
    attachments: desired.attachments,
    attachmentsBaseline: desired.attachmentsBaseline,
    participants: desired.participants,
    locationPoint: desired.locationChanged
        ? desired.locationPoint
        : master.locationPoint,
    locationChanged: desired.locationChanged,
    recurrence: seriesTiming == null
        ? desired.recurrence
        : seriesTiming.encode({
            'rules': master.recurrenceRules,
            'dates': master.recurrenceDates,
            'excludedDates': master.exceptionDates,
          }),
    recurrenceChanged: seriesTiming != null || desired.recurrenceChanged,
    attendees: desired.attendees,
    attendeesChanged: desired.attendeesChanged,
    organizerAddress: desired.organizerAddress,
    schedulingOrganizer: desired.schedulingOrganizer,
    mutationAtUtc: desired.mutationAtUtc,
    reminders: desired.reminders,
    categories: desired.categories,
    categoriesChanged: desired.categoriesChanged,
    classification:
        (desired.classification ?? '') != (existing.visibility ?? '')
        ? desired.classification
        : master.classification,
    transparency:
        (desired.transparency ?? '') != (existing.transparencyOrShowAs ?? '')
        ? desired.transparency
        : master.transparency,
  );
}

DateTime _editableIcalTemporal(IcalTemporalValue value) {
  final wall = value.localValue;
  if (value.kind == IcalTemporalKind.utcDateTime) return wall.toUtc();
  return DateTime(
    wall.year,
    wall.month,
    wall.day,
    wall.hour,
    wall.minute,
    wall.second,
  );
}

String? _icalTimeZone(IcalTemporalValue value) => switch (value.kind) {
  IcalTemporalKind.utcDateTime => 'UTC',
  IcalTemporalKind.tzidDateTime => value.timeZoneId,
  IcalTemporalKind.date || IcalTemporalKind.floatingDateTime => null,
};

String icalComponentIdentity(IcalComponentKey key) =>
    '${key.componentType.toUpperCase()}\u0000${key.uid}\u0000'
    '${key.recurrenceIdKey ?? ''}';

bool hasDavRecurrence(Object? recurrence) {
  if (recurrence is List) return recurrence.isNotEmpty;
  if (recurrence is Map && recurrence['rules'] is List) {
    return (recurrence['rules']! as List).isNotEmpty;
  }
  return false;
}

String pendingCreateRawIcs(PendingOp operation) {
  try {
    final decoded = jsonDecode(operation.requestJson);
    if (decoded is Map && decoded['rawIcs'] is String) {
      return decoded['rawIcs']! as String;
    }
  } on FormatException {
    // Invalid pending payloads use the same local-state error.
  }
  throw StateError('The pending DAV event body is invalid.');
}
