import 'dart:io';

import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/db/native_database_connection.dart';
import 'package:busymax/src/features/task_lists/data/task_lists_repository.dart';
import 'package:busymax/src/features/tasks/data/tasks_repository.dart';
import 'package:busymax/src/features/tasks/domain/task_remote_models.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;

import '../support/persistence_test_directory.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await database.close();
  });

  for (final failurePoint in ['transition', 'indexes', 'version']) {
    test(
      'supported migration rolls back and reopens after $failurePoint failure',
      () async {
        await database.close();
        final fixture = await _openSchema5Fixture(failurePoint: failurePoint);
        database = fixture.database;
        final file = File('${fixture.directory.path}/busymax.sqlite');
        await expectLater(
          database.customSelect('PRAGMA user_version').get(),
          throwsStateError,
        );
        await database.close();
        final raw = sqlite3.sqlite3.open(file.path);
        try {
          expect(raw.select('PRAGMA user_version').single.values.single, 5);
          expect(
            raw.select('SELECT count(*) AS n FROM accounts').single['n'],
            2,
          );
          expect(
            raw.select('SELECT count(*) AS n FROM pending_ops').single['n'],
            3,
          );
          expect(
            raw.select(
              "SELECT name FROM sqlite_master WHERE name = 'o_auth_transition_accounts'",
            ),
            isEmpty,
          );
          expect(raw.select('PRAGMA foreign_key_check'), isEmpty);
        } finally {
          raw.close();
        }
        database = AppDatabase(NativeDatabase(file));
        expect(
          (await database.customSelect('PRAGMA user_version').getSingle())
              .read<int>('user_version'),
          latestSchemaVersion,
        );
        expect(
          await database.select(database.oAuthTransitionAccounts).get(),
          hasLength(2),
        );
        expect(await database.select(database.pendingOps).get(), hasLength(3));
        expect(
          await database.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
        expect(
          (await database.customSelect('PRAGMA foreign_keys').getSingle())
              .read<int>('foreign_keys'),
          1,
        );
        expect(
          await database
              .customSelect(
                "SELECT name FROM sqlite_master WHERE type = 'trigger'",
              )
              .get(),
          isNotEmpty,
        );
        await database.close();
        await fixture.directory.delete(recursive: true);
        database = AppDatabase.memoryForTests();
      },
    );
  }

  test(
    'interruption after migration commit reopens without repeating the upgrade',
    () async {
      await database.close();
      final fixture = await _openSchema5Fixture(failurePoint: 'after_commit');
      database = fixture.database;
      await expectLater(
        database.customSelect('SELECT 1').get(),
        throwsStateError,
      );
      await database.close();
      final file = File('${fixture.directory.path}/busymax.sqlite');
      final raw = sqlite3.sqlite3.open(file.path);
      try {
        expect(
          raw.select('PRAGMA user_version').single.values.single,
          latestSchemaVersion,
        );
        expect(
          raw.select('SELECT account_id FROM o_auth_transition_accounts'),
          hasLength(2),
        );
        expect(raw.select('PRAGMA foreign_key_check'), isEmpty);
      } finally {
        raw.close();
      }
      database = AppDatabase(NativeDatabase(file));
      expect(await database.select(database.accounts).get(), hasLength(2));
      expect(await database.select(database.pendingOps).get(), hasLength(3));
      expect(
        await database.select(database.oAuthTransitionAccounts).get(),
        hasLength(2),
      );
      await database.close();
      await fixture.directory.delete(recursive: true);
      database = AppDatabase.memoryForTests();
    },
  );

  test('opens the latest schema and creates required indexes', () async {
    final version = await database
        .customSelect('PRAGMA user_version')
        .getSingle();
    final indexes = await database
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND name LIKE 'idx_%' ORDER BY name",
        )
        .get();

    final taskColumns = await database
        .customSelect('PRAGMA table_info(tasks)')
        .get();
    final accountColumns = await database
        .customSelect('PRAGMA table_info(accounts)')
        .get();
    final calendarSourceColumns = await database
        .customSelect('PRAGMA table_info(calendar_sources)')
        .get();
    final taskListColumns = await database
        .customSelect('PRAGMA table_info(task_lists)')
        .get();
    final webCalColumns = await database
        .customSelect('PRAGMA table_info(web_cal_subscriptions)')
        .get();

    expect(version.data['user_version'], latestSchemaVersion);
    expect(
      accountColumns.map((row) => row.read<String>('name')),
      contains('task_import_incomplete'),
    );
    expect(
      taskColumns.map((row) => row.read<String>('name')),
      contains('microsoft_checklist_items_json'),
    );
    expect(
      calendarSourceColumns.map((row) => row.read<String>('name')),
      contains('reminders_enabled'),
    );
    expect(
      taskListColumns.map((row) => row.read<String>('name')),
      contains('reminders_enabled'),
    );
    expect(
      webCalColumns.map((row) => row.read<String>('name')),
      containsAll(['projection_range_start_utc', 'projection_range_end_utc']),
    );
    expect(indexes.map((row) => row.data['name']).toSet(), {
      'idx_accounts_provider',
      'idx_accounts_remote_identity',
      'idx_dav_creation_pending_name',
      'idx_dav_collections_href',
      'idx_dav_collections_sync',
      'idx_dav_objects_href',
      'idx_dav_objects_projection',
      'idx_dav_components_logical_key',
      'idx_dav_journals_collection_date',
      'idx_dav_journals_object',
      'idx_dav_components_uid',
      'idx_task_lists_account_title',
      'idx_task_lists_dirty',
      'idx_task_lists_dav_collection',
      'idx_tasks_parent_uid',
      'idx_tasks_ical_uid',
      'idx_tasks_account_task',
      'idx_tasks_dirty',
      'idx_tasks_missing_title_key',
      'idx_tasks_list_order',
      'idx_tasks_status_due',
      'idx_tasks_updated',
      'idx_tasks_dav_component',
      'idx_calendar_events_dirty',
      'idx_calendar_events_provider_id',
      'idx_calendar_events_range',
      'idx_calendar_events_schedule',
      'idx_calendar_events_dav_occurrence',
      'idx_calendar_sources_provider_id',
      'idx_calendar_sources_visible',
      'idx_calendar_sources_dav_collection',
      'idx_sync_cursors_scope',
      'idx_pending_ops_dav_replay',
      'idx_notification_schedule_source',
      'idx_notification_schedule_due',
      'idx_webcal_subscriptions_due',
    });
  });

  test('schema 31 task titles are backfilled and stay ordered on both native connections', () async {
    await database.close();
    final directory = await createPersistenceTestDirectory(
      'busymax-title-keys-',
    );
    addTearDown(() async {
      await database.close();
      database = AppDatabase(NativeDatabase.memory());
      await directory.delete(recursive: true);
    });
    final file = File('${directory.path}/busymax.sqlite');
    database = AppDatabase(NativeDatabase(file));
    await _insertAccount(database);
    await database.taskListsDao.upsertTaskList(_taskList(id: 'list-1'));
    await database.tasksDao.upsertTask(
      _task(id: 'old', title: 'ÉCOLE', position: '1'),
    );
    await database.close();
    final old = sqlite3.sqlite3.open(file.path);
    try {
      old.execute('DROP INDEX idx_tasks_missing_title_key');
      old.execute('ALTER TABLE tasks DROP COLUMN title_sort_key');
      old.execute('PRAGMA user_version = 31');
    } finally {
      old.close();
    }

    database = AppDatabase(await openNativeDatabase(file, android: false));
    final original = await database.select(database.tasks).getSingle();
    expect(original.title, 'ÉCOLE');
    expect(original.titleSortKey, isNotEmpty);
    await database.close();

    database = AppDatabase(await openNativeDatabase(file, android: true));
    await database.tasksDao.upsertTask(
      _task(id: 'new', title: 'école', position: '2'),
    );
    final rows = await database.select(database.tasks).get();
    expect(rows, hasLength(2));
    for (final row in rows) {
      expect(row.titleSortKey, original.titleSortKey);
    }
    await database.tasksDao.upsertTask(
      _task(id: 'old', title: '予定', position: '1'),
    );
    final renamed = await (database.select(
      database.tasks,
    )..where((t) => t.id.equals('old'))).getSingle();
    expect(renamed.titleSortKey, isNotEmpty);
    expect(renamed.titleSortKey, isNot(original.titleSortKey));
  });

  test(
    'schema 30 databases gain scoped reminder and hierarchy indexes',
    () async {
      await database.close();
      final directory = await createPersistenceTestDirectory(
        'busymax-indexes-',
      );
      addTearDown(() async {
        await database.close();
        database = AppDatabase(NativeDatabase.memory());
        await directory.delete(recursive: true);
      });
      final file = File('${directory.path}/busymax.sqlite');
      database = AppDatabase(NativeDatabase(file));
      await _insertAccount(database);
      const indexes = {
        'idx_tasks_account_task',
        'idx_notification_schedule_source',
        'idx_tasks_parent_uid',
        'idx_tasks_ical_uid',
      };
      for (final name in indexes) {
        await database.customStatement('DROP INDEX $name');
      }
      await database.customStatement('PRAGMA user_version = 30');
      await database.close();
      database = AppDatabase(NativeDatabase(file));
      final result = await database
          .customSelect("SELECT name FROM sqlite_master WHERE type='index'")
          .get();
      expect(
        result.map((row) => row.read<String>('name')),
        containsAll(indexes),
      );
      expect(
        (await database.select(database.accounts).getSingle()).id,
        'account',
      );
    },
  );

  test('schema 19 migration adds contacts without changing app data', () async {
    await database.close();
    final directory = await createPersistenceTestDirectory(
      'busymax-contacts-migration-',
    );
    addTearDown(() async {
      await database.close();
      database = AppDatabase(NativeDatabase.memory());
      await directory.delete(recursive: true);
    });
    final file = File('${directory.path}/busymax.sqlite');
    database = AppDatabase(NativeDatabase(file));
    await _insertAccount(database);
    for (final table in const <String>[
      'bm_contact_source_preferences',
      'bm_contact_drafts',
      'bm_contact_sync_states',
      'bm_contact_mutations',
      'bm_contact_records',
      'bm_contact_sources',
      'bm_contact_account_links',
      'bm_contact_accounts',
    ]) {
      await database.customStatement('DROP TABLE $table');
    }
    await database.customStatement('PRAGMA user_version = 19');
    await database.close();

    database = AppDatabase(NativeDatabase(file));
    final version = await database
        .customSelect('PRAGMA user_version')
        .getSingle();
    final contactTables = await database
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name LIKE 'bm_contact_%' ORDER BY name",
        )
        .get();

    expect(version.read<int>('user_version'), latestSchemaVersion);
    expect(
      (await database.select(database.accounts).getSingle()).id,
      'account',
    );
    expect(contactTables.map((row) => row.read<String>('name')).toSet(), {
      'bm_contact_account_links',
      'bm_contact_accounts',
      'bm_contact_drafts',
      'bm_contact_mutations',
      'bm_contact_records',
      'bm_contact_source_preferences',
      'bm_contact_sources',
      'bm_contact_sync_states',
    });
    expect(
      await database.customSelect('PRAGMA foreign_key_check').get(),
      isEmpty,
    );
  });

  test('reopens the current schema with coordinates, remembered provenance, and pending work', () async {
    await database.close();
    final directory = await createPersistenceTestDirectory(
      'busymax-schema14-location-',
    );
    addTearDown(() async {
      await database.close();
      database = AppDatabase(NativeDatabase.memory());
      await directory.delete(recursive: true);
    });
    final file = File('${directory.path}/busymax.sqlite');
    database = AppDatabase(NativeDatabase(file));
    await _insertAccount(database);
    await database
        .into(database.calendarSources)
        .insert(
          CalendarSourcesCompanion.insert(
            id: 'source',
            accountId: 'account',
            provider: 'google',
            providerCalendarId: 'calendar',
            summary: 'Calendar',
            createdAtLocal: 1,
            updatedAtLocal: 1,
          ),
        );
    await database
        .into(database.calendarEvents)
        .insert(
          CalendarEventsCompanion.insert(
            id: 'event',
            accountId: 'account',
            calendarSourceId: 'source',
            provider: 'google',
            providerCalendarId: 'calendar',
            providerEventId: 'event',
            title: 'Located event',
            location: const Value('Harbour Centre'),
            locationLatitude: const Value(49.2827),
            locationLongitude: const Value(-123.1207),
            rawJson: const Value('{}'),
            createdAtLocal: 1,
            updatedAtLocal: 2,
          ),
        );
    await database
        .into(database.locationResolutions)
        .insert(
          LocationResolutionsCompanion.insert(
            kind: 'event',
            accountId: 'account',
            sourceId: 'source',
            itemId: 'event',
            locationText: 'Harbour Centre',
            label: 'Harbour Centre',
            latitude: 49.2827,
            longitude: -123.1207,
            source: 'legacy-provider',
            attribution: 'Existing provenance',
          ),
        );
    await database
        .into(database.pendingOps)
        .insert(_pendingOp(id: 'pending', createdAtUtc: _now));
    await database.customStatement('DROP TABLE creation_receipts');
    await database.customStatement('PRAGMA user_version = 25');
    await database.close();

    database = AppDatabase(NativeDatabase(file));
    expect(await database.select(database.creationReceipts).get(), isEmpty);
    await database.close();

    database = AppDatabase(NativeDatabase(file));
    final version = await database
        .customSelect('PRAGMA user_version')
        .getSingle();
    final event = await database.select(database.calendarEvents).getSingle();
    final remembered = await database
        .select(database.locationResolutions)
        .getSingle();

    expect(latestSchemaVersion, 32);
    expect(version.read<int>('user_version'), latestSchemaVersion);
    expect(event.locationLatitude, 49.2827);
    expect(event.locationLongitude, -123.1207);
    expect(remembered.source, 'legacy-provider');
    expect(remembered.attribution, 'Existing provenance');
    expect(
      (await database.select(database.pendingOps).getSingle()).id,
      'pending',
    );
  });

  test('schema 20 upgrade preserves delivered identity for native cleanup', () async {
    await database.close();
    final directory = await createPersistenceTestDirectory(
      'busymax-notification-v20-',
    );
    addTearDown(() async {
      await database.close();
      database = AppDatabase(NativeDatabase.memory());
      await directory.delete(recursive: true);
    });
    final file = File('${directory.path}/busymax.sqlite');
    database = AppDatabase(NativeDatabase(file));
    await _insertAccount(database);
    await database
        .into(database.notificationSchedule)
        .insert(
          NotificationScheduleCompanion.insert(
            id: 'reminder',
            accountId: 'account',
            sourceType: 'task',
            sourceId: 'task',
            generation: const Value('delivered-generation'),
            scheduledAtUtc: 100,
            sentAtUtc: const Value(101),
            title: 'Existing reminder',
            createdAtLocal: 1,
            updatedAtLocal: 2,
          ),
        );
    await database
        .into(database.androidNotificationMappings)
        .insert(
          AndroidNotificationMappingsCompanion.insert(
            scheduleId: 'reminder',
            generation: 'delivered-generation',
            platformId: 123,
            scheduledAtUtc: 100,
            updatedAtUtc: 101,
          ),
        );
    await database.close();
    final raw = sqlite3.sqlite3.open(file.path);
    try {
      raw.execute('DROP TABLE notification_issues');
      raw.execute('DROP TABLE daily_summary_history');
      for (final column in [
        'expires_at_utc',
        'expired_at_utc',
        'deferred_until_utc',
        'sent_private',
      ]) {
        raw.execute('ALTER TABLE notification_schedule DROP COLUMN $column');
      }
      raw.execute(
        'ALTER TABLE android_notification_mappings RENAME TO mapping_copy',
      );
      raw.execute('''CREATE TABLE android_notification_mappings (
        schedule_id TEXT NOT NULL PRIMARY KEY REFERENCES notification_schedule(id) ON DELETE CASCADE,
        generation TEXT NOT NULL, platform_id INTEGER NOT NULL UNIQUE,
        scheduled_at_utc INTEGER NOT NULL, state TEXT NOT NULL DEFAULT 'scheduled',
        updated_at_utc INTEGER NOT NULL)''');
      raw.execute(
        'INSERT INTO android_notification_mappings SELECT * FROM mapping_copy',
      );
      raw.execute('DROP TABLE mapping_copy');
      raw.execute('PRAGMA user_version = 20');
    } finally {
      raw.close();
    }
    database = AppDatabase(NativeDatabase(file));
    final reminder = await database
        .select(database.notificationSchedule)
        .getSingle();
    expect(reminder.generation, 'delivered-generation');
    expect(reminder.sentAtUtc, 101);
    expect(reminder.sentPrivate, isFalse);
    expect(reminder.expiredAtUtc, null);
    expect(await database.select(database.notificationIssues).get(), isEmpty);
    expect(await database.select(database.dailySummaryHistory).get(), isEmpty);
    await (database.delete(
      database.accounts,
    )..where((row) => row.id.equals('account'))).go();
    expect(await database.select(database.notificationSchedule).get(), isEmpty);
    // Cancellation can still address the native post after source/account cascade.
    expect(
      (await database.select(database.androidNotificationMappings).getSingle())
          .platformId,
      123,
    );
    expect(
      await database.customSelect('PRAGMA foreign_key_check').get(),
      isEmpty,
    );
  });

  test('schema 14 migration preserves actionable legacy reminders', () async {
    await database.close();
    final directory = await createPersistenceTestDirectory(
      'busymax-reminder-migration-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/busymax.sqlite');
    database = AppDatabase(NativeDatabase(file));
    await _insertAccount(database);
    await database
        .into(database.notificationSchedule)
        .insert(
          NotificationScheduleCompanion.insert(
            id: 'reminder',
            accountId: 'account',
            sourceType: 'task',
            sourceId: 'task',
            scheduledAtUtc: 100,
            title: 'Reminder',
            sentAtUtc: const Value(101),
            createdAtLocal: 1,
            updatedAtLocal: 2,
          ),
        );
    await database.close();
    final raw = sqlite3.sqlite3.open(file.path);
    try {
      raw.execute('ALTER TABLE notification_schedule DROP COLUMN generation');
      raw.execute('PRAGMA user_version = 14');
    } finally {
      raw.close();
    }
    database = AppDatabase(NativeDatabase(file));
    final row = await database
        .select(database.notificationSchedule)
        .getSingle();
    expect(row.generation, 'legacy');
    expect(row.id, 'reminder');
    expect(row.sentAtUtc, 101);
    expect(row.scheduledAtUtc, 100);
    expect(
      (await database.select(database.accounts).getSingle())
          .taskImportIncomplete,
      isFalse,
    );
    expect(
      (await database.customSelect('PRAGMA user_version').getSingle())
          .read<int>('user_version'),
      latestSchemaVersion,
    );
    expect(
      await database.customSelect('PRAGMA foreign_key_check').get(),
      isEmpty,
    );
    await database.close();
    database = AppDatabase(NativeDatabase.memory());
  });

  test('schema 15 migration adds the durable task-import guard', () async {
    await database.close();
    final directory = await createPersistenceTestDirectory(
      'busymax-task-import-migration-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/busymax.sqlite');
    database = AppDatabase(NativeDatabase(file));
    await _insertAccount(database);
    await database.close();

    final raw = sqlite3.sqlite3.open(file.path);
    try {
      raw.execute('ALTER TABLE accounts DROP COLUMN task_import_incomplete');
      raw.execute('PRAGMA user_version = 15');
    } finally {
      raw.close();
    }

    database = AppDatabase(NativeDatabase(file));
    final account = await database.select(database.accounts).getSingle();
    expect(account.taskImportIncomplete, isFalse);
    expect(
      (await database.customSelect('PRAGMA user_version').getSingle())
          .read<int>('user_version'),
      latestSchemaVersion,
    );

    await database.close();
    database = AppDatabase(NativeDatabase.memory());
  });

  test('schema 10 migration preserves accounts and enables WebCal', () async {
    await database.close();
    final tempDir = await createPersistenceTestDirectory(
      'busymax-db-v10-test-',
    );
    final file = File('${tempDir.path}/busymax.sqlite');
    final schemaTenDatabase = AppDatabase(NativeDatabase(file));
    await _insertAccount(schemaTenDatabase);
    await schemaTenDatabase.close();

    final raw = sqlite3.sqlite3.open(file.path);
    try {
      raw.execute('DROP TABLE ical_import_receipts');
      raw.execute('DROP TABLE web_cal_subscriptions');
      raw.execute('PRAGMA user_version = 10');
    } finally {
      raw.close();
    }

    database = AppDatabase(NativeDatabase(file));
    final existing = await (database.select(
      database.accounts,
    )..where((row) => row.id.equals('account'))).getSingle();
    expect(existing.provider, 'google');
    expect(
      (await database.customSelect('PRAGMA user_version').getSingle())
          .read<int>('user_version'),
      latestSchemaVersion,
    );

    await database
        .into(database.accounts)
        .insert(
          AccountsCompanion.insert(
            id: 'webcal-account-subscription',
            provider: 'webcal',
            authority: 'https://calendar.example.test',
            providerAccountId: 'fingerprint',
            credentialKind: 'webcal_subscription',
            authState: const Value('signed_in'),
            calendarsEnabled: const Value(true),
            tasksEnabled: const Value(false),
            grantedScopes: const Value(''),
            createdAtUtc: _now,
            updatedAtUtc: _now,
          ),
        );
    expect(
      await database.customSelect('PRAGMA foreign_key_check').get(),
      isEmpty,
    );

    await database.close();
    database = AppDatabase(NativeDatabase.memory());
    await tempDir.delete(recursive: true);
  });

  test(
    'schema 13 migration reprojects coordinates without changing pending work',
    () async {
      await database.close();
      final directory = await createPersistenceTestDirectory('busymax-db-v13-');
      final file = File('${directory.path}/busymax.sqlite');
      database = AppDatabase(NativeDatabase(file));
      await _insertAccount(database);
      await database.into(database.taskLists).insert(_taskList(id: 'list-1'));
      await database
          .into(database.davCollections)
          .insert(
            DavCollectionsCompanion.insert(
              id: 'dav',
              accountId: 'account',
              hrefKey: '/tasks/',
              requestUri: 'https://example.test/tasks/',
              displayName: 'Tasks',
              createdAtUtc: _now,
              updatedAtUtc: _now,
            ),
          );
      await database
          .into(database.davObjects)
          .insert(
            DavObjectsCompanion.insert(
              id: 'todo',
              accountId: 'account',
              collectionId: 'dav',
              hrefKey: '/tasks/todo.ics',
              requestUri: 'https://example.test/tasks/todo.ics',
              rawIcsBody:
                  'BEGIN:VCALENDAR\r\nVERSION:2.0\r\n'
                  'BEGIN:VTODO\r\nUID:task\r\nGEO:49.2;-123.1\r\nEND:VTODO\r\n'
                  'END:VCALENDAR\r\n',
              rawBodyHash: 'hash',
              firstSeenAtUtc: _now,
              lastFetchedAtUtc: _now,
              lastChangedAtUtc: _now,
            ),
          );
      await database
          .into(database.tasks)
          .insert(
            _task(id: 'task', position: '1').copyWith(
              davObjectId: const Value('todo'),
              icalUid: const Value('task'),
            ),
          );
      await database
          .into(database.pendingOps)
          .insert(_pendingOp(id: 'pending', createdAtUtc: _now));
      await database
          .into(database.calendarSources)
          .insert(
            CalendarSourcesCompanion.insert(
              id: 'source',
              accountId: 'account',
              provider: 'microsoft',
              providerCalendarId: 'calendar',
              summary: 'Calendar',
              createdAtLocal: 1,
              updatedAtLocal: 1,
            ),
          );
      await database
          .into(database.calendarEvents)
          .insert(
            CalendarEventsCompanion.insert(
              id: 'event',
              accountId: 'account',
              calendarSourceId: 'source',
              provider: 'microsoft',
              providerCalendarId: 'calendar',
              providerEventId: 'event',
              title: 'Existing',
              location: const Value('Zero coordinates'),
              rawJson: const Value(
                '{"location":{"displayName":"Zero coordinates","coordinates":{"latitude":0,"longitude":0}}}',
              ),
              createdAtLocal: 1,
              updatedAtLocal: 2,
              syncStatus: const Value('pending'),
            ),
          );
      await database
          .into(database.calendarSources)
          .insert(
            CalendarSourcesCompanion.insert(
              id: 'feed',
              accountId: 'account',
              provider: 'webcal',
              providerCalendarId: 'feed',
              summary: 'Feed',
              createdAtLocal: 1,
              updatedAtLocal: 1,
            ),
          );
      const snapshot =
          'BEGIN:VCALENDAR\r\nVERSION:2.0\r\n'
          'BEGIN:VEVENT\r\nUID:one\r\nDTSTART:20260101T120000Z\r\nGEO:49.2;-123.1\r\nEND:VEVENT\r\n'
          'BEGIN:VEVENT\r\nUID:two\r\nDTSTART:20260102T120000Z\r\nGEO:0;1\r\nEND:VEVENT\r\n'
          'END:VCALENDAR\r\n';
      await database
          .into(database.webCalSubscriptions)
          .insert(
            WebCalSubscriptionsCompanion.insert(
              id: 'feed',
              accountId: 'account',
              calendarSourceId: 'feed',
              feedFingerprint: 'fixture',
              safeOrigin: 'https://example.test',
              snapshotIcsBody: snapshot,
              rawBodyHash: 'body',
              semanticHash: 'semantic',
              refreshMode: 'manual',
              nextRefreshAtUtc: _now,
              createdAtUtc: _now,
              updatedAtUtc: _now,
            ),
          );
      for (final uid in ['one', 'two', 'missing']) {
        await database
            .into(database.calendarEvents)
            .insert(
              CalendarEventsCompanion.insert(
                id: uid,
                accountId: 'account',
                calendarSourceId: 'feed',
                provider: 'webcal',
                providerCalendarId: 'feed',
                providerEventId: uid,
                icalUid: Value(uid),
                title: uid,
                createdAtLocal: 1,
                updatedAtLocal: 2,
              ),
            );
      }
      final pending = await database.select(database.pendingOps).getSingle();
      await database.close();
      final raw = sqlite3.sqlite3.open(file.path);
      try {
        for (final kind in ['event', 'task']) {
          for (final action in ['delete', 'invalidate', 'identity']) {
            raw.execute('DROP TRIGGER location_${kind}_$action');
          }
        }
        raw.execute('DROP TABLE location_resolutions');
        raw.execute('DROP INDEX idx_tasks_missing_title_key');
        raw.execute('ALTER TABLE tasks DROP COLUMN title_sort_key');
        for (final table in ['calendar_events', 'tasks']) {
          for (final name in ['location_latitude', 'location_longitude']) {
            raw.execute('ALTER TABLE $table DROP COLUMN $name');
          }
        }
        raw.execute('PRAGMA user_version = 13');
      } finally {
        raw.close();
      }
      database = AppDatabase(NativeDatabase(file));
      final events = {
        for (final row in await database.select(database.calendarEvents).get())
          row.id: row,
      };
      final event = events['event']!;
      expect(events['one']!.locationLatitude, 49.2);
      expect(events['one']!.locationLongitude, -123.1);
      expect(events['two']!.locationLatitude, 0);
      expect(events['two']!.locationLongitude, 1);
      expect(events['missing']!.locationLatitude, null);
      expect(
        (await database.select(database.webCalSubscriptions).getSingle())
            .snapshotIcsBody,
        snapshot,
      );
      expect(event.locationLatitude, 0);
      expect(event.locationLongitude, 0);
      expect(event.updatedAtLocal, 2);
      expect(event.syncStatus, 'pending');
      expect(await database.select(database.pendingOps).getSingle(), pending);
      expect(
        await database.select(database.locationResolutions).get(),
        isEmpty,
      );
      final task = await database.select(database.tasks).getSingle();
      expect(task.locationLatitude, 49.2);
      expect(task.locationLongitude, -123.1);
      expect(
        await database.customSelect('PRAGMA foreign_key_check').get(),
        isEmpty,
      );
      await database.close();
      database = AppDatabase(NativeDatabase.memory());
      await directory.delete(recursive: true);
    },
  );

  test(
    'schema 29 upgrade preserves tasks and requires a fresh list snapshot',
    () async {
      await database.close();
      final directory = await createPersistenceTestDirectory('busymax-db-v29-');
      final file = File('${directory.path}/busymax.sqlite');
      database = AppDatabase(NativeDatabase(file));
      await _insertAccount(database);
      await database.taskListsDao.upsertTaskList(_taskList(id: 'list-1'));
      await database.tasksDao.upsertTask(_task(id: 'visible', position: '1'));
      await database.tasksDao.upsertTask(
        _task(
          id: 'missing',
          position: '2',
        ).copyWith(serverMissing: const Value(true)),
      );
      await database.customStatement(
        'ALTER TABLE task_lists DROP COLUMN has_task_snapshot',
      );
      await database.customStatement('PRAGMA user_version = 29');
      await database.close();

      database = AppDatabase(NativeDatabase(file));
      final list = await database.select(database.taskLists).getSingle();
      expect(list.hasTaskSnapshot, isFalse);
      final tasks = await database.tasksDao.listTasks('account', list.id);
      expect(
        {for (final task in tasks) task.id: task.serverMissing},
        {'visible': false, 'missing': true},
      );
      await database.close();
      database = AppDatabase(NativeDatabase.memory());
      await directory.delete(recursive: true);
    },
  );

  test(
    'schema 11 migration enables task-list reminders without data loss',
    () async {
      await database.close();
      final tempDir = await createPersistenceTestDirectory(
        'busymax-db-v11-test-',
      );
      final file = File('${tempDir.path}/busymax.sqlite');
      final schemaElevenDatabase = AppDatabase(NativeDatabase(file));
      await _insertAccount(schemaElevenDatabase);
      await schemaElevenDatabase.taskListsDao.upsertTaskList(
        _taskList(id: 'list-1', title: 'Existing list'),
      );
      await schemaElevenDatabase.close();

      final raw = sqlite3.sqlite3.open(file.path);
      try {
        raw.execute('ALTER TABLE task_lists DROP COLUMN reminders_enabled');
        raw.execute('PRAGMA user_version = 11');
      } finally {
        raw.close();
      }

      database = AppDatabase(NativeDatabase(file));
      final version = await database
          .customSelect('PRAGMA user_version')
          .getSingle();
      final list = await (database.select(
        database.taskLists,
      )..where((row) => row.id.equals('list-1'))).getSingle();

      expect(version.read<int>('user_version'), latestSchemaVersion);
      expect(list.title, 'Existing list');
      expect(list.remindersEnabled, isTrue);
      expect(
        await database.customSelect('PRAGMA foreign_key_check').get(),
        isEmpty,
      );

      await database.close();
      database = AppDatabase(NativeDatabase.memory());
      await tempDir.delete(recursive: true);
    },
  );

  test(
    'schema 12 migration adds WebCal coverage and account pair constraints',
    () async {
      await database.close();
      final tempDir = await createPersistenceTestDirectory(
        'busymax-db-v12-test-',
      );
      final file = File('${tempDir.path}/busymax.sqlite');
      final schemaTwelveDatabase = AppDatabase(NativeDatabase(file));
      await _insertAccount(schemaTwelveDatabase);
      await schemaTwelveDatabase.close();

      final raw = sqlite3.sqlite3.open(file.path);
      try {
        raw.execute(
          'ALTER TABLE web_cal_subscriptions '
          'DROP COLUMN projection_range_start_utc',
        );
        raw.execute(
          'ALTER TABLE web_cal_subscriptions '
          'DROP COLUMN projection_range_end_utc',
        );
        _removeProviderCredentialPairConstraint(raw);
        raw.execute('PRAGMA user_version = 12');
      } finally {
        raw.close();
      }

      database = AppDatabase(NativeDatabase(file));
      final columns = await database
          .customSelect('PRAGMA table_info(web_cal_subscriptions)')
          .get();
      expect(
        (await database.customSelect('PRAGMA user_version').getSingle())
            .read<int>('user_version'),
        latestSchemaVersion,
      );
      expect(
        columns.map((row) => row.read<String>('name')),
        containsAll(['projection_range_start_utc', 'projection_range_end_utc']),
      );
      await expectLater(
        database
            .into(database.accounts)
            .insert(
              AccountsCompanion.insert(
                id: 'invalid-pair',
                provider: 'google',
                authority: 'https://accounts.google.com',
                providerAccountId: 'invalid',
                credentialKind: 'webcal_subscription',
                createdAtUtc: _now,
                updatedAtUtc: _now,
              ),
            ),
        throwsA(anything),
      );
      expect(
        await database.customSelect('PRAGMA foreign_key_check').get(),
        isEmpty,
      );

      await database.close();
      database = AppDatabase(NativeDatabase.memory());
      await tempDir.delete(recursive: true);
    },
  );

  test(
    'schema 12 migration rejects a corrupt provider credential pair',
    () async {
      await database.close();
      final tempDir = await createPersistenceTestDirectory(
        'busymax-db-v12-corrupt-test-',
      );
      final file = File('${tempDir.path}/busymax.sqlite');
      final schemaTwelveDatabase = AppDatabase(NativeDatabase(file));
      await _insertAccount(schemaTwelveDatabase);
      await schemaTwelveDatabase.close();

      final raw = sqlite3.sqlite3.open(file.path);
      try {
        raw.execute('PRAGMA ignore_check_constraints = ON');
        raw.execute(
          "UPDATE accounts SET credential_kind = 'webcal_subscription' "
          "WHERE id = 'account'",
        );
        raw.execute('PRAGMA user_version = 12');
      } finally {
        raw.close();
      }

      database = AppDatabase(NativeDatabase(file));
      await expectLater(
        database.customSelect('SELECT 1').get(),
        throwsA(
          isA<BusyMaxMigrationException>().having(
            (error) => error.code,
            'code',
            'account_identity_invariant_failed',
          ),
        ),
      );

      await database.close();
      database = AppDatabase(NativeDatabase.memory());
      await tempDir.delete(recursive: true);
    },
  );

  test(
    'schema 9 migration adds calendar ownership columns without data loss',
    () async {
      await database.close();
      final tempDir = await createPersistenceTestDirectory(
        'busymax-db-v9-test-',
      );
      final file = File('${tempDir.path}/busymax.sqlite');
      final schemaNineDatabase = AppDatabase(NativeDatabase(file));
      await _insertAccount(schemaNineDatabase);
      await schemaNineDatabase
          .into(schemaNineDatabase.calendarSources)
          .insert(
            CalendarSourcesCompanion.insert(
              id: 'calendar',
              accountId: 'account',
              provider: 'google',
              providerCalendarId: 'shared@example.com',
              summary: 'Shared calendar',
              createdAtLocal: 1,
              updatedAtLocal: 1,
            ),
          );
      await schemaNineDatabase.close();

      final raw = sqlite3.sqlite3.open(file.path);
      try {
        raw.execute('ALTER TABLE calendar_sources DROP COLUMN data_owner');
        raw.execute('ALTER TABLE calendar_sources DROP COLUMN is_removable');
        raw.execute('PRAGMA user_version = 9');
      } finally {
        raw.close();
      }

      database = AppDatabase(NativeDatabase(file));
      final version = await database
          .customSelect('PRAGMA user_version')
          .getSingle();
      final columns = await database
          .customSelect('PRAGMA table_info(calendar_sources)')
          .get();
      final source = await (database.select(
        database.calendarSources,
      )..where((row) => row.id.equals('calendar'))).getSingle();

      expect(version.read<int>('user_version'), latestSchemaVersion);
      expect(
        columns.map((row) => row.read<String>('name')),
        containsAll(['data_owner', 'is_removable']),
      );
      expect(source.summary, 'Shared calendar');
      expect(source.dataOwner, equals(null));
      expect(source.isRemovable, equals(null));
      expect(
        await database.customSelect('PRAGMA foreign_key_check').get(),
        isEmpty,
      );

      await database.close();
      database = AppDatabase(NativeDatabase.memory());
      await tempDir.delete(recursive: true);
    },
  );

  test('upserts task lists and preserves raw JSON', () async {
    await _insertAccount(database);

    await database.taskListsDao.upsertTaskList(
      _taskList(id: 'list-1', title: 'Inbox', rawJson: '{"unknown":1}'),
    );
    await database.taskListsDao.upsertTaskList(
      _taskList(id: 'list-1', title: 'Renamed', rawJson: '{"unknown":2}'),
    );

    final lists = await database.taskListsDao.listTaskLists('account');

    expect(lists, hasLength(1));
    expect(lists.single.title, 'Renamed');
    expect(lists.single.rawJson, '{"unknown":2}');
  });

  test(
    'upserts tasks and orders tree rows by opaque position string',
    () async {
      await _insertAccount(database);
      await database.taskListsDao.upsertTaskList(_taskList(id: 'list-1'));

      await database.tasksDao.upsertTask(
        _task(id: 'task-2', position: '2', title: 'Second'),
      );
      await database.tasksDao.upsertTask(
        _task(id: 'task-10', position: '10', title: 'Tenth'),
      );

      final tasks = await database.tasksDao.listTasks('account', 'list-1');

      expect(tasks.map((task) => task.id), ['task-10', 'task-2']);
      expect(tasks.first.rawJson, '{"id":"task-10"}');
    },
  );

  test(
    'cascade deletes task lists and tasks when account is deleted',
    () async {
      await _insertAccount(database);
      await database.taskListsDao.upsertTaskList(_taskList(id: 'list-1'));
      await database.tasksDao.upsertTask(_task(id: 'task-1', position: '1'));

      await (database.delete(
        database.accounts,
      )..where((row) => row.id.equals('account'))).go();

      expect(await database.taskListsDao.listTaskLists('account'), isEmpty);
      expect(await database.tasksDao.listTasks('account', 'list-1'), isEmpty);
    },
  );

  test(
    'pending ops are returned in replay order and respect backoff',
    () async {
      await _insertAccount(database);
      await database.pendingOpsDao.enqueue(
        _pendingOp(id: 'later', createdAtUtc: '2026-06-04T00:01:00.000Z'),
      );
      await database.pendingOpsDao.enqueue(
        _pendingOp(id: 'first', createdAtUtc: '2026-06-04T00:00:00.000Z'),
      );
      await database.pendingOpsDao.enqueue(
        _pendingOp(
          id: 'backoff',
          createdAtUtc: '2026-06-04T00:00:30.000Z',
          nextAttemptAtUtc: const Value('2026-06-04T00:10:00.000Z'),
        ),
      );

      final ops = await database.pendingOpsDao.pendingOpsForReplay(
        'account',
        DateTime.utc(2026, 6, 4, 0, 5),
      );

      expect(ops.map((op) => op.id), ['first', 'later']);
    },
  );

  test('Microsoft list and task fields survive DTO upsert', () async {
    await _insertAccount(database);

    await database.taskListsDao.upsertTaskList(
      taskListFromDto(
        'account',
        const TaskListDto(
          id: 'ms-list',
          title: 'Tasks',
          rawJson: {
            'id': 'ms-list',
            'displayName': 'Tasks',
            'wellknownListName': 'defaultList',
            'isOwner': true,
            'isShared': false,
          },
        ),
        _now,
      ),
    );
    await database.tasksDao.upsertTask(
      taskFromDto(
        'account',
        'ms-list',
        const TaskDto(
          id: 'ms-task',
          title: 'Task',
          status: 'completed',
          rawJson: {
            'id': 'ms-task',
            'title': 'Task',
            'status': 'completed',
            'dueDateTime': {
              'dateTime': '2026-06-06T14:30:00',
              'timeZone': 'America/Vancouver',
            },
            'reminderDateTime': {
              'dateTime': '2026-06-06T09:00:00',
              'timeZone': 'America/Vancouver',
            },
            'startDateTime': {
              'dateTime': '2026-06-06T08:00:00',
              'timeZone': 'America/Vancouver',
            },
            'completedDateTime': {
              'dateTime': '2026-06-06T15:45:00',
              'timeZone': 'America/Vancouver',
            },
            'isReminderOn': true,
            'recurrence': {
              'pattern': {'type': 'weekly', 'interval': 1},
              'range': {'type': 'noEnd', 'startDate': '2026-06-06'},
            },
            'importance': 'high',
            'categories': ['Important'],
            'hasAttachments': true,
            'body': {'content': '<p>Notes</p>', 'contentType': 'html'},
          },
        ),
        _now,
      ),
    );

    final list = (await database.taskListsDao.listTaskLists('account')).single;
    final task = (await database.tasksDao.listTasks(
      'account',
      'ms-list',
    )).single;

    expect(list.providerListKind, 'defaultList');
    expect(list.isOwner, isTrue);
    expect(list.isShared, isFalse);
    expect(task.providerStatus, 'completed');
    expect(task.dueUtc, '2026-06-06');
    expect(task.microsoftDueDateTime, '2026-06-06T14:30:00');
    expect(task.microsoftDueTimeZone, 'America/Vancouver');
    expect(task.microsoftStartDateTime, '2026-06-06T08:00:00');
    expect(task.microsoftStartTimeZone, 'America/Vancouver');
    expect(task.microsoftReminderDateTime, '2026-06-06T09:00:00');
    expect(task.microsoftReminderTimeZone, 'America/Vancouver');
    expect(task.microsoftCompletedDateTime, '2026-06-06T15:45:00');
    expect(task.microsoftCompletedTimeZone, 'America/Vancouver');
    expect(task.completedUtc, null);
    expect(task.microsoftIsReminderOn, isTrue);
    expect(task.recurrenceJson, contains('weekly'));
    expect(task.importance, 'high');
    expect(task.categoriesJson, contains('Important'));
    expect(task.hasAttachments, isTrue);
    expect(task.bodyContentType, 'html');
  });

  test(
    'production-like schema 5 fixture migrates both providers without loss',
    () async {
      await database.close();
      final fixture = await _openSchema5Fixture();
      database = fixture.database;

      final version = await database
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.read<int>('user_version'), latestSchemaVersion);

      final accounts = await database.select(database.accounts).get();
      expect(accounts, hasLength(2));
      expect(
        accounts
            .map(
              (account) => (
                account.provider,
                account.authority,
                account.providerAccountId,
                account.credentialKind,
              ),
            )
            .toSet(),
        {
          ('google', 'https://accounts.google.com', 'g-sub', 'oauth'),
          (
            'microsoft',
            'https://login.microsoftonline.com/tenant-a',
            'm-sub',
            'oauth',
          ),
        },
      );

      final tasks = await database.select(database.tasks).get();
      expect(tasks, hasLength(3));
      expect(tasks.every((task) => task.taskLocation == null), isTrue);
      expect(tasks.every((task) => task.taskUrl == null), isTrue);
      expect(tasks.every((task) => task.taskClassification == null), isTrue);
      expect(tasks.every((task) => task.taskPinned == null), isTrue);
      expect(tasks.every((task) => task.taskAlarmsJson == null), isTrue);
      expect(
        tasks.singleWhere((task) => task.id == 'g-child').parent,
        'g-parent',
      );
      expect(
        tasks.singleWhere((task) => task.id == 'm-recurring').recurrenceJson,
        contains('weekly'),
      );
      expect(await database.select(database.taskLists).get(), hasLength(2));

      final pendingOps = await database.select(database.pendingOps).get();
      expect(pendingOps.map((op) => op.operationType).toSet(), {
        'create',
        'update',
        'delete',
      });
      expect(
        pendingOps.singleWhere((op) => op.id == 'op-update').baselineRawJson,
        contains('Recurring task'),
      );

      final events = await database.select(database.calendarEvents).get();
      expect(events, hasLength(2));
      expect(
        events.singleWhere((event) => event.id == 'g-event').recurrenceJson,
        contains('RRULE:FREQ=WEEKLY'),
      );
      final calendarSources = await database
          .select(database.calendarSources)
          .get();
      expect(calendarSources, hasLength(2));
      expect(
        calendarSources.every((source) => source.remindersEnabled),
        isTrue,
      );

      final cursors = await database.select(database.syncCursors).get();
      expect(cursors, hasLength(2));
      expect(
        cursors
            .map((cursor) => (cursor.cursorKind, cursor.cursorValue))
            .toSet(),
        {
          ('google_sync_token', 'g-token'),
          ('microsoft_delta_link', 'https://graph.example/delta-2'),
        },
      );
      expect(
        await database
            .customSelect(
              "SELECT name FROM sqlite_master WHERE name = 'calendar_sync_states'",
            )
            .getSingleOrNull(),
        equals(null),
      );

      expect(await database.select(database.davCollections).get(), isEmpty);
      expect(await database.select(database.davObjects).get(), isEmpty);
      expect(
        await database.customSelect('PRAGMA foreign_key_check').get(),
        isEmpty,
      );
      final accountColumns = await database
          .customSelect('PRAGMA table_info(accounts)')
          .get();
      final providerColumn = accountColumns.singleWhere(
        (row) => row.read<String>('name') == 'provider',
      );
      expect(providerColumn.data['dflt_value'], equals(null));
      expect(providerColumn.read<int>('notnull'), 1);

      await database.close();
      database = AppDatabase(NativeDatabase.memory());
      await fixture.directory.delete(recursive: true);
    },
  );

  test('schema 5 migration rejects an unsupported provider value', () async {
    await database.close();
    final fixture = await _openSchema5Fixture(
      prepare: (raw) {
        raw.execute(
          "UPDATE accounts SET provider = 'unsupported' "
          "WHERE id = 'google:g-sub'",
        );
      },
    );
    database = fixture.database;

    await expectLater(
      database.customSelect('PRAGMA user_version').getSingle(),
      throwsA(
        isA<BusyMaxMigrationException>().having(
          (error) => error.code,
          'code',
          'unsupported_provider_value',
        ),
      ),
    );

    await database.close();
    database = AppDatabase(NativeDatabase.memory());
    await fixture.directory.delete(recursive: true);
  });

  test(
    'migration to v2 preserves pending ops with null baselineRawJson',
    () async {
      await database.close();

      final tempDir = await createPersistenceTestDirectory('busymax-db-test-');
      final file = File('${tempDir.path}/busymax.sqlite');
      final raw = sqlite3.sqlite3.open(file.path);
      try {
        raw.execute('''
        CREATE TABLE accounts (
          id TEXT NOT NULL PRIMARY KEY,
          display_name TEXT NULL,
          auth_state TEXT NOT NULL DEFAULT 'signed_out',
          granted_scopes TEXT NOT NULL DEFAULT '',
          created_at_utc TEXT NOT NULL,
          updated_at_utc TEXT NOT NULL,
          last_successful_sync_at_utc TEXT NULL,
          last_full_sync_at_utc TEXT NULL
        );
      ''');
        raw.execute('''
        CREATE TABLE pending_ops (
          id TEXT NOT NULL PRIMARY KEY,
          account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
          entity_type TEXT NOT NULL,
          operation TEXT NOT NULL,
          task_list_id TEXT NULL,
          task_id TEXT NULL,
          local_temp_id TEXT NULL,
          depends_on_op_id TEXT NULL,
          request_json TEXT NOT NULL,
          baseline_updated_utc TEXT NULL,
          attempt_count INTEGER NOT NULL DEFAULT 0,
          next_attempt_at_utc TEXT NULL,
          last_error_code TEXT NULL,
          last_error_message TEXT NULL,
          created_at_utc TEXT NOT NULL,
          updated_at_utc TEXT NOT NULL
        );
      ''');
        raw.execute(
          'INSERT INTO accounts (id, created_at_utc, updated_at_utc) '
          "VALUES ('account', '$_now', '$_now')",
        );
        raw.execute(
          'INSERT INTO pending_ops '
          '(id, account_id, entity_type, operation, request_json, '
          'created_at_utc, updated_at_utc) '
          "VALUES ('op-1', 'account', 'task', 'patch_task', '{}', "
          "'$_now', '$_now')",
        );
        raw.execute('PRAGMA user_version = 1');
      } finally {
        raw.close();
      }

      database = AppDatabase(NativeDatabase(file));
      final version = await database
          .customSelect('PRAGMA user_version')
          .getSingle();
      final op = await database.pendingOpsDao.getOp('op-1');

      expect(version.data['user_version'], latestSchemaVersion);
      expect(op, isNot(equals(null)));
      expect(op!.baselineRawJson, equals(null));

      await database.close();
      database = AppDatabase(NativeDatabase.memory());
      await tempDir.delete(recursive: true);
    },
  );
}

Future<void> _insertAccount(AppDatabase database) {
  return database
      .into(database.accounts)
      .insert(
        AccountsCompanion.insert(
          id: 'account',
          provider: 'google',
          authority: 'https://accounts.google.com',
          providerAccountId: 'google-account',
          credentialKind: 'oauth',
          createdAtUtc: _now,
          updatedAtUtc: _now,
        ),
      );
}

TaskListsCompanion _taskList({
  required String id,
  String title = 'Inbox',
  String rawJson = '{"id":"list-1"}',
}) {
  return TaskListsCompanion.insert(
    accountId: 'account',
    id: id,
    title: title,
    rawJson: rawJson,
    createdLocalAtUtc: _now,
    updatedLocalAtUtc: _now,
  );
}

TasksCompanion _task({
  required String id,
  required String position,
  String title = 'Task',
}) {
  return TasksCompanion.insert(
    accountId: 'account',
    taskListId: 'list-1',
    id: id,
    title: title,
    rawJson: '{"id":"$id"}',
    position: Value(position),
    createdLocalAtUtc: _now,
    updatedLocalAtUtc: _now,
  );
}

PendingOpsCompanion _pendingOp({
  required String id,
  required String createdAtUtc,
  Value<String?> nextAttemptAtUtc = const Value.absent(),
}) {
  return PendingOpsCompanion.insert(
    id: id,
    accountId: 'account',
    entityType: 'task',
    operation: 'patch_task',
    requestJson: '{}',
    createdAtUtc: createdAtUtc,
    updatedAtUtc: createdAtUtc,
    nextAttemptAtUtc: nextAttemptAtUtc,
  );
}

const _now = '2026-06-04T00:00:00.000Z';

void _removeProviderCredentialPairConstraint(sqlite3.Database database) {
  final sql =
      database
              .select(
                "SELECT sql FROM sqlite_schema WHERE type = 'table' AND name = 'accounts'",
              )
              .single['sql']
          as String;
  const marker =
      "CHECK ((provider IN ('google', 'microsoft') AND credential_kind = 'oauth')";
  final start = sql.indexOf(marker);
  if (start < 0) {
    throw StateError('Provider credential constraint fixture not found.');
  }

  var quoted = false;
  var depth = 0;
  var opened = false;
  int? end;
  for (var index = start; index < sql.length; index += 1) {
    final character = sql[index];
    if (character == "'") {
      if (quoted && index + 1 < sql.length && sql[index + 1] == "'") {
        index += 1;
      } else {
        quoted = !quoted;
      }
      continue;
    }
    if (quoted) continue;
    if (character == '(') {
      opened = true;
      depth += 1;
    } else if (character == ')') {
      depth -= 1;
      if (opened && depth == 0) {
        end = index + 1;
        break;
      }
    }
  }
  if (end == null) {
    throw StateError('Provider credential constraint fixture is malformed.');
  }

  var removalStart = start;
  while (removalStart > 0 &&
      (sql[removalStart - 1] == ' ' || sql[removalStart - 1] == '\n')) {
    removalStart -= 1;
  }
  if (removalStart > 0 && sql[removalStart - 1] == ',') {
    removalStart -= 1;
  }
  final legacySql = sql.replaceRange(removalStart, end, '');
  database.execute('PRAGMA writable_schema = ON');
  try {
    database.execute(
      "UPDATE sqlite_schema SET sql = ? WHERE type = 'table' AND name = 'accounts'",
      [legacySql],
    );
  } finally {
    database.execute('PRAGMA writable_schema = OFF');
  }
  final schemaVersion =
      database.select('PRAGMA schema_version').single.values.first as int;
  database.execute('PRAGMA schema_version = ${schemaVersion + 1}');
}

Future<({AppDatabase database, Directory directory})> _openSchema5Fixture({
  void Function(sqlite3.Database raw)? prepare,
  String? failurePoint,
}) async {
  final directory = await createPersistenceTestDirectory(
    'busymax-schema5-fixture-',
  );
  final file = File('${directory.path}/busymax.sqlite');
  final raw = sqlite3.sqlite3.open(file.path);
  try {
    raw.execute(
      File('test/fixtures/schema_v5_production_like.sql').readAsStringSync(),
    );
    prepare?.call(raw);
  } finally {
    raw.close();
  }
  final executor = NativeDatabase(file);
  return (
    database: failurePoint == null
        ? AppDatabase(executor)
        : _FailingMigrationDatabase(executor, failurePoint),
    directory: directory,
  );
}

class _FailingMigrationDatabase extends AppDatabase {
  _FailingMigrationDatabase(super.executor, this.point);
  final String point;
  bool populated = false;
  @override
  Future<void> customStatement(String statement, [List<Object?>? args]) async {
    if (point == 'after_commit' && statement == 'PRAGMA foreign_keys = ON') {
      throw StateError('injected before Drift advances the version');
    }
    if (point == 'indexes' && populated && statement.contains('CREATE INDEX')) {
      throw StateError('injected late migration failure');
    }
    if (point == 'version' && statement.contains('PRAGMA user_version =')) {
      throw StateError('injected version failure');
    }
    await super.customStatement(statement, args);
    if (statement.startsWith('INSERT INTO o_auth_transition_accounts')) {
      populated = true;
      if (point == 'transition') throw StateError('injected after population');
    }
  }
}
