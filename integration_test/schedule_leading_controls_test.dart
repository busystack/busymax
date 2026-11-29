import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:busymax/src/android/android_app.dart';
import 'package:busymax/src/android/android_notifications.dart';
import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/app/app_router.dart';
import 'package:busymax/src/app/busymax_app.dart';
import 'package:busymax/src/app/windows/windows_busymax_app.dart';
import 'package:busymax/src/config/build_config.dart';
import 'package:busymax/src/dav/ical/ical_document.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/journal/journal_repository.dart';
import 'package:busymax/src/ui/common/schedule/schedule_presentation.dart';
import 'package:busymax/src/platform/common/desktop_services.dart';
import 'package:busymax/src/schedule/schedule_view_mode.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busymax/src/ui/windows/windows_schedule_page.dart';
import 'package:drift/drift.dart' show Value;
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:infinite_calendar_view/infinite_calendar_view.dart' as icv;
import 'package:busymax/src/ui/common/schedule/schedule_interactions.dart';
import 'package:path_provider/path_provider.dart';

import '../test/support/local_journal_fixture.dart';
import '../test/support/memory_settings_store.dart';
import '../test/support/schedule_parity_fixture.dart';
import 'support/journal_workflow.dart'
    show waitJournalWidget, openJournalSearch, journalScheduleSearchInput;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final preview = Platform.environment['BUSYMAX_FLUENT_EDITOR_PREVIEW'] == '1';
  final selectedTheme = Platform.environment['BUSYMAX_EDITOR_REVIEW_THEME'];
  final windows = Platform.isWindows || preview;
  final platform = windows
      ? 'windows'
      : Platform.isAndroid
      ? 'android'
      : 'linux';
  testWidgets('$platform Schedule task controls in every view', (tester) async {
    final database = AppDatabase.memoryForTests();
    await tester.runAsync(() => _seed(database));
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        if (windows)
          systemAppearanceSourceProvider.overrideWithValue(
            const _ComparisonAppearance(),
          ),
        initialAppSettingsProvider.overrideWithValue(
          AppSettings.defaults().copyWith(
            scheduleViewMode: ScheduleViewMode.agenda,
            androidScheduleViewMode: ScheduleViewMode.agenda,
          ),
        ),
        localSettingsStoreProvider.overrideWithValue(MemorySettingsStore()),
        if (Platform.isAndroid) ...[
          buildConfigProvider.overrideWithValue(BuildConfig.forAndroid()),
          androidNotificationServiceProvider.overrideWith((ref) {
            final service = AndroidNotificationService(
              database: database,
              settings: AppSettings.defaults,
            );
            ref.onDispose(service.dispose);
            return service;
          }),
        ],
      ],
    );
    addTearDown(() async {
      container.dispose();
      await database.close();
    });
    if (windows) {
      windowsAppRouter.go('/schedule');
    } else if (Platform.isLinux) {
      container.read(appRouterProvider).go('/schedule');
    }
    final captureKey = GlobalKey();
    tester.testTextInput.register();
    await tester.pumpWidget(
      RepaintBoundary(
        key: captureKey,
        child: UncontrolledProviderScope(
          container: container,
          child: windows
              ? const WindowsBusyMaxApp()
              : Platform.isAndroid
              ? const AndroidBusyMaxApp()
              : const LinuxBusyMaxApp(),
        ),
      ),
    );
    final folder = await tester.runAsync(() async {
      final override = Platform.environment['BUSYMAX_LEADING_REVIEW_DIR'];
      return Directory(
        override ??
            '${(await getTemporaryDirectory()).path}/leading-comparison',
      )..createSync(recursive: true);
    });
    final settings = container.read(appSettingsControllerProvider.notifier);
    final themes = [
      BusyMaxThemeModePreference.light,
      BusyMaxThemeModePreference.dark,
    ].where((theme) => selectedTheme == null || theme.name == selectedTheme);
    Finder control(bool value) => find
        .byWidgetPredicate(
          (widget) =>
              widget is ScheduleTaskLeading &&
              widget.label == 'Leading control task' &&
              widget.value == value,
          description: 'Leading control task with completed=$value',
        )
        .hitTestable();

    Future<void> verify(String mode, BusyMaxThemeModePreference theme) async {
      final checkbox = control(false);
      await waitJournalWidget(tester, checkbox);
      expect(
        tester.getSize(checkbox.first).width,
        !windows && Platform.isLinux
            ? 24
            : greaterThanOrEqualTo(windows ? 24 : 30),
      );
      final where = tester.getCenter(checkbox.first);
      await tester.tapAt(where);
      await waitJournalWidget(tester, control(true));
      expect(
        find.byKey(const ValueKey('schedule-item-details-scroll')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('android-schedule-details-scroll')),
        findsNothing,
      );
      expect(find.byType(fluent.ContentDialog), findsNothing);
      if (mode == 'day' || mode == 'week' || mode == 'month') {
        expect(
          ScheduleInteractionRegion.maybeOf(tester.element(control(true).first))
              ?.active,
          isNot(true),
        );
      }

      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final surface =
            captureKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await surface.toImage(
          pixelRatio: tester.view.devicePixelRatio,
        );
        try {
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!;
          await File('${folder!.path}/$platform-${theme.name}-$mode.png')
              .writeAsBytes(data.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
      await tester.tap(control(true).first);
      await waitJournalWidget(tester, control(false));
      final task = await tester.runAsync(
        () => (database.select(
          database.tasks,
        )..where((row) => row.id.equals('date-only-task'))).getSingle(),
      );
      expect(task?.status, isNot('completed'));
      expect(
        find.byKey(const ValueKey('schedule-item-details-scroll')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('android-schedule-details-scroll')),
        findsNothing,
      );
      expect(find.byType(fluent.ContentDialog), findsNothing);
      debugPrint(
        'LEADING_CONTROLS $platform ${theme.name} $mode COMPLETE_AND_REOPEN',
      );
    }

    for (final theme in themes) {
      await tester.runAsync(() => settings.setThemeModePreference(theme));
      for (final mode in [
        ScheduleViewMode.day,
        ScheduleViewMode.week,
        ScheduleViewMode.month,
        ScheduleViewMode.agenda,
      ]) {
        if (windows) {
          final menu = find
              .byWidgetPredicate(
                (widget) =>
                    widget is fluent.DropDownButton &&
                    widget.items.any(
                      (item) =>
                          item is fluent.MenuFlyoutItem &&
                          item.text is Text &&
                          (item.text as Text).data == 'Agenda',
                    ),
              )
              .hitTestable();
          await waitJournalWidget(tester, menu);
          await tester.tap(menu);
          final label = switch (mode) {
            ScheduleViewMode.day => 'Day',
            ScheduleViewMode.week => 'Week',
            ScheduleViewMode.month => 'Month',
            ScheduleViewMode.agenda => 'Agenda',
            ScheduleViewMode.year => 'Year',
          };
          final option = find.text(label).hitTestable();
          await waitJournalWidget(tester, option);
          await tester.tap(option.last);
          final surface = switch (mode) {
            ScheduleViewMode.day || ScheduleViewMode.week => find.byKey(
              ValueKey('windows-${mode.name}-planner'),
            ),
            ScheduleViewMode.month => find.byType(WindowsScheduleMonthView),
            ScheduleViewMode.agenda => find.text('Agenda'),
            ScheduleViewMode.year => find.byType(WindowsScheduleYearView),
          };
          await waitJournalWidget(tester, surface);
        } else {
          await tester.runAsync(
            () => Platform.isAndroid
                ? settings.setAndroidScheduleViewMode(mode)
                : settings.setScheduleViewMode(mode),
          );
        }
        await tester.pumpAndSettle();
        if (mode == ScheduleViewMode.week && Platform.isAndroid) {
          final planner = find.byType(icv.EventsPlanner);
          await waitJournalWidget(tester, planner);
          tester
              .state<icv.EventsPlannerState>(planner)
              .jumpToDate(DateTime.now());
          await tester.pumpAndSettle();
        }
        if (mode == ScheduleViewMode.month) {
          final widget = find.byWidgetPredicate(
            (widget) =>
                widget is ScheduleTaskLeading &&
                widget.label == 'Leading control task',
          );
          final grids = find.byType(GridView).hitTestable();
          await waitJournalWidget(tester, grids);
          await tester.scrollUntilVisible(
            widget,
            120,
            scrollable: find
                .descendant(of: grids.last, matching: find.byType(Scrollable))
                .first,
          );
        }
        await verify(mode.name, theme);
      }
    }
    final search = windows
        ? find.byWidgetPredicate(
            (widget) =>
                widget is fluent.TextBox && widget.placeholder == 'Search',
          )
        : journalScheduleSearchInput();
    if (!windows) await openJournalSearch(tester);
    await waitJournalWidget(tester, search);
    await tester.enterText(search, 'Leading control');
    FocusManager.instance.primaryFocus?.unfocus();
    for (final theme in themes) {
      await tester.runAsync(() => settings.setThemeModePreference(theme));
      await tester.pumpAndSettle();
      await verify('search', theme);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Future<void> _seed(AppDatabase database) async {
  await seedScheduleParityFixture(
    database,
    notes: 'Check the schedule and confirm the room.',
  );
  await database.delete(database.calendarEvents).go();
  await (database.delete(
    database.tasks,
  )..where((row) => row.id.isNotValue('date-only-task'))).go();
  await (database.update(database.tasks)
        ..where((row) => row.id.equals('date-only-task')))
      .write(const TasksCompanion(title: Value('Leading control task')));
  final today = DateTime.now();
  final eventStart = DateTime(today.year, today.month, today.day, 9);
  final eventEnd = eventStart.add(const Duration(hours: 1));
  await database
      .into(database.calendarEvents)
      .insert(
        CalendarEventsCompanion.insert(
          id: 'leading-event',
          accountId: 'google:populated',
          calendarSourceId: 'calendar',
          provider: 'google',
          providerCalendarId: 'calendar',
          providerEventId: 'leading-event',
          title: 'Leading control event',
          startDateTime: Value(eventStart.toIso8601String()),
          endDateTime: Value(eventEnd.toIso8601String()),
          rawJson: const Value('{}'),
          createdAtLocal: 1,
          updatedAtLocal: 1,
        ),
      );
  final source = await seedLocalJournalCollection(
    database,
    displayName: 'Field notes',
  );
  await (database.update(database.davCollections)
        ..where((row) => row.id.equals(source.id)))
      .write(const DavCollectionsCompanion(color: Value('#7c58b0')));
  final journalDay = today
      .toIso8601String()
      .substring(0, 10)
      .replaceAll('-', '');
  final dated = IcalDocument.parse(
    'BEGIN:VCALENDAR\r\nBEGIN:VJOURNAL\r\n'
    'DTSTART:${journalDay}T091500\r\nEND:VJOURNAL\r\nEND:VCALENDAR\r\n',
  ).calendarComponents.single;
  final journals = JournalRepository(database);
  await journals.create(
    source,
    title: 'Leading control journal',
    status: 'FINAL',
    start: dated.firstProperty('DTSTART'),
    frequency: JournalFrequency.weekly,
  );
  final entry = (await journals.listEntries()).single;
  await journals.saveDraft(
    id: JournalRepository.entryDraftId(entry.componentId),
    collectionId: source.id,
    baselineDigest: null,
    contentJson: jsonEncode({
      'version': 2,
      'title': 'Leading control journal draft',
      'date': '${journalDay}T091500',
      'zone': '',
      'mode': 'floatingDateTime',
      'status': 'FINAL',
      'frequency': 'weekly',
      'DESCRIPTION': [],
      'ATTACH': [],
    }),
  );
}

class _ComparisonAppearance implements SystemAppearanceSource {
  const _ComparisonAppearance();

  @override
  Color? get accentColor => null;

  @override
  Brightness get brightness => Brightness.light;

  @override
  bool get highContrast => false;

  @override
  Stream<void> get changes => const Stream.empty();
}
