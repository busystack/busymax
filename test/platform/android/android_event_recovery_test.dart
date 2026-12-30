import 'dart:convert';

import 'package:busymax/src/android/android_event_form.dart';
import 'package:busymax/src/android/android_event_recovery.dart';
import 'package:busymax/src/features/calendar/data/calendar_source.dart';
import 'package:busymax/src/features/calendar/domain/event_editor_draft.dart';
import 'package:busymax/src/features/recurrence/domain/recurrence_rule.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const calendar = CalendarSourceEntity(
    id: 'calendar',
    accountId: 'google:work',
    provider: BusyProvider.google,
    providerCalendarId: 'work',
    summary: 'Work',
    selected: true,
    hidden: false,
    readOnly: false,
    isDeleted: false,
  );
  final start = DateTime(2026, 5, 4, 10);
  final original = EventEditorDraft.newEvent(
    accountId: calendar.accountId,
    sourceId: calendar.id,
    providerCalendarId: calendar.providerCalendarId,
    start: start,
    end: start.add(const Duration(hours: 1)),
  );
  const creationId = '90f304d7-c4f2-445a-b185-0c704a5978bc';
  final initial = AndroidEventForm(
    draft: original,
    recurrence: const RecurrenceRule.none(),
    guests: '',
  );
  final edits = AndroidEventForm(
    draft: original.copyWith(
      title: '  Planning  ',
      location: '  Room 2  ',
      categories: const ['Team, planning', 'New'],
    ),
    creationId: creationId,
    recurrence: RecurrenceRule.fromIcalendar(
      rules: const ['FREQ=WEEKLY;BYDAY=MO;INTERVAL=2'],
      baseDate: start,
    ),
    recurrenceChanged: true,
    guests: 'guest@example.com',
    guestDisplayNames: const {'guest@example.com': 'Guest'},
    guestOptionalOverrides: const {'guest@example.com': true},
    pendingLink: (index: null, text: 'https://example.org/link'),
    googleReminders: const {
      'useDefault': false,
      'overrides': [
        {'method': 'popup', 'minutes': 15},
      ],
    },
  );
  Future<AndroidEventRecovery?> restore({
    AndroidEventForm? saved,
    Map<String, Object?> overrides = const {},
    List<CalendarSourceEntity> sources = const [calendar],
    bool committed = false,
    DateTime? now,
  }) => readAndroidEventRecovery(
    raw: jsonEncode({
      ...androidEventDraftValues(saved ?? edits, original),
      'savedAt': start.toIso8601String(),
      ...overrides,
    }),
    key: 'new-work',
    original: original,
    initial: initial,
    sources: sources,
    hasCommitted: (id) async => committed && id == creationId,
    now: now ?? start,
  );

  test(
    'round trip preserves unfinished edits and prepares the same submission',
    () async {
      final result = await restore() as RestorableEventDraft;
      final form = result.form;
      expect(form.creationId, creationId);
      expect(form.draft.title, '  Planning  ');
      expect(form.draft.categories, edits.draft.categories);
      expect(form.pendingLink, edits.pendingLink);
      expect(form.recurrence.frequency, RecurrenceFrequency.weekly);
      expect(form.recurrence.interval, 2);
      expect(form.recurrence.byDay, ['MO']);
      final submitted = form.submission(original, calendar.provider)!;
      expect(submitted.title, 'Planning');
      expect(submitted.location, 'Room 2');
      expect(submitted.recurrenceChanged, isTrue);
      expect(
        submitted.recurrence,
        edits.submission(original, calendar.provider)!.recurrence,
      );
      expect(submitted.attendees.single.displayName, 'Guest');
      expect(submitted.attendees.single.optional, isTrue);
      expect(submitted.reminders, edits.googleReminders);
      expect(submitted.remindersChanged, isTrue);
      expect(initial.submission(original, calendar.provider), isNull);
    },
  );

  test('legacy categories are split and empty entries discarded', () async {
    final result = await restore(
      overrides: {
        'v': 2,
        'creationId': null,
        'categories': ' Team, ,Planning ',
      },
    ) as RestorableEventDraft;
    expect(result.form.draft.categories, ['Team', 'Planning']);
    expect(result.form.creationId, startsWith('legacy:'));
  });

  test(
    'a recovered submission retains subsequent edits after confirmation',
    () async {
      final submitted = androidEventDraftValues(edits, original);
      final result = await restore(
        overrides: {'deviceSubmission': submitted, 'title': 'Later edits'},
        committed: true,
        now: start.add(const Duration(days: 30)),
      ) as RetainedEventDraft;
      expect(result.values['title'], 'Later edits');
      expect(result.values['deviceSubmission'], submitted);
      expect(
        await restore(
          overrides: {'deviceSubmission': submitted},
          committed: true,
        ),
        isNull,
      );
    },
  );

  test('missing destination retains the original draft for preview', () async {
    final result = await restore(sources: []) as RetainedEventDraft;
    expect(result.values['title'], edits.draft.title);
    expect(result.values['creationId'], creationId);
  });

  test('committed and expired drafts cannot be submitted twice', () async {
    expect(await restore(committed: true), isNull);
    expect(await restore(now: start.add(const Duration(days: 15))), isNull);
  });

  test(
    'invalid attachment data cannot install part of the saved form',
    () async {
      await expectLater(
        restore(
          overrides: {
            'pendingAttachmentLink': {'text': 42},
          },
        ),
        throwsA(isA<FormatException>()),
      );
      expect(initial.draft, original);
      expect(initial.guests, isEmpty);
    },
  );

  test('switching providers converts the edited reminder, leaving the original intact', () async {
    final form = AndroidEventForm(
      draft: original.copyWith(importance: 'high'),
      recurrence: initial.recurrence,
      guests: '',
      reminderMinutes: 15,
    );
    final destination = form.forDestination(
      calendar,
      provider: BusyProvider.microsoft,
      localTimeZone: 'UTC',
    );
    expect(destination.reminders, edits.googleReminders);
    expect(destination.importance, isNull);
    expect(form.draft.importance, 'high');
    final result = await restore(
      saved: AndroidEventForm(
        draft: destination,
        recurrence: initial.recurrence,
        guests: '',
      ),
    ) as RestorableEventDraft;
    expect(result.form.draft.reminders, destination.reminders);
    expect(result.form.draft.remindersChanged, isTrue);
  });
}
