import 'dart:convert';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:drift/drift.dart';
import 'package:timezone/timezone.dart' as time_zone;
import 'package:uuid/uuid.dart';

import '../../../calendar_providers/calendar_description.dart';
import '../../../calendar_providers/calendar_mutation.dart';
import '../../../core/time/provider_date_time.dart';
import '../../../db/app_database.dart';
import '../../../microsoft_calendar/microsoft_calendar_mapper.dart';
import '../domain/event_editor_draft.dart';
import '../domain/event_timing_policy.dart';
import '../domain/google_status_event.dart';
import 'calendar_event_detail.dart';
import 'calendar_json.dart';

String? encodeCalendarField(Object? value) =>
    value == null ? null : jsonEncode(value);

CalendarEventDetail eventEditBaseline(
  EventEditorDraft draft,
  CalendarEvent existing,
) {
  final original = draft.originalDetail;
  if (original != null && original.id == existing.id) {
    return original;
  }
  return CalendarEventDetail.fromRow(existing);
}

String? eventDetailBaselineRawJson(CalendarEventDetail detail) {
  final baseline = detail.baselineRaw ?? detail.raw;
  return baseline == null ? null : jsonEncode(baseline);
}

DateTime? _eventDetailStartDateTime(CalendarEventDetail detail) {
  return providerDateTimeAsCivilTime(
    detail.allDay ? detail.startDate : detail.startDateTime,
    detail.startTimeZone,
  );
}

DateTime? _eventDetailEndDateTime(CalendarEventDetail detail) {
  return providerDateTimeAsCivilTime(
    detail.allDay ? detail.endDate : detail.endDateTime,
    detail.endTimeZone,
  );
}

CalendarEventsCompanion eventPatchProjection({
  required EventEditorDraft draft,
  required CalendarEvent existing,
  required BusyProvider provider,
  required Map<String, Object?> request,
  required String? startTimeZone,
  required String? endTimeZone,
  required Object? conference,
  required int now,
}) {
  final rangeChanged = request.containsKey('allDay');
  final rawChanged = switch (provider) {
    BusyProvider.google =>
      request.containsKey('hideAttendees') ||
          request.containsKey('eventLabelId'),
    BusyProvider.microsoft =>
      request.containsKey('importance') ||
          request.containsKey('description') ||
          request.containsKey('responseRequested') ||
          request.containsKey('hideAttendees') ||
          request.containsKey('allowNewTimeProposals') ||
          request.containsKey('structuredLocation'),
    BusyProvider.appleICloud ||
    BusyProvider.nextcloud ||
    BusyProvider.caldav ||
    BusyProvider.deviceCalendars ||
    BusyProvider.webCal => false,
  };
  return CalendarEventsCompanion(
    title: request.containsKey('title')
        ? Value(draft.title.trim())
        : const Value.absent(),
    description: request.containsKey('description')
        ? Value(draft.description)
        : const Value.absent(),
    location: request.containsKey('location')
        ? Value(draft.location)
        : const Value.absent(),
    locationLatitude: request.containsKey('structuredLocation')
        ? Value(draft.locationChange.selection?.point.latitude)
        : const Value.absent(),
    locationLongitude: request.containsKey('structuredLocation')
        ? Value(draft.locationChange.selection?.point.longitude)
        : const Value.absent(),
    allDay: rangeChanged ? Value(draft.allDay) : const Value.absent(),
    startDate: rangeChanged
        ? Value(draft.allDay ? calendarDate(draft.start) : null)
        : const Value.absent(),
    startDateTime: rangeChanged
        ? Value(
            draft.allDay
                ? null
                : eventDateTimeWireValue(draft.start, startTimeZone),
          )
        : const Value.absent(),
    startTimeZone: rangeChanged ? Value(startTimeZone) : const Value.absent(),
    endDate: rangeChanged
        ? Value(draft.allDay ? calendarDate(draft.end) : null)
        : const Value.absent(),
    endDateTime: rangeChanged
        ? Value(
            draft.allDay
                ? null
                : eventDateTimeWireValue(draft.end, endTimeZone),
          )
        : const Value.absent(),
    endTimeZone: rangeChanged ? Value(endTimeZone) : const Value.absent(),
    recurrenceJson: request.containsKey(calendarEventRecurrenceField)
        ? Value(encodeCalendarField(draft.recurrence))
        : const Value.absent(),
    remindersJson: request.containsKey('remindersJson')
        ? Value(encodeCalendarField(draft.reminders))
        : const Value.absent(),
    attendeesJson: request.containsKey(calendarEventAttendeesField)
        ? Value(encodeCalendarField(localAttendeesJson(draft, provider)))
        : const Value.absent(),
    categoriesJson: request.containsKey('categoriesJson')
        ? Value(encodeCalendarField(categoriesJson(draft, provider)))
        : const Value.absent(),
    colorId: request.containsKey('colorId')
        ? Value(draft.colorId)
        : const Value.absent(),
    visibility:
        request.containsKey('visibility') || request.containsKey('sensitivity')
        ? Value(draft.visibilityOrSensitivity)
        : const Value.absent(),
    transparencyOrShowAs: request.containsKey('transparencyOrShowAs')
        ? Value(draft.showAs)
        : const Value.absent(),
    conferenceJson: request.containsKey('conferenceJson')
        ? Value(encodeCalendarField(conference))
        : const Value.absent(),
    rawJson: rawChanged
        ? Value(
            jsonEncode(
              _optimisticEventRawForPatch(
                draft,
                provider,
                request: request,
                existingJson: existing.rawJson,
              ),
            ),
          )
        : const Value.absent(),
    updatedAtLocal: Value(now),
    syncStatus: const Value('pending'),
  );
}

Map<String, Object?> eventDeltaRequest(
  EventEditorDraft draft,
  CalendarEventDetail original,
  BusyProvider provider, {
  required String? startTimeZone,
  required String? endTimeZone,
  required Object? conference,
  required CalendarGuestUpdatePolicy guestUpdatePolicy,
}) {
  final full = eventRequest(
    draft,
    provider,
    isCreate: false,
    startTimeZone: startTimeZone,
    endTimeZone: endTimeZone,
    conference: conference,
    guestUpdatePolicy: guestUpdatePolicy,
  );
  final result = <String, Object?>{
    calendarEventGuestUpdatePolicyKey: guestUpdatePolicy.name,
  };
  void copy(String key) {
    if (full.containsKey(key)) result[key] = full[key];
  }

  if (draft.title.trim() != original.title) copy('title');
  final originalBody = provider == BusyProvider.microsoft
      ? calendarJsonObject(calendarJsonObject(original.raw)['body'])
      : const <String, Object?>{};
  final descriptionChanged =
      (draft.description ?? '') != (original.description ?? '') ||
      (provider == BusyProvider.microsoft &&
          (draft.descriptionContentType?.toLowerCase() !=
                  originalBody['contentType']?.toString().toLowerCase() ||
              (draft.descriptionHtml != null &&
                  draft.descriptionHtml != originalBody['content'])));
  if (descriptionChanged) {
    result['description'] = draft.description ?? '';
    copy('descriptionContentType');
    copy('descriptionHtml');
  }
  if ((draft.location ?? '') != (original.location ?? '')) {
    result['location'] = draft.location ?? '';
  }
  if (provider == BusyProvider.microsoft &&
      (draft.locationChange.changed || result.containsKey('location'))) {
    result['structuredLocation'] = _graphLocation(draft);
  }
  final rangeChanged =
      draft.allDay != original.allDay ||
      !_sameCivilDateTime(draft.start, _eventDetailStartDateTime(original)) ||
      !_sameCivilDateTime(draft.end, _eventDetailEndDateTime(original)) ||
      draft.startTimeZone != original.startTimeZone ||
      draft.endTimeZone != original.endTimeZone;
  if (rangeChanged) {
    copy('allDay');
    copy('start');
    copy('end');
    copy('startTimeZone');
    copy('endTimeZone');
  }
  if (draft.recurrenceChanged) copy(calendarEventRecurrenceField);
  if (!sameJsonValue(original.reminders, draft.reminders)) {
    copy('remindersJson');
  }
  if (draft.attendeesChanged) copy(calendarEventAttendeesField);
  if (draft.colorId != original.colorId) copy('colorId');
  if (provider == BusyProvider.google &&
      draft.eventLabelChanged &&
      (draft.eventLabelId ?? '') !=
          (calendarJsonObject(original.raw)['eventLabelId']?.toString() ??
              '')) {
    copy('eventLabelId');
  }
  if (provider == BusyProvider.google && draft.googleStatusChanged) {
    copy('googleStatusProperties');
    if (!googleStatusEventTypes.contains(original.eventType)) {
      throw StateError('The existing Google status event type is unavailable.');
    }
    result[calendarEventGoogleStatusTypeContextKey] = original.eventType;
  }
  if (draft.categoriesChanged) copy('categoriesJson');
  if (draft.visibilityOrSensitivity != original.visibility) {
    copy(provider == BusyProvider.google ? 'visibility' : 'sensitivity');
  }
  if (draft.showAs != original.transparencyOrShowAs) {
    copy('transparencyOrShowAs');
  }
  final raw = calendarJsonObject(original.raw);
  if (draft.importance != raw['importance']?.toString()) copy('importance');
  if (conference != null) copy('conferenceJson');
  if (draft.responseRequested != raw['responseRequested']) {
    copy('responseRequested');
  }
  final existingHidden = provider == BusyProvider.google
      ? raw['guestsCanSeeOtherGuests'] is bool
            ? !(raw['guestsCanSeeOtherGuests'] as bool)
            : null
      : raw['hideAttendees'];
  if (draft.hideAttendees != existingHidden) copy('hideAttendees');
  if (draft.allowNewTimeProposals != raw['allowNewTimeProposals']) {
    copy('allowNewTimeProposals');
  }
  final clearFields = <String>{
    for (final value in full[calendarEventClearFieldsKey] as List? ?? const [])
      value.toString(),
  }..removeWhere((field) => !result.containsKey(field));
  if (clearFields.isNotEmpty) {
    result[calendarEventClearFieldsKey] = clearFields.toList();
  }
  return result;
}

bool _sameCivilDateTime(DateTime? left, DateTime? right) {
  if (left == null || right == null) return left == right;
  return left.year == right.year &&
      left.month == right.month &&
      left.day == right.day &&
      left.hour == right.hour &&
      left.minute == right.minute &&
      left.second == right.second &&
      left.millisecond == right.millisecond &&
      left.microsecond == right.microsecond;
}

Map<String, Object?> eventRequest(
  EventEditorDraft draft,
  BusyProvider provider, {
  required bool isCreate,
  String? startTimeZone,
  String? endTimeZone,
  Object? conference,
  required CalendarGuestUpdatePolicy guestUpdatePolicy,
}) {
  final attendees = _attendeesJson(draft, provider);
  final clearFields = <String>[
    if (!isCreate && draft.recurrenceChanged && draft.recurrence == null)
      calendarEventRecurrenceField,
    if (!isCreate && draft.attendeesChanged && attendees == null)
      calendarEventAttendeesField,
  ];
  return {
    'title': draft.title.trim(),
    'description': draft.description,
    'descriptionContentType': draft.descriptionContentType,
    'descriptionHtml': draft.descriptionHtml,
    'location': draft.location,
    if (provider == BusyProvider.microsoft &&
        (isCreate || draft.locationChange.changed))
      'structuredLocation': _graphLocation(draft),
    'allDay': draft.allDay,
    'start': eventDateTimeWireValue(draft.start, startTimeZone),
    'end': eventDateTimeWireValue(draft.end, endTimeZone),
    'startTimeZone': startTimeZone,
    'endTimeZone': endTimeZone,
    if (isCreate || draft.recurrenceChanged)
      calendarEventRecurrenceField: draft.recurrence,
    'remindersJson': draft.reminders,
    if (isCreate || draft.attendeesChanged)
      calendarEventAttendeesField: attendees,
    'colorId': draft.colorId,
    if (provider == BusyProvider.google &&
        (isCreate ? draft.eventLabelId != null : draft.eventLabelChanged))
      'eventLabelId': draft.eventLabelId ?? '',
    if (provider == BusyProvider.google &&
        isCreate &&
        googleStatusEventTypes.contains(draft.eventType))
      'eventType': draft.eventType,
    if (provider == BusyProvider.google &&
        googleStatusEventTypes.contains(draft.eventType) &&
        (isCreate || draft.googleStatusChanged))
      'googleStatusProperties': draft.googleStatusProperties,
    if (isCreate || draft.categoriesChanged)
      'categoriesJson': categoriesJson(draft, provider),
    'visibility': provider == BusyProvider.google
        ? draft.visibilityOrSensitivity
        : null,
    'sensitivity': provider == BusyProvider.microsoft
        ? draft.visibilityOrSensitivity
        : null,
    'transparencyOrShowAs': draft.showAs,
    'importance': draft.importance,
    if (conference != null) 'conferenceJson': conference,
    'responseRequested': draft.responseRequested,
    'hideAttendees': draft.hideAttendees,
    'allowNewTimeProposals': draft.allowNewTimeProposals,
    calendarEventGuestUpdatePolicyKey: guestUpdatePolicy.name,
    if (clearFields.isNotEmpty) calendarEventClearFieldsKey: clearFields,
  };
}

String? eventDateTimeWireValue(DateTime? value, String? timeZone) {
  if (value == null) return null;
  if (value is time_zone.TZDateTime && value.location.name == timeZone) {
    // Calculated import endpoints can land in the second autumn hour. A
    // civil string alone would resolve to the first occurrence of that hour.
    return value.toIso8601String().replaceFirstMapped(
      RegExp(r'([+-]\d{2})(\d{2})$'),
      (match) => '${match[1]}:${match[2]}',
    );
  }
  if (isUtcTimeZone(timeZone)) {
    return DateTime.utc(
      value.year,
      value.month,
      value.day,
      value.hour,
      value.minute,
      value.second,
      value.millisecond,
      value.microsecond,
    ).toIso8601String();
  }
  if (timeZone == null || timeZone.isEmpty) return value.toIso8601String();
  return providerWallTimeIso8601String(value);
}

Map<String, Object?> _graphLocation(EventEditorDraft draft) {
  final selection = draft.locationChange.selection;
  return microsoftStructuredLocation(
    displayName: draft.location ?? '',
    details: selection,
  );
}

Object? buildConferenceRequest(EventEditorDraft draft, BusyProvider provider) {
  if (!draft.createConference) return null;
  return switch (provider) {
    BusyProvider.google => {
      'createRequest': {
        'requestId': const Uuid().v4(),
        'conferenceSolutionKey': {'type': 'hangoutsMeet'},
      },
    },
    BusyProvider.microsoft => 'teamsForBusiness',
    BusyProvider.appleICloud ||
    BusyProvider.nextcloud ||
    BusyProvider.caldav ||
    BusyProvider.deviceCalendars ||
    BusyProvider.webCal => null,
  };
}

String? effectiveStartTimeZone(
  EventEditorDraft draft,
  String? sourceTimeZone,
  String? localTimeZone,
) {
  if (draft.allDay) {
    return null;
  }
  return _effectiveTimedEventZone(
    explicitTimeZone: draft.startTimeZone,
    sourceTimeZone: sourceTimeZone,
    localTimeZone: localTimeZone,
  );
}

String? effectiveEndTimeZone(
  EventEditorDraft draft,
  String? sourceTimeZone,
  String? startTimeZone,
  String? localTimeZone,
) {
  if (draft.allDay) {
    return null;
  }
  final explicit = _nonBlank(draft.endTimeZone);
  return explicit ??
      _nonBlank(startTimeZone) ??
      _nonBlank(localTimeZone) ??
      _nonBlank(sourceTimeZone) ??
      'UTC';
}

String _effectiveTimedEventZone({
  required String? explicitTimeZone,
  required String? sourceTimeZone,
  required String? localTimeZone,
}) {
  final explicit = _nonBlank(explicitTimeZone);
  return explicit ??
      _nonBlank(localTimeZone) ??
      _nonBlank(sourceTimeZone) ??
      'UTC';
}

String? _nonBlank(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

Object? _attendeesJson(EventEditorDraft draft, BusyProvider provider) {
  if (draft.attendees.isEmpty) {
    return null;
  }
  return [
    for (final attendee in draft.attendees)
      provider == BusyProvider.microsoft
          ? attendee.toMicrosoftJson()
          : attendee.toGoogleJson(),
  ];
}

Object? localAttendeesJson(EventEditorDraft draft, BusyProvider provider) {
  if (draft.attendees.isEmpty) return null;
  return [
    for (final attendee in draft.attendees)
      if (provider == BusyProvider.microsoft)
        {
          ...attendee.rawJson,
          ...attendee.toMicrosoftJson(),
          if (attendee.responseStatus case final response?
              when response.isNotEmpty)
            'status': {'response': response},
        }
      else
        {
          ...attendee.rawJson,
          ...attendee.toGoogleJson(),
          // The provider serializer omits false, but optimistic local state
          // must override an original optional:true when changing to required.
          'optional': attendee.optional,
          if (attendee.self) 'self': true,
          if (attendee.organizer) 'organizer': true,
        },
  ];
}

Map<String, Object?>? optimisticOrganizer(
  EventEditorDraft draft,
  BusyProvider provider, {
  String? existingJson,
}) {
  final existing = calendarJsonMap(existingJson);
  if (provider != BusyProvider.google || draft.isOrganizer == null) {
    return existing.isEmpty ? null : existing;
  }
  return {...existing, 'self': draft.isOrganizer};
}

Map<String, Object?> optimisticEventRaw(
  EventEditorDraft draft,
  BusyProvider provider, {
  String? existingJson,
  bool descriptionChanged = false,
}) {
  final raw = {...calendarJsonMap(existingJson)};
  if (provider == BusyProvider.microsoft && draft.locationChange.changed) {
    raw['location'] = _graphLocation(draft);
    raw['locations'] = [_graphLocation(draft)];
  }
  switch (provider) {
    case BusyProvider.google:
      if (googleStatusEventTypes.contains(draft.eventType)) {
        raw['eventType'] = draft.eventType;
        if (googleStatusPropertiesKey(draft.eventType) case final key?) {
          raw[key] = draft.googleStatusProperties;
        }
      }
      if (draft.eventLabelId case final label?) {
        raw['eventLabelId'] = label;
      }
      if (draft.hideAttendees case final hidden?) {
        raw['guestsCanSeeOtherGuests'] = !hidden;
      }
    case BusyProvider.microsoft:
      if (descriptionChanged) {
        final html = draft.descriptionHtml;
        raw['body'] =
            html != null ||
                draft.descriptionContentType?.toLowerCase() == 'html'
            ? {
                'contentType': 'html',
                'content': html ?? escapeHtml(draft.description ?? ''),
              }
            : {'contentType': 'text', 'content': draft.description ?? ''};
      }
      if (draft.importance case final importance?) {
        raw['importance'] = importance;
      }
      if (draft.responseRequested case final requested?) {
        raw['responseRequested'] = requested;
      }
      if (draft.hideAttendees case final hidden?) {
        raw['hideAttendees'] = hidden;
      }
      if (draft.allowNewTimeProposals case final allowed?) {
        raw['allowNewTimeProposals'] = allowed;
      }
      if (draft.isOrganizer case final organizer?) {
        raw['isOrganizer'] = organizer;
      }
    case BusyProvider.appleICloud:
    case BusyProvider.nextcloud:
    case BusyProvider.caldav:
    case BusyProvider.deviceCalendars:
    case BusyProvider.webCal:
      break;
  }
  return raw;
}

Map<String, Object?> _optimisticEventRawForPatch(
  EventEditorDraft draft,
  BusyProvider provider, {
  required Map<String, Object?> request,
  String? existingJson,
}) {
  final raw = {...calendarJsonMap(existingJson)};
  if (provider == BusyProvider.microsoft &&
      request.containsKey('structuredLocation')) {
    raw['location'] = request['structuredLocation'];
    raw['locations'] = [request['structuredLocation']];
  }
  switch (provider) {
    case BusyProvider.google:
      final statusKey = googleStatusPropertiesKey(draft.eventType);
      if (request.containsKey('googleStatusProperties') && statusKey != null) {
        raw[statusKey] = draft.googleStatusProperties;
      }
      if (request.containsKey('eventLabelId')) {
        if (draft.eventLabelId case final label? when label.isNotEmpty) {
          raw['eventLabelId'] = label;
        } else {
          raw.remove('eventLabelId');
        }
      }
      if (request.containsKey('hideAttendees')) {
        final hidden = draft.hideAttendees;
        if (hidden == null) {
          raw.remove('guestsCanSeeOtherGuests');
        } else {
          raw['guestsCanSeeOtherGuests'] = !hidden;
        }
      }
    case BusyProvider.microsoft:
      if (request.containsKey('description')) {
        final html = draft.descriptionHtml;
        raw['body'] =
            html != null ||
                draft.descriptionContentType?.toLowerCase() == 'html'
            ? {
                'contentType': 'html',
                'content': html ?? escapeHtml(draft.description ?? ''),
              }
            : {'contentType': 'text', 'content': draft.description ?? ''};
      }
      _setOrRemoveRawField(
        raw,
        request: request,
        key: 'importance',
        value: draft.importance,
      );
      _setOrRemoveRawField(
        raw,
        request: request,
        key: 'responseRequested',
        value: draft.responseRequested,
      );
      _setOrRemoveRawField(
        raw,
        request: request,
        key: 'hideAttendees',
        value: draft.hideAttendees,
      );
      _setOrRemoveRawField(
        raw,
        request: request,
        key: 'allowNewTimeProposals',
        value: draft.allowNewTimeProposals,
      );
    case BusyProvider.appleICloud:
    case BusyProvider.nextcloud:
    case BusyProvider.caldav:
    case BusyProvider.deviceCalendars:
    case BusyProvider.webCal:
      break;
  }
  return raw;
}

void _setOrRemoveRawField(
  Map<String, Object?> raw, {
  required Map<String, Object?> request,
  required String key,
  required Object? value,
}) {
  if (!request.containsKey(key)) return;
  if (value == null) {
    raw.remove(key);
  } else {
    raw[key] = value;
  }
}

List<Map<String, Object?>> jsonMapList(String? value) {
  if (value == null || value.isEmpty) return const [];
  try {
    final decoded = jsonDecode(value);
    if (decoded is! List) return const [];
    return [
      for (final item in decoded)
        if (item is Map) Map<String, Object?>.from(item),
    ];
  } on FormatException {
    return const [];
  }
}

String? googleSelfAttendeeEmail(List<Map<String, Object?>> attendees) {
  for (final attendee in attendees) {
    if (attendee['self'] != true) continue;
    final email = attendee['email']?.toString().trim();
    if (email != null && email.isNotEmpty) return email;
  }
  return null;
}

List<Map<String, Object?>> withGoogleSelfResponse(
  List<Map<String, Object?>> attendees,
  CalendarInvitationResponse response,
) {
  final status = switch (response) {
    CalendarInvitationResponse.accept => 'accepted',
    CalendarInvitationResponse.tentative => 'tentative',
    CalendarInvitationResponse.decline => 'declined',
  };
  return [
    for (final attendee in attendees)
      attendee['self'] == true
          ? {...attendee, 'responseStatus': status}
          : attendee,
  ];
}

Map<String, Object?> withMicrosoftResponse(
  Map<String, Object?> raw,
  CalendarInvitationResponse response,
) {
  final current = raw['responseStatus'];
  final responseStatus = current is Map
      ? Map<String, Object?>.from(current)
      : <String, Object?>{};
  responseStatus['response'] = switch (response) {
    CalendarInvitationResponse.accept => 'accepted',
    CalendarInvitationResponse.tentative => 'tentativelyAccepted',
    CalendarInvitationResponse.decline => 'declined',
  };
  return {...raw, 'responseStatus': responseStatus};
}

Object? categoriesJson(EventEditorDraft draft, BusyProvider provider) {
  if (provider != BusyProvider.microsoft) {
    return null;
  }
  return draft.categories;
}

String? storedEventStart(CalendarEvent event) =>
    event.allDay ? event.startDate : event.startDateTime;

String? storedEventEnd(CalendarEvent event) =>
    event.allDay ? event.endDate : event.endDateTime;

bool eventRequiresRecurringScope(CalendarEvent event) =>
    CalendarEventDetail.fromRow(event).requiresRecurringMutationScope;

DateTime? storedEventStartDateTime(CalendarEvent event) =>
    providerDateTimeAsCivilTime(storedEventStart(event), event.startTimeZone);

DateTime? storedEventEndDateTime(CalendarEvent event) =>
    providerDateTimeAsCivilTime(storedEventEnd(event), event.endTimeZone);

Map<String, Object?> storedEventTimingBaseline(CalendarEvent event) => {
  'start': storedEventStart(event),
  'end': storedEventEnd(event),
  'startTimeZone': event.startTimeZone,
  'endTimeZone': event.endTimeZone,
};

bool seriesRowInScope(
  CalendarEvent row,
  CalendarEvent target,
  RecurringEventMutationScope scope,
) {
  if (scope == RecurringEventMutationScope.entireSeries) return true;
  if (scope != RecurringEventMutationScope.thisAndFuture) {
    return row.id == target.id;
  }
  final targetStart = _seriesOriginalStart(target);
  final rowStart = _seriesOriginalStart(row);
  if (targetStart == null || rowStart == null) return row.id == target.id;
  return !rowStart.isBefore(targetStart);
}

bool storedGoogleEventCanSplit(CalendarEvent event) {
  return googleEventCanSplit(
    eventType: event.eventType,
    conference: decodeStoredJson(event.conferenceJson),
  );
}

DateTime? _seriesOriginalStart(CalendarEvent event) {
  return DateTime.tryParse(event.providerOriginalStartKey ?? '') ??
      storedEventStartDateTime(event);
}

Object? decodeStoredJson(String? value) {
  if (value == null || value.isEmpty) return null;
  try {
    return jsonDecode(value);
  } on FormatException {
    return null;
  }
}

bool sameJsonValue(Object? left, Object? right) {
  return jsonEncode(_normalizedJson(left)) ==
      jsonEncode(_normalizedJson(right));
}

bool eventRequestHasMutation(Map<String, Object?> request) {
  const metadata = {
    calendarEventGuestUpdatePolicyKey,
    calendarEventRecurringScopeKey,
    calendarEventTargetProviderIdKey,
    calendarEventOriginalStartKey,
    calendarEventOriginalEndKey,
    calendarEventTimingBaselineKey,
    calendarEventDestinationCalendarIdKey,
    calendarEventDestinationSourceIdKey,
    calendarEventGoogleStatusTypeContextKey,
  };
  return request.entries.any(
    (entry) =>
        !metadata.contains(entry.key) &&
        (entry.value != null || entry.key == calendarEventClearFieldsKey),
  );
}

Object eventRemindersForProvider(Object? reminders, BusyProvider provider) {
  final minutes = <int>[];
  if (reminders is Map) {
    final map = reminders.cast<Object?, Object?>();
    final single = map['reminderMinutesBeforeStart'];
    if (single is int && single >= 0) minutes.add(single);
    final overrides = map['overrides'];
    if (overrides is List) {
      for (final override in overrides) {
        if (override is! Map) continue;
        final value = override['minutes'];
        if (value is int && value >= 0 && !minutes.contains(value)) {
          minutes.add(value);
        }
      }
    }
    final davMinutes = map['minutes'];
    if (davMinutes is List) {
      for (final value in davMinutes.whereType<int>()) {
        if (value >= 0 && !minutes.contains(value)) minutes.add(value);
      }
    }
  }
  if (provider == BusyProvider.microsoft) {
    return minutes.isEmpty
        ? const {'isReminderOn': false}
        : {'isReminderOn': true, 'reminderMinutesBeforeStart': minutes.first};
  }
  return {
    'useDefault': false,
    'overrides': [
      for (final value in minutes) {'method': 'popup', 'minutes': value},
    ],
  };
}

Object? _normalizedJson(Object? value) {
  if (value is Map) {
    final entries = value.entries.toList()
      ..sort(
        (left, right) => left.key.toString().compareTo(right.key.toString()),
      );
    return {
      for (final entry in entries)
        entry.key.toString(): _normalizedJson(entry.value),
    };
  }
  if (value is List) {
    return [for (final item in value) _normalizedJson(item)];
  }
  return value;
}

String? calendarDate(DateTime? value) {
  if (value == null) {
    return null;
  }
  return '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}
