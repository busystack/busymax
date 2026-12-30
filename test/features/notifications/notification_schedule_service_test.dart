import 'package:busymax/src/google_calendar/google_calendar_mapper.dart';

import 'dart:async';
import 'dart:convert';

import 'package:busymax/src/calendar_providers/calendar_sync_dto.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/features/calendar/data/calendar_repository.dart';
import 'package:busymax/src/features/calendar/domain/event_editor_draft.dart';
import 'package:busymax/src/features/notifications/notification_schedule_service.dart';
import 'package:busymax/src/features/notifications/notification_scheduler.dart';
import 'package:busymax/src/features/notifications/desktop_notification_service.dart';
import 'package:busymax/src/app/app_settings.dart';

import '../../support/recording_notification_backend.dart';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;
  late NotificationScheduleService service;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    service = NotificationScheduleService(
      database: database,
      nowUtc: () => DateTime.utc(2026, 6, 8, 8),
    );
    await _insertAccount(
      database,
      id: 'google:g',
      provider: BusyProvider.google,
    );
    await _insertAccount(
      database,
      id: 'microsoft:m',
      provider: BusyProvider.microsoft,
    );
    await _insertAccount(
      database,
      id: 'nextcloud:n',
      provider: BusyProvider.nextcloud,
    );
    await _insertAccount(
      database,
      id: 'apple:a',
      provider: BusyProvider.appleICloud,
    );
  });

  tearDown(() async {
    await database.close();
  });

  test('unchanged page alarms do not wake database observers', () async {
    await _insertTaskReminder(database, status: 'needsAction');
    Future<bool> reconcile() => service.rebuildUpcomingTaskNotifications(
      'microsoft:m',
      sourceIds: {'task-1'},
    );
    expect(await reconcile(), isTrue);
    await database.customStatement(
      "CREATE TEMP TRIGGER reject_rewrite BEFORE UPDATE ON notification_schedule BEGIN SELECT RAISE(ABORT,'unchanged alarm'); END",
    );
    expect(await reconcile(), isFalse);
    expect(
      await service.rebuildUpcomingTaskNotifications(
        'microsoft:m',
        sourceIds: {},
      ),
      isFalse,
    );
    await database.customStatement('DROP TRIGGER reject_rewrite');
    await database
        .update(database.tasks)
        .write(const TasksCompanion(title: Value('Changed title')));
    expect(await reconcile(), isTrue);
    expect(
      (await database.select(database.notificationSchedule).getSingle()).title,
      'Changed title',
    );
  });

  test(
    'task page cleanup only withdraws alarms for tasks on that page',
    () async {
      await _insertTaskReminder(database, status: 'needsAction');
      final task = await database.select(database.tasks).getSingle();
      await database.into(database.tasks).insert(task.copyWith(id: 'task-2'));
      await service.rebuildUpcomingTaskNotifications('microsoft:m');
      await database
          .update(database.tasks)
          .write(const TasksCompanion(status: Value('completed')));
      await service.rebuildUpcomingTaskNotifications(
        'microsoft:m',
        sourceIds: {'task-1'},
      );
      expect(
        (await database.select(database.notificationSchedule).getSingle())
            .sourceId,
        'task-2',
      );
      await service.rebuildUpcomingTaskNotifications('microsoft:m');
      expect(
        await database.select(database.notificationSchedule).get(),
        isEmpty,
      );
    },
  );

  test('an event page does not reconcile unrelated removals', () async {
    await _upsertEvent(
      database,
      accountId: 'google:g',
      provider: BusyProvider.google,
      remindersJson: {
        'overrides': [
          {'method': 'popup', 'minutes': 10},
        ],
      },
    );
    final event = await database.select(database.calendarEvents).getSingle();
    await database
        .into(database.calendarEvents)
        .insert(event.copyWith(id: 'other', providerEventId: 'other'));
    await service.rebuildUpcomingEventNotifications('google:g');
    await database
        .update(database.calendarEvents)
        .write(const CalendarEventsCompanion(isDeleted: Value(true)));
    await service.rebuildUpcomingEventNotifications(
      'google:g',
      sourceIds: {event.id},
    );
    expect(
      (await database.select(database.notificationSchedule).getSingle())
          .sourceId,
      'other',
    );
    await service.rebuildUpcomingEventNotifications('google:g');
    expect(await database.select(database.notificationSchedule).get(), isEmpty);
  });

  for (final (zone, offset) in [
    ('America/Vancouver', -7),
    ('America/Edmonton', -6),
    ('America/Winnipeg', -5),
    ('America/Inuvik', -6),
    ('Africa/Casablanca', 0),
    ('Africa/El_Aaiun', 0),
    ('America/Havana', -4),
  ]) {
    test('$zone reminder uses the November 2026 IANA offset', () async {
      await _upsertEvent(
        database,
        accountId: 'nextcloud:n',
        provider: BusyProvider.nextcloud,
        startDateTime: '2026-11-02T09:00:00',
        endDateTime: '2026-11-02T10:00:00',
        startTimeZone: zone,
        remindersJson: {
          'alarms': [_displayAlarm('-PT15M')],
        },
      );
      await NotificationScheduleService(
        database: database,
        nowUtc: () => DateTime.utc(2026, 11, 2),
      ).rebuildUpcomingEventNotifications('nextcloud:n');
      final row = await database
          .select(database.notificationSchedule)
          .getSingle();
      expect(
        row.scheduledAtUtc,
        DateTime.utc(
          2026,
          11,
          2,
          9 - offset,
        ).subtract(const Duration(minutes: 15)).millisecondsSinceEpoch,
      );
    });
  }

  test('Google HTML descriptions become plain notification previews', () async {
    final repository = CalendarRepository(database: database);
    await repository.upsertSource(
      accountId: 'google:g',
      source: const CalendarSourceDto(
        provider: BusyProvider.google,
        providerCalendarId: 'cal-1',
        summary: 'Calendar',
      ),
    );
    await repository.upsertEvent(
      accountId: 'google:g',
      event: googleCalendarEventFromJson('cal-1', {
        'id': 'html-event',
        'summary': 'Planning',
        'description':
            '<p>First &amp; second</p><p>Next &lt; step</p>'
            '<ul><li>One</li><li><a href="https://example.com">Read more</a></li></ul>'
            '<p>2 < 3 & 5 > 4</p>',
        'start': {'dateTime': '2026-06-08T09:00:00Z'},
        'end': {'dateTime': '2026-06-08T10:00:00Z'},
        'reminders': {
          'overrides': [
            {'method': 'popup', 'minutes': 10},
          ],
        },
      }),
    );
    await service.rebuildUpcomingEventNotifications('google:g');
    final schedule = await database
        .select(database.notificationSchedule)
        .getSingle();
    expect(
      schedule.body,
      'First & second\n\nNext < step\n\n• One\n\n• Read more\n\n2 < 3 & 5 > 4',
    );
  });

  test(
    'malformed numeric entities do not block unrelated alarm reconciliation',
    () async {
      await _upsertEvent(
        database,
        accountId: 'google:g',
        provider: BusyProvider.google,
        remindersJson: {
          'overrides': [
            {'method': 'popup', 'minutes': 10},
          ],
        },
      );
      await service.rebuildUpcomingEventNotifications('google:g');
      final before = await database
          .select(database.notificationSchedule)
          .getSingle();
      await database
          .update(database.calendarEvents)
          .write(
            const CalendarEventsCompanion(
              startDateTime: Value('2026-06-08T10:00:00Z'),
            ),
          );
      await CalendarRepository(database: database).upsertEvent(
        accountId: 'google:g',
        event: googleCalendarEventFromJson('cal-1', {
          'id': 'malformed',
          'summary': 'Notes',
          'description': '<p>Notes &#x110000; &#1114112; &#xD800; &#99999999999999999999999999;</p>',
          'start': {'dateTime': '2026-06-08T09:00:00Z'},
          'end': {'dateTime': '2026-06-08T10:00:00Z'},
          'reminders': {
            'overrides': [
              {'method': 'popup', 'minutes': 10},
            ],
          },
        }),
      );
      await service.rebuildUpcomingEventNotifications('google:g');
      final schedules = await database
          .select(database.notificationSchedule)
          .get();
      expect(schedules, hasLength(2));
      final changed = schedules.singleWhere((row) => row.id == before.id);
      expect(
        changed.scheduledAtUtc,
        DateTime.utc(2026, 6, 8, 9, 50).millisecondsSinceEpoch,
      );
      expect(changed.generation, isNot(before.generation));
      expect(
        schedules.singleWhere((row) => row.id != before.id).body,
        'Notes \uFFFD \uFFFD \uFFFD \uFFFD',
      );
    },
  );

  for (final source in ['event', 'task']) {
    test(
      'sync retains delivered $source actions after the relevance cutoff',
      () async {
        if (source == 'event') {
          await _upsertEvent(
            database,
            accountId: 'microsoft:m',
            provider: BusyProvider.microsoft,
            remindersJson: {
              'isReminderOn': true,
              'reminderMinutesBeforeStart': 10,
            },
          );
        } else {
          await _insertTaskReminder(database, status: 'needsAction');
        }
        await service.rebuildUpcomingNotifications('microsoft:m');
        var now = DateTime.utc(2026, 6, 8, 9, 15);
        final backend = RecordingNotificationBackend();
        NotificationScheduleData? opened;
        final scheduler = NotificationScheduler(
          database: database,
          notifications: DesktopNotificationService(
            backend: backend,
            settings: AppSettings.defaults(),
          ),
          nowUtc: () => now,
          onNotificationActivated: (row) async => opened = row,
        );
        addTearDown(scheduler.stop);
        await scheduler.checkNow();
        final delivered = await database
            .select(database.notificationSchedule)
            .getSingle();
        expect(delivered.sentAtUtc, isNotNull);
        now = DateTime.utc(2026, 6, 8, 10);
        service = NotificationScheduleService(
          database: database,
          nowUtc: () => now,
        );
        await service.rebuildUpcomingNotifications('microsoft:m');
        final retained = await database
            .select(database.notificationSchedule)
            .getSingle();
        expect(retained.generation, delivered.generation);
        expect(retained.sentAtUtc, delivered.sentAtUtc);
        expect(retained.scheduledAtUtc, delivered.scheduledAtUtc);
        await scheduler.handleActivation(
          notificationScheduleId: delivered.id,
          notificationGeneration: delivered.generation,
          action: 'open',
        );
        expect(opened?.sourceId, delivered.sourceId);
        await backend.invoke(0, 'snooze');
        final snoozed = await database
            .select(database.notificationSchedule)
            .getSingle();
        expect(snoozed.sentAtUtc, null);
        expect(
          snoozed.snoozedUntilUtc,
          now.add(const Duration(minutes: 10)).millisecondsSinceEpoch,
        );
      },
    );
  }

  test(
    'event rescheduling during delivery keeps the replacement unsent',
    () async {
      await _upsertEvent(
        database,
        accountId: 'microsoft:m',
        provider: BusyProvider.microsoft,
        remindersJson: {'isReminderOn': true, 'reminderMinutesBeforeStart': 10},
      );
      await service.rebuildUpcomingEventNotifications('microsoft:m');
      final backend = RecordingNotificationBackend()
        ..barrier = Completer<void>();
      final scheduler = NotificationScheduler(
        database: database,
        notifications: DesktopNotificationService(
          backend: backend,
          settings: AppSettings.defaults(),
        ),
        nowUtc: () => DateTime.utc(2026, 6, 8, 8, 50),
      );
      addTearDown(scheduler.stop);
      final delivery = scheduler.checkNow();
      while (backend.requests.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      await database
          .update(database.calendarEvents)
          .write(
            const CalendarEventsCompanion(
              startDateTime: Value('2026-06-09T09:00:00.000Z'),
            ),
          );
      await service.rebuildUpcomingEventNotifications('microsoft:m');
      final replacement = await database
          .select(database.notificationSchedule)
          .getSingle();
      backend.barrier!.complete();
      await delivery;
      expect(
        await database.select(database.notificationSchedule).getSingle(),
        replacement,
      );
      expect(replacement.sentAtUtc, null);
      expect(
        replacement.generation,
        isNot(backend.requests.single.payload!['notificationGeneration']),
      );
      expect(backend.cancelledIds, contains(backend.requests.single.stableId));
      await backend.invoke(0, 'dismiss');
      expect(
        (await database.select(database.notificationSchedule).getSingle())
            .dismissedAtUtc,
        null,
      );
    },
  );

  test(
    'completing a task cancels the displayed reminder after reconciliation',
    () async {
      await _insertTaskReminder(database, status: 'needsAction');
      await service.rebuildUpcomingTaskNotifications('microsoft:m');
      final backend = RecordingNotificationBackend();
      final scheduler = NotificationScheduler(
        database: database,
        notifications: DesktopNotificationService(
          backend: backend,
          settings: AppSettings.defaults(),
        ),
        nowUtc: () => DateTime.utc(2026, 6, 8, 9, 15),
      );
      addTearDown(scheduler.stop);
      await scheduler.checkNow();
      await database
          .update(database.tasks)
          .write(const TasksCompanion(status: Value('completed')));
      await service.rebuildUpcomingTaskNotifications('microsoft:m');
      await scheduler.checkNow();
      final consumed = await database
          .select(database.notificationSchedule)
          .getSingle();
      expect(consumed.sentAtUtc, isNotNull);
      expect(consumed.title, isEmpty);
      expect(consumed.body, isNull);
      expect(backend.cancelledIds, contains(backend.requests.single.stableId));
    },
  );

  test('Google event popup reminder schedules notification', () async {
    await _upsertEvent(
      database,
      accountId: 'google:g',
      provider: BusyProvider.google,
      remindersJson: {
        'useDefault': false,
        'overrides': [
          {'method': 'popup', 'minutes': 10},
        ],
      },
    );

    await service.rebuildUpcomingEventNotifications('google:g');

    final rows = await database.select(database.notificationSchedule).get();
    expect(rows.single.sourceType, 'event');
    expect(
      rows.single.scheduledAtUtc,
      DateTime.utc(2026, 6, 8, 8, 50).millisecondsSinceEpoch,
    );
  });

  test(
    'Google event default reminder schedules from calendar source',
    () async {
      await _upsertEvent(
        database,
        accountId: 'google:g',
        provider: BusyProvider.google,
        remindersJson: {'useDefault': true},
        sourceRawJson: {
          'id': 'cal-1',
          'defaultReminders': [
            {'method': 'popup', 'minutes': 15},
          ],
        },
      );

      await service.rebuildUpcomingEventNotifications('google:g');

      final rows = await database.select(database.notificationSchedule).get();
      expect(rows.single.sourceType, 'event');
      expect(
        rows.single.scheduledAtUtc,
        DateTime.utc(2026, 6, 8, 8, 45).millisecondsSinceEpoch,
      );
    },
  );

  test(
    'Google event explicit empty reminder ignores calendar defaults',
    () async {
      await _upsertEvent(
        database,
        accountId: 'google:g',
        provider: BusyProvider.google,
        remindersJson: {'useDefault': false, 'overrides': const []},
        sourceRawJson: {
          'id': 'cal-1',
          'defaultReminders': [
            {'method': 'popup', 'minutes': 15},
          ],
        },
      );

      await service.rebuildUpcomingEventNotifications('google:g');

      expect(
        await database.select(database.notificationSchedule).get(),
        isEmpty,
      );
    },
  );

  test('Microsoft event reminder schedules notification', () async {
    await _upsertEvent(
      database,
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      remindersJson: {'isReminderOn': true, 'reminderMinutesBeforeStart': 30},
    );

    await service.rebuildUpcomingEventNotifications('microsoft:m');

    final rows = await database.select(database.notificationSchedule).get();
    expect(
      rows.single.scheduledAtUtc,
      DateTime.utc(2026, 6, 8, 8, 30).millisecondsSinceEpoch,
    );
  });

  test('Nextcloud DISPLAY alarm schedules a desktop notification', () async {
    await _upsertEvent(
      database,
      accountId: 'nextcloud:n',
      provider: BusyProvider.nextcloud,
      startDateTime: '2026-06-08T09:00:00',
      startTimeZone: 'America/Vancouver',
      remindersJson: {
        'alarms': [_displayAlarm('-PT15M')],
      },
    );

    await service.rebuildUpcomingEventNotifications('nextcloud:n');

    final row = await database
        .select(database.notificationSchedule)
        .getSingle();
    expect(row.id, endsWith('|dav-0'));
    expect(
      row.scheduledAtUtc,
      DateTime.utc(2026, 6, 8, 15, 45).millisecondsSinceEpoch,
    );
  });

  test(
    'pending Nextcloud reminder rows reconcile notifications before sync',
    () async {
      await _upsertEvent(
        database,
        accountId: 'nextcloud:n',
        provider: BusyProvider.nextcloud,
        remindersJson: const {
          'davEditableRows': [
            {'originalIndex': 0, 'minutes': 0},
            {'minutes': 30},
          ],
        },
      );
      await service.rebuildUpcomingEventNotifications('nextcloud:n');
      final rows = await database.select(database.notificationSchedule).get();
      expect(rows, hasLength(2));
      expect(rows.map((row) => row.scheduledAtUtc).toSet(), {
        DateTime.utc(2026, 6, 8, 9).millisecondsSinceEpoch,
        DateTime.utc(2026, 6, 8, 8, 30).millisecondsSinceEpoch,
      });
    },
  );

  test('Apple absolute DISPLAY alarm schedules a notification', () async {
    await _upsertEvent(
      database,
      accountId: 'apple:a',
      provider: BusyProvider.appleICloud,
      startDateTime: '2026-06-08T17:00:00.000Z',
      remindersJson: {
        'alarms': [
          _displayAlarm(
            '20260608T163000Z',
            action: 'AUDIO',
            triggerParameters: [
              {
                'name': 'VALUE',
                'values': ['DATE-TIME'],
              },
            ],
          ),
        ],
      },
    );

    await service.rebuildUpcomingEventNotifications('apple:a');

    final row = await database
        .select(database.notificationSchedule)
        .getSingle();
    expect(
      row.scheduledAtUtc,
      DateTime.utc(2026, 6, 8, 16, 30).millisecondsSinceEpoch,
    );
  });

  test('DAV alarm related to event end uses the end instant', () async {
    await _upsertEvent(
      database,
      accountId: 'nextcloud:n',
      provider: BusyProvider.nextcloud,
      remindersJson: {
        'alarms': [
          _displayAlarm(
            '-PT5M',
            triggerParameters: [
              {
                'name': 'RELATED',
                'values': ['END'],
              },
            ],
          ),
        ],
      },
    );

    await service.rebuildUpcomingEventNotifications('nextcloud:n');

    final row = await database
        .select(database.notificationSchedule)
        .getSingle();
    expect(
      row.scheduledAtUtc,
      DateTime.utc(2026, 6, 8, 9, 55).millisecondsSinceEpoch,
    );
  });

  test('G start and zero-minute end DAV alarms project separately', () async {
    await _upsertEvent(
      database,
      accountId: 'nextcloud:n',
      provider: BusyProvider.nextcloud,
      remindersJson: {
        'alarms': [
          _displayAlarm('-PT15M'),
          _displayAlarm(
            '-PT0M',
            triggerParameters: [
              {
                'name': 'RELATED',
                'values': ['END'],
              },
            ],
          ),
        ],
      },
    );
    await service.rebuildUpcomingEventNotifications('nextcloud:n');
    final rows = await database.select(database.notificationSchedule).get();
    expect(rows.map((row) => row.scheduledAtUtc).toSet(), {
      DateTime.utc(2026, 6, 8, 8, 45).millisecondsSinceEpoch,
      DateTime.utc(2026, 6, 8, 10).millisecondsSinceEpoch,
    });
  });

  test('DAV repeating alarm schedules every RFC repetition', () async {
    await _upsertEvent(
      database,
      accountId: 'nextcloud:n',
      provider: BusyProvider.nextcloud,
      remindersJson: {
        'alarms': [_displayAlarm('-PT15M', repeat: 2, repeatInterval: 'PT5M')],
      },
    );

    await service.rebuildUpcomingEventNotifications('nextcloud:n');

    final rows = await database.select(database.notificationSchedule).get();
    expect(rows, hasLength(3));
    expect(rows.map((row) => row.scheduledAtUtc).toSet(), {
      DateTime.utc(2026, 6, 8, 8, 45).millisecondsSinceEpoch,
      DateTime.utc(2026, 6, 8, 8, 50).millisecondsSinceEpoch,
      DateTime.utc(2026, 6, 8, 8, 55).millisecondsSinceEpoch,
    });
  });

  test('Microsoft UTC event reminder uses event timezone', () async {
    await _upsertEvent(
      database,
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      startDateTime: '2026-06-08T09:00:00',
      startTimeZone: 'UTC',
      remindersJson: {'isReminderOn': true, 'reminderMinutesBeforeStart': 30},
    );

    await service.rebuildUpcomingEventNotifications('microsoft:m');

    final rows = await database.select(database.notificationSchedule).get();
    expect(
      rows.single.scheduledAtUtc,
      DateTime.utc(2026, 6, 8, 8, 30).millisecondsSinceEpoch,
    );
  });

  test('Microsoft IANA event reminder resolves the event instant', () async {
    await _upsertEvent(
      database,
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      startDateTime: '2026-06-08T09:00:00',
      startTimeZone: 'America/Vancouver',
      remindersJson: {'isReminderOn': true, 'reminderMinutesBeforeStart': 30},
    );

    await service.rebuildUpcomingEventNotifications('microsoft:m');

    final rows = await database.select(database.notificationSchedule).get();
    expect(
      rows.single.scheduledAtUtc,
      DateTime.utc(2026, 6, 8, 15, 30).millisecondsSinceEpoch,
    );
  });

  test('missed event reminder before event start fires immediately', () async {
    service = NotificationScheduleService(
      database: database,
      nowUtc: () => DateTime.utc(2026, 6, 8, 4, 21, 30),
    );
    await _upsertEvent(
      database,
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      startDateTime: '2026-06-08T04:26:00.000Z',
      remindersJson: {'isReminderOn': true, 'reminderMinutesBeforeStart': 5},
    );

    await service.rebuildUpcomingEventNotifications('microsoft:m');

    final rows = await database.select(database.notificationSchedule).get();
    expect(
      rows.single.scheduledAtUtc,
      DateTime.utc(2026, 6, 8, 4, 21).millisecondsSinceEpoch,
    );
  });

  test('rebuild preserves sent event reminder history', () async {
    await _upsertEvent(
      database,
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      remindersJson: {'isReminderOn': true, 'reminderMinutesBeforeStart': 10},
    );
    await service.rebuildUpcomingEventNotifications('microsoft:m');
    final sentAt = DateTime.utc(2026, 6, 8, 8, 50).millisecondsSinceEpoch;
    await database
        .update(database.notificationSchedule)
        .write(NotificationScheduleCompanion(sentAtUtc: Value(sentAt)));
    service = NotificationScheduleService(
      database: database,
      nowUtc: () => DateTime.utc(2026, 6, 8, 8, 55),
    );

    await service.rebuildUpcomingEventNotifications('microsoft:m');

    final rows = await database.select(database.notificationSchedule).get();
    expect(rows, hasLength(1));
    expect(rows.single.sourceType, 'event');
    expect(rows.single.sentAtUtc, sentAt);
  });

  test('rebuild preserves dismissed and snoozed event state', () async {
    await _upsertEvent(
      database,
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      remindersJson: {'isReminderOn': true, 'reminderMinutesBeforeStart': 10},
    );
    await service.rebuildUpcomingEventNotifications('microsoft:m');
    final dismissedAt = DateTime.utc(2026, 6, 8, 8, 10).millisecondsSinceEpoch;
    final snoozedUntil = DateTime.utc(2026, 6, 8, 8, 40).millisecondsSinceEpoch;
    await database
        .update(database.notificationSchedule)
        .write(
          NotificationScheduleCompanion(
            dismissedAtUtc: Value(dismissedAt),
            snoozedUntilUtc: Value(snoozedUntil),
          ),
        );

    await service.rebuildUpcomingEventNotifications('microsoft:m');

    final row = await database
        .select(database.notificationSchedule)
        .getSingle();
    expect(row.dismissedAtUtc, dismissedAt);
    expect(row.snoozedUntilUtc, snoozedUntil);
  });

  test('rebuild keeps a snoozed reminder after the event starts', () async {
    await _upsertEvent(
      database,
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      remindersJson: {'isReminderOn': true, 'reminderMinutesBeforeStart': 10},
    );
    await service.rebuildUpcomingEventNotifications('microsoft:m');
    final snoozedUntil = DateTime.utc(2026, 6, 8, 9, 10).millisecondsSinceEpoch;
    await database
        .update(database.notificationSchedule)
        .write(
          NotificationScheduleCompanion(snoozedUntilUtc: Value(snoozedUntil)),
        );
    service = NotificationScheduleService(
      database: database,
      nowUtc: () => DateTime.utc(2026, 6, 8, 9, 5),
    );

    await service.rebuildUpcomingEventNotifications('microsoft:m');

    final row = await database
        .select(database.notificationSchedule)
        .getSingle();
    expect(row.snoozedUntilUtc, snoozedUntil);
    expect(row.sentAtUtc, null);
  });

  test('moving an event resets delivery state for the new reminder', () async {
    await _upsertEvent(
      database,
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      remindersJson: {'isReminderOn': true, 'reminderMinutesBeforeStart': 10},
    );
    await service.rebuildUpcomingEventNotifications('microsoft:m');
    await database
        .update(database.notificationSchedule)
        .write(
          NotificationScheduleCompanion(
            sentAtUtc: Value(
              DateTime.utc(2026, 6, 8, 8, 50).millisecondsSinceEpoch,
            ),
          ),
        );
    await _upsertEvent(
      database,
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      startDateTime: '2026-06-08T09:45:00.000Z',
      remindersJson: {'isReminderOn': true, 'reminderMinutesBeforeStart': 10},
    );

    await service.rebuildUpcomingEventNotifications('microsoft:m');

    final row = await database
        .select(database.notificationSchedule)
        .getSingle();
    expect(row.sentAtUtc, null);
    expect(
      row.scheduledAtUtc,
      DateTime.utc(2026, 6, 8, 9, 35).millisecondsSinceEpoch,
    );
  });

  test('rebuild cannot recreate reminders for a signed-out account', () async {
    await _upsertEvent(
      database,
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      remindersJson: {'isReminderOn': true, 'reminderMinutesBeforeStart': 10},
    );
    await service.rebuildUpcomingEventNotifications('microsoft:m');
    await (database.update(database.accounts)
          ..where((row) => row.id.equals('microsoft:m')))
        .write(const AccountsCompanion(authState: Value('signed_out')));

    await service.rebuildUpcomingEventNotifications('microsoft:m');

    final retained = await database
        .select(database.notificationSchedule)
        .getSingle();
    expect(retained.title, isEmpty);
    expect(await service.validateAndReconcileReminder(retained), isFalse);
  });

  test(
    'temporary unavailability preserves reminder delivery lifecycle',
    () async {
      await _upsertEvent(
        database,
        accountId: 'microsoft:m',
        provider: BusyProvider.microsoft,
        remindersJson: {'isReminderOn': true, 'reminderMinutesBeforeStart': 10},
      );
      await service.rebuildUpcomingEventNotifications('microsoft:m');
      await (database.update(
        database.accounts,
      )..where((row) => row.id.equals('microsoft:m'))).write(
        const AccountsCompanion(authState: Value('temporarily_unavailable')),
      );

      for (final lifecycle in const [
        (sent: 101, dismissed: null, snoozed: null),
        (sent: null, dismissed: 202, snoozed: null),
        (sent: null, dismissed: null, snoozed: 303),
      ]) {
        await database
            .update(database.notificationSchedule)
            .write(
              NotificationScheduleCompanion(
                sentAtUtc: Value(lifecycle.sent),
                dismissedAtUtc: Value(lifecycle.dismissed),
                snoozedUntilUtc: Value(lifecycle.snoozed),
              ),
            );

        await service.rebuildUpcomingEventNotifications('microsoft:m');

        final row = await database
            .select(database.notificationSchedule)
            .getSingle();
        expect(row.sentAtUtc, lifecycle.sent);
        expect(row.dismissedAtUtc, lifecycle.dismissed);
        expect(row.snoozedUntilUtc, lifecycle.snoozed);
      }
    },
  );

  test('a start reminder remains useful during its occurrence', () async {
    service = NotificationScheduleService(
      database: database,
      nowUtc: () => DateTime.utc(2026, 6, 8, 4, 26, 30),
    );
    await _upsertEvent(
      database,
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      startDateTime: '2026-06-08T04:26:00.000Z',
      remindersJson: {'isReminderOn': true, 'reminderMinutesBeforeStart': 5},
    );

    await service.rebuildUpcomingEventNotifications('microsoft:m');

    expect(
      await database.select(database.notificationSchedule).get(),
      hasLength(1),
    );
  });

  test('local Microsoft event reminder wakes notification scheduler', () async {
    var schedulerCalls = 0;
    final repository = CalendarRepository(
      database: database,
      now: () => DateTime.utc(2026, 6, 8, 8),
      onNotificationScheduleChanged: () async => schedulerCalls += 1,
    );
    await repository.upsertSource(
      accountId: 'microsoft:m',
      source: const CalendarSourceDto(
        provider: BusyProvider.microsoft,
        providerCalendarId: 'cal-1',
        summary: 'Calendar',
      ),
    );

    await repository.createLocalEvent(
      EventEditorDraft.newEvent(
        accountId: 'microsoft:m',
        sourceId: 'microsoft:m|microsoft|cal-1',
        providerCalendarId: 'cal-1',
        start: DateTime.utc(2026, 6, 8, 9),
        end: DateTime.utc(2026, 6, 8, 10),
      ).copyWith(
        title: 'Standup',
        reminders: const {
          'isReminderOn': true,
          'reminderMinutesBeforeStart': 15,
        },
      ),
    );

    final rows = await database.select(database.notificationSchedule).get();
    expect(schedulerCalls, 1);
    expect(rows.single.sourceType, 'event');
    expect(
      rows.single.scheduledAtUtc,
      DateTime.utc(2026, 6, 8, 8, 45).millisecondsSinceEpoch,
    );
  });

  test('deleted event removes scheduled notification', () async {
    await _upsertEvent(
      database,
      accountId: 'google:g',
      provider: BusyProvider.google,
      remindersJson: {
        'overrides': [
          {'method': 'popup', 'minutes': 10},
        ],
      },
    );
    await service.rebuildUpcomingEventNotifications('google:g');
    await (database.update(database.calendarEvents)
          ..where((row) => row.accountId.equals('google:g')))
        .write(const CalendarEventsCompanion(isDeleted: Value(true)));

    await service.rebuildUpcomingEventNotifications('google:g');

    expect(await database.select(database.notificationSchedule).get(), isEmpty);
  });

  test('deselected calendar keeps its scheduled event reminder', () async {
    await _expectSourceVisibilityUpdateKeepsEventReminder(
      database: database,
      service: service,
      update: const CalendarSourcesCompanion(selected: Value(false)),
    );
  });

  test('hidden calendar keeps its scheduled event reminder', () async {
    await _expectSourceVisibilityUpdateKeepsEventReminder(
      database: database,
      service: service,
      update: const CalendarSourcesCompanion(hidden: Value(true)),
    );
  });

  test('calendar reminder policy retains inactive delivery identity', () async {
    await _expectSourceUpdateRemovesEventReminder(
      database: database,
      service: service,
      update: const CalendarSourcesCompanion(remindersEnabled: Value(false)),
      retained: true,
    );
  });

  test('deleted calendar removes scheduled event reminder', () async {
    await _expectSourceUpdateRemovesEventReminder(
      database: database,
      service: service,
      update: const CalendarSourcesCompanion(isDeleted: Value(true)),
    );
  });

  test('completed task removes scheduled task reminder', () async {
    await _insertTaskReminder(database, status: 'needsAction');
    await service.rebuildUpcomingTaskNotifications('microsoft:m');
    expect(
      await database.select(database.notificationSchedule).get(),
      hasLength(1),
    );

    await (database.update(database.tasks)
          ..where((row) => row.accountId.equals('microsoft:m')))
        .write(const TasksCompanion(status: Value('completed')));
    await service.rebuildUpcomingTaskNotifications('microsoft:m');

    expect(await database.select(database.notificationSchedule).get(), isEmpty);
  });

  test('task-list reminder policy controls scheduled task reminders', () async {
    await _insertTaskReminder(database, status: 'needsAction');
    await service.rebuildUpcomingTaskNotifications('microsoft:m');
    expect(
      await database.select(database.notificationSchedule).get(),
      hasLength(1),
    );

    await database
        .update(database.taskLists)
        .write(const TaskListsCompanion(remindersEnabled: Value(false)));
    await service.rebuildUpcomingTaskNotifications('microsoft:m');
    final inactive = await database
        .select(database.notificationSchedule)
        .getSingle();
    expect(await service.validateAndReconcileReminder(inactive), isFalse);

    await database
        .update(database.taskLists)
        .write(const TaskListsCompanion(remindersEnabled: Value(true)));
    await service.rebuildUpcomingTaskNotifications('microsoft:m');
    expect(
      await database.select(database.notificationSchedule).get(),
      hasLength(1),
    );
  });

  test('server-missing task removes scheduled task reminder', () async {
    await _insertTaskReminder(database, status: 'needsAction');
    await service.rebuildUpcomingTaskNotifications('microsoft:m');
    expect(
      await database.select(database.notificationSchedule).get(),
      hasLength(1),
    );

    await (database.update(database.tasks)
          ..where((row) => row.accountId.equals('microsoft:m')))
        .write(const TasksCompanion(serverMissing: Value(true)));
    await service.rebuildUpcomingTaskNotifications('microsoft:m');

    expect(await database.select(database.notificationSchedule).get(), isEmpty);
  });

  test(
    'Microsoft UTC task reminder schedules from provider timezone',
    () async {
      await _insertTaskReminder(
        database,
        status: 'needsAction',
        reminderDateTime: '2026-06-08T13:15:00',
        reminderTimeZone: 'UTC',
      );

      await service.rebuildUpcomingTaskNotifications('microsoft:m');

      final rows = await database.select(database.notificationSchedule).get();
      expect(rows.single.sourceType, 'task');
      expect(
        rows.single.scheduledAtUtc,
        DateTime.utc(2026, 6, 8, 13, 15).millisecondsSinceEpoch,
      );
    },
  );
}

Future<void> _insertAccount(
  AppDatabase database, {
  required String id,
  required BusyProvider provider,
}) {
  return database
      .into(database.accounts)
      .insert(
        AccountsCompanion.insert(
          id: id,
          provider: provider.storageValue,
          authority: switch (provider) {
            BusyProvider.microsoft =>
              'https://login.microsoftonline.com/common',
            BusyProvider.google => 'https://accounts.google.com',
            BusyProvider.appleICloud => 'https://caldav.icloud.com',
            BusyProvider.nextcloud => 'https://cloud.example.com',
            BusyProvider.deviceCalendars => throw UnsupportedError(
              'Use a device fixture',
            ),
            BusyProvider.webCal => 'https://calendar.example.com',
            BusyProvider.caldav => 'https://dav.example.com/',
          },
          providerAccountId: id,
          credentialKind: switch (provider) {
            BusyProvider.google || BusyProvider.microsoft => 'oauth',
            BusyProvider.appleICloud => 'apple_app_specific_password',
            BusyProvider.nextcloud => 'nextcloud_app_password',
            BusyProvider.deviceCalendars => throw UnsupportedError(
              'Use a device fixture',
            ),
            BusyProvider.webCal => 'webcal_subscription',
            BusyProvider.caldav => 'caldav_password',
          },
          authState: const Value('signed_in'),
          grantedScopes: const Value(''),
          createdAtUtc: '2026-06-08T00:00:00.000Z',
          updatedAtUtc: '2026-06-08T00:00:00.000Z',
        ),
      );
}

Map<String, Object?> _displayAlarm(
  String trigger, {
  String action = 'DISPLAY',
  List<Map<String, Object?>> triggerParameters = const [],
  int? repeat,
  String? repeatInterval,
}) {
  return {
    'properties': [
      {'name': 'ACTION', 'value': action},
      {
        'name': 'TRIGGER',
        'value': trigger,
        if (triggerParameters.isNotEmpty) 'parameters': triggerParameters,
      },
      if (repeat != null) {'name': 'REPEAT', 'value': '$repeat'},
      if (repeatInterval != null) {'name': 'DURATION', 'value': repeatInterval},
    ],
  };
}

Future<void> _upsertEvent(
  AppDatabase database, {
  required String accountId,
  required BusyProvider provider,
  required Object remindersJson,
  String startDateTime = '2026-06-08T09:00:00.000Z',
  String endDateTime = '2026-06-08T10:00:00.000Z',
  String? startTimeZone,
  Map<String, Object?> sourceRawJson = const {},
}) async {
  final repository = CalendarRepository(database: database);
  await repository.upsertSource(
    accountId: accountId,
    source: CalendarSourceDto(
      provider: provider,
      providerCalendarId: 'cal-1',
      summary: 'Calendar',
      rawJson: sourceRawJson,
    ),
  );
  await repository.upsertEvent(
    accountId: accountId,
    event: CalendarEventDto(
      provider: provider,
      providerCalendarId: 'cal-1',
      providerEventId: 'event-1',
      title: 'Standup',
      startDateTime: startDateTime,
      startTimeZone: startTimeZone,
      endDateTime: endDateTime,
      remindersJson: remindersJson,
      rawJson: {'id': 'event-1', 'subject': 'Standup'},
    ),
  );
}

Future<void> _expectSourceUpdateRemovesEventReminder({
  required AppDatabase database,
  required NotificationScheduleService service,
  required CalendarSourcesCompanion update,
  bool retained = false,
}) async {
  await _upsertEvent(
    database,
    accountId: 'google:g',
    provider: BusyProvider.google,
    remindersJson: {
      'overrides': [
        {'method': 'popup', 'minutes': 10},
      ],
    },
  );
  await service.rebuildUpcomingEventNotifications('google:g');
  expect(
    await database.select(database.notificationSchedule).get(),
    hasLength(1),
  );

  await database.update(database.calendarSources).write(update);
  await service.rebuildUpcomingEventNotifications('google:g');

  if (retained) {
    final row = await database
        .select(database.notificationSchedule)
        .getSingle();
    expect(row.title, isEmpty);
    expect(await service.isReminderSourceEligible(row), isFalse);
  } else {
    expect(await database.select(database.notificationSchedule).get(), isEmpty);
  }
}

Future<void> _expectSourceVisibilityUpdateKeepsEventReminder({
  required AppDatabase database,
  required NotificationScheduleService service,
  required CalendarSourcesCompanion update,
}) async {
  await _upsertEvent(
    database,
    accountId: 'google:g',
    provider: BusyProvider.google,
    remindersJson: {
      'overrides': [
        {'method': 'popup', 'minutes': 10},
      ],
    },
  );
  await service.rebuildUpcomingEventNotifications('google:g');

  await database.update(database.calendarSources).write(update);
  await service.rebuildUpcomingEventNotifications('google:g');

  expect(
    await database.select(database.notificationSchedule).get(),
    hasLength(1),
  );
}

Future<void> _insertTaskReminder(
  AppDatabase database, {
  required String status,
  String reminderDateTime = '2026-06-08T09:15:00.000Z',
  String? reminderTimeZone,
}) async {
  await database
      .into(database.taskLists)
      .insert(
        TaskListsCompanion.insert(
          accountId: 'microsoft:m',
          id: 'list-1',
          title: 'Tasks',
          rawJson: '{}',
          createdLocalAtUtc: '2026-06-08T00:00:00.000Z',
          updatedLocalAtUtc: '2026-06-08T00:00:00.000Z',
        ),
      );
  await database
      .into(database.tasks)
      .insert(
        TasksCompanion.insert(
          accountId: 'microsoft:m',
          taskListId: 'list-1',
          id: 'task-1',
          title: 'File report',
          status: Value(status),
          microsoftIsReminderOn: const Value(true),
          microsoftReminderDateTime: Value(reminderDateTime),
          microsoftReminderTimeZone: Value(reminderTimeZone),
          rawJson: jsonEncode({'id': 'task-1'}),
          createdLocalAtUtc: '2026-06-08T00:00:00.000Z',
          updatedLocalAtUtc: '2026-06-08T00:00:00.000Z',
        ),
      );
}
