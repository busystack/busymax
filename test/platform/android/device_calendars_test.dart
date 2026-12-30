import 'dart:convert';

import 'package:busymax/src/android/android_draft_recovery.dart';
import 'package:busymax/src/android/device_calendars.dart';
import 'package:busymax/src/android/presentation/android_draft_dialog.dart';
import 'package:busymax/src/android/presentation/android_event_editor.dart';
import 'package:busymax/src/app/providers/cloud_client_providers.dart';
import 'package:busymax/src/app/providers/repository_providers.dart';
import 'package:busymax/src/app/providers/runtime_providers.dart';
import 'package:busymax/src/config/build_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:busymax/src/core/auth/authorization_persistence.dart';
import 'package:busymax/src/core/secrets/secret_store.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/db/creation_receipt_store.dart';
import 'package:busymax/src/features/accounts/data/accounts_repository.dart';
import 'package:busymax/src/features/calendar/data/calendar_event_detail.dart';
import 'package:busymax/src/features/calendar/data/calendar_repository.dart';
import 'package:busymax/src/features/calendar/domain/event_editor_draft.dart';
import 'package:busymax/src/features/schedule/application/schedule_export.dart';
import 'package:drift/drift.dart' show Value;
import 'package:busymax/src/features/sync/account_sync_operations.dart';
import 'package:busymax/src/features/sync/account_sync_activity.dart';
import 'package:busymax/src/features/sync/account_synchronization_service.dart';
import 'package:busymax/src/features/sync/domain_sync_schedule.dart';
import 'package:busymax/src/features/sync/sync_request.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/schedule/schedule_event_rescheduling.dart';
import 'package:busymax/src/schedule/schedule_item.dart';
import 'package:busymax/src/schedule/schedule_range.dart';
import 'package:busymax/src/schedule/schedule_repository.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busymax_android_platform/busymax_android_platform.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_localized_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('device.calendar.fixture');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late AppDatabase db;
  late DeviceCalendars service;
  late AccountsRepository accounts;
  final calendar = <String, Object?>{
    'id': '31',
    'type': 'org.example',
    'account': 'owner',
    'owner': 'owner',
    'title': 'Calendar',
    'name': 'key',
    'active': true,
    'writable': true,
    'alerts': true,
  };
  final begin = DateTime.utc(2026, 3, 8).millisecondsSinceEpoch;
  final end = DateTime.utc(2026, 3, 9).millisecondsSinceEpoch;
  final event = <String, Object?>{
    '_id': 18,
    'allDay': 1,
    'eventTimezone': 'UTC',
    'title': 'Example',
    'isOrganizer': 1,
  };
  final instance = <String, Object?>{
    'event': event,
    'begin': begin,
    'end': end,
    'attendees': [
      {'attendeeEmail': 'guest@example.org', 'attendeeStatus': 1},
    ],
    'reminders': [
      {'method': 1, 'minutes': 15},
    ],
  };
  late List<DeviceRow> inventory, occurrences;
  late bool read, write;
  final calls = <Map>[];
  late void Function(Map)? onMutation;
  setUp(() {
    db = AppDatabase.memoryForTests();
    accounts = AccountsRepository(database: db);
    service = DeviceCalendars(
      db,
      accounts,
      const InProcessAccountGate(),
      BusyMaxAndroidPlatform(methodChannel: channel),
      now: () => DateTime.utc(2026, 3, 15),
    );
    read = true;
    write = true;
    inventory = [
      calendar,
      {...calendar, 'type': 'LOCAL'},
    ];
    occurrences = [instance];
    calls.clear();
    onMutation = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'hasCalendarPermission':
          return read && ((call.arguments as Map)['write'] != true || write);
        case 'deviceCalendars':
          if (!read) throw PlatformException(code: 'permission');
          return inventory;
        case 'deviceOccurrences':
          final args = call.arguments as Map;
          expect(
            (args['end'] as int) - (args['start'] as int),
            inInclusiveRange(730 * 86400000, 731 * 86400000),
          );
          return occurrences;
        case 'mutateDeviceEvent':
          calls.add(call.arguments as Map);
          onMutation?.call(calls.last);
          return null;
        default:
          fail('Unexpected platform call ${call.method}');
      }
    });
  });
  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    await db.close();
  });
  Future<DeviceCalendar> enable() async {
    final choices = await service.discover();
    await service.select(choices, {choices.first.id});
    return choices.first;
  }

  for (final uncertain in [false, true]) {
    testWidgets(
      'device calendar creation notice is localized in French, uncertain=$uncertain',
      (tester) async {
        FlutterSecureStorage.setMockInitialValues({});
        final selected = await enable();
        final sources = await CalendarRepository(database: db)
            .listVisibleSources([selected.accountId]);
        final draft =
            EventEditorDraft.newEvent(
              accountId: selected.accountId,
              sourceId: selected.id,
              providerCalendarId: selected.id,
              start: DateTime.utc(2027, 3, 2, 12),
              end: DateTime.utc(2027, 3, 2, 13),
            ).copyWith(
              title: 'Test de calendrier',
              startTimeZone: 'UTC',
              endTimeZone: 'UTC',
            );
        if (uncertain) {
          onMutation = (_) => throw PlatformException(
            code: 'calendar/creation-uncertain',
            message: 'English diagnostic from an earlier Android plugin',
          );
        }
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              localTimeZoneProvider.overrideWithValue('UTC'),
              deviceCalendarsProvider.overrideWithValue(service),
            ],
            child: localizedTestApp(
              locale: const Locale('fr'),
              child: const Scaffold(),
            ),
          ),
        );
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => AndroidEventEditor(sources: sources, draft: draft),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
        expect(calls, hasLength(1));
        expect(
          find.text(
            uncertain
                ? 'BusyMax n’a pas pu confirmer l’enregistrement précédent. '
                      'Vérifiez le calendrier du système avant de créer un nouvel événement.'
                : 'Événement enregistré dans le calendrier du système. '
                      'BusyMax affiche les événements du 1 mars 2025 inclus au '
                      '1 mars 2027 exclu (UTC).',
          ),
          findsOneWidget,
        );
        expect(
          find.byType(AndroidEventEditor),
          uncertain ? findsOneWidget : findsNothing,
        );
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'recovery looks up the original marker and keeps later edits after restart',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final store = AndroidDraftStore(storage);
      final selected = await enable();
      final sources = await CalendarRepository(database: db)
          .listVisibleSources([selected.accountId]);
      final draft = EventEditorDraft.newEvent(
        accountId: selected.accountId,
        sourceId: selected.id,
        providerCalendarId: selected.id,
        start: DateTime.utc(2026, 3, 20, 12),
        end: DateTime.utc(2026, 3, 20, 13),
      ).copyWith(title: 'Submitted', startTimeZone: 'UTC', endTimeZone: 'UTC');
      final key =
          'busymax.android.event-draft.${selected.accountId}.new-${selected.id}';
      Future<void> open() async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              androidDraftStoreProvider.overrideWithValue(store),
              localTimeZoneProvider.overrideWithValue('UTC'),
              deviceCalendarsProvider.overrideWithValue(service),
            ],
            child: localizedTestApp(child: const Scaffold()),
          ),
        );
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push<void>(
              MaterialPageRoute(
                builder: (_) =>
                    AndroidEventEditor(sources: sources, draft: draft),
              ),
            );
        await tester.pumpAndSettle();
      }

      onMutation = (_) =>
          throw PlatformException(code: 'calendar/creation-uncertain');
      await open();
      await storage.write(key: key, value: 'Newer draft from another editor');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      expect(await db.select(db.creationReceipts).get(), isEmpty);
      expect(await store.read(key), 'Newer draft from another editor');
      await storage.delete(key: key);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(calls.single['title'], 'Submitted');
      await tester.enterText(find.byType(EditableText).first, 'Later edits');
      await tester.pumpWidget(const SizedBox());
      final saved = jsonDecode((await store.read(key))!) as Map;
      expect(saved['title'], 'Later edits');
      expect(saved['deviceSubmission']['title'], 'Submitted');

      onMutation = null;
      await open();
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(calls, hasLength(2));
      expect(calls.last['creationMarker'], calls.first['creationMarker']);
      expect(calls.last['recoverCreation'], isTrue);
      expect(calls.last.containsKey('title'), isFalse);
      expect(find.byType(AndroidEventDraftPreview), findsOneWidget);
      expect(find.text('Later edits'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await open();
      expect(find.byType(AndroidEventDraftPreview), findsOneWidget);
      expect(find.text('Later edits'), findsOneWidget);
      expect(calls, hasLength(2));
      await tester.pumpWidget(const SizedBox());
    },
  );

  Future<CalendarEvent> cached() => db.select(db.calendarEvents).getSingle();
  Future<EventEditorDraft> draft() async => EventEditorDraft.fromEventDetail(
    CalendarEventDetail.fromRow(await cached()),
  );
  test(
    'selection is explicit, account-type scoped, idempotent and event only',
    () async {
      final choices = await service.discover();
      expect(choices.first.id, isNot(choices.last.id));
      expect(await service.selected(), isEmpty);
      final first = await enable();
      await enable();
      expect(await service.selected(), {first.id});
      expect(
        (await accounts.listVisibleAccounts()).single.tasksEnabled,
        isFalse,
      );
      expect(await db.select(db.taskLists).get(), isEmpty);
      final row = await cached();
      expect(row.startDate, '2026-03-08');
      expect(row.endDate, '2026-03-09');
      expect(row.attendeesJson, contains('accepted'));
      expect(row.remindersJson, contains('15'));
      expect(
        (await db.select(db.calendarSources).getSingle()).remindersEnabled,
        false,
      );
      expect(calls, isEmpty);
    },
  );
  test('read loss, disabled sync and reused IDs preserve cached records and block writes', () async {
    final first = await enable();
    final before = await draft();
    read = false;
    await expectLater(
      service.refresh(first.accountId, null),
      throwsA(isA<PlatformException>()),
    );
    read = true;
    for (final row in [
      {...calendar, 'active': false},
      {...calendar, 'name': 'replacement'},
      calendar,
    ]) {
      write = false;
      inventory = [row];
      await service.refresh(first.accountId, null);
      expect((await cached()).title, 'Example');
      await expectLater(
        service.write(before, localZone: 'UTC'),
        throwsStateError,
      );
    }
    write = true;
    inventory = [calendar];
    occurrences = [];
    await service.refresh(first.accountId, null);
    expect(await db.select(db.calendarEvents).get(), isEmpty);
    expect(calls, isEmpty);
  });
  test(
    'unlinked series keep their siblings and reject occurrence edits',
    () async {
      occurrences = [
        {
          ...instance,
          'event': {...event, 'rrule': 'FREQ=WEEKLY'},
        },
      ];
      await enable();
      final edit = (await draft()).copyWith(
        title: 'Moved',
        recurringMutationScope: RecurringEventMutationScope.singleOccurrence,
      );
      for (final delete in [false, true]) {
        await expectLater(
          service.write(edit, localZone: 'UTC', delete: delete),
          throwsStateError,
        );
      }
      expect(calls, isEmpty);
      await service.write(
        edit.copyWith(
          recurringMutationScope: RecurringEventMutationScope.entireSeries,
        ),
        localZone: 'UTC',
      );
      expect(calls.single['occurrence'], false);
      expect((await cached()).title, 'Example');
    },
  );
  test('external exceptions replace the instance with stable master and original time', () async {
    occurrences = [
      {
        ...instance,
        'event': {...event, 'rrule': 'FREQ=WEEKLY', '_sync_id': 'master'},
      },
    ];
    final first = await enable();
    final previous = await cached();
    expect(previous.providerRecurringEventId, '18');
    final edit = (await draft()).copyWith(
      title: 'Moved',
      recurringMutationScope: RecurringEventMutationScope.singleOccurrence,
    );
    await service.write(edit, localZone: 'UTC');
    expect(calls.single['occurrence'], true);
    expect(calls.single['original'], begin);
    occurrences = [
      {
        ...instance,
        'event': {
          ...event,
          '_id': 20,
          'original_id': 18,
          'originalInstanceTime': begin,
          'title': 'Moved',
        },
        'begin': end,
        'end': end + 86400000,
      },
    ];
    await service.refresh(first.accountId, null);
    final updated = await cached();
    expect(updated.id, previous.id);
    expect(updated.title, 'Moved');
    expect(updated.startDate, '2026-03-09');
  });
  test('schedule moves use the local provider, never REST replay or guest delivery', () async {
    final selected = await enable();
    Future<CalendarScheduleItem> displayed() async =>
        (await ScheduleRepository(db)
                .listItems(range: ScheduleRange.day(DateTime(2026, 3, 8))))
            .whereType<CalendarScheduleItem>()
            .single;
    final item = await displayed();
    expect(item.canReschedule, isTrue);
    final coordinator = ScheduleReschedulingCoordinator(
      repository: CalendarRepository(database: db),
      chooseScope: (_, _) => fail('Unexpected series prompt'),
      chooseGuestUpdates: (_) => fail('Unexpected guest prompt'),
      requestSync: (_) => fail('Unexpected remote replay'),
      writeDeviceEvent: (draft) => service.write(draft, localZone: 'UTC'),
    );
    final request = ScheduleRescheduleRequest(
      item: item,
      interval: ScheduleInterval(DateTime(2026, 3, 9), DateTime(2026, 3, 10)),
    );
    expect(await coordinator.commit(request), ScheduleRescheduleResult.saved);
    expect(
      await coordinator.commit(request),
      ScheduleRescheduleResult.cancelled,
    );
    expect(calls.single['start'], end);
    expect(calls.single['end'], end + 86400000);
    expect(calls.single.containsKey('title'), isFalse);
    expect(await db.select(db.pendingOps).get(), isEmpty);
    occurrences = [
      {
        ...instance,
        'event': {...event, 'rrule': 'FREQ=WEEKLY'},
      },
    ];
    await service.refresh(selected.accountId, null);
    expect((await displayed()).canReschedule, isFalse);
  });
  test('edits patch changed fields only, local deletes never enter the REST outbox', () async {
    await enable();
    final original = await draft();
    await service.write(original.copyWith(title: 'New'), localZone: 'UTC');
    expect(calls.single['title'], 'New');
    expect(calls.single.containsKey('start'), false);
    expect(calls.single.containsKey('minutes'), false);
    await service.write(original, delete: true, localZone: 'UTC');
    expect(calls.last['delete'], true);
    expect(calls.last['event'], event);
    expect(await db.select(db.pendingOps).get(), isEmpty);
  });
  test(
    'Android runtime refuses Google clients before constructing transport',
    () {
      final runtime = ProviderContainer(
        overrides: [
          buildConfigProvider.overrideWithValue(BuildConfig.forAndroid()),
          retryingHttpClientProvider.overrideWith(
            (ref) => fail('Unexpected HTTP transport'),
          ),
        ],
      );
      addTearDown(runtime.dispose);
      expect(
        () => runtime.read(googleTasksApiClientForAccountProvider('legacy')),
        throwsUnsupportedError,
      );
      expect(
        () => runtime.read(googleCalendarApiClientForAccountProvider('legacy')),
        throwsUnsupportedError,
      );
    },
  );
  test('explicit selection after a provider reset separates reused IDs and keeps the old cache', () async {
    final old = await enable();
    final stale = await draft();
    inventory = [
      {...calendar, 'name': 'replacement'},
    ];
    occurrences = [
      {
        ...instance,
        'event': {...event, 'title': 'Replacement'},
      },
    ];
    final replacement = await enable();
    expect(replacement.id, isNot(old.id));
    expect(await service.selected(), {replacement.id});
    final records = await db.select(db.calendarEvents).get();
    expect(
      {for (final row in records) row.calendarSourceId: row.title},
      {old.id: 'Example', replacement.id: 'Replacement'},
    );
    await expectLater(
      service.write(stale, delete: true, localZone: 'UTC'),
      throwsStateError,
    );
    expect(calls, isEmpty);
    await accounts.deleteAccount(replacement.accountId);
    expect(await db.select(db.calendarSources).get(), isEmpty);
    expect(await db.select(db.calendarEvents).get(), isEmpty);
    expect(calls, isEmpty);
  });
  test(
    'timed creation across spring DST uses elapsed time and a single receipt',
    () async {
      final source = await enable();
      final create =
          EventEditorDraft.newEvent(
            accountId: source.accountId,
            sourceId: source.id,
            providerCalendarId: source.id,
            start: DateTime.utc(2026, 3, 8, 1, 30),
            end: DateTime.utc(2026, 3, 8, 3, 30),
          ).copyWith(
            title: 'DST',
            description: 'local',
            location: 'Office',
            startTimeZone: 'America/Vancouver',
            endTimeZone: 'America/Vancouver',
            recurrence: const {
              'rules': ['FREQ=WEEKLY;COUNT=3'],
            },
          );
      for (var i = 0; i < 2; i++) {
        await service.write(
          create,
          localZone: 'UTC',
          creationId: 'new-event',
          minutes: 10,
        );
      }
      final command = calls.single;
      expect(
        command['start'],
        DateTime.utc(2026, 3, 8, 9, 30).millisecondsSinceEpoch,
      );
      expect(
        command['end'],
        DateTime.utc(2026, 3, 8, 10, 30).millisecondsSinceEpoch,
      );
      expect(command['rule'], 'FREQ=WEEKLY;COUNT=3');
      expect(command['eventLocation'], 'Office');
      expect(command['minutes'], 10);
      expect(await db.select(db.pendingOps).get(), isEmpty);
    },
  );
  test(
    'interrupted event creation only looks up the original provider marker',
    () async {
      final source = await enable();
      final draft = EventEditorDraft.newEvent(
        accountId: source.accountId,
        sourceId: source.id,
        providerCalendarId: source.id,
        start: DateTime.utc(2026, 3, 8, 12),
        end: DateTime.utc(2026, 3, 8, 13),
      ).copyWith(title: 'Opened in both calendars');
      final persistedMarkers = <Object?>[];
      var interrupted = true;
      onMutation = (command) {
        final marker = command['creationMarker'];
        if (command['recoverCreation'] == true) {
          if (!persistedMarkers.contains(marker)) {
            throw PlatformException(code: 'calendar/creation-uncertain');
          }
          return;
        }
        persistedMarkers.add(marker);
        if (interrupted) throw PlatformException(code: 'channel-closed');
      };

      Future<void> submit() =>
          service.write(draft, localZone: 'UTC', creationId: 'interrupted');
      await expectLater(submit(), throwsA(isA<PlatformException>()));
      final reservation = await db.select(db.creationReceipts).getSingle();
      expect(reservation.resultId, isNull);

      interrupted = false;
      final marker = persistedMarkers.removeLast();
      await expectLater(submit(), throwsA(isA<PlatformException>()));
      expect(calls.last['recoverCreation'], true);
      expect(persistedMarkers, isEmpty);

      persistedMarkers.add(marker);
      await submit();
      await submit();
      expect(calls.map((c) => c['recoverCreation']), [false, true, true]);
      expect(calls.map((c) => c['creationMarker']), everyElement(marker));
      expect(
        (await db.select(db.creationReceipts).getSingle()).resultId,
        source.id,
      );
    },
  );

  test(
    'device event creation works on both sides of the UTC projection boundary',
    () async {
      final source = await enable();
      Future<void> submit(DateTime start) => service.write(
        EventEditorDraft.newEvent(
          accountId: source.accountId,
          sourceId: source.id,
          providerCalendarId: source.id,
          start: start,
          end: start.add(const Duration(days: 1)),
        ).copyWith(title: 'Window boundary', allDay: true),
        localZone: 'UTC',
        creationId: 'bounds-${start.toIso8601String()}',
      );
      final starts = [
        DateTime.utc(2025, 2, 28),
        DateTime.utc(2025, 3),
        DateTime.utc(2027, 3),
      ];
      for (final start in starts) {
        await submit(start);
      }
      expect(
        calls.map((call) => call['start']),
        starts.map((start) => start.millisecondsSinceEpoch),
      );
      expect(await db.select(db.creationReceipts).get(), hasLength(3));
    },
  );

  test('confirmed rejection releases the receipt and concurrent retries insert once', () async {
    final source = await enable();
    final draft = EventEditorDraft.newEvent(
      accountId: source.accountId,
      sourceId: source.id,
      providerCalendarId: source.id,
      start: DateTime.utc(2026, 3, 8, 12),
      end: DateTime.utc(2026, 3, 8, 13),
    ).copyWith(title: 'Retry');
    Future<void> submit() =>
        service.write(draft, localZone: 'UTC', creationId: 'retry');
    onMutation = (_) =>
        throw PlatformException(code: 'calendar/creation-rejected');
    await expectLater(submit(), throwsA(isA<ExternalEventCreationRejected>()));
    expect(await db.select(db.creationReceipts).get(), isEmpty);

    onMutation = null;
    await Future.wait([submit(), submit()]);
    expect(
      calls.where((call) => call['recoverCreation'] == false),
      hasLength(2),
    );
    expect(calls.map((call) => call['creationMarker']).toSet(), hasLength(1));
    expect(
      (await db.select(db.creationReceipts).getSingle()).resultId,
      source.id,
    );
  });

  test(
    'replacement of event alerts passes the original reminders to the provider',
    () async {
      await enable();
      final original = await draft();
      await service.write(original, minutes: 30, localZone: 'UTC');
      expect(calls.single['reminders'], instance['reminders']);
    },
  );

  test('Android blocks direct sync before and after migration for every trigger and recovery scope', () async {
    final auth = AuthorizationPersistence(
      database: db,
      secrets: InMemorySecretStore(),
    );
    await accounts.upsertSignedInAccount(
      id: 'legacy',
      provider: BusyProvider.google,
      providerAccountId: 'subject',
      grantedScopes: 'calendar tasks',
    );
    final activity = AccountSyncActivity();
    addTearDown(activity.dispose);
    final unexpected = <String>[];
    Never forbidden(String action) {
      unexpected.add(action);
      throw StateError(action);
    }

    final runner = AccountSynchronizationService(
      accounts: accounts,
      database: db,
      authorization: auth,
      activity: activity,
      gate: const InProcessAccountGate(),
      coordinator: AccountSyncCoordinator(),
      allowGoogle: BuildConfig.forAndroid().googleSetupAvailable,
      refreshDeviceCalendars: service.refresh,
      requireNetwork: () => forbidden('network'),
      webCalService: () => forbidden('subscription'),
      davEngine: (id) => forbidden('dav'),
      tasksEngine: (id, provider) => forbidden('tasks'),
      calendarEngine: (id, provider) => forbidden('calendar'),
      loadDavCreationNotices: (id, errors) => forbidden('notices'),
      discoverFederation: (id, full) => forbidden('federation'),
      onManualFailure: (id, error) async {},
      clearAccountFailure: (id) async {},
    ).operations;
    for (final migrate in [false, true]) {
      if (migrate) await auth.retireAndroidGoogleAccounts();
      for (final origin in SyncTrigger.values) {
        for (final scope in [
          accountSyncScope('legacy'),
          calendarSyncScope('legacy', 'cal'),
          taskListSyncScope('legacy', 'list'),
        ]) {
          final outcome = await runner.execute((
            scope: scope,
            origin: origin,
            strategy: SyncStrategy.fullRecovery,
          ));
          expect(outcome.disposition, SyncDisposition.disabled);
        }
      }
    }
    final source = await enable();
    final outcome = await runner.execute((
      scope: accountSyncScope(source.accountId),
      origin: SyncTrigger.background,
      strategy: SyncStrategy.ordinary,
    ));
    expect(outcome.disposition, SyncDisposition.completed);
    expect(unexpected, isEmpty);
    expect(calls, isEmpty);
  });
  test('a retired Google occurrence exports from cache without offering online series export', () async {
    await accounts.upsertSignedInAccount(
      id: 'legacy',
      provider: BusyProvider.google,
      grantedScopes: '',
      providerAccountId: 'subject',
    );
    await db
        .into(db.calendarSources)
        .insert(
          CalendarSourcesCompanion.insert(
            id: 'legacy-source',
            accountId: 'legacy',
            provider: 'google',
            providerCalendarId: 'primary',
            summary: 'Cached',
            createdAtLocal: 1,
            updatedAtLocal: 1,
          ),
        );
    await db
        .into(db.calendarEvents)
        .insert(
          CalendarEventsCompanion.insert(
            id: 'legacy-occurrence',
            accountId: 'legacy',
            provider: 'google',
            calendarSourceId: 'legacy-source',
            providerCalendarId: 'primary',
            providerEventId: 'occurrence',
            providerRecurringEventId: const Value('series'),
            title: 'Cached occurrence',
            allDay: const Value(true),
            startDate: const Value('2026-03-08'),
            endDate: const Value('2026-03-09'),
            createdAtLocal: 1,
            updatedAtLocal: 1,
          ),
        );
    await AuthorizationPersistence(
      database: db,
      secrets: InMemorySecretStore(),
    ).retireAndroidGoogleAccounts();
    final container = ProviderContainer(
      overrides: [
        buildConfigProvider.overrideWithValue(BuildConfig.forAndroid()),
        calendarRepositoryProvider.overrideWithValue(
          CalendarRepository(database: db),
        ),
        retryingHttpClientProvider.overrideWith(
          (_) => fail('Unexpected transport'),
        ),
      ],
    );
    addTearDown(container.dispose);
    final item = (await ScheduleRepository(db).listItems(
      range: ScheduleRange.day(DateTime(2026, 3, 8)),
    )).whereType<CalendarScheduleItem>().single;
    expect(item.capabilities.canEdit, isFalse);
    final export = await container
        .read(scheduleExportProvider)
        .prepare(
          item,
          chooseSeries: () => fail('Unexpected online export prompt'),
        );
    expect(export, contains('SUMMARY:Cached occurrence'));
    expect(export, contains('DTEND;VALUE=DATE:20260309'));
  });
  test('retirement preserves identity and unsent mutations across repeated startup', () async {
    final auth = AuthorizationPersistence(
      database: db,
      secrets: InMemorySecretStore(),
    );
    await accounts.upsertSignedInAccount(
      id: 'legacy',
      provider: BusyProvider.google,
      providerAccountId: 'subject',
      grantedScopes: 'contacts.readonly',
    );
    for (final kind in ['task', 'event']) {
      await db
          .into(db.pendingOps)
          .insert(
            PendingOpsCompanion.insert(
              id: kind,
              accountId: 'legacy',
              entityType: kind,
              operation: 'create',
              requestJson: '{"title":"unsent"}',
              createdAtUtc: '2026-01-01',
              updatedAtUtc: '2026-01-01',
            ),
          );
    }
    await auth.retireAndroidGoogleAccounts();
    await auth.retireAndroidGoogleAccounts();
    final account = (await db.select(db.accounts).getSingle());
    expect(account.authState, 'retired');
    expect(account.providerAccountId, 'subject');
    expect((await accounts.listVisibleAccounts()).single.id, 'legacy');
    expect(await db.select(db.pendingOps).get(), hasLength(2));
    await enable();
    expect(calls, isEmpty);
    expect(await db.select(db.pendingOps).get(), hasLength(2));
  });
}
