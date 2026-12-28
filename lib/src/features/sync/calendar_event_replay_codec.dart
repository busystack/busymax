import 'dart:convert';

import 'package:busymax/src/providers/busy_provider.dart';

import '../../calendar_providers/calendar_description.dart';
import '../../calendar_providers/calendar_mutation.dart';
import '../calendar/domain/google_status_event.dart';

/// Microsoft models the primary and structured location as a single field.
const microsoftLocationStateField = 'locationState';

/// Persisted replay state must never be included in comparisons of event data.
const googleSplitMasterRawKey = '_googleSplitMasterRaw';
const googleSplitFollowingCountKey = '_googleSplitFollowingCount';
const seriesResolvedRequestKey = '_seriesResolvedRequest';
const seriesExceptionsKey = '_seriesExceptions';
const seriesLocalOccurrencesKey = '_seriesLocalOccurrences';
const seriesAppliedMasterKey = calendarEventSeriesAppliedMasterKey;
const googleTrimmedMasterKey = '_googleTrimmedMaster';
const googleTrimRequestKey = '_googleTrimRequest';

const eventRequestMetadataFields = {
  calendarEventClearFieldsKey,
  calendarEventGuestUpdatePolicyKey,
  calendarEventRecurringScopeKey,
  calendarEventTargetProviderIdKey,
  calendarEventOriginalStartKey,
  calendarEventOriginalEndKey,
  calendarEventTimingBaselineKey,
  calendarEventSeriesTimingKey,
  calendarEventSeriesCheckedMasterKey,
  googleSplitMasterRawKey,
  googleSplitFollowingCountKey,
  seriesResolvedRequestKey,
  seriesExceptionsKey,
  seriesLocalOccurrencesKey,
  seriesAppliedMasterKey,
  googleTrimmedMasterKey,
  googleTrimRequestKey,
};

Set<String> changedSemanticFields(
  Map<String, Object?> request,
  Map<String, Object?> baseline,
  Map<String, Object?> remote,
  BusyProvider provider,
) {
  final changed = <String>{};
  for (final key in eventMutationFields(request, provider)) {
    if (!deepEquals(baseline[key], remote[key])) {
      changed.add(key);
    }
  }
  return changed;
}

Set<String> eventMutationFields(
  Map<String, Object?> request,
  BusyProvider provider,
) {
  final clearFields = _eventClearFields(request);
  const metadataFields = {
    ...eventRequestMetadataFields,
    calendarEventDestinationCalendarIdKey,
    calendarEventDestinationSourceIdKey,
    calendarEventCopyConfirmationRequiredKey,
    calendarEventCopyConfirmedKey,
    calendarEventCopyDestinationEventIdKey,
    calendarEventGoogleStatusTypeContextKey,
  };
  final fields = {
    for (final entry in request.entries)
      if (!metadataFields.contains(entry.key) &&
          (entry.value != null || clearFields.contains(entry.key)))
        entry.key,
  };
  if (provider == BusyProvider.microsoft &&
      (fields.remove('location') | fields.remove('structuredLocation'))) {
    fields.add(microsoftLocationStateField);
  }
  if (provider == BusyProvider.google &&
      fields.contains('googleStatusProperties')) {
    fields.add('googleStatusEventType');
  }
  return fields;
}

Map<String, Object?> eventBaselineSnapshot(
  BusyProvider provider,
  String encodedBaseline,
) {
  final raw = jsonObject(encodedBaseline);
  final semantic = raw[calendarEventSemanticBaselineKey];
  if (semantic is Map) {
    return semantic.cast<String, Object?>();
  }
  return semanticSnapshot(provider, raw);
}

Map<String, Object?> semanticSnapshot(
  BusyProvider provider,
  Map<String, Object?> raw,
) {
  if (provider == BusyProvider.google) {
    final start = mapValue(raw['start']);
    final end = mapValue(raw['end']);
    return {
      'title': raw['summary'],
      'description': raw['description'],
      'location': raw['location'],
      'allDay': start['date'] != null,
      'start': start['dateTime'] ?? start['date'],
      'end': end['dateTime'] ?? end['date'],
      'startTimeZone': start['timeZone'],
      'endTimeZone': end['timeZone'],
      'recurrenceJson': raw['recurrence'],
      'remindersJson': raw['reminders'],
      'attendeesJson': raw['attendees'],
      'attachmentsJson': raw['attachments'],
      'colorId': raw['colorId'],
      'eventLabelId': raw['eventLabelId']?.toString() ?? '',
      'googleStatusEventType': raw['eventType']?.toString(),
      'googleStatusProperties': googleStatusPropertiesFromRaw(
        raw['eventType']?.toString(),
        raw,
      ),
      'visibility': raw['visibility'],
      'transparencyOrShowAs': raw['transparency'],
      'conferenceJson': raw['conferenceData'],
      'hideAttendees': raw['guestsCanSeeOtherGuests'] == false,
    };
  }

  final start = mapValue(raw['start']);
  final end = mapValue(raw['end']);
  final location = mapValue(raw['location']);
  final body = mapValue(raw['body']);
  final bodyContent = body['content']?.toString();
  final bodyContentType = body['contentType']?.toString();
  return {
    'title': raw['subject'],
    'description': calendarDescriptionDocumentFromBody(
      content: bodyContent,
      contentType: bodyContentType,
    ).text,
    'descriptionContentType': bodyContentType,
    if (isHtmlContentType(bodyContentType)) 'descriptionHtml': bodyContent,
    'location': location['displayName'],
    microsoftLocationStateField: _microsoftLocationState(raw),
    'allDay': raw['isAllDay'],
    'start': start['dateTime'],
    'end': end['dateTime'],
    'startTimeZone': start['timeZone'],
    'endTimeZone': end['timeZone'],
    'recurrenceJson': raw['recurrence'],
    'remindersJson': {
      'isReminderOn': raw['isReminderOn'],
      'reminderMinutesBeforeStart': raw['reminderMinutesBeforeStart'],
    },
    'attendeesJson': raw['attendees'],
    'categoriesJson': raw['categories'],
    'importance': raw['importance'],
    'sensitivity': raw['sensitivity'],
    'transparencyOrShowAs': raw['showAs'],
    'conferenceJson': raw['onlineMeeting'],
    'responseRequested': raw['responseRequested'],
    'hideAttendees': raw['hideAttendees'],
    'allowNewTimeProposals': raw['allowNewTimeProposals'],
  };
}

CalendarEventMutation eventMutation(
  Map<String, Object?> request, {
  String? fallbackTimeZone,
  String? providerEventId,
  String? transactionId,
  Map<String, Object?>? providerRaw,
}) {
  final clearFields = _eventClearFields(request);
  final allDay = request['allDay'] == true;
  final start = request['start']?.toString();
  final end = request['end']?.toString();
  final hasStartMutation = request.containsKey('start');
  final hasEndMutation = request.containsKey('end');
  final startTimeZone = allDay || !hasStartMutation
      ? null
      : nonBlank(request['startTimeZone']?.toString()) ??
            nonBlank(fallbackTimeZone) ??
            'UTC';
  final endTimeZone = allDay || !hasEndMutation
      ? null
      : nonBlank(request['endTimeZone']?.toString()) ??
            startTimeZone ??
            nonBlank(fallbackTimeZone) ??
            'UTC';
  return CalendarEventMutation(
    title: request['title']?.toString(),
    description: request['description']?.toString(),
    descriptionContentType: request['descriptionContentType']?.toString(),
    descriptionHtml: request['descriptionHtml']?.toString(),
    location: request['location']?.toString(),
    structuredLocation: request['structuredLocation'] is Map
        ? Map<String, Object?>.from(request['structuredLocation'] as Map)
        : null,
    allDay: request['allDay'] as bool?,
    startDate: allDay ? _dateFromIso(start) : null,
    startDateTime: allDay ? null : start,
    startTimeZone: startTimeZone,
    endDate: allDay ? _dateFromIso(end) : null,
    endDateTime: allDay ? null : end,
    endTimeZone: endTimeZone,
    recurrence: request['recurrenceJson'],
    clearRecurrence: clearFields.contains(calendarEventRecurrenceField),
    reminders: request['remindersJson'],
    attendees: request['attendeesJson'],
    clearAttendees: clearFields.contains(calendarEventAttendeesField),
    colorId: request['colorId']?.toString(),
    eventLabelId: request['eventLabelId']?.toString(),
    eventType: request['eventType']?.toString(),
    googleStatusEventTypeContext:
        request[calendarEventGoogleStatusTypeContextKey]?.toString(),
    googleStatusProperties: request['googleStatusProperties'] is Map
        ? Map<String, Object?>.from(request['googleStatusProperties'] as Map)
        : null,
    visibility:
        request['visibility']?.toString() ?? request['sensitivity']?.toString(),
    transparencyOrShowAs: request['transparencyOrShowAs']?.toString(),
    conference: request['conferenceJson'],
    categories: _stringList(request['categoriesJson']),
    importance: request['importance']?.toString(),
    sensitivity: request['sensitivity']?.toString(),
    responseRequested: request['responseRequested'] as bool?,
    hideAttendees: request['hideAttendees'] as bool?,
    allowNewTimeProposals: request['allowNewTimeProposals'] as bool?,
    providerEventId: providerEventId,
    transactionId: transactionId,
    providerRaw: providerRaw,
  );
}

Set<String> _eventClearFields(Map<String, Object?> request) {
  final value = request[calendarEventClearFieldsKey];
  if (value is! List) {
    return const {};
  }
  return {for (final field in value) field.toString()};
}

CalendarGuestUpdatePolicy guestUpdatePolicy(Map<String, Object?> request) {
  return switch (request[calendarEventGuestUpdatePolicyKey]?.toString()) {
    'doNotSend' => CalendarGuestUpdatePolicy.doNotSend,
    _ => CalendarGuestUpdatePolicy.send,
  };
}

CalendarInvitationResponse invitationResponse(Object? value) {
  return switch (value?.toString()) {
    'accept' => CalendarInvitationResponse.accept,
    'tentative' => CalendarInvitationResponse.tentative,
    'decline' => CalendarInvitationResponse.decline,
    _ => throw StateError('Invalid pending invitation response.'),
  };
}

Map<String, Object?> jsonObject(String rawJson) {
  return (jsonDecode(rawJson) as Map).cast<String, Object?>();
}

Map<String, Object?> mapValue(Object? value) {
  if (value is Map<String, Object?>) {
    return value;
  }
  if (value is Map) {
    return value.cast<String, Object?>();
  }
  return const {};
}

String? _dateFromIso(String? value) {
  if (value == null || value.length < 10) {
    return null;
  }
  return value.substring(0, 10);
}

String? nonBlank(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

List<String>? _stringList(Object? value) {
  if (value is! List) {
    return null;
  }
  return [for (final item in value) item.toString()];
}

/// A semantic snapshot of all Graph location data that updating the singular
/// `location` property can replace. The provider-computed `locationType` is
/// deliberately excluded because Graph documents it as read-only.
Map<String, Object?> _microsoftLocationState(Map<String, Object?> raw) {
  final collection =
      <Map<String, Object?>>[
        for (final value in raw['locations'] as List? ?? const [])
          if (value is Map) _microsoftLocation(value),
      ]..sort(
        (first, second) =>
            jsonEncode(_normalize(first))
                .compareTo(jsonEncode(_normalize(second))),
      );
  return {
    'location': raw['location'] is Map
        ? _microsoftLocation(raw['location'] as Map)
        : null,
    'locations': collection,
  };
}

Map<String, Object?> _microsoftLocation(Map value) => {
  for (final entry in value.entries)
    if (entry.key.toString() != 'locationType')
      entry.key.toString(): _locationSemanticValue(entry.value),
};

Object? _locationSemanticValue(Object? value) {
  if (value is Map) {
    return {
      for (final entry in value.entries)
        entry.key.toString(): _locationSemanticValue(entry.value),
    };
  }
  if (value is List) {
    return [for (final item in value) _locationSemanticValue(item)];
  }
  return value;
}

bool deepEquals(Object? first, Object? second) {
  return jsonEncode(_normalize(first)) == jsonEncode(_normalize(second));
}

Object? _normalize(Object? value) {
  if (value is Map) {
    final entries = value.entries.toList()
      ..sort((a, b) => a.key.toString().compareTo(b.key.toString()));
    return {
      for (final entry in entries)
        entry.key.toString(): _normalize(entry.value),
    };
  }
  if (value is List) {
    return [for (final item in value) _normalize(item)];
  }
  return value;
}
