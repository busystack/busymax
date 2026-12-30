import 'dart:io';

import 'package:busymax/src/android/android_background.dart';
import 'package:busymax/src/android/device_calendars.dart';
import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/core/auth/oauth_models.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/features/accounts/data/accounts_repository.dart';
import 'package:busymax/src/features/calendar/domain/event_editor_draft.dart';
import 'package:busymax/src/features/sync/account_sync_operations.dart';
import 'package:busymax/src/features/sync/domain_sync_schedule.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax_android_platform/busymax_android_platform.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:workmanager/workmanager.dart';

/// Exercise the actual provider only with a disposable calendar selected by
/// its complete BusyMax source ID. Never pick the first writable calendar.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const retirement = bool.fromEnvironment('BUSYMAX_QA_ANDROID_RETIREMENT');
  const worker = bool.fromEnvironment('BUSYMAX_QA_RETIRED_WORKER');
  testWidgets(
    'Android runtime archives queued Google edits before sync and reconciliation',
    (tester) async {
      const id = 'google:synthetic-retirement-qa';
      // Never seed disk data in the normal installation. A real worker
      // uses the same app-private database in a second engine.
      if (worker) {
        final support = await getApplicationSupportDirectory();
        expect(support.path, endsWith('/io.busystack.busymax.caldavqa/files'));
      }
      final db = worker ? AppDatabase.open() : AppDatabase.memoryForTests();
      expect(await db.select(db.accounts).get(), isEmpty);
      final accounts = AccountsRepository(database: db);
      await accounts.upsertSignedInAccount(
        id: id,
        provider: BusyProvider.google,
        providerAccountId: 'synthetic-retirement-qa',
        grantedScopes: 'https://www.googleapis.com/auth/contacts.readonly',
      );
      final now = DateTime.now().toUtc().toIso8601String();
      await db
          .into(db.taskLists)
          .insert(
            TaskListsCompanion.insert(
              accountId: id,
              id: 'list',
              title: 'Cached list',
              rawJson: '{}',
              createdLocalAtUtc: now,
              updatedLocalAtUtc: now,
            ),
          );
      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              accountId: id,
              taskListId: 'list',
              id: 'task',
              title: 'Unsent task',
              rawJson: '{}',
              createdLocalAtUtc: now,
              updatedLocalAtUtc: now,
            ),
          );
      await db
          .into(db.calendarSources)
          .insert(
            CalendarSourcesCompanion.insert(
              id: 'source',
              accountId: id,
              provider: 'google',
              providerCalendarId: 'remote',
              summary: 'Cached calendar',
              createdAtLocal: 1,
              updatedAtLocal: 1,
            ),
          );
      await db
          .into(db.calendarEvents)
          .insert(
            CalendarEventsCompanion.insert(
              id: 'event',
              calendarSourceId: 'source',
              accountId: id,
              provider: 'google',
              providerCalendarId: 'remote',
              providerEventId: 'remote-event',
              title: 'Unsent event',
              createdAtLocal: 1,
              updatedAtLocal: 1,
            ),
          );
      for (final kind in ['event', 'task']) {
        await db
            .into(db.pendingOps)
            .insert(
              PendingOpsCompanion.insert(
                id: kind,
                accountId: id,
                entityType: kind,
                operation: 'create',
                requestJson: '{"title":"unsent"}',
                createdAtUtc: now,
                updatedAtUtc: now,
              ),
            );
      }
      if (worker) {
        // Let the production dispatcher retire the account before the
        // foreground runtime exists. No Calendar Provider access is needed.
        await db.close();
        await Workmanager().initialize(busyMaxWorkmanagerDispatcher);
        await enqueueImmediateBusyMaxSync();
        final deadline = DateTime.now().add(const Duration(seconds: 90));
        while (true) {
          final info = await Workmanager().getWorkInfo(
            busyMaxImmediateSyncUniqueName,
          );
          if (info?.state == WorkState.succeeded) break;
          if (info?.state == WorkState.failed ||
              DateTime.now().isAfter(deadline)) {
            fail('Retained worker did not complete: ${info?.state.name}');
          }
          await tester.pump(const Duration(milliseconds: 500));
        }
        final check = AppDatabase.open();
        try {
          expect(
            (await check.select(check.accounts).getSingle()).authState,
            'retired',
          );
          expect(await check.select(check.pendingOps).get(), hasLength(2));
        } finally {
          await check.close();
        }
      }
      var attempted = 0;
      final client = MockClient((request) async {
        attempted++;
        throw StateError('Unexpected HTTP during retirement');
      });
      final runtime = await AndroidHeadlessRuntime.create(
        databaseForTesting: worker ? null : () => db,
        httpClientForTesting: () => client,
        overridesForTesting: (_) => [
          baseHttpClientProvider.overrideWithValue(client),
        ],
      );
      try {
        final db = runtime.database;
        final accounts = AccountsRepository(database: db);
        final container = runtime.container;
        expect((await accounts.accountById(id))?.isRetired, isTrue);
        expect(
          (await db.select(db.calendarSources).getSingle()).readOnly,
          isTrue,
        );
        for (final trigger in [
          SyncTrigger.foreground,
          SyncTrigger.background,
        ]) {
          await withSyncTrigger(
            trigger,
            container.read(allAccountsSyncRunnerProvider),
          );
          await runtime.notifications.reconcile();
        }
        final broker = container.read(accountTokenBrokerProvider);
        await expectLater(
          broker.authorizationHeader(BusyProvider.google, id),
          throwsA(isA<OAuthException>()),
        );
        await expectLater(
          broker.recoverUnauthorized(BusyProvider.google, id),
          throwsA(isA<OAuthException>()),
        );
        expect(
          () => container.read(googleCalendarApiClientForAccountProvider(id)),
          throwsUnsupportedError,
        );
        expect(
          () => container.read(googleTasksApiClientForAccountProvider(id)),
          throwsUnsupportedError,
        );
        expect((await db.select(db.tasks).getSingle()).title, 'Unsent task');
        expect(
          (await db.select(db.calendarEvents).getSingle()).title,
          'Unsent event',
        );
        expect(await db.select(db.pendingOps).get(), hasLength(2));
        expect(await db.select(db.notificationSchedule).get(), isEmpty);
        expect(attempted, 0);
      } finally {
        await runtime.dispose();
      }
    },
    skip: !Platform.isAndroid || !(retirement || worker),
  );

  const denied = bool.fromEnvironment('BUSYMAX_QA_CALENDAR_DENIED');
  testWidgets('Calendar operations fail without permission and never prompt', (
    tester,
  ) async {
    final platform = BusyMaxAndroidPlatform.instance;
    expect(await platform.hasCalendarPermission(), isFalse);
    expect(await platform.hasCalendarPermission(write: true), isFalse);
    final refused = throwsA(
      isA<PlatformException>().having(
        (e) => e.code,
        'code',
        'calendar/permission',
      ),
    );
    await expectLater(platform.deviceCalendars(), refused);
    await expectLater(platform.deviceOccurrences(const {}, 0, 1), refused);
    await expectLater(platform.mutateDeviceEvent(const {}), refused);
    expect(await platform.hasCalendarPermission(), isFalse);
  }, skip: !Platform.isAndroid || !denied);
  const selected = String.fromEnvironment('BUSYMAX_QA_DEVICE_CALENDAR');
  const listIds = bool.fromEnvironment('BUSYMAX_QA_LIST_DEVICE_CALENDARS');
  const extended = bool.fromEnvironment('BUSYMAX_QA_DEVICE_SERIES');
  const lifecycle = bool.fromEnvironment('BUSYMAX_QA_DEVICE_LIFECYCLE');
  testWidgets('LOCAL emulator cache survives revocation and process restarts', (
    tester,
  ) async {
    final support = await getApplicationSupportDirectory();
    expect(support.path, endsWith('/io.busystack.busymax.caldavqa/files'));
    final platform = BusyMaxAndroidPlatform.instance;
    final db = AppDatabase.open();
    final accounts = AccountsRepository(database: db);
    const interrupt = bool.fromEnvironment('BUSYMAX_QA_INTERRUPT_CREATE');
    final device = DeviceCalendars(
      db,
      accounts,
      const InProcessAccountGate(),
      interrupt
          ? BusyMaxAndroidPlatform(methodChannel: const _InterruptAfterInsert())
          : platform,
    );
    const label = 'BusyMax QA offline lifecycle';
    Future<CalendarEvent> cached() => db.select(db.calendarEvents).getSingle();
    try {
      final saved = await db.select(db.calendarSources).getSingleOrNull();
      final receipt = await db.select(db.creationReceipts).getSingleOrNull();
      final recovering =
          interrupt && receipt != null && receipt.resultId == null;
      if (saved != null) expect(saved.id == selected, isTrue);
      if (recovering) {
        expect(saved, isNotNull);
        expect(receipt.creationId, 'offline-qa-create');
        expect(await db.select(db.calendarEvents).get(), isEmpty);
      } else if (saved != null) {
        expect((await cached()).title, label);
        if (!await platform.hasCalendarPermission()) {
          await expectLater(
            device.refresh(saved.accountId, null),
            throwsA(isA<PlatformException>()),
          );
          expect((await cached()).title, label);
          expect(
            (await db.select(db.calendarSources).getSingle()).readOnly,
            isTrue,
          );
          debugPrint('BusyMax QA cached event protected during revocation');
          return;
        }
      }
      final inventory = await device.discover();
      final source = inventory.singleWhere(
        (c) =>
            c.id == selected &&
            c.type == 'LOCAL' &&
            c.account == 'qa@example.invalid' &&
            c.row['name'] == 'qaSource',
      );
      final readOnly = inventory.singleWhere(
        (c) => c.accountId == source.accountId && c.row['name'] == 'qaReadOnly',
      );
      expect(readOnly.row['writable'], false);
      expect(readOnly.title == source.title, isTrue);
      if (saved == null) {
        expect(await db.select(db.accounts).get(), isEmpty);
        expect(await device.selected(), isEmpty);
        for (var n = 0; n < 2; n++) {
          await device.select(inventory, {selected});
        }
        expect((await device.selected()).length, 1);
        expect(await db.select(db.calendarEvents).get(), isEmpty);
      }
      if (saved == null || recovering) {
        final now = DateTime.now().toUtc();
        final start = DateTime.utc(now.year, now.month, now.day + 6, 12);
        final draft =
            EventEditorDraft.newEvent(
              accountId: source.accountId,
              sourceId: selected,
              providerCalendarId: selected,
              start: start,
              end: start.add(const Duration(hours: 1)),
            ).copyWith(
              title: label,
              description: label,
              startTimeZone: 'UTC',
              endTimeZone: 'UTC',
            );
        final changed = recovering
            ? null
            : platform.events.firstWhere(
                (event) => event.type == 'calendarChanged',
              );
        for (var n = 0; n < 2; n++) {
          await device.write(
            draft,
            creationId: 'offline-qa-create',
            localZone: 'UTC',
          );
        }
        await changed?.timeout(const Duration(seconds: 5));
        expect(
          (await db.select(db.creationReceipts).getSingle()).resultId,
          selected,
        );
        expect((await cached()).title, label);
        expect(await db.select(db.taskLists).get(), isEmpty);
        expect(await db.select(db.pendingOps).get(), isEmpty);
        debugPrint(
          recovering
              ? 'BusyMax QA recovered interrupted insert exactly one event cached'
              : 'BusyMax QA observer received offline create exactly one event cached',
        );
      } else {
        await device.refresh(saved.accountId, null);
        final row = await cached();
        expect(row.title, '$label external');
        expect(
          (await db.select(db.calendarSources).getSingle()).readOnly,
          isTrue,
        );
        await accounts.deleteAccount(source.accountId);
        expect(await db.select(db.calendarEvents).get(), isEmpty);
        final start = DateTime.parse(row.startDateTime!);
        expect(
          (await platform.deviceOccurrences(
            source.row,
            start.millisecondsSinceEpoch,
            start.add(const Duration(hours: 1)).millisecondsSinceEpoch,
          )).length,
          1,
        );
        debugPrint(
          'BusyMax QA external change refreshed read-only and removal preserved provider event',
        );
      }
    } finally {
      await db.close();
    }
  }, skip: !Platform.isAndroid || selected.isEmpty || !lifecycle);
  testWidgets('List calendar IDs for disposable provider testing', (
    tester,
  ) async {
    final platform = BusyMaxAndroidPlatform.instance;
    expect(await platform.hasCalendarPermission(), isTrue);
    const account = String.fromEnvironment('BUSYMAX_QA_DEVICE_ACCOUNT');
    final candidates = (await platform.deviceCalendars())
        .map(DeviceCalendar.new)
        .where((source) => account.isEmpty || account == source.accountId);
    expect(candidates.isNotEmpty, isTrue);
    for (final source in candidates) {
      // Do not log account names, addresses, calendar titles or event fields.
      final own =
          source.account == source.row['owner'] &&
          source.row['name'] == source.account;
      debugPrint(
        'Calendar row ${source.localId} -> ${source.id} '
        'active=${source.active} writable=${source.row['writable']} own=$own',
      );
    }
  }, skip: !Platform.isAndroid || !listIds);
  testWidgets(
    'CalendarContract local event round trip',
    (tester) async {
      final platform = BusyMaxAndroidPlatform.instance;
      expect(await platform.hasCalendarPermission(), isTrue);
      expect(await platform.hasCalendarPermission(write: true), isTrue);
      final inventory = (await platform.deviceCalendars()).map(
        DeviceCalendar.new,
      );
      final calendar = inventory.singleWhere((source) => source.id == selected);
      expect(calendar.active, isTrue);
      expect(calendar.row['writable'], isTrue);
      final now = DateTime.now().toUtc();
      final test = _CalendarProbe(platform, calendar, now);
      final start = await test.freeSlot(
        DateTime.utc(now.year, now.month, now.day + 3, 18),
      );
      final end = start.add(const Duration(hours: 1));
      final label = test.label;
      final edited = '$label edited';
      final alerts = calendar.row['alerts'] == true;
      final marker = now.microsecondsSinceEpoch
          .toRadixString(16)
          .padLeft(64, '0');
      Future<List<DeviceRow>> matching() => test.matching(start, end);
      expect(await matching(), isEmpty);
      try {
        await expectLater(
          test.write({'creationMarker': marker, 'recoverCreation': true}),
          throwsA(
            isA<PlatformException>().having(
              (error) => error.code,
              'code',
              'calendar/creation-uncertain',
            ),
          ),
        );
        await expectLater(
          test.write({
            'creationMarker': marker,
            'start': start.millisecondsSinceEpoch,
            'end': start.millisecondsSinceEpoch,
            'allDay': false,
          }),
          throwsA(
            isA<PlatformException>().having(
              (error) => error.code,
              'code',
              'calendar/creation-rejected',
            ),
          ),
        );
        await test.write({
          'creationMarker': marker,
          'title': label,
          'description': label,
          'eventLocation': 'QA',
          'start': start.millisecondsSinceEpoch,
          'end': end.millisecondsSinceEpoch,
          'zone': 'UTC',
          'endZone': 'UTC',
          'allDay': false,
          if (alerts) 'minutes': 10,
        });
        final row = (await matching()).single;
        final created = row['event'] as Map;
        expect(created['dtstart'], start.millisecondsSinceEpoch);
        await test.write({'creationMarker': marker, 'recoverCreation': true});
        expect((await matching()).length, 1);
        final baseline = row['reminders'] as List;
        if (alerts) {
          expect(baseline, isNotEmpty);
          await test.write({
            'event': created,
            'reminders': baseline,
            'minutes': 20,
          });
          final current = (await matching()).single;
          // Give the provider its current event fields but stale reminder rows.
          await expectLater(
            test.write({
              'event': current['event'],
              'reminders': baseline,
              'minutes': 15,
            }),
            throwsA(isA<PlatformException>()),
          );
          final reminders = (await matching()).single['reminders'] as List;
          expect(reminders.map((row) => (row as Map)['minutes']), contains(20));
        }
        await test.write({
          'event': (await matching()).single['event'],
          'title': edited,
        });
        final updated = (await matching()).single['event'] as Map;
        expect(updated['_id'], created['_id']);
        expect(updated['title'], edited);
        expect(updated['description'], label);
        expect(updated['eventLocation'], 'QA');
        const hold = int.fromEnvironment('BUSYMAX_QA_CALENDAR_HOLD_SECONDS');
        debugPrint(
          'BusyMax QA timed edit and alert=$alerts verified, $edited at ${start.toIso8601String()}',
        );
        // Leave a short, bounded observation window for a second client.
        for (var i = 0; i < hold.clamp(0, 300); i++) {
          await tester.pump(const Duration(seconds: 1));
        }
      } finally {
        await test.cleanup(start, end);
      }
    },
    timeout: const Timeout(Duration(minutes: 7)),
    skip: !Platform.isAndroid || selected.isEmpty || lifecycle,
  );
  testWidgets('UTC days, weekly DST series, moved and cancelled exceptions', (
    tester,
  ) async {
    final platform = BusyMaxAndroidPlatform.instance;
    expect(await platform.hasCalendarPermission(write: true), isTrue);
    final source = (await platform.deviceCalendars())
        .map(DeviceCalendar.new)
        .singleWhere(
          (c) => c.id == selected && c.active && c.row['writable'] == true,
        );
    final now = DateTime.now().toUtc();
    final test = _CalendarProbe(platform, source, now);
    final day = await test.freeSlot(
      DateTime.utc(now.year, now.month, now.day + 12),
      length: const Duration(days: 2),
    );
    final until = day.add(const Duration(days: 2));
    try {
      await test.write({
        'title': test.label,
        'description': test.label,
        'start': day.millisecondsSinceEpoch,
        'end': until.millisecondsSinceEpoch,
        'allDay': true,
      });
      final row = (await test.matching(day, until)).single;
      final event = row['event'] as Map;
      expect(event['eventTimezone'], 'UTC');
      expect(event['allDay'], 1);
      expect(row['begin'], day.millisecondsSinceEpoch);
      expect(row['end'], until.millisecondsSinceEpoch);
      final projected = DeviceCalendars.project(source, row);
      expect(projected.startDate.value, day.toIso8601String().substring(0, 10));
      expect(projected.endDate.value, until.toIso8601String().substring(0, 10));
    } finally {
      await test.cleanup(day, until);
    }

    // 10 am in New York on the first three Sundays of March.
    final march = DateTime.utc(
      now.month < 2 ? now.year : now.year + 1,
      3,
      1,
      15,
    );
    final start = march.add(Duration(days: DateTime.sunday - march.weekday));
    final second = start.add(const Duration(days: 6, hours: 23));
    final third = second.add(const Duration(days: 7));
    final end = third.add(const Duration(hours: 2));
    for (final date in [start, second, third]) {
      expect(
        (await test._rows(date, date.add(const Duration(hours: 2)))).length,
        0,
      );
    }
    Future<List<DeviceRow>> series() async {
      return (await test.matching(start, end))
        ..sort((a, b) => (a['begin'] as int).compareTo(b['begin'] as int));
    }

    const zone = 'America/New_York';
    try {
      await test.write({
        'title': test.label,
        'description': test.label,
        'start': start.millisecondsSinceEpoch,
        'end': start.add(const Duration(minutes: 30)).millisecondsSinceEpoch,
        'zone': zone,
        'endZone': zone,
        'allDay': false,
        'rule': 'FREQ=WEEKLY;COUNT=3',
      });
      var original = await series();
      expect(original.map((r) => r['begin']), [
        for (final d in [start, second, third]) d.millisecondsSinceEpoch,
      ]);
      expect(original.map((r) => (r['event'] as Map)['_id']).toSet().length, 1);
      const waitForAdapter = bool.fromEnvironment(
        'BUSYMAX_QA_WAIT_FOR_ADAPTER',
      );
      if ((original.first['event'] as Map)['_sync_id'] == null) {
        await expectLater(
          test.write({
            'event': original[1]['event'],
            'occurrence': true,
            'original': original[1]['begin'],
            'delete': true,
          }),
          throwsA(isA<PlatformException>()),
        );
        expect((await series()).length, 3);
        debugPrint('BusyMax QA unlinked series protected');
        if (!waitForAdapter) return;
        // An external fixture or the installed adapter supplies the ID.
        // The application must never assign or change it.
        for (var i = 0; i < 80; i++) {
          await tester.pump(const Duration(milliseconds: 500));
          original = await series();
          if ((original.first['event'] as Map)['_sync_id'] != null) break;
        }
        expect((original.first['event'] as Map)['_sync_id'] != null, isTrue);
      }
      final originalId = DeviceCalendars.project(source, original[1]).id.value;
      final move = <String, Object?>{
        'event': original[1]['event'],
        'occurrence': true,
        'original': original[1]['begin'],
        'title': '${test.label} edited',
        'start': second.add(const Duration(hours: 1)).millisecondsSinceEpoch,
        'end': second.add(const Duration(minutes: 90)).millisecondsSinceEpoch,
        'zone': zone,
        'endZone': zone,
        'allDay': false,
      };
      await test.write(move);
      await expectLater(test.write(move), throwsA(isA<PlatformException>()));
      final moved = await series();
      expect(moved.length, 3);
      expect(
        moved[1]['begin'],
        second.add(const Duration(hours: 1)).millisecondsSinceEpoch,
      );
      expect(DeviceCalendars.project(source, moved[1]).id.value, originalId);
      expect((moved[1]['event'] as Map)['title'], '${test.label} edited');
      await test.write({
        'event': moved[2]['event'],
        'occurrence': true,
        'original': moved[2]['begin'],
        'delete': true,
      });
      final remaining = await series();
      expect(remaining.map((r) => r['begin']), [
        original.first['begin'],
        moved[1]['begin'],
      ]);
      debugPrint('BusyMax QA moved and cancelled exceptions verified');
    } finally {
      await test.cleanup(start, end);
    }
  }, skip: !Platform.isAndroid || selected.isEmpty || !extended);
}

/// Hold the real provider reply before Dart can finalize its receipt. The
/// host force-stops only the disposable CalDAV QA process at this checkpoint.
class _InterruptAfterInsert extends MethodChannel {
  const _InterruptAfterInsert() : super('io.busystack.busymax/android');

  @override
  Future<T?> invokeMethod<T>(String method, [Object? arguments]) async {
    final result = await super.invokeMethod<T>(method, arguments);
    if (method == 'mutateDeviceEvent' &&
        arguments is Map &&
        arguments['recoverCreation'] == false) {
      debugPrint('BusyMax QA provider inserted, interrupt now');
      await Future<void>.delayed(const Duration(seconds: 60));
      fail('Expected the host to stop the QA process after provider insert');
    }
    return result;
  }
}

/// Restrict hardware writes and cleanup to this run and this exact source.
/// Do not print provider rows or attendee data, even on a failed assertion.
class _CalendarProbe {
  _CalendarProbe(this.platform, this.source, DateTime now)
    : label = 'BusyMax QA ${now.microsecondsSinceEpoch}';

  final BusyMaxAndroidPlatform platform;
  final DeviceCalendar source;
  final String label;

  Future<void> write(DeviceRow changes) =>
      platform.mutateDeviceEvent({'source': source.row, ...changes});

  Future<List<DeviceRow>> _rows(DateTime start, DateTime end) =>
      platform.deviceOccurrences(
        source.row,
        start.millisecondsSinceEpoch,
        end.millisecondsSinceEpoch,
      );

  Future<DateTime> freeSlot(
    DateTime first, {
    Duration length = const Duration(hours: 1),
  }) async {
    for (var day = 0; day < 7; day++) {
      final start = first.add(Duration(days: day));
      if ((await _rows(start, start.add(length))).isEmpty) {
        return start;
      }
    }
    fail('No free test slot');
  }

  Future<List<DeviceRow>> matching(DateTime start, DateTime end) async {
    final rows = await _rows(start, end);
    return rows.where((row) {
      final event = row['event'] as Map;
      return event['description'] == label &&
          [label, '$label edited'].contains(event['title']);
    }).toList();
  }

  Future<void> cleanup(DateTime start, DateTime end) async {
    final deleted = <int>{};
    for (final row in await matching(start, end)) {
      final event = row['event'] as Map;
      if (event['original_id'] == null && deleted.add(event['_id'] as int)) {
        await write({'event': event, 'delete': true});
      }
    }
    expect((await matching(start, end)).length, 0);
    debugPrint('BusyMax QA cleanup verified for $label');
  }
}
