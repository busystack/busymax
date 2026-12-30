import 'dart:convert';

import 'package:collection/collection.dart';

import '../dav/ical/ical_people.dart';
import '../dav/mutation/dav_mutation_patch.dart';
import '../features/calendar/data/calendar_source.dart';
import '../features/calendar/domain/dav_event_reminders.dart';
import '../features/calendar/domain/event_editor_draft.dart';
import '../features/recurrence/domain/recurrence_editing.dart';
import '../features/recurrence/domain/recurrence_rule.dart';
import '../providers/busy_provider.dart';
import 'android_creation_recovery.dart';
import 'android_event_form.dart';

sealed class AndroidEventRecovery {
  const AndroidEventRecovery();
}

final class RetainedEventDraft extends AndroidEventRecovery {
  const RetainedEventDraft(this.values);
  final Map<String, Object?> values;
}

final class RestorableEventDraft extends AndroidEventRecovery {
  const RestorableEventDraft(this.form, {this.deviceSubmission});
  final Map<String, Object?>? deviceSubmission;
  final AndroidEventForm form;
}

/// Null identifies an expired, unrelated or already committed entry. Decode
/// the entire form before exposing it so malformed fields cannot partially
/// replace an editor's state.
Future<AndroidEventRecovery?> readAndroidEventRecovery({
  required String raw,
  required String key,
  required EventEditorDraft original,
  required AndroidEventForm initial,
  required List<CalendarSourceEntity> sources,
  required Future<bool> Function(String creationId) hasCommitted,
  required DateTime now,
}) async {
  final map = jsonDecode(raw);
  if (map is! Map<String, Object?>) {
    throw const FormatException('Invalid event draft');
  }
  final version = map['v'];
  final editingExistingEvent = original.eventId != null;
  final storedEventId = map['eventId']?.toString();
  final identityMatches = editingExistingEvent
      ? version == 2 || storedEventId == original.eventId
      : storedEventId == null;
  final submitted = map['deviceSubmission'] as Map<String, Object?>?;
  if ((submitted == null && androidDraftExpired(map, now)) ||
      (version != 2 && version != 3) ||
      !identityMatches) {
    return null;
  }
  final creationId = editingExistingEvent
      ? null
      : recoverAndroidCreationId(map['creationId'], key, raw);
  if (creationId != null && await hasCommitted(creationId)) {
    return submitted == null || matchesDeviceSubmission(submitted, map)
        ? null
        : RetainedEventDraft(map);
  }
  if (submitted != null &&
      submitted['legacy'] != true &&
      [
        'creationId',
        'sourceId',
        'accountId',
        'providerCalendarId',
      ].any((key) => submitted[key] != map[key])) {
    return RetainedEventDraft(map);
  }
  final start = DateTime.tryParse(map['start']?.toString() ?? '');
  final end = DateTime.tryParse(map['end']?.toString() ?? '');
  if (start == null || end == null) {
    return null;
  }
  final recoveredSource = sources
      .where(
        (source) =>
            source.id == map['sourceId'] &&
            source.accountId == map['accountId'] &&
            source.providerCalendarId == map['providerCalendarId'] &&
            (original.eventId == null
                ? source.capabilities.canCreateEvents
                : source.capabilities.canEditEvents),
      )
      .firstOrNull;
  final baselineChanged =
      editingExistingEvent &&
      (map['baseTitle'] != original.title ||
          map['baseStart'] != original.start?.toIso8601String());
  if (recoveredSource == null ||
      baselineChanged ||
      (submitted != null &&
          recoveredSource.provider != BusyProvider.deviceCalendars)) {
    // The record is valid, but applying it now could overwrite another
    // edit or put the event in a different calendar.
    return RetainedEventDraft(map);
  }
  return RestorableEventDraft(
    _decodeForm(
      map,
      initial,
      original,
      recoveredSource,
      creationId,
      start,
      end,
    ),
    deviceSubmission: submitted,
  );
}

/// A fresh editor can open on a different day. Its initial values are not
/// user edits to the recovered entry.
bool matchesDeviceSubmission(
  Map<String, Object?> submitted,
  Map<String, Object?> current,
) {
  Map<String, Object?> fields(Map<String, Object?> values) => Map.of(values)
    ..remove('baseTitle')
    ..remove('baseStart')
    ..remove('savedAt')
    ..remove('deviceSubmission');
  return const DeepCollectionEquality().equals(
    fields(submitted),
    fields(current),
  );
}

Map<String, T> _guestFields<T>(Object? values) => {
  if (values is Map)
    for (final entry in values.entries)
      if (entry.key is String && entry.value is T)
        entry.key as String: entry.value as T,
};

AndroidEventForm _decodeForm(
  Map<String, Object?> map,
  AndroidEventForm initial,
  EventEditorDraft original,
  CalendarSourceEntity recoveredSource,
  String? creationId,
  DateTime start,
  DateTime end,
) {
  final frequency = RecurrenceFrequency.values
      .where((value) => value.name == map['frequency'])
      .firstOrNull;
  final recoveredRule = map['recurrenceRule'] is String
      ? RecurrenceRule.fromJson(
          map['recurrenceRule'] as String,
          baseDate: start,
        )
      : null;
  final recurringScope = RecurringEventMutationScope.values
      .where((value) => value.name == map['recurringMutationScope'])
      .firstOrNull;
  final recoveredCategories = map['categories'];
  final values = recoveredCategories is List
      ? recoveredCategories.whereType<String>().toList()
      : recoveredCategories is String
      ? recoveredCategories
            .split(',')
            .map((v) => v.trim())
            .where((v) => v.isNotEmpty)
            .toList()
      : initial.draft.categories;
  final draft = initial.draft;
  final labelChanged =
      map['eventLabelChanged'] == true &&
      recoveredSource.provider == BusyProvider.google &&
      map['eventLabelSourceId'] == recoveredSource.id;
  final primaryGoogle =
      recoveredSource.provider == BusyProvider.google &&
      recoveredSource.primaryCalendar;
  // Supplying an unchanged field to copyWith can flag it as an explicit
  // edit. Preserve the original when recovery only changed the title.
  const equality = DeepCollectionEquality();
  final description = map['description']?.toString();
  final type = map['eventType']?.toString();
  final restored = draft.copyWith(
    categories: equality.equals(values, draft.categories) ? null : values,
    reminders: map['convertedReminders'] as Map<String, Object?>?,
    accountId: recoveredSource.accountId,
    sourceId: recoveredSource.id,
    providerCalendarId: recoveredSource.providerCalendarId,
    title: map['title']?.toString() ?? draft.title,
    location: map['location']?.toString() ?? draft.location ?? '',
    url: map['url']?.toString() ?? draft.url,
    urlBaseline: map['urlBaseline'] as String?,
    attachments: DavRawPropertyValue.listFromJson(map['icalAttachments']),
    attachmentsBaseline: map['attachmentsBaseline'] as String?,
    participants: DavParticipantsDraft.fromJson(map['participants']),
    description: description == (draft.editableDescription ?? '')
        ? null
        : description,
    descriptionContentType: map['descriptionContentType']?.toString(),
    descriptionHtml: map['descriptionHtml']?.toString(),
    startTimeZone: map['startTimeZone']?.toString(),
    endTimeZone: map['endTimeZone']?.toString(),
    importance: map['importance']?.toString(),
    responseRequested: map['responseRequested'] as bool?,
    hideAttendees: map['hideAttendees'] as bool?,
    allowNewTimeProposals: map['allowNewTimeProposals'] as bool?,
    allDay: map['allDay'] as bool? ?? draft.allDay,
    start: start,
    end: end,
    recurringMutationScope: recurringScope,
    clearRecurringMutationScope:
        recurringScope == null ||
        (draft.originalDetail?.davCollectionId != null &&
            recurringScope == RecurringEventMutationScope.entireSeries &&
            map['urlBaseline'] == null),
    showAs: map['showAs']?.toString(),
    clearShowAs: map['showAs'] == null,
    visibilityOrSensitivity: map['visibility']?.toString(),
    clearVisibilityOrSensitivity: map['visibility'] == null,
    createConference:
        map['createConference'] == true &&
        (recoveredSource.provider == BusyProvider.google
            ? recoveredSource.allowedConferenceSolutions.contains(
                'hangoutsMeet',
              )
            : recoveredSource.provider == BusyProvider.microsoft &&
                  recoveredSource.allowedConferenceSolutions.contains(
                    'teamsForBusiness',
                  )),
    eventLabelId: labelChanged ? map['eventLabelId']?.toString() : null,
    clearEventLabelId: labelChanged && map['eventLabelId'] == null,
    eventLabelChanged: labelChanged,
    eventType:
        primaryGoogle &&
            type != draft.eventType &&
            (original.eventId == null || type == original.eventType)
        ? type
        : null,
    googleStatusProperties:
        primaryGoogle &&
            map['googleStatusProperties'] is Map &&
            !equality.equals(
              map['googleStatusProperties'],
              draft.googleStatusProperties,
            )
        ? Map<String, Object?>.from(map['googleStatusProperties'] as Map)
        : null,
  );
  final recurrence =
      recoveredRule ??
      (frequency != null && frequency != initial.recurrence.frequency
          ? const RecurrenceRule.none().withFrequency(frequency, start)
          : initial.recurrence);
  final pending = map['pendingAttachmentLink'];
  final pendingLink = switch (pending) {
    null => null,
    {'text': final String text, 'index': final int? index} => (
      index: index,
      text: text,
    ),
    {'text': final String text} when !pending.containsKey('index') => (
      index: null,
      text: text,
    ),
    _ => throw const FormatException('Invalid pending attachment link'),
  };
  return AndroidEventForm(
    draft: restored,
    creationId: creationId,
    guests: map['guests']?.toString() ?? initial.guests,
    guestOptionalOverrides: _guestFields<bool>(map['guestOptionalOverrides']),
    guestDisplayNames: _guestFields<String>(map['guestDisplayNames']),
    pendingLink: pendingLink,
    reminderMinutes: map['reminderMinutes'] as int?,
    googleReminders: map['googleReminders'] is Map
        ? (map['googleReminders'] as Map).cast<String, Object?>()
        : null,
    davReminders: map['nextcloudReminders'] is List
        ? [
            for (final value in map['nextcloudReminders'] as List)
              DavEventReminderRow.fromJson(value),
          ]
        : null,
    recurrence: recurrence,
    recurrenceChanged: recurrence != initial.recurrence,
  );
}

Map<String, Object?> androidEventDraftValues(
  AndroidEventForm form,
  EventEditorDraft original,
) => {
  'v': 3,
  'eventId': original.eventId,
  if (form.creationId != null) 'creationId': form.creationId,
  'baseTitle': original.title,
  'baseStart': original.start?.toIso8601String(),
  'accountId': form.draft.accountId,
  'sourceId': form.draft.sourceId,
  'providerCalendarId': form.draft.providerCalendarId,
  'recurringMutationScope': form.draft.recurringMutationScope?.name,
  'showAs': form.draft.showAs,
  'visibility': form.draft.visibilityOrSensitivity,
  'title': form.draft.title,
  'location': form.draft.location ?? '',
  'url': form.draft.url,
  if (form.draft.urlBaseline case final urlBaseline?)
    'urlBaseline': urlBaseline,
  if (form.draft.attachments case final attachments?)
    'icalAttachments': [for (final item in attachments) item.toJson()],
  if (form.draft.participants case final participants?)
    'participants': participants.toJson(),
  if (form.draft.attachmentsBaseline case final baseline?)
    'attachmentsBaseline': baseline,
  if (form.pendingLink case final pending?)
    'pendingAttachmentLink': {'index': pending.index, 'text': pending.text},
  'description': form.draft.editableDescription ?? '',
  'descriptionContentType': form.draft.descriptionContentType,
  'descriptionHtml': form.draft.editableDescriptionHtml,
  'startTimeZone': form.draft.startTimeZone,
  'endTimeZone': form.draft.endTimeZone,
  'importance': form.draft.importance,
  'responseRequested': form.draft.responseRequested,
  'hideAttendees': form.draft.hideAttendees,
  'allowNewTimeProposals': form.draft.allowNewTimeProposals,
  'guests': form.guests,
  'guestOptionalOverrides': form.guestOptionalOverrides,
  'guestDisplayNames': form.guestDisplayNames,
  'categories': form.draft.categories,
  'allDay': form.draft.allDay,
  'start': form.draft.start?.toIso8601String(),
  'end': form.draft.end?.toIso8601String(),
  // Provider changes translate offsets into the destination's payload and
  // reset the per-control overrides. Retain that translation on reopen.
  if (form.draft.remindersChanged && form.draft.reminders is Map)
    'convertedReminders': form.draft.reminders,
  'reminderMinutes': form.reminderMinutes,
  'googleReminders': form.googleReminders,
  'nextcloudReminders': form.davReminders == null
      ? null
      : [for (final row in form.davReminders!) row.toJson()],
  'createConference': form.draft.createConference,
  'eventLabelId': form.draft.eventLabelId,
  'eventLabelChanged': form.draft.eventLabelChanged,
  'eventLabelSourceId': form.draft.sourceId,
  'eventType': form.draft.eventType,
  'googleStatusProperties': form.draft.googleStatusProperties,
  'frequency': form.recurrence.frequency.name,
  if (form.recurrenceChanged && form.recurrence.isSupported)
    'recurrenceRule': form.recurrence.toJsonString(),
};
