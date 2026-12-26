import 'dart:async';

import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/app/busymax_design.dart';
import 'package:busymax/src/app/busymax_surface_colors.dart';
import 'package:busymax/src/app/linux/linux_header_style.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/features/accounts/data/accounts_repository.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_agenda_view.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_empty_states.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_month_view.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_sidebar.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_workspace.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_year_view.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/schedule/schedule_filters.dart';
import 'package:busymax/src/schedule/schedule_item.dart';
import 'package:busymax/src/schedule/schedule_range.dart';
import 'package:busymax/src/schedule/schedule_repository.dart';
import 'package:busymax/src/schedule/schedule_view_mode.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaru/yaru.dart';

import '../../../test_localized_app.dart';

void main() {
  testWidgets('only visible ranges reload on committed changes, not resize', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(590, 700);
    addTearDown(tester.view.reset);
    final revisions = StreamController<int>();
    addTearDown(revisions.close);
    final reads = <int>[];
    await _pumpWorkspace(
      tester,
      accountsFactory: () => Stream.value(const []),
      overrides: [
        scheduleRepositoryProvider.overrideWith(
          (ref) =>
              _CountingScheduleRepository(ref.watch(databaseProvider), reads),
        ),
        scheduleDataRevisionProvider.overrideWith((ref) => revisions.stream),
      ],
    );
    await tester.pumpAndSettle();
    expect(reads, [7]);
    tester.view.physicalSize = const Size(620, 700);
    await tester.pumpAndSettle();
    expect(reads, [7]);

    tester.view.physicalSize = const Size(1450, 800);
    await tester.pumpAndSettle();
    expect(reads, [7, greaterThanOrEqualTo(28)]);
    tester.view.physicalSize = const Size(1500, 830);
    await tester.pumpAndSettle();
    expect(reads, hasLength(2));
    final month = reads.last;
    revisions.add(1);
    await tester.pumpAndSettle();
    expect(reads.skip(2), unorderedEquals([7, month]));
    tester.view.physicalSize = const Size(590, 700);
    await tester.pumpAndSettle();
    revisions.add(2);
    await tester.pumpAndSettle();
    expect(reads.skip(4), [7]);
  });

  testWidgets(
    'keyboard view commands switch the live planner and preserve Today mode',
    (tester) async {
      await _pumpWorkspace(
        tester,
        accountsFactory: () => Stream.value(const []),
      );
      await tester.pumpAndSettle();
      for (final (key, view) in [
        (
          LogicalKeyboardKey.digit1,
          find.byKey(const ValueKey('schedule-day-planner')),
        ),
        (
          LogicalKeyboardKey.digit2,
          find.byKey(const ValueKey('schedule-week-planner')),
        ),
        (LogicalKeyboardKey.digit3, find.byType(ScheduleMonthView)),
        (LogicalKeyboardKey.digit4, find.byType(ScheduleYearView)),
        (LogicalKeyboardKey.digit5, find.byType(ScheduleAgendaView)),
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
        expect(view, findsOneWidget, reason: key.keyLabel);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
        expect(view, findsOneWidget);
      }
    },
  );

  for (final mode in ScheduleViewMode.values) {
    testWidgets('empty inventory renders the saved ${mode.name} calendar', (
      tester,
    ) async {
      await _pumpWorkspace(
        tester,
        mode: mode,
        accountsFactory: () => Stream.value(const <AccountEntity>[]),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ScheduleNoSourcesState), findsNothing);
      expect(find.byType(ScheduleLoadingState), findsNothing);
      expect(find.text('Add account'), findsOneWidget);
      switch (mode) {
        case ScheduleViewMode.day:
        case ScheduleViewMode.week:
          expect(
            find.byKey(ValueKey('schedule-${mode.name}-planner')),
            findsOneWidget,
          );
        case ScheduleViewMode.month:
          expect(find.byType(ScheduleMonthView), findsOneWidget);
        case ScheduleViewMode.year:
          expect(find.byType(ScheduleYearView), findsOneWidget);
        case ScheduleViewMode.agenda:
          expect(find.byType(ScheduleAgendaView), findsOneWidget);
          expect(find.byType(ScheduleEmptyState), findsOneWidget);
      }
      // Creation shortcuts and empty slots cannot create an unsavable draft.
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.pumpAndSettle();
      expect(find.text('New event'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('configured account without collections retains source status', (
    tester,
  ) async {
    await _pumpWorkspace(
      tester,
      accountsFactory: () => Stream.value(const [
        AccountEntity(
          id: 'apple:calendar',
          provider: BusyProvider.appleICloud,
          authority: 'https://caldav.icloud.com',
          providerAccountId: 'calendar',
          authState: accountAuthStateSignedIn,
        ),
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ScheduleNoSourcesState), findsOneWidget);
    expect(find.text('Add account'), findsNothing);
  });

  testWidgets('no-source state is a compact centered status page', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(900, 600);
    addTearDown(tester.view.reset);
    var settingsOpened = false;
    var refreshed = false;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: ScheduleNoSourcesState(
            onOpenSettings: () => settingsOpened = true,
            onRefresh: () => refreshed = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(YaruInfoBox), findsNothing);
    expect(find.byIcon(YaruIcons.calendar), findsOneWidget);
    expect(find.byIcon(YaruIcons.settings), findsOneWidget);
    expect(find.byIcon(YaruIcons.refresh), findsOneWidget);

    final iconRect = tester.getRect(find.byIcon(YaruIcons.calendar));
    final actionRect = tester.getRect(
      find.ancestor(
        of: find.text('Settings'),
        matching: find.byType(ElevatedButton),
      ),
    );
    final contentCenterY = (iconRect.top + actionRect.bottom) / 2;
    expect(contentCenterY, closeTo(300, 2));
    expect(actionRect.bottom - iconRect.top, lessThan(280));

    await tester.tap(find.text('Settings'));
    await tester.tap(find.text('Refresh'));
    expect(settingsOpened, isTrue);
    expect(refreshed, isTrue);
  });

  testWidgets('empty agenda leaves creation in the header menu', (
    tester,
  ) async {
    await tester.pumpWidget(
      localizedTestApp(child: const Scaffold(body: ScheduleEmptyState())),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(YaruIcons.calendar_day), findsOneWidget);
    expect(find.text('No events, tasks, or journal entries'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(ElevatedButton), findsNothing);
  });

  testWidgets('schedule exposes a labeled loading state', (tester) async {
    final accounts = StreamController<List<AccountEntity>>();
    addTearDown(accounts.close);

    await _pumpWorkspace(tester, accountsFactory: () => accounts.stream);
    await tester.pump();

    expect(find.byType(ScheduleLoadingState), findsOneWidget);
    expect(find.text('Loading schedule...'), findsOneWidget);
    expect(find.text('Add account'), findsNothing);
    final loadingContext = tester.element(find.byType(ScheduleLoadingState));
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      BusyMaxSurfaceColors.of(loadingContext).window,
    );
  });

  testWidgets('schedule errors are generic and retry the data pipeline', (
    tester,
  ) async {
    var attempts = 0;
    await _pumpWorkspace(
      tester,
      accountsFactory: () {
        attempts += 1;
        if (attempts == 1) {
          return Stream<List<AccountEntity>>.error(
            StateError('private account database details'),
          );
        }
        return Stream.value(const <AccountEntity>[]);
      },
    );
    await tester.pumpAndSettle();

    expect(find.byType(ScheduleUnavailableState), findsOneWidget);
    expect(find.text('Schedule unavailable'), findsOneWidget);
    expect(find.text('Add account'), findsNothing);
    expect(
      find.textContaining('private account database details'),
      findsNothing,
    );

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.byType(ScheduleUnavailableState), findsNothing);
    expect(find.byType(ScheduleNoSourcesState), findsNothing);
    expect(find.byKey(const ValueKey('schedule-week-planner')), findsOneWidget);
    expect(find.text('Add account'), findsOneWidget);
  });

  testWidgets('standard search shortcut opens and dismisses schedule search', (
    tester,
  ) async {
    await _pumpWorkspace(
      tester,
      accountsFactory: () => Stream.value(const <AccountEntity>[]),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(find.byType(BusyMaxLinuxHeaderSearchField), findsOneWidget);
    expect(find.byType(YaruSearchField), findsNothing);
    expect(_searchFieldHasPrimaryFocus(tester), isTrue);

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(_searchFieldHasPrimaryFocus(tester), isTrue);

    await tester.enterText(
      find.descendant(
        of: find.byType(BusyMaxLinuxHeaderSearchField),
        matching: find.byType(TextField),
      ),
      'planning',
    );
    await tester.pump();
    await tester.tap(find.byKey(BusyMaxLinuxHeaderSearchField.clearKey));
    await tester.pump();

    expect(find.byType(BusyMaxLinuxHeaderSearchField), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byType(BusyMaxLinuxHeaderSearchField),
              matching: find.byType(TextField),
            ),
          )
          .controller!
          .text,
      '',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    expect(
      find.byType(BusyMaxLinuxHeaderSearchField).hitTestable(),
      findsNothing,
    );
    await tester.pumpAndSettle();
  });

  testWidgets('F9 hides and shows the schedule sidebar', (tester) async {
    await _pumpWorkspace(
      tester,
      accountsFactory: () => Stream.value(const <AccountEntity>[]),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ScheduleSidebar).hitTestable(), findsOneWidget);
    expect(
      tester
          .widgetList<BusyMaxSidebarSurface>(find.byType(BusyMaxSidebarSurface))
          .every((surface) => !surface.showEndBorder),
      isTrue,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.f9);
    await tester.pumpAndSettle();
    expect(find.byType(ScheduleSidebar).hitTestable(), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.f9);
    await tester.pumpAndSettle();
    expect(find.byType(ScheduleSidebar).hitTestable(), findsOneWidget);
  });

  testWidgets(
    'Flutter search and main menu remain reachable with sidebar collapsed',
    (tester) async {
      await _pumpWorkspace(
        tester,
        accountsFactory: () => Stream.value(const <AccountEntity>[]),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.f9);
      await tester.pumpAndSettle();
      expect(find.byType(ScheduleSidebar).hitTestable(), findsNothing);
      expect(find.byTooltip('Main Menu'), findsOneWidget);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(
        find.byType(BusyMaxLinuxHeaderSearchField).hitTestable(),
        findsOneWidget,
      );
      expect(_searchFieldHasPrimaryFocus(tester), isTrue);
      expect(find.byTooltip('Filters'), findsOneWidget);
      expect(find.byTooltip('Main Menu'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        find.byType(BusyMaxLinuxHeaderSearchField).hitTestable(),
        findsNothing,
      );
      expect(find.byType(ScheduleSidebar).hitTestable(), findsNothing);
    },
  );
}

bool _searchFieldHasPrimaryFocus(WidgetTester tester) {
  final searchElement = tester.element(
    find.byType(BusyMaxLinuxHeaderSearchField),
  );
  final focusContext = FocusManager.instance.primaryFocus?.context;
  if (identical(focusContext, searchElement)) {
    return true;
  }
  var found = false;
  if (focusContext is Element) {
    focusContext.visitAncestorElements((ancestor) {
      found = identical(ancestor, searchElement);
      return !found;
    });
  }
  return found;
}

Future<void> _pumpWorkspace(
  WidgetTester tester, {
  required Stream<List<AccountEntity>> Function() accountsFactory,
  ScheduleViewMode mode = ScheduleViewMode.week,
  List<Override> overrides = const [],
}) async {
  final database = AppDatabase.memoryForTests();
  addTearDown(database.close);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...overrides,
        databaseProvider.overrideWithValue(database),
        accountsStreamProvider.overrideWith((ref) => accountsFactory()),
        localTimeZoneProvider.overrideWithValue('UTC'),
        localSettingsStoreProvider.overrideWithValue(
          _MemorySettingsStore(mode),
        ),
      ],
      child: localizedTestApp(child: const ScheduleWorkspace()),
    ),
  );
}

class _MemorySettingsStore implements LocalSettingsStore {
  _MemorySettingsStore(this.mode);
  final ScheduleViewMode mode;
  @override
  Future<Map<String, Object?>> load() async => {'scheduleViewMode': mode.name};

  @override
  Future<void> save(Map<String, Object?> json) async {}
}

class _CountingScheduleRepository extends ScheduleRepository {
  _CountingScheduleRepository(super.database, this.reads);
  final List<int> reads;

  @override
  Future<List<ScheduleItem>> listItems({
    required ScheduleRange range,
    ScheduleFilters filters = const ScheduleFilters(),
  }) async {
    reads.add((range.end.difference(range.start).inHours / 24).round());
    return const [];
  }
}
