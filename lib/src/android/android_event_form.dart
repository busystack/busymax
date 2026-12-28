import 'package:flutter/foundation.dart';

import '../features/calendar/application/event_edit_move.dart';
import '../features/calendar/data/calendar_source.dart';
import '../features/calendar/domain/dav_event_reminders.dart';
import '../features/calendar/domain/event_editor_draft.dart';
import '../features/calendar/domain/event_property_policy.dart';
import '../features/calendar/domain/event_reminders.dart';
import '../features/recurrence/domain/event_recurrence_codec.dart';
import '../features/recurrence/domain/recurrence_rule.dart';
import '../providers/busy_provider.dart';

/// The same edited values drive destination changes, recovery and submission.
/// Provider-owned fields stay in the underlying draft until explicitly edited.
final class AndroidEventForm {
  const AndroidEventForm({
    required this.draft,
    required this.recurrence,
    required this.guests,
    this.creationId,
    this.recurrenceChanged = false,
    this.guestOptionalOverrides = const {},
    this.guestDisplayNames = const {},
    this.pendingLink,
    this.reminderMinutes,
    this.googleReminders,
    this.davReminders,
  });

  final EventEditorDraft draft;
  final String? creationId;
  final RecurrenceRule recurrence;
  final bool recurrenceChanged;
  final String guests;
  final Map<String, bool> guestOptionalOverrides;
  final Map<String, String> guestDisplayNames;
  final ({int? index, String text})? pendingLink;
  final int? reminderMinutes;
  final Object? googleReminders;
  final List<DavEventReminderRow>? davReminders;

  List<EventAttendeeDraft> attendees(EventEditorDraft original) {
    final merged = mergeAndroidEventAttendees(
      original.attendees,
      guests,
    ).attendees;
    final originalEmails = {
      for (final attendee in original.attendees) attendee.email.toLowerCase(),
    };
    return merged
        .map((attendee) {
          final key = attendee.email.toLowerCase();
          final name = guestDisplayNames[key];
          return !originalEmails.contains(key) && name != null
              ? EventAttendeeDraft(email: attendee.email, displayName: name)
              : attendee;
        })
        .toList(growable: false);
  }

  Object? _editedReminders(BusyProvider provider) {
    if (provider == BusyProvider.google && googleReminders != null) {
      return googleReminders;
    }
    if (provider.isDav && davReminders != null) {
      return davEventReminderPayload(davReminders!);
    }
    return reminderMinutes == null
        ? null
        : _eventReminders(provider, reminderMinutes!);
  }

  EventEditorDraft forDestination(
    CalendarSourceEntity source, {
    required BusyProvider provider,
    required String localTimeZone,
  }) {
    final changedProvider = provider != source.provider;
    final changedCalendar = !matchesEventSource(source, draft);
    final reminders = EventReminderEditor(
      provider,
      _editedReminders(provider) ?? draft.reminders,
    ).forDestination(source.provider);
    return draft.copyWith(
      accountId: source.accountId,
      sourceId: source.id,
      providerCalendarId: source.providerCalendarId,
      startTimeZone:
          source.provider.isDav &&
              draft.eventId == null &&
              !draft.allDay &&
              draft.startTimeZone == null
          ? localTimeZone
          : draft.startTimeZone,
      endTimeZone:
          source.provider.isDav &&
              draft.eventId == null &&
              !draft.allDay &&
              draft.endTimeZone == null
          ? localTimeZone
          : draft.endTimeZone,
      clearEventLabelId: changedCalendar,
      eventLabelChanged: changedCalendar,
      reminders: reminders,
      remindersChanged: changedProvider || draft.remindersChanged,
      clearImportance: source.provider != BusyProvider.microsoft,
      clearColorId: changedProvider,
      showAs: changedProvider
          ? eventShowAsForProvider(draft.showAs, source.provider)
          : draft.showAs,
      visibilityOrSensitivity: changedProvider
          ? eventVisibilityForProvider(
              draft.visibilityOrSensitivity,
              source.provider,
            )
          : draft.visibilityOrSensitivity,
      clearRecurringMutationScope:
          draft.providerRecurringEventId != null && changedCalendar,
    );
  }

  EventEditorDraft? submission(
    EventEditorDraft original,
    BusyProvider provider,
  ) {
    final start = draft.start;
    if (start == null || draft.title.trim().isEmpty) return null;
    final current = attendees(original);
    final edit = applyAndroidEventAttendeeRoles(
      AndroidEventAttendeeEdit(
        attendees: current,
        changed: !listEquals(current, original.attendees),
      ),
      guestOptionalOverrides,
    );
    final reminders = _editedReminders(provider);
    var result = draft.copyWith(
      title: draft.title.trim(),
      location: draft.location?.trim() ?? '',
      attendees: edit.attendees,
      attendeesChanged: edit.changed,
      categoriesChanged: !listEquals(draft.categories, original.categories),
      reminders: reminders,
      remindersChanged: reminders != null || draft.remindersChanged,
    );
    if (recurrenceChanged) {
      result = result.copyWith(
        recurrence: recurrence.repeats
            ? EventRecurrenceCodec.encode(
                provider,
                recurrence,
                baseDate: start,
                allDay: draft.allDay,
                timeZone: draft.startTimeZone,
                original: original.recurrence,
              )
            : null,
        recurrenceChanged: true,
        clearRecurrence: !recurrence.repeats,
      );
    }
    return result.canSave ? result : null;
  }
}

final class AndroidEventAttendeeEdit {
  const AndroidEventAttendeeEdit({
    required this.attendees,
    required this.changed,
  });

  final List<EventAttendeeDraft> attendees;
  final bool changed;
}

AndroidEventAttendeeEdit applyAndroidEventAttendeeRoles(
  AndroidEventAttendeeEdit edit,
  Map<String, bool> optionalByEmail,
) {
  if (optionalByEmail.isEmpty) {
    return edit;
  }
  final attendees = [
    for (final attendee in edit.attendees)
      if (!attendee.self &&
          !attendee.organizer &&
          optionalByEmail.containsKey(attendee.email.toLowerCase()))
        attendee.withOptional(optionalByEmail[attendee.email.toLowerCase()]!)
      else
        attendee,
  ];
  return AndroidEventAttendeeEdit(
    attendees: attendees,
    changed: edit.changed || !listEquals(attendees, edit.attendees),
  );
}

/// Applies the Android email editor without destroying provider-owned guest
/// metadata. Existing matching guests retain names, optional/required state,
/// response status and organizer/self flags.
AndroidEventAttendeeEdit mergeAndroidEventAttendees(
  List<EventAttendeeDraft> original,
  String editedEmails,
) {
  final requested = <String, String>{};
  for (final value in editedEmails.split(RegExp(r'[,;\n]'))) {
    final email = value.trim();
    if (email.isNotEmpty) {
      requested.putIfAbsent(email.toLowerCase(), () => email);
    }
  }
  final result = <EventAttendeeDraft>[];
  final matched = <String>{};
  for (final attendee in original) {
    if (attendee.self || attendee.organizer) {
      result.add(attendee);
      continue;
    }
    final key = eventAttendeeIdentity(attendee.email);
    if (requested.containsKey(key) && matched.add(key)) {
      result.add(attendee);
    }
  }
  for (final entry in requested.entries) {
    if (matched.add(entry.key)) {
      result.add(EventAttendeeDraft(email: entry.value));
    }
  }
  return AndroidEventAttendeeEdit(
    attendees: listEquals(result, original) ? original : result,
    changed: !listEquals(result, original),
  );
}

Object? _eventReminders(BusyProvider provider, int minutes) {
  if (minutes == -1 && provider == BusyProvider.google) {
    return const {'useDefault': true};
  }
  if (minutes < 0) {
    return provider == BusyProvider.microsoft
        ? const {'isReminderOn': false}
        : const {'useDefault': false, 'overrides': <Object>[]};
  }
  return provider == BusyProvider.microsoft
      ? {'isReminderOn': true, 'reminderMinutesBeforeStart': minutes}
      : {
          'useDefault': false,
          'overrides': [
            {'method': 'popup', 'minutes': minutes},
          ],
        };
}

typedef AndroidNextcloudReminderRow = DavEventReminderRow;

List<DavEventReminderRow>? androidNextcloudEditableReminderRows(
  Object? value,
) => davEventEditableReminderRows(value);

bool androidNextcloudHasUnsupportedAlarms(Object? value) {
  if (value is! Map || value['alarms'] is! List) {
    return false;
  }
  final rows = androidNextcloudEditableReminderRows(value);
  return rows != null && rows.length < (value['alarms'] as List).length;
}

/// A negative selection is explicit default (-1) or no reminder (-2).
/// Null means a provider-specific representation that this single-choice
/// editor must preserve until the user actively replaces it.
int? androidEventReminderSelection(BusyProvider provider, Object? value) {
  if (value == null) {
    return provider == BusyProvider.google ? -1 : -2;
  }
  if (value is! Map) {
    return null;
  }
  if (provider == BusyProvider.microsoft) {
    if (value['isReminderOn'] == false) {
      return -2;
    }
    return value['reminderMinutesBeforeStart'] is int
        ? value['reminderMinutesBeforeStart'] as int
        : null;
  }
  if (value['useDefault'] == true) {
    return -1;
  }
  final overrides = value['overrides'];
  if (overrides is List) {
    if (overrides.isEmpty) {
      return -2;
    }
    if (overrides.length == 1 && overrides.single is Map) {
      final entry = overrides.single as Map;
      if (entry['method'] == 'popup' && entry['minutes'] is int) {
        return entry['minutes'] as int;
      }
    }
  }
  return null;
}

List<int>? androidEventReminderMinutes(BusyProvider provider, Object? value) {
  if (value is! Map) {
    return null;
  }
  if (provider.isDav &&
      (value.containsKey('davEditableRows') || value.containsKey('alarms'))) {
    return davEventEditableReminderRows(value)
        ?.map((row) => row.minutes)
        .toList();
  }
  if (provider == BusyProvider.microsoft) {
    if (value['isReminderOn'] == false) {
      return const [];
    }
    final minutes = value['reminderMinutesBeforeStart'];
    return minutes is int && minutes >= 0 ? [minutes] : null;
  }
  if (value['useDefault'] == true) {
    return null;
  }
  final overrides = value['overrides'];
  if (overrides is List) {
    final result = <int>[];
    for (final entry in overrides) {
      if (entry is! Map ||
          entry['method'] != 'popup' ||
          entry['minutes'] is! int ||
          (entry['minutes'] as int) < 0) {
        return null;
      }
      result.add(entry['minutes'] as int);
    }
    return result;
  }
  final minutes = value['minutes'];
  return minutes is List &&
          minutes.every((element) => element is int && element >= 0)
      ? minutes.cast<int>()
      : null;
}
