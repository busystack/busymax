import 'dart:async';
import 'dart:convert';

import 'package:busymax/l10n/generated/app_localizations.dart';
import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/calendar_providers/calendar_sync_dto.dart';
import 'package:busymax/src/dav/storage/dav_object_repository.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/features/accounts/data/accounts_repository.dart';
import 'package:busymax/src/features/calendar/data/calendar_repository.dart';
import 'package:busymax/src/features/connectivity/network_connectivity_service.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_toolbar.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_workspace.dart';
import 'package:busymax/src/features/sync/domain_sync_schedule.dart';
import 'package:busymax/src/features/sync/sync_request.dart';
import 'package:busymax/src/features/task_lists/data/task_lists_repository.dart';
import 'package:busymax/src/features/tasks/data/tasks_repository.dart';
import 'package:busymax/src/features/tasks/domain/task_capabilities.dart';
import 'package:busymax/src/journal/journal_repository.dart';
import 'package:busymax/src/journal/presentation/journal_pane.dart';
import 'package:busymax/src/platform/common/desktop_services.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/schedule/schedule_commands.dart';
import 'package:busymax/src/schedule/schedule_filters.dart';
import 'package:busymax/src/schedule/schedule_item.dart';
import 'package:busymax/src/schedule/schedule_range.dart';
import 'package:busymax/src/schedule/schedule_repository.dart';
import 'package:busymax/src/schedule/schedule_scope.dart';
import 'package:busymax/src/schedule/schedule_view_mode.dart';
import 'package:busymax/src/ui/common/flutter_material.dart' as material;
import 'package:busymax/src/ui/windows/windows_journal_page.dart';
import 'package:busymax/src/ui/windows/windows_schedule_day_week_view.dart';
import 'package:busymax/src/ui/windows/windows_schedule_page.dart';
import 'package:drift/drift.dart' show Value;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/local_journal_fixture.dart';
import '../../support/memory_settings_store.dart';
import '../../support/recording_notification_backend.dart';
import '../../test_localized_app.dart';

void main() {
  for (final linux in [true, false]) {
    testWidgets(
      '${linux ? 'Linux' : 'Windows'} Schedule opens the journal editor with J',
      (tester) async {
        final db = AppDatabase.memoryForTests();
        addTearDown(db.close);
        await seedLocalJournalCollection(db);
        await _mount(
          tester,
          db,
          CalendarRepository(database: db),
          linux: linux,
        );
        await tester.pumpAndSettle();
        if (!linux) _focusWorkspace(tester);
        await tester.pump();

        await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
        final editor = find.byType(JournalPane);
        await _until(tester, editor);
        expect(
          tester.widget<JournalPane>(editor).action,
          JournalPaneAction.create,
        );
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'Windows search reads only the settled query and keeps task lists',
    (tester) async {
      final db = AppDatabase.memoryForTests();
      addTearDown(db.close);
      final calendar = CalendarRepository(database: db);
      await _seed(db, calendar);
      final schedule = _CountingSchedule(db);
      final lists = _CountingTaskLists(database: db, accountId: 'account');
      await _mount(
        tester,
        db,
        calendar,
        schedule: schedule,
        taskLists: (_) => lists,
      );
      await tester.pumpAndSettle();
      final label = AppLocalizations.of(
        tester.element(find.byType(WindowsSchedulePage)),
      ).windowsSearch;
      final field = find.byWidgetPredicate(
        (w) => w is TextBox && w.placeholder == label,
      );
      await tester.tap(field);
      await tester.pumpAndSettle();
      final initialReads = lists.reads;
      expect(initialReads, greaterThan(0));
      schedule.queries.clear();
      await tester.enterText(field, 'tar');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(field, 'target');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('Target event'), findsOneWidget);
      expect(schedule.queries, ['target']);
      await tester.enterText(field, 'unrelated');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('Target event'), findsNothing);
      expect(schedule.queries, ['target', 'unrelated']);
      expect(lists.reads, initialReads);

      schedule.queries.clear();
      await tester.enterText(field, 'cancelled');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(tester.widget<TextBox>(field).controller!.text, isEmpty);
      expect(schedule.queries, ['']);
      expect(lists.reads, initialReads);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('read-only journal uses the Schedule Fluent details actions', (
    tester,
  ) async {
    final db = AppDatabase.memoryForTests();
    addTearDown(db.close);
    final calendar = CalendarRepository(database: db);
    await _seed(db, calendar);
    final source = await seedLocalJournalCollection(
      db,
      displayName: 'Shared journals',
    );
    final today = DateTime.now()
        .toIso8601String()
        .substring(0, 10)
        .replaceAll('-', '');
    await DavObjectRepository(database: db).commitConfirmedMutation(
      accountId: source.accountId,
      collectionId: source.id,
      provider: BusyProvider.caldav,
      canonicalObject: DavPreparedObject.parse(
        hrefKey: '/source/shared.ics',
        requestUri: Uri.parse('https://example.invalid/source/shared.ics'),
        etag: '"shared"',
        contentType: 'text/calendar',
        rawIcsBody: [
          'BEGIN:VCALENDAR',
          'VERSION:2.0',
          'PRODID:-//BusyMax//Details test//EN',
          'BEGIN:VJOURNAL',
          'UID:shared@example.invalid',
          'DTSTAMP:20261126T000000Z',
          'DTSTART;VALUE=DATE:$today',
          'SUMMARY:Shared field note',
          'STATUS:DRAFT',
          'DESCRIPTION:Visible note',
          'END:VJOURNAL',
          'END:VCALENDAR',
          '',
        ].join('\r\n'),
      ),
      completedAtUtc: DateTime.utc(2026, 11, 28),
    );
    await (db.update(
      db.davCollections,
    )..where((row) => row.id.equals(source.id))).write(
      const DavCollectionsCompanion(
        currentUserPrivilegesJson: Value('["{DAV:}read"]'),
      ),
    );
    await _mount(tester, db, calendar, view: ScheduleViewMode.agenda);
    await _waitForDetails(
      tester,
      find.widgetWithText(ListTile, 'Shared field note'),
    );
    await tester.tap(find.widgetWithText(ListTile, 'Shared field note'));
    await _waitForDetails(tester, find.byType(ContentDialog));
    final dialog = find.byType(ContentDialog);
    Finder inside(Finder matching) =>
        find.descendant(of: dialog, matching: matching);
    expect(find.byType(JournalPane), findsNothing);
    expect(
      inside(find.textContaining('Status: Draft', findRichText: true)),
      findsWidgets,
    );
    expect(
      inside(find.textContaining('Visible note', findRichText: true)),
      findsWidgets,
    );
    expect(
      inside(find.textContaining('Read-only', findRichText: true)),
      findsWidgets,
    );
    expect(inside(find.byTooltip('Export')), findsOneWidget);
    expect(inside(find.byTooltip('Edit journal entry')), findsNothing);
    expect(inside(find.byTooltip('Delete')), findsNothing);
    await tester.tap(inside(find.byTooltip('Close')));
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
  });

  testWidgets(
    'Fluent journal editor uses native grouped actions and confirms discard',
    (tester) async {
      final db = AppDatabase.memoryForTests();
      addTearDown(db.close);
      final calendar = CalendarRepository(database: db);
      await _seed(db, calendar);
      final source = await seedLocalJournalCollection(
        db,
        displayName: 'Field notes',
      );
      final journals = JournalRepository(db);
      await _mount(tester, db, calendar, view: ScheduleViewMode.agenda);
      unawaited(
        showWindowsJournalDialog(
          tester.element(find.byType(WindowsSchedulePage)),
          JournalPaneAction.create,
          sourceId: source.id,
          accountId: source.accountId,
        ),
      );
      final editor = find.byType(JournalPane);
      Finder inside(Finder finder) =>
          find.descendant(of: editor, matching: finder);
      final title = inside(
        find.descendant(
          of: find.widgetWithText(InfoLabel, 'Title'),
          matching: find.byType(TextBox),
        ),
      );
      await _waitForDetails(tester, title);
      expect(
        inside(find.widgetWithText(ListTile, 'Choose file…')),
        findsOneWidget,
      );
      expect(inside(find.widgetWithText(ListTile, 'Web link')), findsOneWidget);

      final webLink = inside(find.widgetWithText(ListTile, 'Web link'));
      await tester.ensureVisible(webLink);
      await tester.tap(webLink);
      await tester.pumpAndSettle();
      final url = inside(
        find.byWidgetPredicate(
          (widget) => widget is TextBox && widget.placeholder == 'Web link',
        ),
      );
      expect(url, findsOneWidget);
      expect(find.byType(ContentDialog), findsOneWidget);
      await tester.enterText(url, 'invalid link');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        find.text('Enter an absolute URL, including its scheme.'),
        findsOneWidget,
      );
      await tester.tap(inside(find.byTooltip('Cancel')));
      await tester.pumpAndSettle();
      expect(url, findsNothing);
      expect(webLink, findsOneWidget);
      expect(
        inside(find.widgetWithText(ListTile, 'Technical details')),
        findsOneWidget,
      );
      expect(inside(find.text('Journal details')), findsNothing);

      final details = inside(find.text('Organization'));
      await tester.ensureVisible(details);
      await tester.tap(details);
      await tester.pumpAndSettle();
      expect(inside(find.text('Status')), findsOneWidget);
      expect(inside(find.text('Not specified')), findsWidgets);
      expect(inside(find.text('TZID')), findsNothing);
      expect(inside(find.text('Property type')), findsNothing);

      await tester.ensureVisible(title);
      await tester.enterText(title, 'Changes in the Fluent editor');
      await _waitForDetails(tester, inside(find.text('Cancel')));
      await tester.tap(inside(find.text('Cancel')));
      final confirmation = find.widgetWithText(
        ContentDialog,
        'Discard changes?',
      );
      await _waitForDetails(tester, confirmation);
      await tester.tap(
        find.descendant(of: confirmation, matching: find.text('Cancel')),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextBox>(title).controller!.text,
        'Changes in the Fluent editor',
      );

      await tester.tap(inside(find.text('Cancel')));
      await _waitForDetails(tester, confirmation);
      await tester.tap(
        find.descendant(of: confirmation, matching: find.text('Discard')),
      );
      for (
        var attempt = 0;
        attempt < 30 && editor.evaluate().isNotEmpty;
        attempt++
      ) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
      }
      expect(editor, findsNothing);
      expect(await tester.runAsync(journals.listNewDrafts), isEmpty);
    },
  );

  for (final linux in [false, true]) {
    testWidgets(
      '${linux ? 'Linux' : 'Windows'} Refresh all submits manual ordinary work and settles quietly',
      (tester) async {
        final db = AppDatabase.memoryForTests();
        addTearDown(db.close);
        final calendar = CalendarRepository(database: db);
        await _seed(db, calendar);
        final release = Completer<void>();
        final requests = <SyncRequest>[];
        await _mount(
          tester,
          db,
          calendar,
          linux: linux,
          refresh: (scope, {strategy = SyncStrategy.ordinary}) async {
            final request = (
              scope: scope,
              origin: SyncTrigger.manual,
              strategy: strategy,
            );
            requests.add(request);
            await release.future;
            return SyncOutcome(request, SyncDisposition.completed);
          },
        );
        await tester.pumpAndSettle();
        expect(requests, isEmpty);
        final coverage = find.byKey(
          const ValueKey('schedule-coverage-warning'),
        );
        expect(coverage, findsNothing);
        if (linux) {
          await tester.tap(
            find.byKey(const ValueKey('schedule-refresh-button')),
          );
        } else {
          await tester.tap(find.byTooltip('See more'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Refresh all'));
        }
        await tester.pump();
        expect(requests.single.scope, allSyncScope);
        expect(requests.single.strategy, SyncStrategy.ordinary);
        release.complete();
        await tester.pumpAndSettle();
        expect(coverage, findsNothing);
        expect(find.byType(material.SnackBar), findsNothing);
        expect(find.text('All accounts refreshed'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  for (final preference in [
    'none',
    'invalid-default',
    'default',
    'last-used',
  ]) {
    testWidgets(
      'Windows creates in eligible hidden list with $preference preference',
      (tester) async {
        final db = AppDatabase.memoryForTests();
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          await db.close();
        });
        final calendar = CalendarRepository(database: db);
        await _seed(db, calendar);
        final container = await _mount(tester, db, calendar);
        await tester.pumpAndSettle();
        final settings = container.read(appSettingsControllerProvider.notifier);
        await settings.setTaskListVisibleInSchedule(
          accountId: 'account',
          taskListId: 'list',
          visible: false,
        );
        const destination = CreationDestination(
          accountId: 'account',
          id: 'list',
        );
        if (preference == 'default') {
          await settings.setDefaultTaskList(destination);
        }
        if (preference == 'last-used') {
          await settings.rememberTaskList(destination);
        }
        if (preference == 'invalid-default') {
          await settings.setDefaultTaskList(
            const CreationDestination(accountId: 'missing', id: 'missing'),
          );
        }
        await tester.pumpAndSettle();
        await tester.tap(_createMenu());
        await tester.pumpAndSettle();
        final action = tester.widget<FlyoutListTile>(
          find.ancestor(
            of: find.text('New task'),
            matching: find.byType(FlyoutListTile),
          ),
        );
        expect(action.onPressed, isNotNull);
        await tester.tap(find.text('New task'));
        await _until(tester, find.byType(ContentDialog));
        expect(find.byType(ContentDialog), findsOneWidget);
        expect(find.text('No task lists have been synced yet.'), findsNothing);
        expect(find.byType(TextBox), findsWidgets);
        final selected = tester
            .widgetList<ComboBox<TaskListEntity>>(
              find.byType(ComboBox<TaskListEntity>),
            )
            .single
            .value!;
        expect(selected.accountId, 'account');
        expect(selected.id, 'list');
        expect(
          container
              .read(appSettingsControllerProvider)
              .isTaskListVisibleInSchedule('account', 'list'),
          isFalse,
        );
        await tester.tap(find.text('Cancel').last);
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  for (final exclusion in ['read-only', 'pending-deletion']) {
    testWidgets('Windows creation rejects $exclusion destinations', (
      tester,
    ) async {
      final db = AppDatabase.memoryForTests();
      final calendar = CalendarRepository(database: db);
      addTearDown(db.close);
      await _seed(db, calendar, provider: BusyProvider.nextcloud);
      await db
          .update(db.calendarSources)
          .write(const CalendarSourcesCompanion(readOnly: Value(true)));
      if (exclusion == 'pending-deletion') {
        await db
            .update(db.taskLists)
            .write(const TaskListsCompanion(pendingDelete: Value(true)));
      }
      await _mount(
        tester,
        db,
        calendar,
        davCapabilities: exclusion == 'read-only'
            ? nextcloudTaskCollectionCapabilities.asReadOnly()
            : nextcloudTaskCollectionCapabilities,
      );
      await tester.pumpAndSettle();
      expect(_eventAction(tester).onPressed, isNull);
      expect((await _taskAction(tester)).onPressed, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      _focusWorkspace(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.pumpAndSettle();
      expect(find.byType(ContentDialog), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets('Linux Schedule rejects a visible read-only DAV task list', (
    tester,
  ) async {
    final db = AppDatabase.memoryForTests();
    addTearDown(db.close);
    final calendar = CalendarRepository(database: db);
    await _seed(db, calendar, provider: BusyProvider.nextcloud);
    await _mount(
      tester,
      db,
      calendar,
      linux: true,
      davCapabilities: nextcloudTaskCollectionCapabilities.asReadOnly(),
    );
    await tester.pumpAndSettle();
    final toolbar = tester.widget<ScheduleToolbar>(
      find.byType(ScheduleToolbar),
    );
    expect(toolbar.canCreateTask, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Windows creation availability follows destination additions and removals',
    (tester) async {
      final db = AppDatabase.memoryForTests();
      final calendar = CalendarRepository(database: db);
      addTearDown(db.close);
      await _mount(tester, db, calendar);
      await tester.pumpAndSettle();
      final workspace = tester.state(find.byType(WindowsSchedulePage));
      expect(_eventAction(tester).onPressed, isNull);
      expect((await _taskAction(tester)).onPressed, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await _seed(db, calendar);
      await tester.pumpAndSettle();
      expect(_eventAction(tester).onPressed, isNotNull);
      expect((await _taskAction(tester)).onPressed, isNotNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      _focusWorkspace(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await _until(tester, find.byType(ContentDialog));
      expect(find.byType(ComboBox<TaskListEntity>), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      await db
          .update(db.taskLists)
          .write(const TaskListsCompanion(pendingDelete: Value(true)));
      await db
          .update(db.calendarSources)
          .write(const CalendarSourcesCompanion(readOnly: Value(true)));
      await tester.pumpAndSettle();
      expect(_eventAction(tester).onPressed, isNull);
      expect((await _taskAction(tester)).onPressed, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      _focusWorkspace(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.pumpAndSettle();
      expect(find.byType(ContentDialog), findsNothing);
      expect(tester.state(find.byType(WindowsSchedulePage)), same(workspace));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  for (final linux in [false, true]) {
    for (final filter in ['scope', 'search', 'hidden']) {
      testWidgets(
        '${linux ? 'Linux' : 'Windows'} reminder Open resolves local day and exact event with $filter filter',
        (tester) async {
          final db = AppDatabase.memoryForTests();
          addTearDown(() async {
            await tester.pumpWidget(const SizedBox.shrink());
            await db.close();
          });
          final calendar = CalendarRepository(database: db);
          await _seed(db, calendar);
          final event = await db.select(db.calendarEvents).getSingle();
          // Written September 16 in Tokyo is September 15 on UTC and Vancouver hosts.
          final year = DateTime.now().year;
          final instant = DateTime.utc(year, 9, 15, 15, 30);
          final local = instant.toLocal();
          expect(local.day, isNot(16));
          await db
              .update(db.calendarEvents)
              .write(
                CalendarEventsCompanion(
                  allDay: const Value(false),
                  startDate: const Value(null),
                  endDate: const Value(null),
                  startDateTime: Value('$year-09-16T00:30:00'),
                  endDateTime: Value('$year-09-16T01:30:00'),
                  startTimeZone: Value(
                    filter == 'hidden' ? 'Custom/Embedded' : 'Asia/Tokyo',
                  ),
                  endTimeZone: Value(
                    filter == 'hidden' ? 'Custom/Embedded' : 'Asia/Tokyo',
                  ),
                  description: const Value('Exact notification event details'),
                  webLink: const Value('https://calendar.example.test/event'),
                  attachmentsJson: const Value(
                    '[{"fileUrl":"https://example.test/agenda",'
                    '"title":"Agenda attachment"}]',
                  ),
                  rawJson: Value(
                    filter == 'hidden'
                        ? jsonEncode({
                            'hangoutLink': 'https://meet.example.test/room',
                            'startUtc': instant.toIso8601String(),
                            'endUtc': instant
                                .add(const Duration(hours: 1))
                                .toIso8601String(),
                          })
                        : '{"hangoutLink":"https://meet.example.test/room"}',
                  ),
                ),
              );
          if (filter == 'hidden') {
            await calendar.setSourceSelected(event.calendarSourceId, false);
          }
          final container = await _mount(
            tester,
            db,
            calendar,
            linux: linux,
            scope: filter == 'scope' ? ScheduleScope.tasks : ScheduleScope.all,
          );
          await tester.pumpAndSettle();
          if (filter == 'search') {
            if (linux) {
              await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
              await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
              await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
              await tester.pumpAndSettle();
              await tester.enterText(
                find.byType(material.TextField).first,
                'unrelated search',
              );
            } else {
              await tester.enterText(
                find.byType(TextBox).first,
                'unrelated search',
              );
            }
            await tester.pump(const Duration(milliseconds: 400));
            await tester.pumpAndSettle();
          }
          await db
              .into(db.notificationSchedule)
              .insert(
                NotificationScheduleCompanion.insert(
                  id: 'event-reminder',
                  accountId: 'account',
                  sourceType: 'event',
                  sourceId: event.id,
                  scheduledAtUtc: instant.millisecondsSinceEpoch,
                  sentAtUtc: const Value(1),
                  title: event.title,
                  createdAtLocal: 0,
                  updatedAtLocal: 0,
                ),
              );
          ScheduleWorkspaceCommand? received;
          final subscription = container.listen(
            scheduleWorkspaceCommandProvider,
            (_, command) {
              if (command != null) received = command;
            },
          );
          addTearDown(subscription.close);
          await container
              .read(notificationSchedulerProvider)
              .handleActivation(
                notificationScheduleId: 'event-reminder',
                action: 'open',
              );
          container.read(notificationSchedulerProvider).stop();
          container.read(operationalNotificationCoordinatorProvider).stop();
          expect(received?.date, local);
          expect(received?.itemId, event.id);
          await _until(
            tester,
            find.textContaining('Exact notification event details'),
          );
          expect(
            find.textContaining('Exact notification event details'),
            findsOneWidget,
          );
          expect(find.text('Join meeting'), findsOneWidget);
          expect(find.textContaining('UTC'), findsWidgets);
          expect(find.textContaining('Asia/Tokyo'), findsNothing);
          expect(find.textContaining('Custom/Embedded'), findsNothing);
          expect(find.text('Event link'), findsOneWidget);
          expect(find.text('Agenda attachment'), findsOneWidget);
          if (!linux) {
            final planner = tester.widget<WindowsScheduleDayWeekView>(
              find.byType(WindowsScheduleDayWeekView),
            );
            expect(
              planner.initialDate,
              DateTime(local.year, local.month, local.day),
            );
          }
          expect(
            (await db.select(db.calendarSources).getSingle()).selected,
            filter != 'hidden',
          );
          if (linux && filter == 'hidden') {
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await tester.pumpAndSettle();
            // The planner schedules its final cell measurements on the next turn.
            await tester.pump(Duration.zero);
            expect(find.text('Target event'), findsNothing);
            expect(
              (await db.select(db.calendarSources).getSingle()).selected,
              isFalse,
            );
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'Linux task reminder opens its exact all-day task from Events scope',
    (tester) async {
      final db = AppDatabase.memoryForTests();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await db.close();
      });
      final calendar = CalendarRepository(database: db);
      await _seed(db, calendar);
      final date = DateTime.now();
      await db.tasksDao.upsertTask(
        TasksCompanion.insert(
          accountId: 'account',
          taskListId: 'list',
          id: 'task-reminder-target',
          title: 'Target task',
          notes: const Value('Exact notification task details'),
          dueUtc: Value(date.toIso8601String().substring(0, 10)),
          status: const Value('needsAction'),
          rawJson: '{}',
          createdLocalAtUtc: _now,
          updatedLocalAtUtc: _now,
        ),
      );
      final container = await _mount(
        tester,
        db,
        calendar,
        linux: true,
        scope: ScheduleScope.events,
      );
      await tester.pumpAndSettle();
      expect(find.text('Target task'), findsNothing);
      await db
          .into(db.notificationSchedule)
          .insert(
            NotificationScheduleCompanion.insert(
              id: 'task-reminder',
              accountId: 'account',
              sourceType: 'task',
              sourceId: 'task-reminder-target',
              scheduledAtUtc: date.toUtc().millisecondsSinceEpoch,
              sentAtUtc: const Value(1),
              title: 'Target task',
              createdAtLocal: 0,
              updatedAtLocal: 0,
            ),
          );
      await container
          .read(notificationSchedulerProvider)
          .handleActivation(
            notificationScheduleId: 'task-reminder',
            action: 'open',
          );
      container.read(notificationSchedulerProvider).stop();
      container.read(operationalNotificationCoordinatorProvider).stop();
      await _until(tester, find.text('Exact notification task details'));
      expect(find.text('Exact notification task details'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a pending notification opens its exact event across date and visibility filters',
    (tester) async {
      final db = AppDatabase.memoryForTests();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await db.close();
      });
      final calendar = CalendarRepository(database: db);
      await _seed(db, calendar);
      final id = CalendarRepository.eventId(
        accountId: 'account',
        provider: BusyProvider.google,
        providerCalendarId: 'calendar',
        providerEventId: 'event',
      );
      final source = (await calendar.listVisibleSources(['account'])).single;
      final container = await _mount(
        tester,
        db,
        calendar,
        command: ScheduleWorkspaceCommand(
          ScheduleWorkspaceCommandKind.openCalendarEvent,
          1,
          date: DateTime(2030, 9, 15),
          accountId: 'account',
          sourceId: source.id,
          itemId: id,
        ),
      );
      await _until(tester, find.byType(ContentDialog));
      expect(
        find.descendant(
          of: find.byType(ContentDialog),
          matching: find.text('Target event'),
        ),
        findsOneWidget,
      );
      final planner = tester.widget<WindowsScheduleDayWeekView>(
        find.byType(WindowsScheduleDayWeekView),
      );
      expect(planner.initialDate, DateTime(2030, 9, 15));
      expect(container.read(scheduleWorkspaceCommandProvider), isNull);
      await tester.tap(find.byTooltip('Close').last);
      await tester.pumpAndSettle();
      container.read(scheduleWorkspaceCommandProvider.notifier).state =
          const ScheduleWorkspaceCommand(ScheduleWorkspaceCommandKind.today, 2);
      await tester.pumpAndSettle();
      final today = DateTime.now();
      final todayPlanner = tester.widget<WindowsScheduleDayWeekView>(
        find.byType(WindowsScheduleDayWeekView),
      );
      expect(
        todayPlanner.initialDate,
        DateTime(today.year, today.month, today.day),
      );
      expect(todayPlanner.daysShowed, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Schedule refreshes background edits with unchanged account/source identifiers',
    (tester) async {
      final db = AppDatabase.memoryForTests();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await db.close();
      });
      final calendar = CalendarRepository(database: db);
      await _seed(db, calendar, date: DateTime.now());
      await _mount(tester, db, calendar);
      await _until(tester, find.text('Target event'));
      await (db.update(db.calendarEvents)).write(
        const CalendarEventsCompanion(title: Value('Background update')),
      );
      await _until(tester, find.text('Background update'));
      expect(find.text('Target event'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'task notification remains pending until sync inserts the exact task',
    (tester) async {
      final db = AppDatabase.memoryForTests();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await db.close();
      });
      final calendar = CalendarRepository(database: db);
      await _seed(db, calendar);
      final container = await _mount(
        tester,
        db,
        calendar,
        command: const ScheduleWorkspaceCommand(
          ScheduleWorkspaceCommandKind.openTask,
          3,
          accountId: 'account',
          sourceId: 'list',
          itemId: 'late-task',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ContentDialog), findsNothing);
      await db.tasksDao.upsertTask(
        TasksCompanion.insert(
          accountId: 'account',
          taskListId: 'list',
          id: 'late-task',
          title: 'Synced notification task',
          status: const Value('completed'),
          rawJson: '{}',
          createdLocalAtUtc: _now,
          updatedLocalAtUtc: _now,
        ),
      );
      await _until(tester, find.byType(ContentDialog));
      expect(
        find.descendant(
          of: find.byType(ContentDialog),
          matching: find.text('Synced notification task'),
        ),
        findsOneWidget,
      );
      expect(container.read(scheduleWorkspaceCommandProvider), isNull);
      await tester.tap(find.byTooltip('Close').last);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

Future<void> _waitForDetails(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 100 && finder.evaluate().isEmpty; attempt++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
  expect(finder, findsOneWidget);
  await tester.pumpAndSettle();
}

class _CountingSchedule extends ScheduleRepository {
  _CountingSchedule(super.database);
  final queries = <String>[];

  @override
  Future<List<ScheduleItem>> listItems({
    required ScheduleRange range,
    ScheduleFilters filters = const ScheduleFilters(),
  }) {
    queries.add(filters.query);
    return super.listItems(range: range, filters: filters);
  }
}

class _CountingTaskLists extends TaskListsRepository {
  _CountingTaskLists({required super.database, required super.accountId});
  int reads = 0;

  @override
  Stream<List<TaskListEntity>> watchTaskLists() =>
      super.watchTaskLists().map((lists) {
        reads++;
        return lists;
      });

  @override
  Future<List<TaskListEntity>> listTaskLists() {
    reads++;
    return super.listTaskLists();
  }
}

Future<ProviderContainer> _mount(
  WidgetTester tester,
  AppDatabase db,
  CalendarRepository calendar, {
  ScheduleRepository? schedule,
  TaskListsRepository Function(String)? taskLists,
  ScheduleWorkspaceCommand? command,
  bool linux = false,
  ManualSyncRunner? refresh,
  ScheduleScope scope = ScheduleScope.all,
  ScheduleViewMode view = ScheduleViewMode.day,
  TaskCollectionCapabilities davCapabilities =
      nextcloudTaskCollectionCapabilities,
}) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      if (refresh != null) manualSyncRunnerProvider.overrideWithValue(refresh),
      databaseProvider.overrideWithValue(db),
      davTaskCollectionCapabilitiesProvider.overrideWith(
        (ref, key) => Stream.value(davCapabilities),
      ),
      desktopWindowServiceProvider.overrideWithValue(
        const NoOpDesktopWindowService(),
      ),
      desktopNotificationBackendProvider.overrideWithValue(
        RecordingNotificationBackend(),
      ),
      networkAvailabilityProvider.overrideWith(
        (ref) => Stream.value(NetworkAvailability.online),
      ),
      localTimeZoneProvider.overrideWithValue('UTC'),
      localSettingsStoreProvider.overrideWithValue(MemorySettingsStore()),
      initialAppSettingsProvider.overrideWithValue(
        AppSettings.defaults().copyWith(scheduleViewMode: view),
      ),
      accountsRepositoryProvider.overrideWithValue(
        AccountsRepository(database: db),
      ),
      calendarRepositoryProvider.overrideWithValue(calendar),
      scheduleRepositoryProvider.overrideWithValue(
        schedule ?? ScheduleRepository(db),
      ),
      taskListsRepositoryForAccountProvider.overrideWith(
        (ref, id) =>
            taskLists?.call(id) ??
            TaskListsRepository(database: db, accountId: id),
      ),
      tasksRepositoryForAccountProvider.overrideWith(
        (ref, id) => TasksRepository(database: db, accountId: id),
      ),
    ],
  );
  addTearDown(container.dispose);
  container.read(scheduleWorkspaceCommandProvider.notifier).state = command;
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: linux
          ? localizedTestApp(child: ScheduleWorkspace(initialScope: scope))
          : FluentApp(
              localizationsDelegates: const [AppLocalizations.delegate],
              supportedLocales: AppLocalizations.supportedLocales,
              home: const WindowsSchedulePage(),
            ),
    ),
  );
  return container;
}

Future<void> _seed(
  AppDatabase db,
  CalendarRepository calendar, {
  DateTime? date,
  BusyProvider provider = BusyProvider.google,
}) async {
  await db
      .into(db.accounts)
      .insert(
        AccountsCompanion.insert(
          id: 'account',
          provider: provider.storageValue,
          authority: provider == BusyProvider.nextcloud
              ? 'https://cloud.example.test/'
              : 'https://accounts.google.com',
          providerAccountId: 'me@example.test',
          credentialKind: provider == BusyProvider.nextcloud
              ? 'nextcloud_app_password'
              : 'oauth',
          authState: const Value('signed_in'),
          createdAtUtc: _now,
          updatedAtUtc: _now,
        ),
      );
  await db.taskListsDao.upsertTaskList(
    TaskListsCompanion.insert(
      accountId: 'account',
      id: 'list',
      title: 'Tasks',
      rawJson: '{}',
      createdLocalAtUtc: _now,
      updatedLocalAtUtc: _now,
    ),
  );
  await calendar.upsertSource(
    accountId: 'account',
    source: const CalendarSourceDto(
      provider: BusyProvider.google,
      providerCalendarId: 'calendar',
      summary: 'Calendar',
    ),
  );
  final day = date ?? DateTime(2030, 9, 15);
  await calendar.upsertEvent(
    accountId: 'account',
    event: CalendarEventDto(
      provider: BusyProvider.google,
      providerCalendarId: 'calendar',
      providerEventId: 'event',
      title: 'Target event',
      allDay: true,
      startDate: day.toIso8601String().substring(0, 10),
      endDate: DateTime(
        day.year,
        day.month,
        day.day + 1,
      ).toIso8601String().substring(0, 10),
      updatedAtServer: _now,
    ),
  );
}

Future<void> _until(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 30));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
  }
  expect(finder, findsWidgets);
  await tester.pumpAndSettle();
}

Finder _createMenu() => find.byWidgetPredicate(
  (widget) =>
      widget is DropDownButton &&
      widget.items.whereType<MenuFlyoutItem>().any(
        (item) =>
            item.text is Text && (item.text as Text).data == 'Journal Entry',
      ),
);

MenuFlyoutItem _eventAction(WidgetTester tester) => tester
    .widget<DropDownButton>(_createMenu())
    .items
    .whereType<MenuFlyoutItem>()
    .singleWhere(
      (item) => item.text is Text && (item.text as Text).data == 'New event',
    );

Future<FlyoutListTile> _taskAction(WidgetTester tester) async {
  await tester.tap(_createMenu());
  await tester.pumpAndSettle();
  return tester.widget<FlyoutListTile>(
    find.ancestor(
      of: find.text('New task'),
      matching: find.byType(FlyoutListTile),
    ),
  );
}

void _focusWorkspace(WidgetTester tester) {
  final scaffold = find.descendant(
    of: find.byType(WindowsSchedulePage),
    matching: find.byType(ScaffoldPage),
  );
  Focus.of(tester.element(scaffold)).requestFocus();
}

const _now = '2026-09-01T12:00:00Z';
