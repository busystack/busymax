import 'dart:async';

import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/app/busymax_design.dart';
import 'package:busymax/src/app/busymax_window_close.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/features/accounts/data/accounts_repository.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_workspace.dart';
import 'package:busymax/src/features/task_lists/data/task_lists_repository.dart';
import 'package:busymax/src/features/tasks/data/tasks_repository.dart';
import 'package:busymax/src/platform/native_dialog_service.dart';
import 'package:busymax/src/platform/native_menu_service.dart';
import 'package:busymax/src/schedule/schedule_scope.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:drift/drift.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaru/yaru.dart';

import '../../../test_localized_app.dart';

const _nativeDialogChannel = MethodChannel(nativeDialogChannelName);
const _nativeMenuChannel = MethodChannel(nativeMenuChannelName);

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_nativeDialogChannel, (_) async => null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          _nativeMenuChannel,
          (_) async => throw MissingPluginException(),
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_nativeDialogChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_nativeMenuChannel, null);
  });

  testWidgets('creating a task from Schedule refreshes the visible items', (
    tester,
  ) async {
    final harness = await _pumpScheduleWorkspace(tester);

    expect(find.text('Created from Schedule'), findsNothing);

    await tester.tap(find.byTooltip('Create'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Task'));
    await tester.pumpAndSettle();

    final titleField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.labelText == 'Title',
    );
    expect(titleField, findsOneWidget);
    await tester.enterText(titleField, 'Created from Schedule');
    await tester.pump();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    final tasks = await harness.database.tasksDao.listTasks(
      _accountId,
      _taskListId,
    );
    expect(tasks.map((task) => task.title), contains('Created from Schedule'));
    expect(find.text('Created from Schedule'), findsOneWidget);
  });

  testWidgets(
    'F11 creation waits for durable persistence and retains all values on retry',
    (tester) async {
      late _DelayedCreationRepository repository;
      final harness = await _pumpScheduleWorkspace(
        tester,
        tasksRepositoryFactory: (db, id) =>
            repository = _DelayedCreationRepository(db, id),
      );
      await tester.tap(find.byTooltip('Create'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Task'));
      await tester.pumpAndSettle();
      final title = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Title',
      );
      final notes = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Notes',
      );
      await tester.enterText(title, 'Durable creation');
      await tester.enterText(notes, 'Exact creation notes');
      await tester.pump();
      await tester.tap(find.text('Create'));
      for (
        var frame = 0;
        frame < 20 && !repository.received.isCompleted;
        frame++
      ) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(repository.received.isCompleted, isTrue);
      await tester.pump();
      expect(title, findsOneWidget);
      expect(tester.widget<TextField>(title).enabled, isFalse);
      await tester.runAsync(() async {
        expect(
          await harness.database.select(harness.database.tasks).get(),
          isEmpty,
        );
        expect(
          await harness.database.select(harness.database.pendingOps).get(),
          isEmpty,
        );
      });
      repository.failure = StateError('synthetic commit failure');
      repository.release.complete();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(title).controller!.text,
        'Durable creation',
      );
      expect(
        tester.widget<TextField>(notes).controller!.text,
        'Exact creation notes',
      );
      expect(find.text('Operation failed'), findsOneWidget);
      repository.failure = null;
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(title, findsNothing);
      await tester.runAsync(() async {
        final task = await harness.database
            .select(harness.database.tasks)
            .getSingle();
        expect(task.title, 'Durable creation');
        expect(task.notes, 'Exact creation notes');
        final op = await harness.database
            .select(harness.database.pendingOps)
            .getSingle();
        expect(op.operation, 'create_task');
      });
      expect(repository.calls, 2);
    },
  );

  testWidgets(
    'F11 postcommit notification failure closes successful creation exactly once',
    (tester) async {
      var auxiliary = 0;
      final harness = await _pumpScheduleWorkspace(
        tester,
        tasksRepositoryFactory: (db, id) => TasksRepository(
          database: db,
          accountId: id,
          onNotificationScheduleChanged: () async =>
              throw StateError('synthetic scheduler failure'),
          onAuxiliaryFailure: (_, _) async {
            auxiliary++;
          },
        ),
      );
      await tester.tap(find.byTooltip('Create'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Task'));
      await tester.pumpAndSettle();
      final title = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Title',
      );
      await tester.enterText(title, 'Committed once');
      await tester.pump();
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(title, findsNothing);
      expect(find.text('Operation failed'), findsNothing);
      expect(auxiliary, 1);
      await tester.runAsync(() async {
        expect(
          await harness.database.select(harness.database.tasks).get(),
          hasLength(1),
        );
        expect(
          await harness.database.select(harness.database.pendingOps).get(),
          hasLength(1),
        );
      });
    },
  );

  testWidgets('new task uses the shared provider-qualified account label', (
    tester,
  ) async {
    await _pumpScheduleWorkspace(tester);

    await tester.tap(find.byTooltip('Create'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Task'));
    await tester.pumpAndSettle();

    final accountRow = tester.widget<BusyMaxComboRow<String>>(
      find.byWidgetPredicate(
        (widget) =>
            widget is BusyMaxComboRow<String> && widget.title == 'Account',
      ),
    );
    expect(accountRow.selected, _accountId);
    expect(accountRow.labelFor(_accountId), 'Google · schedule@example.test');
    expect(accountRow.subtitle, null);
  });

  testWidgets('task-list route defaults new tasks to that account and list', (
    tester,
  ) async {
    final harness = await _pumpScheduleWorkspace(
      tester,
      initialTaskAccountId: _accountId,
      initialTaskListId: _projectListId,
    );

    await tester.tap(find.byTooltip('Create'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Task'));
    await tester.pumpAndSettle();
    final titleField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.labelText == 'Title',
    );
    await tester.enterText(titleField, 'Created in Projects');
    await tester.pump();
    expect(
      tester
              .widget<BusyMaxEditorHeader>(find.byType(BusyMaxEditorHeader))
              .onSave ==
          null,
      isFalse,
    );
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    final allTasks = await harness.database
        .select(harness.database.tasks)
        .get();
    expect(allTasks, isNotEmpty);
    final createdTask = allTasks.single;
    expect(createdTask.title, 'Created in Projects');
    expect(createdTask.accountId, _accountId);
    expect(createdTask.taskListId, _projectListId);
  });

  testWidgets('completing a task from Schedule refreshes its checkbox', (
    tester,
  ) async {
    final harness = await _pumpScheduleWorkspace(
      tester,
      taskTitle: 'Complete from Schedule',
    );

    final taskRow = find.ancestor(
      of: find.text('Complete from Schedule'),
      matching: find.byType(InkWell),
    );
    final checkbox = find.descendant(
      of: taskRow.first,
      matching: find.byType(YaruCheckbox),
    );
    expect(checkbox, findsOneWidget);
    expect(tester.widget<YaruCheckbox>(checkbox).value, isFalse);

    await tester.tap(checkbox);
    await tester.pumpAndSettle();

    final task = (await harness.database.tasksDao.listTasks(
      _accountId,
      _taskListId,
    )).single;
    expect(task.status, 'completed');
    expect(tester.widget<YaruCheckbox>(checkbox).value, isTrue);
  });

  for (final elapsed in [Duration.zero, const Duration(milliseconds: 40)]) {
    testWidgets(
      'a deep-linked task returning after $elapsed stays visible and interactive',
      (tester) async {
        final harness = await _pumpScheduleWorkspace(
          tester,
          taskTitle: 'Temporary absence',
          initialTaskAccountId: _accountId,
          initialTaskListId: _taskListId,
          initialTaskId: 'task-1',
        );
        final db = harness.database;
        final task = await db.select(db.tasks).getSingle();
        expect(find.text('Edit Task'), findsOneWidget);
        await db.delete(db.tasks).delete(task);
        await tester.pump();
        await tester.pump(elapsed);
        expect(find.text('Edit Task'), findsNothing);
        await db.into(db.tasks).insert(task);
        await tester.pumpAndSettle();
        expect(find.text('Edit Task'), findsOneWidget);
        expect(
          tester
              .widgetList<ModalBarrier>(find.byType(ModalBarrier))
              .any((barrier) => (barrier.color?.a ?? 0) > 0),
          isTrue,
        );
        await tester.tap(find.byType(TextField).first);
        await tester.pump();
        expect(tester.testTextInput.hasAnyClients, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text('Edit Task'), findsNothing);
      },
    );
  }

  testWidgets('dirty deep-linked task confirms before Escape closes it', (
    tester,
  ) async {
    await _pumpScheduleWorkspace(
      tester,
      taskTitle: 'Opened from route',
      initialTaskAccountId: _accountId,
      initialTaskListId: _taskListId,
      initialTaskId: 'task-1',
    );

    expect(find.text('Edit Task'), findsOneWidget);
    expect(find.text('Opened from route'), findsWidgets);
    expect(find.byType(ModalBarrier), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'Unsaved route edit');
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('Discard changes?'), findsOneWidget);
    final modalBarrierColors = tester
        .widgetList<ModalBarrier>(find.byType(ModalBarrier))
        .map((barrier) => barrier.color)
        .toList();
    expect(modalBarrierColors.where((color) => color != null && color.a != 0), [
      busyMaxModalBarrierColor(tester.element(find.byType(ModalBarrier).first)),
    ]);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(find.text('Edit Task'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Task'), findsNothing);
    expect(find.text('Opened from route'), findsOneWidget);
    final visibleBarriers = tester
        .widgetList<ModalBarrier>(find.byType(ModalBarrier))
        .where((barrier) => (barrier.color?.a ?? 0) > 0);
    expect(visibleBarriers, isEmpty);
  });

  testWidgets('dirty task resolves a destructive window close request', (
    tester,
  ) async {
    final harness = await _pumpScheduleWorkspace(
      tester,
      taskTitle: 'Protected draft',
      initialTaskAccountId: _accountId,
      initialTaskListId: _taskListId,
      initialTaskId: 'task-1',
    );
    await tester.enterText(find.byType(TextField).first, 'Unsaved window edit');
    await tester.pump();

    final cancelledClose = harness.closeCoordinator.requestClose();
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();

    expect(await cancelledClose, isFalse);
    expect(find.text('Edit Task'), findsOneWidget);
    expect(find.text('Unsaved window edit'), findsOneWidget);

    final confirmedClose = harness.closeCoordinator.requestClose();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    expect(await confirmedClose, isTrue);
    expect(find.text('Edit Task'), findsOneWidget);
  });
}

Future<_ScheduleHarness> _pumpScheduleWorkspace(
  WidgetTester tester, {
  String? taskTitle,
  String? initialTaskAccountId,
  String? initialTaskListId,
  String? initialTaskId,
  TasksRepository Function(AppDatabase db, String accountId)?
  tasksRepositoryFactory,
}) async {
  final database = AppDatabase.memoryForTests();
  addTearDown(database.close);
  await database
      .into(database.accounts)
      .insert(
        AccountsCompanion.insert(
          id: _accountId,
          provider: BusyProvider.google.storageValue,
          authority: 'https://accounts.google.com',
          providerAccountId: _accountId,
          credentialKind: 'oauth',
          displayName: const Value('Schedule test'),
          authState: const Value(accountAuthStateSignedIn),
          createdAtUtc: _nowUtc,
          updatedAtUtc: _nowUtc,
        ),
      );
  await database.taskListsDao.upsertTaskList(
    TaskListsCompanion.insert(
      accountId: _accountId,
      id: _taskListId,
      title: 'Inbox',
      rawJson: '{}',
      createdLocalAtUtc: _nowUtc,
      updatedLocalAtUtc: _nowUtc,
    ),
  );
  await database.taskListsDao.upsertTaskList(
    TaskListsCompanion.insert(
      accountId: _accountId,
      id: _projectListId,
      title: 'Projects',
      rawJson: '{}',
      createdLocalAtUtc: _nowUtc,
      updatedLocalAtUtc: _nowUtc,
    ),
  );
  if (taskTitle != null) {
    await database.tasksDao.upsertTask(
      TasksCompanion.insert(
        accountId: _accountId,
        taskListId: _taskListId,
        id: 'task-1',
        title: taskTitle,
        status: const Value('needsAction'),
        dueUtc: Value(_todayUtc()),
        rawJson: '{"id":"task-1","title":"$taskTitle"}',
        createdLocalAtUtc: _nowUtc,
        updatedLocalAtUtc: _nowUtc,
      ),
    );
  }

  final account = AccountEntity(
    id: _accountId,
    provider: BusyProvider.google,
    authority: 'https://accounts.google.com',
    providerAccountId: _accountId,
    authState: accountAuthStateSignedIn,
    displayName: 'Schedule test',
    email: 'schedule@example.test',
  );
  final closeCoordinator = BusyMaxWindowCloseCoordinator();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(database),
        accountsStreamProvider.overrideWith((ref) => Stream.value([account])),
        activeAccountProvider.overrideWithValue(_accountId),
        localTimeZoneProvider.overrideWithValue('UTC'),
        localSettingsStoreProvider.overrideWithValue(_MemorySettingsStore()),
        taskListsRepositoryForAccountProvider.overrideWith((ref, accountId) {
          return TaskListsRepository(database: database, accountId: accountId);
        }),
        tasksRepositoryForAccountProvider.overrideWith((ref, accountId) {
          return tasksRepositoryFactory?.call(database, accountId) ??
              TasksRepository(database: database, accountId: accountId);
        }),
      ],
      child: localizedTestApp(
        child: BusyMaxWindowCloseScope(
          coordinator: closeCoordinator,
          child: ScheduleWorkspace(
            initialScope: ScheduleScope.tasks,
            initialTaskAccountId: initialTaskAccountId,
            initialTaskListId: initialTaskListId,
            initialTaskId: initialTaskId,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return _ScheduleHarness(database, closeCoordinator);
}

String _todayUtc() {
  final today = DateTime.now();
  return DateTime.utc(today.year, today.month, today.day).toIso8601String();
}

class _ScheduleHarness {
  const _ScheduleHarness(this.database, this.closeCoordinator);

  final AppDatabase database;
  final BusyMaxWindowCloseCoordinator closeCoordinator;
}

class _MemorySettingsStore implements LocalSettingsStore {
  @override
  Future<Map<String, Object?>> load() async => <String, Object?>{};

  @override
  Future<void> save(Map<String, Object?> json) async {}
}

const _accountId = 'google:schedule-test';
const _taskListId = 'inbox';
const _projectListId = 'projects';
const _nowUtc = '2026-07-19T00:00:00.000Z';

class _DelayedCreationRepository extends TasksRepository {
  _DelayedCreationRepository(AppDatabase db, String accountId)
    : super(database: db, accountId: accountId);
  final received = Completer<void>();
  final release = Completer<void>();
  Object? failure;
  var calls = 0;
  @override
  Future<String> createTask(String taskListId, TaskCreateInput input) async {
    calls++;
    if (!received.isCompleted) received.complete();
    await release.future;
    if (failure != null) throw failure!;
    return super.createTask(taskListId, input);
  }
}
