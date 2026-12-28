import 'package:busymax/src/features/sync/sync_request.dart';
import 'package:busymax/src/features/notifications/notification_scheduler.dart';
import 'package:busymax/src/features/notifications/notification_schedule_service.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:busymax/src/app/app_settings.dart';
import 'package:busymax/src/features/accounts/data/accounts_repository.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/features/notifications/desktop_notification_service.dart';
import 'package:busymax/src/features/notifications/due_today_notification_scheduler.dart';
import 'package:busymax/src/features/sync/account_sync_operations.dart';
import 'package:busymax/src/features/sync/sync_engine.dart';
import 'package:busymax/src/features/tasks/data/tasks_repository.dart';
import 'package:busymax/src/features/task_lists/data/task_lists_repository.dart';
import 'package:busymax/src/features/tasks/domain/task_remote_client.dart';
import 'package:busymax/src/features/tasks/domain/task_remote_models.dart';
import 'package:busymax/src/features/tasks/domain/task_checklist_item.dart';

import '../../support/recording_notification_backend.dart';

import '../../support/persistence_test_directory.dart';

void main() {
  late AppDatabase database;
  late FakeTaskRemoteClient apiClient;
  Directory? databaseDirectory;

  setUp(() async {
    databaseDirectory = null;
    database = AppDatabase(NativeDatabase.memory());
    await _insertAccount(database);
    apiClient = FakeTaskRemoteClient();
  });

  tearDown(() async {
    await database.close();
    final directory = databaseDirectory;
    if (directory != null && await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  test('a repeated task page fails before reconciling unseen tasks', () async {
    await database.taskListsDao.upsertTaskList(_localTaskList('list-1'));
    await database.tasksDao.upsertTask(_localTask('cached'));
    apiClient.taskListsPages = [
      TaskListsPageDto(items: [_taskListDto('list-1')], rawJson: const {}),
    ];
    apiClient.taskPages['list-1'] = const [
      TasksPageDto(items: [], nextPageToken: 'again', rawJson: {}),
      TasksPageDto(items: [], nextPageToken: 'again', rawJson: {}),
      TasksPageDto(items: [], rawJson: {}),
    ];
    final engine = SyncEngine(
      database: database,
      apiClient: apiClient,
      accountId: 'account',
    );
    await expectLater(engine.fullSync(), throwsFormatException);
    expect(apiClient.taskPageTokens['list-1'], [null, 'again']);
    expect(
      (await database.select(database.tasks).getSingle()).serverMissing,
      isFalse,
    );
    expect(
      (await database.select(database.syncRuns).getSingle()).status,
      'failed',
    );
  });

  test(
    'targeted task snapshot isolates replay, lists, accounts and checkpoint',
    () async {
      final account = await database.select(database.accounts).getSingle();
      await database
          .into(database.accounts)
          .insert(
            account
                .toCompanion(false)
                .copyWith(
                  id: const Value('other'),
                  providerAccountId: const Value('other'),
                ),
          );
      await _insertSuccessfulRun(
        database,
        id: 'prior',
        startedAtUtc: '2026-06-04T00:10:00.000Z',
        finishedAtUtc: '2026-06-04T00:15:00.000Z',
      );
      await database.taskListsDao.upsertTaskList(
        _localTaskList('list-1')
            .copyWith(lastSyncedAtUtc: const Value('2026-06-04T00:16:00.000Z')),
      );
      await database.taskListsDao.upsertTaskList(_localTaskList('list-2'));
      await database.taskListsDao.upsertTaskList(
        _localTaskList('list-1').copyWith(accountId: const Value('other')),
      );
      await database.tasksDao.upsertTask(_localTask('absent'));
      await database.tasksDao.upsertTask(
        _localTask('unchanged', taskListId: 'list-2'),
      );
      await database.tasksDao.upsertTask(
        _localTask('older').copyWith(accountId: const Value('other')),
      );
      final pending = TasksRepository(
        database: database,
        accountId: 'account',
        nowUtc: () => DateTime.utc(2026, 6, 4),
      );
      await pending.createTask(
        'list-2',
        const TaskCreateInput(title: 'Unrelated queued task'),
      );
      final queued = await database.select(database.pendingOps).getSingle();
      apiClient.taskPages['list-1'] = [
        TasksPageDto(
          items: [_taskDto('older')],
          nextPageToken: 'next',
          rawJson: const {},
        ),
        TasksPageDto(items: [_taskDto('second')], rawJson: const {}),
        const TasksPageDto(items: [], rawJson: {}),
      ];
      apiClient.checklistPages['list-1/older'] = [
        const TaskChecklistItemsPageDto(
          items: [],
          nextPageToken: 'checklist-next',
          rawJson: {},
        ),
        const TaskChecklistItemsPageDto(items: [], rawJson: {}),
      ];
      final engine = SyncEngine(
        database: database,
        apiClient: apiClient,
        accountId: 'account',
        nowUtc: () => DateTime.utc(2026, 6, 4, 1),
      );
      expect(await engine.refreshList('list-1'), SyncDisposition.completed);
      expect(apiClient.listPageTokens, isEmpty);
      expect(apiClient.taskPageTokens, {
        'list-1': [null, 'next'],
      });
      expect(apiClient.checklistPageTokens['list-1/older'], [
        null,
        'checklist-next',
      ]);
      expect(apiClient.lastUpdatedMin, isNull);
      expect(await database.select(database.pendingOps).getSingle(), queued);
      expect(
        await database.syncRunsDao
            .latestSuccessfulRun('account')
            .then((row) => row?.id),
        'prior',
      );
      final target = await database.tasksDao.listTasks('account', 'list-1');
      expect(
        target.singleWhere((task) => task.id == 'absent').serverMissing,
        isTrue,
      );
      expect(
        target.where((task) => !task.serverMissing).map((task) => task.id),
        unorderedEquals(['older', 'second']),
      );
      expect(
        (await database.tasksDao.listTasks('other', 'list-1')).single.title,
        'Local task',
      );
      expect(
        (await database.tasksDao.listTasks(
          'account',
          'list-2',
        )).singleWhere((task) => task.id == 'unchanged').serverMissing,
        isFalse,
      );
      apiClient.taskListsPages = [
        TaskListsPageDto(
          items: [_taskListDto('list-1'), _taskListDto('list-2')],
          rawJson: const {},
        ),
      ];
      apiClient.taskPages['list-2'] = [
        TasksPageDto(items: [_taskDto('intervening')], rawJson: const {}),
      ];
      await engine.incrementalSync();
      expect(apiClient.lastUpdatedMin, DateTime.utc(2026, 6, 4, 0, 8));
      expect(
        (await database.tasksDao.listTasks(
          'account',
          'list-2',
        )).map((row) => row.id),
        contains('intervening'),
      );
    },
  );

  test('a failed later target page cannot reconcile missing tasks or sibling lists', () async {
    await database.taskListsDao.upsertTaskList(_localTaskList('list-1'));
    await database.taskListsDao.upsertTaskList(_localTaskList('list-2'));
    await database.tasksDao.upsertTask(_localTask('cached'));
    apiClient.taskPages['list-1'] = [
      TasksPageDto(
        items: [_taskDto('first')],
        nextPageToken: 'failed',
        rawJson: const {},
      ),
    ];
    apiClient.blockedTaskPageToken = 'failed';
    apiClient.blockedTaskPageError = StateError('synthetic late page failure');
    final engine = SyncEngine(
      database: database,
      apiClient: apiClient,
      accountId: 'account',
    );
    await expectLater(engine.refreshList('list-1'), throwsStateError);
    final tasks = await database.tasksDao.listTasks('account', 'list-1');
    expect(tasks.map((task) => task.id), unorderedEquals(['cached', 'first']));
    expect(tasks.every((task) => !task.serverMissing), isTrue);
    expect(
      (await database.taskListsDao.listTaskLists('account'))
          .every((row) => !row.serverMissing),
      isTrue,
    );
    expect(await database.select(database.syncRuns).get(), isEmpty);
  });

  for (final action in [
    'edit task',
    'delete task',
    'rename list',
    'delete list',
  ]) {
    test(
      'remote import serializes a concurrent $action through the real executor',
      () async {
        await database.close();
        final gate = _ImportInterleaving(
          action.contains('task') ? 'tasks' : 'task_lists',
        );
        database = AppDatabase(NativeDatabase.memory().interceptWith(gate));
        await _insertAccount(database);
        await database.taskListsDao.upsertTaskList(_localTaskList('list-1'));
        await database.tasksDao.upsertTask(_localTask('task-1'));
        apiClient.taskListsPages = [
          TaskListsPageDto(items: [_taskListDto('list-1')], rawJson: const {}),
        ];
        apiClient.taskPages['list-1'] = [
          TasksPageDto(
            items: [_taskDto('task-1', title: 'Remote')],
            rawJson: const {},
          ),
        ];
        gate.armed = true;
        final sync = SyncEngine(
          database: database,
          apiClient: apiClient,
          accountId: 'account',
        ).fullSync();
        await gate.beforeImport.future;
        final tasks = TasksRepository(database: database, accountId: 'account');
        final lists = TaskListsRepository(
          database: database,
          accountId: 'account',
        );
        final mutation = switch (action) {
          'edit task' => tasks.patchTask(
            'list-1',
            'task-1',
            const TaskPatchInput({'title': 'Local edit'}),
          ),
          'delete task' => tasks.deleteTask('list-1', 'task-1'),
          'rename list' => lists.renameTaskList('list-1', 'Local rename'),
          _ => lists.deleteTaskList('list-1'),
        };
        await gate.localAttempt.future;
        // Outside a transaction the local mutation can commit before the stale
        // import. Inside one, SQLite serializes it behind the paused import.
        if (!gate.importInTransaction) await mutation;
        gate.release.complete();
        await Future.wait([sync, mutation]);
        expect(await database.select(database.pendingOps).get(), hasLength(1));
        if (action.contains('task')) {
          final row = await database.select(database.tasks).getSingle();
          expect(row.localDirty, isTrue);
          expect(row.pendingDelete, action == 'delete task');
          if (action == 'edit task') expect(row.title, 'Local edit');
        } else {
          final row = await database.select(database.taskLists).getSingle();
          expect(row.localDirty, isTrue);
          expect(row.pendingDelete, action == 'delete list');
          if (action == 'rename list') expect(row.title, 'Local rename');
        }
      },
    );
  }

  for (final incremental in [false, true]) {
    for (final completed in [false, true]) {
      test(
        '${incremental ? 'incremental' : 'full'} task sync reconciles ${completed ? 'completion' : 'rescheduling'} before a later page fails',
        () async {
          final now = DateTime.utc(2026, 6, 4, 8);
          await database
              .update(database.accounts)
              .write(
                const AccountsCompanion(
                  provider: Value('microsoft'),
                  authState: Value('signed_in'),
                ),
              );
          await database.taskListsDao.upsertTaskList(_localTaskList('list-1'));
          await database.tasksDao.upsertTask(
            _localTask('task-1').copyWith(
              microsoftIsReminderOn: const Value(true),
              microsoftReminderDateTime: const Value('2026-06-04T09:00:00Z'),
              microsoftReminderTimeZone: const Value('UTC'),
            ),
          );
          await NotificationScheduleService(
            database: database,
            nowUtc: () => now,
          ).rebuildUpcomingTaskNotifications('account');
          expect(
            await database.select(database.notificationSchedule).get(),
            hasLength(1),
          );
          apiClient.taskListsPages = [
            TaskListsPageDto(
              items: [_taskListDto('list-1')],
              rawJson: const {},
            ),
          ];
          apiClient.taskPages['list-1'] = [
            TasksPageDto(
              items: [
                TaskDto(
                  id: 'task-1',
                  title: 'Changed',
                  status: completed ? 'completed' : 'needsAction',
                  rawJson: const {
                    'isReminderOn': true,
                    'reminderDateTime': {
                      'dateTime': '2026-06-04T11:00:00',
                      'timeZone': 'UTC',
                    },
                  },
                ),
              ],
              nextPageToken: 'fail',
              rawJson: const {},
            ),
          ];
          final failure = StateError('later page failed');
          apiClient.blockedTaskPageToken = 'fail';
          apiClient.blockedTaskPageError = failure;
          final engine = SyncEngine(
            database: database,
            apiClient: apiClient,
            accountId: 'account',
            nowUtc: () => now,
          );
          await expectLater(
            incremental ? engine.incrementalSync() : engine.fullSync(),
            throwsA(same(failure)),
          );
          final task = await database.select(database.tasks).getSingle();
          expect(task.title, 'Changed');
          expect(task.status, completed ? 'completed' : 'needsAction');
          final reminders = await database
              .select(database.notificationSchedule)
              .get();
          if (completed) {
            expect(reminders, isEmpty);
          } else {
            expect(
              reminders.single.scheduledAtUtc,
              DateTime.utc(2026, 6, 4, 11).millisecondsSinceEpoch,
            );
          }
          expect(
            (await database.select(database.syncRuns).get()).single.status,
            'failed',
          );
        },
      );
    }
  }

  for (final incremental in [false, true]) {
    for (final disabled in [false, true]) {
      test(
        'task reminder ${disabled ? 'disabled' : 'moved'} during pending ${incremental ? 'incremental' : 'full'} sync never fires at its former time',
        () async {
          var now = DateTime.utc(2026, 6, 4, 8);
          await database
              .update(database.accounts)
              .write(
                const AccountsCompanion(
                  provider: Value('microsoft'),
                  authState: Value('signed_in'),
                ),
              );
          await database.taskListsDao.upsertTaskList(_localTaskList('list-1'));
          await database.tasksDao.upsertTask(
            _localTask('task-1').copyWith(
              microsoftIsReminderOn: const Value(true),
              microsoftReminderDateTime: const Value('2026-06-04T09:00:00Z'),
              microsoftReminderTimeZone: const Value('UTC'),
            ),
          );
          await NotificationScheduleService(
            database: database,
            nowUtc: () => now,
          ).rebuildUpcomingTaskNotifications('account');
          apiClient.taskListsPages = [
            TaskListsPageDto(
              items: [_taskListDto('list-1')],
              rawJson: const {},
            ),
          ];
          apiClient.taskPages['list-1'] = [
            TasksPageDto(
              items: [
                TaskDto(
                  id: 'task-1',
                  title: 'Changed',
                  status: 'needsAction',
                  rawJson: {
                    'isReminderOn': !disabled,
                    'reminderDateTime': {
                      'dateTime': '2026-06-04T11:00:00',
                      'timeZone': 'UTC',
                    },
                  },
                ),
              ],
              nextPageToken: 'held',
              rawJson: const {},
            ),
          ];
          apiClient.blockedTaskPageToken = 'held';
          apiClient.blockedTaskPageStarted = Completer<void>();
          apiClient.blockedTaskPageRelease = Completer<void>();
          apiClient.blockedTaskPageError = StateError('second page failed');
          final engine = SyncEngine(
            database: database,
            apiClient: apiClient,
            accountId: 'account',
            nowUtc: () => now,
          );
          final sync = expectLater(
            incremental ? engine.incrementalSync() : engine.fullSync(),
            throwsStateError,
          );
          await apiClient.blockedTaskPageStarted!.future;
          final backend = RecordingNotificationBackend();
          final scheduler = NotificationScheduler(
            database: database,
            notifications: DesktopNotificationService(
              backend: backend,
              settings: AppSettings.defaults(),
            ),
            nowUtc: () => now,
          );
          addTearDown(scheduler.stop);
          try {
            expect(
              (await database.select(database.tasks).getSingle())
                  .microsoftIsReminderOn,
              !disabled,
            );
            now = DateTime.utc(2026, 6, 4, 9);
            await scheduler.checkNow();
            expect(backend.requests, isEmpty);
            // The new time must also work without waiting for sync completion.
            now = DateTime.utc(2026, 6, 4, 11);
            await scheduler.checkNow();
            expect(backend.requests, hasLength(disabled ? 0 : 1));
          } finally {
            apiClient.blockedTaskPageRelease!.complete();
            await sync;
          }
        },
      );
    }
  }

  for (final incremental in [false, true]) {
    test(
      'task reminder moved earlier during pending ${incremental ? 'incremental' : 'full'} sync fires once at its new time',
      () async {
        var now = DateTime.utc(2026, 6, 4, 8, 59);
        await database
            .update(database.accounts)
            .write(
              const AccountsCompanion(
                provider: Value('microsoft'),
                authState: Value('signed_in'),
              ),
            );
        await database.taskListsDao.upsertTaskList(_localTaskList('list-1'));
        await database.tasksDao.upsertTask(
          _localTask('task-1').copyWith(
            microsoftIsReminderOn: const Value(true),
            microsoftReminderDateTime: const Value('2026-06-04T11:00:00Z'),
            microsoftReminderTimeZone: const Value('UTC'),
          ),
        );
        await NotificationScheduleService(
          database: database,
          nowUtc: () => now,
        ).rebuildUpcomingTaskNotifications('account');
        expect(
          (await database.select(database.notificationSchedule).getSingle())
              .scheduledAtUtc,
          DateTime.utc(2026, 6, 4, 11).millisecondsSinceEpoch,
        );
        apiClient.taskListsPages = [
          TaskListsPageDto(items: [_taskListDto('list-1')], rawJson: const {}),
        ];
        apiClient.taskPages['list-1'] = [
          const TasksPageDto(
            items: [
              TaskDto(
                id: 'task-1',
                title: 'Changed',
                status: 'needsAction',
                rawJson: {
                  'isReminderOn': true,
                  'reminderDateTime': {
                    'dateTime': '2026-06-04T09:00:00',
                    'timeZone': 'UTC',
                  },
                },
              ),
            ],
            nextPageToken: 'held',
            rawJson: {},
          ),
        ];
        apiClient.blockedTaskPageToken = 'held';
        apiClient.blockedTaskPageStarted = Completer<void>();
        apiClient.blockedTaskPageRelease = Completer<void>();
        apiClient.blockedTaskPageError = StateError('second page failed');
        final engine = SyncEngine(
          database: database,
          apiClient: apiClient,
          accountId: 'account',
          nowUtc: () => now,
        );
        final sync = expectLater(
          incremental ? engine.incrementalSync() : engine.fullSync(),
          throwsStateError,
        );
        await apiClient.blockedTaskPageStarted!.future;
        final schedule = await database
            .select(database.notificationSchedule)
            .getSingle();
        expect(
          schedule.scheduledAtUtc,
          DateTime.utc(2026, 6, 4, 9).millisecondsSinceEpoch,
        );
        final backend = RecordingNotificationBackend();
        final scheduler = NotificationScheduler(
          database: database,
          notifications: DesktopNotificationService(
            backend: backend,
            settings: AppSettings.defaults(),
          ),
          nowUtc: () => now,
        );
        addTearDown(scheduler.stop);
        try {
          now = DateTime.utc(2026, 6, 4, 9);
          await scheduler.checkNow();
          expect(backend.requests, hasLength(1));
          now = DateTime.utc(2026, 6, 4, 11);
          await scheduler.checkNow();
          expect(backend.requests, hasLength(1));
        } finally {
          apiClient.blockedTaskPageRelease!.complete();
          await sync;
        }
      },
    );
  }

  test('full sync upserts task lists and tasks', () async {
    apiClient.taskListsPages = [
      TaskListsPageDto(items: [_taskListDto('list-1')], rawJson: const {}),
    ];
    apiClient.taskPages['list-1'] = [
      TasksPageDto(items: [_taskDto('task-1')], rawJson: const {}),
    ];

    await SyncEngine(
      database: database,
      apiClient: apiClient,
      accountId: 'account',
      nowUtc: () => DateTime.utc(2026, 6, 4),
    ).fullSync();

    final lists = await database.taskListsDao.listTaskLists('account');
    final tasks = await database.tasksDao.listTasks('account', 'list-1');
    final runs = await database.syncRunsDao.recentRuns('account');

    expect(lists.single.id, 'list-1');
    expect(tasks.single.id, 'task-1');
    expect(runs.single.status, 'success');
    expect(runs.single.taskListsSeen, 1);
    expect(runs.single.tasksSeen, 1);
  });

  test('full sync marks absent tasks server missing', () async {
    await database.taskListsDao.upsertTaskList(_localTaskList('list-1'));
    await database.tasksDao.upsertTask(_localTask('old-task'));
    apiClient.taskListsPages = [
      TaskListsPageDto(items: [_taskListDto('list-1')], rawJson: const {}),
    ];
    apiClient.taskPages['list-1'] = [
      const TasksPageDto(items: [], rawJson: {}),
    ];

    await SyncEngine(
      database: database,
      apiClient: apiClient,
      accountId: 'account',
      nowUtc: () => DateTime.utc(2026, 6, 4),
    ).fullSync();

    final tasks = await database.tasksDao.listTasks('account', 'list-1');

    expect(tasks.single.serverMissing, isTrue);
  });

  test('incremental sync checkpoints from the successful run start', () async {
    await database.taskListsDao.upsertTaskList(_localTaskList('list-1'));
    await (database.update(
      database.accounts,
    )..where((row) => row.id.equals('account'))).write(
      const AccountsCompanion(
        lastSuccessfulSyncAtUtc: Value('2026-06-04T00:15:00.000Z'),
      ),
    );
    await _insertSuccessfulRun(
      database,
      id: 'previous-run',
      startedAtUtc: '2026-06-04T00:10:00.000Z',
      finishedAtUtc: '2026-06-04T00:15:00.000Z',
    );
    apiClient.taskListsPages = [
      TaskListsPageDto(items: [_taskListDto('list-1')], rawJson: const {}),
    ];
    apiClient.taskPages['list-1'] = [
      const TasksPageDto(items: [], rawJson: {}),
    ];

    await SyncEngine(
      database: database,
      apiClient: apiClient,
      accountId: 'account',
      nowUtc: () => DateTime.utc(2026, 6, 4, 0, 20),
    ).incrementalSync();

    expect(apiClient.lastUpdatedMin, DateTime.utc(2026, 6, 4, 0, 8));
    final account = await (database.select(
      database.accounts,
    )..where((row) => row.id.equals('account'))).getSingle();
    expect(account.lastSuccessfulSyncAtUtc, '2026-06-04T00:15:00.000Z');
  });

  test(
    'Google incremental sync reconciles lists but not omitted tasks',
    () async {
      await (database.update(
        database.accounts,
      )..where((row) => row.id.equals('account'))).write(
        const AccountsCompanion(
          lastSuccessfulSyncAtUtc: Value('2026-06-04T00:15:00.000Z'),
        ),
      );
      await _insertSuccessfulRun(
        database,
        id: 'previous-run',
        startedAtUtc: '2026-06-04T00:10:00.000Z',
        finishedAtUtc: '2026-06-04T00:15:00.000Z',
      );
      await database.taskListsDao.upsertTaskList(_localTaskList('list-1'));
      await database.taskListsDao.upsertTaskList(
        _localTaskList('deleted-list'),
      );
      await database.tasksDao.upsertTask(_localTask('unchanged-task'));
      await database.tasksDao.upsertTask(
        _localTask('cached-task', taskListId: 'deleted-list'),
      );
      apiClient.taskListsPages = [
        TaskListsPageDto(items: [_taskListDto('list-1')], rawJson: const {}),
      ];
      apiClient.taskPages['list-1'] = [
        const TasksPageDto(items: [], rawJson: {}),
      ];

      await SyncEngine(
        database: database,
        apiClient: apiClient,
        accountId: 'account',
        nowUtc: () => DateTime.utc(2026, 6, 4),
      ).incrementalSync();

      final lists = await database.taskListsDao.listTaskLists('account');
      final activeTasks = await database.tasksDao.listTasks(
        'account',
        'list-1',
      );
      final deletedListTasks = await database.tasksDao.listTasks(
        'account',
        'deleted-list',
      );
      expect(
        lists.singleWhere((list) => list.id == 'deleted-list').serverMissing,
        isTrue,
      );
      expect(activeTasks.single.serverMissing, isFalse);
      expect(deletedListTasks.single.serverMissing, isTrue);
      expect(apiClient.lastUpdatedMin, DateTime.utc(2026, 6, 4, 0, 8));
    },
  );

  test('Google snapshots returning and new lists without resetting other checkpoints', () async {
    const empty = TasksPageDto(items: [], rawJson: {});
    final inventory = TaskListsPageDto(
      items: [
        _taskListDto('list-1'),
        _taskListDto('stable'),
        _taskListDto('new'),
        _taskListDto('renamed'),
      ],
      rawJson: const {},
    );
    await database.taskListsDao.upsertTaskList(_localTaskList('list-1'));
    await database.taskListsDao.upsertTaskList(_localTaskList('stable'));
    await database.taskListsDao.upsertTaskList(
      _localTaskList('renamed', title: 'Local rename', localDirty: true),
    );
    await database.tasksDao.upsertTask(_localTask('unchanged'));
    await database.tasksDao.upsertTask(_localTask('deleted'));
    await database.tasksDao.upsertTask(_localTask('local', localDirty: true));
    apiClient.taskListsPages = [
      TaskListsPageDto(items: [_taskListDto('stable')], rawJson: const {}),
      inventory,
      inventory,
    ];
    apiClient.taskPages['stable'] = [empty, empty, empty];
    apiClient.taskPages['list-1'] = [
      const TasksPageDto(items: [], nextPageToken: 'second', rawJson: {}),
      TasksPageDto(items: [_taskDto('unchanged')], rawJson: const {}),
      empty,
    ];
    apiClient.taskPages['new'] = [
      TasksPageDto(items: [_taskDto('historical')], rawJson: const {}),
      empty,
    ];
    apiClient.taskPages['renamed'] = [empty, empty];
    final engine = SyncEngine(
      database: database,
      apiClient: apiClient,
      accountId: 'account',
      nowUtc: () => DateTime.utc(2026, 6, 4),
    );
    await engine.incrementalSync();
    final renamed = (await database.taskListsDao.listTaskLists('account'))
        .singleWhere((list) => list.id == 'renamed');
    expect(renamed.serverMissing, isFalse);
    expect(renamed.title, 'Local rename');
    expect(renamed.hasTaskSnapshot, isFalse);
    expect(
      (await database.tasksDao.listTasks(
        'account',
        'list-1',
      )).singleWhere((t) => t.id == 'unchanged').serverMissing,
      isTrue,
    );
    await engine.incrementalSync();
    final checkpoint = DateTime.utc(2026, 6, 3, 23, 58);
    expect(apiClient.updatedMins['stable'], [null, checkpoint]);
    expect(apiClient.updatedMins['list-1'], [null, null]);
    expect(apiClient.updatedMins['new'], [null]);
    expect(apiClient.updatedMins['renamed'], [null]);
    final tasks = await database.tasksDao.listTasks('account', 'list-1');
    expect(
      tasks.where((t) => !t.serverMissing).map((t) => t.id),
      unorderedEquals(['unchanged', 'local']),
    );
    expect(tasks.singleWhere((t) => t.id == 'deleted').serverMissing, isTrue);
    expect(tasks.singleWhere((t) => t.id == 'local').localDirty, isTrue);
    expect(
      (await database.taskListsDao.listTaskLists('account'))
          .every((list) => !list.serverMissing && list.hasTaskSnapshot),
      isTrue,
    );

    await engine.incrementalSync();
    for (final id in ['list-1', 'stable', 'new', 'renamed']) {
      expect(apiClient.updatedMins[id]!.last, checkpoint, reason: id);
    }
  });

  test('Google retries an incomplete list snapshot after restart', () async {
    await database.close();
    final directory = databaseDirectory = await createPersistenceTestDirectory(
      'busymax-task-snapshot-',
    );
    final file = File('${directory.path}/busymax.sqlite');
    database = AppDatabase(NativeDatabase(file));
    await _insertAccount(database);
    await _insertSuccessfulRun(
      database,
      id: 'previous',
      startedAtUtc: '2026-06-04T00:10:00.000Z',
      finishedAtUtc: '2026-06-04T00:15:00.000Z',
    );
    final inventory = TaskListsPageDto(
      items: [_taskListDto('list-1')],
      rawJson: const {},
    );
    apiClient.taskListsPages = [inventory];
    apiClient.taskPages['list-1'] = [
      TasksPageDto(
        items: [_taskDto('partial')],
        nextPageToken: 'late',
        rawJson: const {},
      ),
    ];
    apiClient.blockedTaskPageToken = 'late';
    apiClient.blockedTaskPageError = StateError('page failed');
    Future<void> sync() => SyncEngine(
      database: database,
      apiClient: apiClient,
      accountId: 'account',
    ).incrementalSync();
    await expectLater(sync(), throwsStateError);
    expect(apiClient.updatedMins['list-1'], [null, null]);
    await database.close();
    database = AppDatabase(NativeDatabase(file));
    expect(
      (await database.select(database.taskLists).getSingle()).hasTaskSnapshot,
      isFalse,
    );
    apiClient = FakeTaskRemoteClient()..taskListsPages = [inventory];
    apiClient.taskPages['list-1'] = [
      TasksPageDto(items: [_taskDto('unchanged')], rawJson: const {}),
    ];
    await sync();
    expect(apiClient.updatedMins['list-1'], [null]);
    expect(
      (await database.select(database.taskLists).getSingle()).hasTaskSnapshot,
      isTrue,
    );
    final tasks = await database.tasksDao.listTasks('account', 'list-1');
    expect(tasks.singleWhere((t) => !t.serverMissing).id, 'unchanged');
  });

  test('full-refresh-only incremental sync does not send updatedMin', () async {
    await (database.update(
      database.accounts,
    )..where((row) => row.id.equals('account'))).write(
      const AccountsCompanion(
        lastSuccessfulSyncAtUtc: Value('2026-06-04T00:10:00.000Z'),
      ),
    );
    apiClient.taskListsPages = [
      TaskListsPageDto(items: [_taskListDto('list-1')], rawJson: const {}),
    ];
    apiClient.taskPages['list-1'] = [
      const TasksPageDto(items: [], rawJson: {}),
    ];

    await SyncEngine(
      database: database,
      apiClient: apiClient,
      accountId: 'account',
      fullRefreshOnly: true,
      nowUtc: () => DateTime.utc(2026, 6, 4),
    ).incrementalSync();

    expect(apiClient.lastUpdatedMin, null);
  });

  test(
    'full-refresh-only incremental sync follows list and task pages',
    () async {
      apiClient.taskListsPages = [
        TaskListsPageDto(
          items: [_taskListDto('list-1')],
          nextPageToken: 'list-next',
          rawJson: const {},
        ),
        TaskListsPageDto(items: [_taskListDto('list-2')], rawJson: const {}),
      ];
      apiClient.taskPages['list-1'] = [
        TasksPageDto(
          items: [_taskDto('task-1')],
          nextPageToken: 'task-next',
          rawJson: const {},
        ),
        TasksPageDto(items: [_taskDto('task-2')], rawJson: const {}),
      ];
      apiClient.taskPages['list-2'] = [
        TasksPageDto(items: [_taskDto('task-3')], rawJson: const {}),
      ];

      await SyncEngine(
        database: database,
        apiClient: apiClient,
        accountId: 'account',
        fullRefreshOnly: true,
        nowUtc: () => DateTime.utc(2026, 6, 4),
      ).incrementalSync();

      expect(apiClient.listPageTokens, [null, 'list-next']);
      expect(apiClient.taskPageTokens['list-1'], [null, 'task-next']);
      expect(apiClient.taskPageTokens['list-2'], [null]);
      expect(
        await database.taskListsDao.listTaskLists('account'),
        hasLength(2),
      );
      expect(
        await database.tasksDao.listTasks('account', 'list-1'),
        hasLength(2),
      );
    },
  );

  test(
    'failed partial task import survives restart before summary retry',
    () async {
      await database.close();
      final directory = databaseDirectory =
          await createPersistenceTestDirectory('busymax-due-today-restart-');
      final databaseFile = File('${directory.path}/busymax.sqlite');
      database = AppDatabase(NativeDatabase(databaseFile));
      await _insertAccount(database);
      await (database.update(database.accounts)
            ..where((row) => row.id.equals('account')))
          .write(const AccountsCompanion(authState: Value('signed_in')));

      final releaseSecondPage = Completer<void>();
      final secondPageRequested = Completer<void>();
      final secondPageFailure = StateError('second task page failed');
      apiClient
        ..blockedTaskPageToken = 'task-next'
        ..blockedTaskPageStarted = secondPageRequested
        ..blockedTaskPageRelease = releaseSecondPage
        ..blockedTaskPageError = secondPageFailure
        ..taskListsPages = [
          TaskListsPageDto(items: [_taskListDto('list-1')], rawJson: const {}),
        ];
      apiClient.taskPages['list-1'] = [
        TasksPageDto(
          items: [_dueTaskDto('task-1')],
          nextPageToken: 'task-next',
          rawJson: const {},
        ),
        TasksPageDto(
          items: [
            for (var index = 2; index <= 10; index += 1)
              _dueTaskDto('task-$index'),
          ],
          rawJson: const {},
        ),
      ];

      var settings = AppSettings.defaults().copyWith(notifyDueToday: true);
      final markedDates = <String>[];
      final backend = RecordingNotificationBackend();
      AccountSyncCoordinator createCoordinator() {
        final accountsRepository = AccountsRepository(database: database);
        return AccountSyncCoordinator(
          restoreIncompleteTaskImports:
              accountsRepository.incompleteTaskImportAccountIds,
          persistTaskImportIncomplete:
              accountsRepository.setTaskImportIncomplete,
        );
      }

      late AccountSyncCoordinator coordinator;
      late DueTodayNotificationScheduler dueToday;

      DueTodayNotificationScheduler createDueTodayScheduler(Duration interval) {
        return DueTodayNotificationScheduler(
          database: database,
          settings: () => settings,
          notifications: () => DesktopNotificationService(
            backend: backend,
            settings: settings,
            locale: const Locale('en'),
            now: () => DateTime(2026, 6, 8, 9),
          ),
          markNotified: (date) async {
            markedDates.add(date);
            settings = settings.copyWith(lastDueTodayNotificationDate: date);
            dueToday.inputsChanged();
          },
          syncBlocksDelivery: coordinator.blocksDueToday,
          accountSyncChanges: coordinator.runningChanges,
          now: () => DateTime(2026, 6, 8, 9),
          interval: interval,
        );
      }

      CoordinatedAccountSyncOperations createOperations() =>
          CoordinatedAccountSyncOperations(
            coordinator: coordinator,
            inner: DelegatingAccountSyncOperations(
              syncTasks: (accountId, {required full}) =>
                  coordinator.trackTaskImport(
                    accountId,
                    () => SyncEngine(
                      database: database,
                      apiClient: apiClient,
                      accountId: accountId,
                      nowUtc: () => DateTime.utc(2026, 6, 8, 9),
                    ).fullSync(),
                  ),
              syncCalendar: (accountId, {required full}) async {},
            ),
          );

      coordinator = createCoordinator();
      dueToday = createDueTodayScheduler(const Duration(days: 1));
      addTearDown(() async {
        dueToday.stop();
        await coordinator.dispose();
      });
      dueToday.start();

      var operations = createOperations();
      final synchronization = operations.syncTasks('account', full: true);
      final failedSyncExpectation = expectLater(
        synchronization,
        throwsA(same(secondPageFailure)),
      );
      await secondPageRequested.future;
      await _waitUntil(
        () async =>
            (await database.tasksDao.listTasks('account', 'list-1')).length ==
            1,
      );
      await dueToday.checkNow();

      expect(await coordinator.blocksDueToday('account'), isTrue);
      expect(backend.requests, isEmpty);
      expect(markedDates, isEmpty);
      expect(settings.lastDueTodayNotificationDate, isNull);

      releaseSecondPage.complete();
      await failedSyncExpectation;
      await dueToday.checkNow();

      expect(coordinator.isRunning('account'), isFalse);
      expect(await coordinator.blocksDueToday('account'), isTrue);
      expect(backend.requests, isEmpty);
      expect(markedDates, isEmpty);
      expect(settings.lastDueTodayNotificationDate, isNull);
      expect(
        await database.tasksDao.listTasks('account', 'list-1'),
        hasLength(1),
      );
      expect(
        (await database.select(database.accounts).getSingle())
            .taskImportIncomplete,
        isTrue,
      );

      dueToday.stop();
      await coordinator.dispose();
      await Future<void>.delayed(Duration.zero);
      await database.close();

      database = AppDatabase(NativeDatabase(databaseFile));
      coordinator = createCoordinator();
      dueToday = createDueTodayScheduler(const Duration(milliseconds: 5));
      dueToday.start();

      expect(await coordinator.blocksDueToday('account'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(backend.requests, isEmpty);

      await dueToday.checkNow();
      expect(backend.requests, isEmpty);

      await (database.update(database.tasks)
            ..where((task) => task.id.equals('task-1')))
          .write(const TasksCompanion(title: Value('Locally changed')));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(backend.requests, isEmpty);
      expect(markedDates, isEmpty);
      expect(settings.lastDueTodayNotificationDate, isNull);
      expect(
        await database.tasksDao.listTasks('account', 'list-1'),
        hasLength(1),
      );

      apiClient = FakeTaskRemoteClient()
        ..taskListsPages = [
          TaskListsPageDto(items: [_taskListDto('list-1')], rawJson: const {}),
        ];
      apiClient.taskPages['list-1'] = [
        TasksPageDto(
          items: [_dueTaskDto('task-1')],
          nextPageToken: 'task-next',
          rawJson: const {},
        ),
        TasksPageDto(
          items: [
            for (var index = 2; index <= 10; index += 1)
              _dueTaskDto('task-$index'),
          ],
          rawJson: const {},
        ),
      ];
      operations = createOperations();
      await operations.syncTasks('account', full: true);
      await _waitUntil(() => backend.requests.isNotEmpty);

      expect(coordinator.isRunning('account'), isFalse);
      expect(await coordinator.blocksDueToday('account'), isFalse);
      expect(backend.requests, hasLength(1));
      expect(backend.requests.single.body, '10 tasks are due today.');
      expect(markedDates, ['2026-06-08']);
      expect(settings.lastDueTodayNotificationDate, '2026-06-08');
      expect(
        await database.tasksDao.listTasks('account', 'list-1'),
        hasLength(10),
      );
      expect(
        (await database.select(database.accounts).getSingle())
            .taskImportIncomplete,
        isFalse,
      );
    },
  );

  test('full-refresh-only sync pulls remote task changes', () async {
    await database.taskListsDao.upsertTaskList(_localTaskList('list-1'));
    await database.tasksDao.upsertTask(_localTask('task-1'));
    apiClient.taskListsPages = [
      TaskListsPageDto(items: [_taskListDto('list-1')], rawJson: const {}),
    ];
    apiClient.taskPages['list-1'] = [
      TasksPageDto(
        items: [
          TaskDto(
            id: 'task-1',
            title: 'Remote title',
            status: 'completed',
            rawJson: {
              'id': 'task-1',
              'title': 'Remote title',
              'status': 'completed',
              'dueDateTime': {
                'dateTime': '2026-06-06T14:30:00',
                'timeZone': 'America/Vancouver',
              },
            },
          ),
        ],
        rawJson: const {},
      ),
    ];

    await SyncEngine(
      database: database,
      apiClient: apiClient,
      accountId: 'account',
      fullRefreshOnly: true,
      nowUtc: () => DateTime.utc(2026, 6, 4),
    ).incrementalSync();

    final task = (await database.tasksDao.listTasks(
      'account',
      'list-1',
    )).single;
    expect(task.title, 'Remote title');
    expect(task.status, 'completed');
    expect(task.dueUtc, '2026-06-06');
    expect(task.microsoftDueDateTime, '2026-06-06T14:30:00');
    expect(task.microsoftDueTimeZone, 'America/Vancouver');
  });

  test('full-refresh-only sync marks missing rows server missing', () async {
    await database.taskListsDao.upsertTaskList(_localTaskList('missing-list'));
    await database.taskListsDao.upsertTaskList(_localTaskList('list-1'));
    await database.tasksDao.upsertTask(_localTask('old-task'));
    apiClient.taskListsPages = [
      TaskListsPageDto(items: [_taskListDto('list-1')], rawJson: const {}),
    ];
    apiClient.taskPages['list-1'] = [
      const TasksPageDto(items: [], rawJson: {}),
    ];

    await SyncEngine(
      database: database,
      apiClient: apiClient,
      accountId: 'account',
      fullRefreshOnly: true,
      nowUtc: () => DateTime.utc(2026, 6, 4),
    ).incrementalSync();

    final lists = await database.taskListsDao.listTaskLists('account');
    final tasks = await database.tasksDao.listTasks('account', 'list-1');
    expect(
      lists.singleWhere((list) => list.id == 'missing-list').serverMissing,
      isTrue,
    );
    expect(tasks.single.serverMissing, isTrue);
  });

  test('sync replays pending operations before pulling remote rows', () async {
    await database.taskListsDao.upsertTaskList(_localTaskList('list-1'));
    await database.tasksDao.upsertTask(_localTask('local-task-1'));
    await database.pendingOpsDao.enqueue(
      PendingOpsCompanion.insert(
        id: 'op-1',
        accountId: 'account',
        entityType: 'task',
        operation: 'create_task',
        taskListId: const Value('list-1'),
        taskId: const Value('local-task-1'),
        localTempId: const Value('local-task-1'),
        requestJson: jsonEncode({
          'body': {'title': 'Offline task'},
        }),
        createdAtUtc: _now,
        updatedAtUtc: _now,
      ),
    );
    apiClient.taskListsPages = [
      TaskListsPageDto(items: [_taskListDto('list-1')], rawJson: const {}),
    ];
    apiClient.taskPages['list-1'] = [
      const TasksPageDto(items: [], rawJson: {}),
    ];

    await SyncEngine(
      database: database,
      apiClient: apiClient,
      accountId: 'account',
      nowUtc: () => DateTime.utc(2026, 6, 4),
    ).fullSync();

    final runs = await database.syncRunsDao.recentRuns('account');
    final tasks = await database.tasksDao.listTasks('account', 'list-1');

    expect(apiClient.calls.first, 'create_task:Offline task');
    expect(runs.single.pendingOpsApplied, 1);
    expect(tasks.map((task) => task.id), contains('task-server'));
    expect(tasks.map((task) => task.id), isNot(contains('local-task-1')));
  });

  test('pull sync does not overwrite pending local task edits', () async {
    await database.taskListsDao.upsertTaskList(_localTaskList('list-1'));
    await database.tasksDao.upsertTask(
      _localTask('task-1', title: 'Local edited title', localDirty: true),
    );
    await database.pendingOpsDao.enqueue(
      PendingOpsCompanion.insert(
        id: 'op-1',
        accountId: 'account',
        entityType: 'task',
        operation: 'patch_task',
        taskListId: const Value('list-1'),
        taskId: const Value('task-1'),
        requestJson: jsonEncode({'title': 'Local edited title'}),
        createdAtUtc: _now,
        updatedAtUtc: _now,
      ),
    );
    apiClient.taskListsPages = [
      TaskListsPageDto(items: [_taskListDto('list-1')], rawJson: const {}),
    ];
    apiClient.taskPages['list-1'] = [
      TasksPageDto(
        items: [_taskDto('task-1', title: 'Old remote title')],
        rawJson: const {},
      ),
    ];

    await SyncEngine(
      database: database,
      apiClient: apiClient,
      accountId: 'account',
      nowUtc: () => DateTime.utc(2026, 6, 4),
    ).fullSync();

    final task = (await database.tasksDao.listTasks(
      'account',
      'list-1',
    )).single;
    final op = await database.pendingOpsDao.getOp('op-1');

    expect(task.title, 'Local edited title');
    expect(task.localDirty, isTrue);
    expect(op == null, isFalse);
    expect(op!.attemptCount, 1);
  });

  test('pull sync does not overwrite pending local task list edits', () async {
    await database.taskListsDao.upsertTaskList(
      _localTaskList('list-1', title: 'Local edited list', localDirty: true),
    );
    await database.pendingOpsDao.enqueue(
      PendingOpsCompanion.insert(
        id: 'op-1',
        accountId: 'account',
        entityType: 'task_list',
        operation: 'patch_task_list',
        taskListId: const Value('list-1'),
        requestJson: jsonEncode({'title': 'Local edited list'}),
        createdAtUtc: _now,
        updatedAtUtc: _now,
      ),
    );
    apiClient.taskListsPages = [
      TaskListsPageDto(
        items: [_taskListDto('list-1', title: 'Old remote list')],
        rawJson: const {},
      ),
    ];
    apiClient.taskPages['list-1'] = [
      const TasksPageDto(items: [], rawJson: {}),
    ];

    await SyncEngine(
      database: database,
      apiClient: apiClient,
      accountId: 'account',
      nowUtc: () => DateTime.utc(2026, 6, 4),
    ).fullSync();

    final list = (await database.taskListsDao.listTaskLists('account')).single;
    final op = await database.pendingOpsDao.getOp('op-1');

    expect(list.title, 'Local edited list');
    expect(list.localDirty, isTrue);
    expect(op == null, isFalse);
    expect(op!.attemptCount, 1);
  });

  for (final action in ['create', 'rename', 'check', 'delete']) {
    test('checklist pull serializes concurrent $action', () async {
      await database.close();
      final gate = _ImportInterleaving('checklist')..armed = true;
      database = AppDatabase(NativeDatabase.memory().interceptWith(gate));
      await _insertAccount(database);
      await database
          .update(database.accounts)
          .write(
            const AccountsCompanion(
              provider: Value('microsoft'),
              authority: Value('https://login.microsoftonline.com'),
            ),
          );
      apiClient.taskListsPages = [
        TaskListsPageDto(items: [_taskListDto('list-1')], rawJson: const {}),
      ];
      const step = {
        'id': 'step-1',
        'displayName': 'Original',
        'isChecked': false,
      };
      apiClient.taskPages['list-1'] = [
        const TasksPageDto(
          items: [
            TaskDto(
              id: 'task-1',
              title: 'Parent',
              rawJson: {
                'checklistItems': [step],
              },
            ),
          ],
          rawJson: {},
        ),
      ];
      apiClient.checklistPages['list-1/task-1'] = [
        const TaskChecklistItemsPageDto(
          items: [
            TaskChecklistItemDto(
              id: 'step-1',
              title: 'Original',
              completed: false,
              rawJson: step,
            ),
          ],
          rawJson: {},
        ),
      ];
      final engine = SyncEngine(
        database: database,
        apiClient: apiClient,
        accountId: 'account',
        fullRefreshOnly: true,
        nowUtc: () => DateTime.utc(2026, 6, 4),
      );
      final pull = engine.incrementalSync();
      await gate.beforeImport.future.timeout(const Duration(seconds: 3));
      final repo = TasksRepository(
        database: database,
        accountId: 'account',
        apiClient: apiClient,
      );

      final mutation = switch (action) {
        'create' => repo.createSubtask(
          taskListId: 'list-1',
          parentTaskId: 'task-1',
          title: 'Added',
        ),
        'delete' => repo.deleteChecklistSubtask(
          taskListId: 'list-1',
          parentTaskId: 'task-1',
          checklistItemId: 'step-1',
        ),
        _ => repo.patchChecklistSubtask(
          taskListId: 'list-1',
          parentTaskId: 'task-1',
          checklistItemId: 'step-1',
          title: action == 'rename' ? 'Changed' : null,
          completed: action == 'check' ? true : null,
        ),
      };
      await gate.localAttempt.future;
      if (!gate.importInTransaction) await mutation;
      gate.release.complete();
      await Future.wait([pull, mutation]);
      final after = await database.select(database.tasks).getSingle();
      final items = decodeTaskChecklistItems(after.microsoftChecklistItemsJson);
      expect(await database.select(database.pendingOps).get(), hasLength(1));
      switch (action) {
        case 'delete':
          expect(items, isEmpty);
        case 'rename':
          expect(items.single.title, 'Changed');
        case 'check':
          expect(items.single.completed, isTrue);
        case 'create':
          expect(
            items.map((item) => item.title),
            unorderedEquals(['Original', 'Added']),
          );
      }
    });
  }

  test(
    'sync stores Microsoft checklist children on their parent task',
    () async {
      apiClient.taskListsPages = [
        TaskListsPageDto(items: [_taskListDto('list-1')], rawJson: const {}),
      ];
      apiClient.taskPages['list-1'] = [
        TasksPageDto(items: [_taskDto('task-1')], rawJson: const {}),
      ];
      apiClient.checklistPages['list-1/task-1'] = [
        TaskChecklistItemsPageDto(
          items: [
            TaskChecklistItemDto(
              id: 'step-1',
              title: 'First step',
              completed: false,
              createdAtUtc: DateTime.utc(2026, 6, 1),
              rawJson: const {
                'id': 'step-1',
                'displayName': 'First step',
                'isChecked': false,
              },
            ),
            const TaskChecklistItemDto(
              id: 'step-2',
              title: 'Second step',
              completed: true,
              rawJson: {
                'id': 'step-2',
                'displayName': 'Second step',
                'isChecked': true,
              },
            ),
          ],
          rawJson: const {},
        ),
      ];

      await SyncEngine(
        database: database,
        apiClient: apiClient,
        accountId: 'account',
        fullRefreshOnly: true,
        nowUtc: () => DateTime.utc(2026, 6, 4),
      ).fullSync();

      final task = (await database.tasksDao.listTasks(
        'account',
        'list-1',
      )).single;
      final checklist = decodeTaskChecklistItems(
        task.microsoftChecklistItemsJson,
      );
      expect(checklist.map((item) => item.title), [
        'First step',
        'Second step',
      ]);
      expect(checklist.last.completed, isTrue);
      expect(apiClient.checklistPageTokens['list-1/task-1'], [null]);
    },
  );
}

class _ImportInterleaving extends QueryInterceptor {
  _ImportInterleaving(this.table);
  final String table;
  bool armed = false;
  bool paused = false;
  bool importInTransaction = false;
  final beforeImport = Completer<void>();
  final localAttempt = Completer<void>();
  final release = Completer<void>();
  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    if (armed && !paused && statement.startsWith('INSERT INTO "$table"')) {
      await _pause(executor);
    }
    return executor.runInsert(statement, args);
  }

  @override
  Future<int> runUpdate(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    if (table == 'checklist' &&
        armed &&
        !paused &&
        statement.contains('microsoft_checklist_items_json')) {
      await _pause(executor);
    }
    return executor.runUpdate(statement, args);
  }

  Future<void> _pause(QueryExecutor executor) {
    paused = true;
    importInTransaction = executor is TransactionExecutor;
    beforeImport.complete();
    return release.future;
  }

  @override
  Future<bool> ensureOpen(QueryExecutor executor, QueryExecutorUser user) {
    if (paused && !localAttempt.isCompleted) localAttempt.complete();
    return executor.ensureOpen(user);
  }
}

class FakeTaskRemoteClient
    implements TaskRemoteClient, TaskChecklistRemoteClient {
  var taskListsPages = <TaskListsPageDto>[];
  final taskPages = <String, List<TasksPageDto>>{};
  final calls = <String>[];
  final listPageTokens = <String?>[];
  final taskPageTokens = <String, List<String?>>{};
  final checklistPages = <String, List<TaskChecklistItemsPageDto>>{};
  final checklistPageTokens = <String, List<String?>>{};
  DateTime? lastUpdatedMin;
  final updatedMins = <String, List<DateTime?>>{};
  String? blockedTaskPageToken;
  Completer<void>? blockedTaskPageStarted;
  Completer<void>? blockedTaskPageRelease;
  Object? blockedTaskPageError;
  var _taskListPageIndex = 0;
  final _taskPageIndexes = <String, int>{};
  final _checklistPageIndexes = <String, int>{};

  @override
  Future<TaskChecklistItemsPageDto> listChecklistItemsPage({
    required String taskListId,
    required String taskId,
    String? pageToken,
  }) async {
    final key = '$taskListId/$taskId';
    checklistPageTokens.putIfAbsent(key, () => []).add(pageToken);
    final pages = checklistPages[key];
    if (pages == null) {
      return const TaskChecklistItemsPageDto(items: [], rawJson: {});
    }
    final index = _checklistPageIndexes.update(
      key,
      (value) => value + 1,
      ifAbsent: () => 0,
    );
    return pages[index];
  }

  @override
  Future<TaskChecklistItemDto> createChecklistItem({
    required String taskListId,
    required String taskId,
    required String title,
    bool completed = false,
  }) => throw UnimplementedError();

  @override
  Future<TaskChecklistItemDto> updateChecklistItem({
    required String taskListId,
    required String taskId,
    required String checklistItemId,
    String? title,
    bool? completed,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteChecklistItem({
    required String taskListId,
    required String taskId,
    required String checklistItemId,
  }) => throw UnimplementedError();

  @override
  Future<TaskListsPageDto> listTaskListsPage({
    int maxResults = 1000,
    String? pageToken,
  }) async {
    listPageTokens.add(pageToken);
    return taskListsPages[_taskListPageIndex++];
  }

  @override
  Future<TasksPageDto> listTasksPage({
    required String taskListId,
    DateTime? completedMax,
    DateTime? completedMin,
    DateTime? dueMax,
    DateTime? dueMin,
    int maxResults = 100,
    String? pageToken,
    bool showCompleted = true,
    bool showDeleted = false,
    bool showHidden = false,
    DateTime? updatedMin,
    bool showAssigned = false,
  }) async {
    lastUpdatedMin = updatedMin;
    updatedMins.putIfAbsent(taskListId, () => []).add(updatedMin);
    taskPageTokens.putIfAbsent(taskListId, () => []).add(pageToken);
    if (pageToken == blockedTaskPageToken) {
      if (blockedTaskPageStarted?.isCompleted == false) {
        blockedTaskPageStarted!.complete();
      }
      await blockedTaskPageRelease?.future;
      final error = blockedTaskPageError;
      if (error != null) throw error;
    }
    final index = _taskPageIndexes.update(
      taskListId,
      (value) => value + 1,
      ifAbsent: () => 0,
    );
    return taskPages[taskListId]![index];
  }

  @override
  Future<void> clearCompletedTasks(String taskListId) =>
      throw UnimplementedError();

  @override
  Future<TaskDto> createTask({
    required String taskListId,
    String? parentTaskId,
    String? previousSiblingTaskId,
    required TaskCreate create,
  }) async {
    calls.add('create_task:${create.fields['title']}');
    return TaskDto(
      id: 'task-server',
      title: create.fields['title']?.toString() ?? 'Task',
      rawJson: {'id': 'task-server', 'title': create.fields['title']},
    );
  }

  @override
  Future<TaskListDto> createTaskList({required String title}) =>
      throw UnimplementedError();

  @override
  Future<void> deleteTask({
    required String taskListId,
    required String taskId,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteTaskList(String taskListId) => throw UnimplementedError();

  @override
  Future<TaskDto> getTask({
    required String taskListId,
    required String taskId,
  }) => throw UnimplementedError();

  @override
  Future<TaskListDto> getTaskList(String taskListId) =>
      throw UnimplementedError();

  @override
  Future<TaskDto> moveTask({
    required String sourceTaskListId,
    required String taskId,
    String? parentTaskId,
    String? previousSiblingTaskId,
    String? destinationTaskListId,
  }) => throw UnimplementedError();

  @override
  Future<TaskDto> patchTask({
    required String taskListId,
    required String taskId,
    required TaskPatch patch,
  }) => throw UnimplementedError();

  @override
  Future<TaskListDto> patchTaskList(String taskListId, TaskListPatch patch) =>
      throw UnimplementedError();

  @override
  Future<TaskDto> updateTask({
    required String taskListId,
    required String taskId,
    required TaskPut replacement,
  }) => throw UnimplementedError();

  @override
  Future<TaskListDto> updateTaskList(
    String taskListId,
    TaskListPut replacement,
  ) => throw UnimplementedError();
}

Future<void> _insertSuccessfulRun(
  AppDatabase database, {
  required String id,
  required String startedAtUtc,
  required String finishedAtUtc,
}) {
  return database.syncRunsDao.insertRun(
    SyncRunsCompanion.insert(
      id: id,
      accountId: 'account',
      mode: 'incremental',
      startedAtUtc: startedAtUtc,
      finishedAtUtc: Value(finishedAtUtc),
      status: 'success',
    ),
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

TaskListDto _taskListDto(String id, {String title = 'List'}) {
  return TaskListDto(id: id, title: title, rawJson: {'id': id, 'title': title});
}

TaskDto _taskDto(String id, {String title = 'Task'}) {
  return TaskDto(id: id, title: title, rawJson: {'id': id, 'title': title});
}

TaskDto _dueTaskDto(String id) {
  final due = DateTime.utc(2026, 6, 8);
  return TaskDto(
    id: id,
    title: 'Task $id',
    status: 'needsAction',
    due: due,
    rawJson: {
      'id': id,
      'title': 'Task $id',
      'status': 'needsAction',
      'due': due.toIso8601String(),
    },
  );
}

Future<void> _waitUntil(FutureOr<bool> Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 3));
  while (!await condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for synchronization state.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

TaskListsCompanion _localTaskList(
  String id, {
  String title = 'Local list',
  bool localDirty = false,
}) {
  return TaskListsCompanion.insert(
    accountId: 'account',
    id: id,
    title: title,
    rawJson: '{}',
    hasTaskSnapshot: const Value(true),
    localDirty: Value(localDirty),
    createdLocalAtUtc: _now,
    updatedLocalAtUtc: _now,
  );
}

TasksCompanion _localTask(
  String id, {
  String title = 'Local task',
  bool localDirty = false,
  String taskListId = 'list-1',
}) {
  return TasksCompanion.insert(
    accountId: 'account',
    taskListId: taskListId,
    id: id,
    title: title,
    rawJson: '{}',
    localDirty: Value(localDirty),
    createdLocalAtUtc: _now,
    updatedLocalAtUtc: _now,
  );
}

const _now = '2026-06-04T00:00:00.000Z';
