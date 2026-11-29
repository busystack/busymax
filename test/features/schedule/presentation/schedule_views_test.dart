import 'package:busymax/src/ui/common/schedule/schedule_presentation.dart';
import 'package:busymax/src/dav/ical/ical_document.dart';
import 'package:busymax/src/journal/journal_component.dart';
import 'package:busymax/src/journal/presentation/journal_item_details.dart';
import 'package:busymax/src/ui/common/schedule/mini_calendar.dart'
    as shared_calendar;
import 'package:busymax/src/ui/common/schedule/schedule_event_block.dart'
    as shared_event;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:busymax/src/app/busymax_design.dart';
import 'package:busymax/l10n/generated/app_localizations.dart';
import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/features/attachments/dav_attachment_providers.dart';
import 'package:busymax/src/features/calendar/data/calendar_repository.dart';
import 'package:busymax/src/schedule/schedule_repository.dart';
import 'package:busymax/src/schedule/schedule_filters.dart';
import 'package:busymax/src/schedule/schedule_view_mode.dart';
import 'package:busymax/src/ui/windows/windows_schedule_page.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:busymax/src/app/busymax_yaru_theme.dart';
import 'package:busymax/src/features/schedule/presentation/calendar_day_semantics.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_agenda_view.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_anchored_popover.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_day_week_view.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_event_block.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_item_chip.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_item_details_popover.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_event_details_format.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_item_exporter.dart';
import 'package:busymax/src/features/schedule/presentation/mini_calendar.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_month_view.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_year_view.dart';
import 'package:busymax/src/features/tasks/domain/task_checklist_item.dart';
import 'package:busymax/src/features/maps/domain/geographic_point.dart';
import 'package:busymax/src/platform/gtk_font_service.dart';
import 'package:busymax/src/schedule/schedule_item.dart';
import 'package:busymax/src/schedule/event_attachment_link.dart';
import 'package:busymax/src/schedule/schedule_range.dart';
import 'package:busymax/src/schedule/schedule_search_criteria.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:flutter/gestures.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinite_calendar_view/infinite_calendar_view.dart' as icv;
import 'package:yaru/yaru.dart';

import '../../../test_localized_app.dart';
import '../../../support/memory_settings_store.dart';
import '../../../support/schedule_planner_gesture_suite.dart';
import '../../../support/schedule_date_gesture_suite.dart';

Widget _emptyPlanner(DateTime day, {required int days}) => ScheduleDayWeekView(
  range: days == 1
      ? ScheduleRange.day(day)
      : ScheduleRange.week(day, firstWeekday: DateTime.monday),
  selectedDate: day,
  daysShowed: days,
  items: const [],
  onDaySelected: (_) {},
  onEmptySlot: (_) {},
  onItemSelected: (_, _, [_]) {},
  onTaskCompletionChanged: (_, _) {},
);

class _EmptyCalendarSources implements CalendarRepository {
  @override
  Stream<List<CalendarSourceEntity>> watchSourcesForAccounts(
    List<String> accountIds,
  ) => Stream.value(const []);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestScheduleItems implements ScheduleRepository {
  @override
  bool? cloudCoverageCompleteFor(
    ScheduleRange range, {
    ScheduleFilters filters = const ScheduleFilters(),
  }) => null;

  @override
  Future<List<ScheduleItem>> listItems({
    required ScheduleRange range,
    ScheduleFilters filters = const ScheduleFilters(),
  }) async => _itemsFor(DateTime.now());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(initializeDateFormatting);
  scheduleDateGestureTests(
    'Linux',
    (scenario) => localizedTestApp(
      child: Scaffold(
        body: ScheduleMonthView(
          range: ScheduleRange.month(
            PlannerGestureScenario.day,
            firstWeekday: DateTime.monday,
          ),
          selectedDate: PlannerGestureScenario.day,
          items: scenario.items,
          firstWeekday: DateTime.monday,
          onDaySelected: (_) {},
          onCreateAtDay: (_, {anchorContext}) {},
          onItemSelected: (_, item, [_]) => scenario.opened.add(item),
          onTaskCompletionChanged: (_, value) => scenario.completed.add(value),
          onReschedule: scenario.save,
        ),
      ),
    ),
  );
  schedulePlannerGestureTests(
    'Linux',
    (scenario) => localizedTestApp(
      child: Scaffold(
        body: Directionality(
          textDirection: scenario.rtl
              ? ui.TextDirection.rtl
              : ui.TextDirection.ltr,
          child: ScheduleDayWeekView(
            range: scenario.days == 1
                ? ScheduleRange.day(PlannerGestureScenario.day)
                : ScheduleRange.week(
                    PlannerGestureScenario.day,
                    firstWeekday: DateTime.monday,
                  ),
            selectedDate: PlannerGestureScenario.day,
            daysShowed: scenario.days,
            items: scenario.items,
            onDaySelected: (_) {},
            onEmptySlot: scenario.clicks.add,
            onRangeCreated: scenario.selections.add,
            onReschedule: scenario.save,
            onItemSelected: (_, item, [_]) => scenario.opened.add(item),
            onTaskCompletionChanged: (_, value) =>
                scenario.completed.add(value),
          ),
        ),
      ),
    ),
  );
  for (final use24Hours in [false, true]) {
    testWidgets(
      'planner current-time and ruler labels retain minutes (24h=$use24Hours)',
      (tester) async {
        final day = DateTime(2026, 9, 5);
        await tester.pumpWidget(
          localizedTestApp(
            alwaysUse24HourFormat: use24Hours,
            child: Scaffold(body: _emptyPlanner(day, days: 1)),
          ),
        );
        await tester.pumpAndSettle();
        final planner = tester.widget<icv.EventsPlanner>(
          find.byType(icv.EventsPlanner),
        );
        final painter =
            planner.timesIndicatorsParam.timesIndicatorsCustomPainter!(0.9)
                as icv.HoursPainter;
        final midnight = painter.textPainterBuilder!(
          const TimeOfDay(hour: 24, minute: 0),
          Colors.black,
        );
        expect(midnight.text!.toPlainText(), use24Hours ? '00:00' : '12:00 AM');
        midnight.dispose();
        for (final minute in [37, 30, 0]) {
          final text = painter.textPainterBuilder!(
            TimeOfDay(hour: 14, minute: minute),
            Colors.black,
          );
          final suffix = minute.toString().padLeft(2, '0');
          expect(
            text.text!.toPlainText(),
            use24Hours ? '14:$suffix' : '2:$suffix PM',
          );
          text.dispose();
        }
      },
    );
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    for (final accent in [const Color(0xFFE95464), const Color(0xFF3465A4)]) {
      testWidgets('Linux today badge follows $brightness and accent $accent', (
        tester,
      ) async {
        final today = DateTime.now();
        final selected = DateTime(
          today.year,
          today.month,
          today.day + (today.weekday == DateTime.sunday ? -1 : 1),
        );
        final theme = BusyMaxYaruTheme.build(
          brightness: brightness,
          accentColor: accent,
        );
        await tester.pumpWidget(
          localizedTestApp(
            theme: theme,
            child: Scaffold(body: _emptyPlanner(selected, days: 7)),
          ),
        );
        await tester.pumpAndSettle();
        final todayText = find.descendant(
          of: find.byType(icv.EventsPlanner),
          matching: find.text('${today.day}'),
        );
        final badge = find
            .ancestor(
              of: todayText,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is Container && widget.constraints?.maxWidth == 28,
              ),
            )
            .first;
        final container = tester.widget<Container>(badge);
        final colorScheme = Theme.of(tester.element(badge)).colorScheme;
        expect(
          (container.decoration! as BoxDecoration).color,
          colorScheme.primary,
        );
        expect(container.constraints?.maxHeight, 24);
        expect(
          tester.widget<Text>(todayText).style?.color,
          colorScheme.onPrimary,
        );
        final otherText = find.descendant(
          of: find.byType(icv.EventsPlanner),
          matching: find.text('${selected.day}'),
        );
        final otherBadge = find
            .ancestor(
              of: otherText,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is Container && widget.constraints?.maxWidth == 28,
              ),
            )
            .first;
        expect(
          (tester.widget<Container>(otherBadge).decoration! as BoxDecoration)
              .color,
          isNull,
        );
      });
    }

    for (final accent in [fluent.Colors.blue, fluent.Colors.purple]) {
      testWidgets(
        'Windows today header follows $brightness and accent $accent',
        (tester) async {
          tester.view.physicalSize = const Size(1500, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final store = MemorySettingsStore();
          final today = DateTime.now();
          final label = DateFormat.MMMEd('en').format(today);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                localSettingsStoreProvider.overrideWithValue(store),
                initialAppSettingsProvider.overrideWithValue(
                  AppSettings.defaults(),
                ),
                accountsStreamProvider.overrideWith(
                  (ref) => Stream.value(const []),
                ),
                calendarRepositoryProvider.overrideWithValue(
                  _EmptyCalendarSources(),
                ),
                scheduleRepositoryProvider.overrideWithValue(
                  _TestScheduleItems(),
                ),
              ],
              child: fluent.FluentApp(
                theme: fluent.FluentThemeData(
                  brightness: brightness,
                  accentColor: accent,
                ),
                localizationsDelegates: const [AppLocalizations.delegate],
                supportedLocales: AppLocalizations.supportedLocales,
                home: const WindowsSchedulePage(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final header = find.ancestor(
            of: find.text(label),
            matching: find.byType(fluent.FilledButton),
          );
          expect(header, findsOneWidget);
          final button = tester.widget<fluent.FilledButton>(header);
          final context = tester.element(header);
          final theme = fluent.FluentTheme.of(context);
          expect(
            button.defaultStyleOf(context).backgroundColor!.resolve({}),
            accent.defaultBrushFor(brightness),
          );
          expect(
            button.defaultStyleOf(context).foregroundColor!.resolve({}),
            theme.resources.textOnAccentFillColorPrimary,
          );
          expect(
            find.byType(fluent.HyperlinkButton).hitTestable(),
            findsNWidgets(6),
          );
          await tester.tap(header);
          await tester.pumpAndSettle();
          expect(
            AppSettings.fromJson(store.value).scheduleViewMode,
            ScheduleViewMode.day,
          );
          expect(
            tester
                .widget<icv.EventsPlanner>(find.byType(icv.EventsPlanner))
                .daysShowed,
            1,
          );
          expect(find.byType(fluent.HyperlinkButton), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  test('day and week modes use separate planner state identities', () {
    final workspace = File(
      'lib/src/features/schedule/presentation/schedule_workspace.dart',
    ).readAsStringSync();

    expect(workspace, contains("ValueKey('schedule-day-planner')"));
    expect(workspace, contains("ValueKey('schedule-week-planner')"));
  });

  testWidgets('year view uses one month column in compact narrow layouts', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 420,
            height: 720,
            child: ScheduleYearView(
              selectedDate: selectedDate,
              items: const [],
              firstWeekday: DateTime.monday,
              onDaySelected: (_) {},
              onMonthSelected: (_) {},
              onWeekSelected: (_) {},
              onCreateAtDay: (_) {},
              compact: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final months = find.byWidgetPredicate(
      (widget) => widget is shared_calendar.YearMonthMiniCalendar,
    );
    expect(months, findsNWidgets(DateTime.monthsPerYear));
    final januaryPosition = tester.getTopLeft(months.at(0));
    final februaryPosition = tester.getTopLeft(months.at(1));
    expect(februaryPosition.dx, januaryPosition.dx);
    expect(februaryPosition.dy, greaterThan(januaryPosition.dy));
  });

  testWidgets(
    'year view highlights a selected spillover date only in its own month',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final selectedDate = DateTime(2026, 7, 30);

      await tester.pumpWidget(
        localizedTestApp(
          child: Scaffold(
            body: SizedBox(
              width: 1000,
              height: 720,
              child: ScheduleYearView(
                selectedDate: selectedDate,
                items: const [],
                firstWeekday: DateTime.monday,
                onDaySelected: (_) {},
                onMonthSelected: (_) {},
                onWeekSelected: (_) {},
                onCreateAtDay: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final months = find.byWidgetPredicate(
        (widget) => widget is shared_calendar.YearMonthMiniCalendar,
      );
      final selectedDateKey = ValueKey((
        selectedDate.year,
        selectedDate.month,
        selectedDate.day,
      ));
      final julyDate = find.descendant(
        of: months.at(DateTime.july - 1),
        matching: find.byKey(selectedDateKey),
      );
      final augustSpilloverDate = find.descendant(
        of: months.at(DateTime.august - 1),
        matching: find.byKey(selectedDateKey),
      );

      expect(julyDate, findsOneWidget);
      expect(augustSpilloverDate, findsOneWidget);
      expect(
        tester.getSemantics(julyDate).flagsCollection.isSelected,
        ui.Tristate.isTrue,
      );
      expect(
        tester.getSemantics(augustSpilloverDate).flagsCollection.isSelected,
        ui.Tristate.isFalse,
      );
      semantics.dispose();
    },
  );

  testWidgets('day view uses package planner with custom BusyMax items', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 720,
            child: ScheduleDayWeekView(
              range: ScheduleRange.day(selectedDate),
              selectedDate: selectedDate,
              daysShowed: 1,
              items: _itemsFor(selectedDate),
              onDaySelected: (_) {},
              onEmptySlot: (_) {},
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(icv.EventsPlanner), findsOneWidget);
    expect(find.text('Design review', skipOffstage: false), findsOneWidget);
    expect(find.text('Submit report', skipOffstage: false), findsOneWidget);
    expect(find.byType(icv.EventsMonths), findsNothing);
    expect(find.byType(icv.EventsList), findsNothing);
  });

  for (final configuration in const [
    (label: 'day', daysShowed: 1),
    (label: 'week', daysShowed: 7),
  ]) {
    testWidgets(
      'dark ${configuration.label} grid stays visible with a recessed GTK divider',
      (tester) async {
        final selectedDate = DateTime(2026, 1, 15);
        final theme = _darkCalendarGridTestTheme();
        final expectedGridColor = theme.colorScheme.onSurface.withValues(
          alpha: BusyMaxAlpha.calendarGridDark,
        );

        await tester.pumpWidget(
          localizedTestApp(
            theme: theme,
            child: Scaffold(
              body: SizedBox(
                width: 1000,
                height: 720,
                child: ScheduleDayWeekView(
                  range: configuration.daysShowed == 1
                      ? ScheduleRange.day(selectedDate)
                      : ScheduleRange.week(
                          selectedDate,
                          firstWeekday: DateTime.monday,
                        ),
                  selectedDate: selectedDate,
                  daysShowed: configuration.daysShowed,
                  items: _itemsFor(selectedDate),
                  onDaySelected: (_) {},
                  onEmptySlot: (_) {},
                  onItemSelected: (_, _, [_]) {},
                  onTaskCompletionChanged: (_, _) {},
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        final viewContext = tester.element(find.byType(ScheduleDayWeekView));
        final planner = tester.widget<icv.EventsPlanner>(
          find.byType(icv.EventsPlanner),
        );
        final painter =
            planner.dayParam.dayCustomPainter!(1, false) as icv.LinesPainter;
        final workspaceColor = theme.extension<BusyMaxSurfaceColors>()!.window;
        final effectiveGridColor = Color.alphaBlend(
          painter.lineColor,
          workspaceColor,
        );

        // GTK's generic separator remains a distinct, recessed native role.
        expect(theme.colorScheme.outlineVariant, _recessedGtkDivider);
        expect(planner.daysShowed, configuration.daysShowed);
        expect(busyMaxCalendarGridColor(viewContext), expectedGridColor);
        expect(painter.lineColor, expectedGridColor);
        expect(painter.lineColor, isNot(_recessedGtkDivider));
        expect(
          effectiveGridColor.computeLuminance(),
          greaterThan(workspaceColor.computeLuminance()),
        );
      },
    );
  }

  testWidgets('planner canvas matches the semantic window surface', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    final theme = BusyMaxYaruTheme.build(
      brightness: Brightness.light,
      accentColor: const Color(0xFF3584E4),
    );
    final workspaceColor = theme.extension<BusyMaxSurfaceColors>()!.window;
    expect(workspaceColor, isNot(theme.colorScheme.surface));

    await tester.pumpWidget(
      localizedTestApp(
        theme: theme,
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 720,
            child: ScheduleDayWeekView(
              range: ScheduleRange.week(
                selectedDate,
                firstWeekday: DateTime.monday,
              ),
              selectedDate: selectedDate,
              daysShowed: 7,
              items: _itemsFor(selectedDate),
              onDaySelected: (_) {},
              onEmptySlot: (_) {},
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final planner = tester.widget<icv.EventsPlanner>(
      find.byType(icv.EventsPlanner),
    );
    expect(planner.daysHeaderParam.daysHeaderColor, workspaceColor);
    expect(planner.fullDayParam.fullDayBackgroundColor, workspaceColor);
    expect(
      (planner.fullDayParam.fullDayEventsBarDecoration as BoxDecoration).color,
      workspaceColor,
    );
    expect(planner.dayParam.dayColor, workspaceColor);
  });

  testWidgets('calendar and agenda panes match the semantic window surface', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    final theme = BusyMaxYaruTheme.build(
      brightness: Brightness.light,
      accentColor: const Color(0xFF3584E4),
    );
    final workspaceColor = theme.extension<BusyMaxSurfaceColors>()!.window;

    await tester.pumpWidget(
      localizedTestApp(
        theme: theme,
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 720,
            child: ScheduleMonthView(
              range: ScheduleRange.month(
                selectedDate,
                firstWeekday: DateTime.monday,
              ),
              selectedDate: selectedDate,
              items: _itemsFor(selectedDate),
              firstWeekday: DateTime.monday,
              onDaySelected: (_) {},
              onCreateAtDay: (_, {anchorContext}) {},
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final monthHeader = tester.widget<ColoredBox>(
      find
          .descendant(
            of: find.byType(ScheduleMonthView),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is ColoredBox &&
                  widget.child is SizedBox &&
                  (widget.child as SizedBox).height == 34,
            ),
          )
          .first,
    );
    expect(monthHeader.color, workspaceColor);
    expect(
      tester
          .widgetList<Material>(
            find.descendant(
              of: find.byType(ScheduleMonthView),
              matching: find.byType(Material),
            ),
          )
          .any((material) => material.color == workspaceColor),
      isTrue,
    );

    await tester.pumpWidget(
      localizedTestApp(
        theme: theme,
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 720,
            child: ScheduleYearView(
              selectedDate: selectedDate,
              items: _itemsFor(selectedDate),
              firstWeekday: DateTime.monday,
              onDaySelected: (_) {},
              onMonthSelected: (_) {},
              onWeekSelected: (_) {},
              onCreateAtDay: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(ScheduleYearView),
        matching: find.byWidgetPredicate(
          (widget) => widget is shared_calendar.YearMonthMiniCalendar,
        ),
      ),
      findsNWidgets(DateTime.monthsPerYear),
    );
    expect(
      find.descendant(
        of: find.byType(ScheduleYearView),
        matching: find.byType(BusyMaxGroupedSurface),
      ),
      findsNWidgets(DateTime.monthsPerYear),
    );
    final yearCanvas = tester.widget<ColoredBox>(
      find
          .descendant(
            of: find.byType(ScheduleYearView),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is ColoredBox &&
                  widget.color == workspaceColor &&
                  widget.child is SingleChildScrollView,
            ),
          )
          .first,
    );
    expect(yearCanvas.color, workspaceColor);

    await tester.pumpWidget(
      localizedTestApp(
        theme: theme,
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 720,
            child: ScheduleAgendaView(
              range: ScheduleRange(
                start: selectedDate,
                end: selectedDate.add(const Duration(days: 7)),
              ),
              items: _itemsFor(selectedDate),
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final agendaCanvas = tester.widget<ColoredBox>(
      find
          .descendant(
            of: find.byType(ScheduleAgendaView),
            matching: find.byWidgetPredicate(
              (widget) => widget is ColoredBox && widget.child is ListView,
            ),
          )
          .first,
    );
    expect(agendaCanvas.color, workspaceColor);
  });

  testWidgets('dark month grid uses the shared neutral grid color', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    final theme = _darkCalendarGridTestTheme();
    final expectedGridColor = theme.colorScheme.onSurface.withValues(
      alpha: BusyMaxAlpha.calendarGridDark,
    );

    await tester.pumpWidget(
      localizedTestApp(
        theme: theme,
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 720,
            child: ScheduleMonthView(
              range: ScheduleRange.month(
                selectedDate,
                firstWeekday: DateTime.monday,
              ),
              selectedDate: selectedDate,
              firstWeekday: DateTime.monday,
              items: const [],
              onDaySelected: (_) {},
              onCreateAtDay: (_, {anchorContext}) {},
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );

    final monthCell = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(GridView),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final cellBorder =
        (monthCell.decoration as BoxDecoration).border! as Border;
    expect(cellBorder.top.color, expectedGridColor);
    expect(cellBorder.left.color, expectedGridColor);
  });

  testWidgets('day view applies configured display hours to planner scroll', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 720,
            child: ScheduleDayWeekView(
              range: ScheduleRange.day(selectedDate),
              selectedDate: selectedDate,
              daysShowed: 1,
              dayStartMinute: 8 * 60,
              dayEndMinute: 18 * 60,
              items: _itemsFor(selectedDate),
              onDaySelected: (_) {},
              onEmptySlot: (_) {},
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final planner = tester.widget<icv.EventsPlanner>(
      find.byType(icv.EventsPlanner),
    );
    expect(planner.initialVerticalScrollOffset, 0.9 * 8 * 60);
    expect(planner.minVerticalScrollOffset, isNull);
    expect(planner.maxVerticalScrollOffset, isNull);
    expect(planner.offTimesParam.offTimesAllDaysRanges, hasLength(2));
    expect(planner.offTimesParam.offTimesAllDaysRanges.first.start.hour, 0);
    expect(planner.offTimesParam.offTimesAllDaysRanges.first.end.hour, 8);
    expect(planner.offTimesParam.offTimesAllDaysRanges.last.start.hour, 18);
    expect(planner.offTimesParam.offTimesAllDaysRanges.last.end.hour, 24);
    final painter = planner.offTimesParam.offTimesAllDaysPainter!(
      0,
      selectedDate,
      true,
      0.9,
      planner.offTimesParam.offTimesAllDaysRanges,
      Theme.of(tester.element(find.byType(ScheduleDayWeekView)))
          .colorScheme
          .surface,
    ) as icv.OffSetAllDaysPainter;
    expect(painter.paintToday, isTrue);
  });

  testWidgets('short overlapping event block does not overflow', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    final item = _itemsFor(selectedDate)
        .whereType<CalendarScheduleItem>()
        .first;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Center(
            child: ScheduleEventBlock(item: item, width: 120, height: 22),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Design review'), findsOneWidget);
  });

  testWidgets('event block is semantically labeled and keyboard-activatable', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    final item = _itemsFor(selectedDate)
        .whereType<CalendarScheduleItem>()
        .first;
    var activationCount = 0;
    Offset? activationPosition = Offset.zero;

    await tester.pumpWidget(
      localizedTestApp(
        alwaysUse24HourFormat: true,
        child: Scaffold(
          body: Center(
            child: ScheduleEventBlock(
              item: item,
              width: 180,
              height: 54,
              onTap: (_, [globalPosition]) {
                activationCount += 1;
                activationPosition = globalPosition;
              },
            ),
          ),
        ),
      ),
    );

    final eventSemantics = find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is shared_event.ScheduleEventBlock,
      ),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label?.startsWith('Design review') == true,
      ),
    );
    expect(eventSemantics, findsOneWidget);
    final semantics = tester.widget<Semantics>(eventSemantics);
    expect(semantics.properties.button, isTrue);
    expect(semantics.properties.enabled, isTrue);
    expect(semantics.properties.label, contains('09:00-10:00'));
    expect(semantics.properties.label, contains('Work'));
    expect(semantics.properties.onTap, isNotNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    final focusedSurface = find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is shared_event.ScheduleEventBlock,
      ),
      matching: find.byWidgetPredicate((widget) {
        if (widget is! Container || widget.decoration is! BoxDecoration) {
          return false;
        }
        final border = (widget.decoration! as BoxDecoration).border;
        return border is BorderDirectional && border.top.width == 2;
      }),
    );
    expect(focusedSurface, findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);

    expect(activationCount, 2);
    expect(activationPosition, isNull);
  });

  testWidgets('interactive task chip uses the event click cursor', (
    tester,
  ) async {
    final task = _itemsFor(DateTime(2026, 1, 15))
        .whereType<TaskScheduleItem>()
        .first;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Center(
            child: ScheduleItemChip(
              item: task,
              width: 180,
              height: 54,
              onTap: (_, [_]) {},
            ),
          ),
        ),
      ),
    );

    final cursor = tester.widget<FocusableActionDetector>(
      find
          .descendant(
            of: find.byType(ScheduleItemChip),
            matching: find.byType(FocusableActionDetector),
          )
          .first,
    );
    expect(cursor.mouseCursor, SystemMouseCursors.click);
  });

  testWidgets('same-slot day items render in a horizontal strip', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 320,
            height: 520,
            child: ScheduleDayWeekView(
              range: ScheduleRange.day(selectedDate),
              selectedDate: selectedDate,
              daysShowed: 1,
              items: _sameSlotItemsFor(selectedDate),
              onDaySelected: (_) {},
              onEmptySlot: (_) {},
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is SingleChildScrollView &&
            widget.scrollDirection == Axis.horizontal,
      ),
      findsOneWidget,
    );
    expect(find.text('Design review', skipOffstage: false), findsOneWidget);
    expect(find.text('Pairing session', skipOffstage: false), findsOneWidget);
    expect(find.text('Submit report', skipOffstage: false), findsOneWidget);
  });

  testWidgets('all-day panel scrolls vertically and resizes from handle', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 420,
            height: 520,
            child: ScheduleDayWeekView(
              range: ScheduleRange.day(selectedDate),
              selectedDate: selectedDate,
              daysShowed: 1,
              items: _manyAllDayItemsFor(selectedDate),
              onDaySelected: (_) {},
              onEmptySlot: (_) {},
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final allDayScroll = find.byKey(const ValueKey('schedule-all-day-scroll'));
    expect(tester.takeException(), isNull);
    expect(allDayScroll, findsOneWidget);
    expect(
      tester.widget<SingleChildScrollView>(allDayScroll).scrollDirection,
      Axis.vertical,
    );
    expect(find.text('All-day task 8', skipOffstage: false), findsOneWidget);

    final handle = find.byKey(const ValueKey('schedule-all-day-resize-handle'));
    expect(handle, findsOneWidget);
    final before = tester.getTopLeft(handle).dy;
    await tester.drag(handle, const Offset(0, 64));
    await tester.pumpAndSettle();
    final after = tester.getTopLeft(handle).dy;

    expect(after, greaterThan(before + 30));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'event and task chips tolerate negative and tiny planner widths',
    (tester) async {
      final selectedDate = DateTime(2026, 1, 15);
      final items = _itemsFor(selectedDate);
      final event = items.whereType<CalendarScheduleItem>().first;
      final task = items.whereType<TaskScheduleItem>().first;

      await tester.pumpWidget(
        localizedTestApp(
          child: Scaffold(
            body: Column(
              children: [
                ScheduleEventBlock(item: event, width: -331.6, height: 54),
                ScheduleItemChip(item: task, width: -331.6, height: 54),
                ScheduleItemChip(item: task, width: 33.5, height: 27),
              ],
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    },
  );

  test('all-day bar uses rendered range and collapses without items', () {
    final source = File(
      'lib/src/ui/common/schedule/schedule_day_week_view.dart',
    ).readAsStringSync();

    expect(source, contains('final fullDayBarHeight = showFullDayBar'));
    expect(source, contains('fullDayEventsBarVisibility: true'));
    expect(source, contains('fullDayEventsBarHeight: fullDayBarHeight'));
    expect(source, contains('fullDayEventHeight: showFullDayBar'));
    expect(source, contains('fullDayEventsBuilder: (events, width)'));
    expect(source, contains("ValueKey('schedule-all-day-scroll')"));
    expect(source, contains("ValueKey('schedule-all-day-resize-handle')"));
    final adapters = File(
      'lib/src/ui/common/schedule/schedule_planner_events.dart',
    ).readAsStringSync();
    expect(adapters, contains('final displayEnd = _endOfDay('));
    expect(adapters, contains('endTime: displayEnd'));
    expect(source, contains('final visibleStart = _plannerStartDate(widget);'));
    expect(source, contains('final renderedRange ='));
    expect(
      source,
      contains('end: visibleStart.add(Duration(days: widget.daysShowed))'),
    );
  });

  testWidgets('month view is a custom BusyMax grid with merged chips', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    final completed = <bool>[];
    var opened = 0;
    await tester.binding.setSurfaceSize(const Size(1000, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 960,
            child: ScheduleMonthView(
              range: ScheduleRange.month(
                selectedDate,
                firstWeekday: DateTime.monday,
              ),
              selectedDate: selectedDate,
              firstWeekday: DateTime.monday,
              items: [
                ..._itemsFor(selectedDate),
                JournalScheduleItem(
                  id: 'journal:1',
                  accountId: 'caldav:user',
                  provider: BusyProvider.caldav,
                  sourceId: 'journal',
                  title: 'Daily notes',
                  start: selectedDate,
                  allDay: true,
                  searchText: '',
                ),
              ],
              onDaySelected: (_) {},
              onCreateAtDay: (_, {anchorContext}) {},
              onItemSelected: (_, _, [_]) => opened++,
              onTaskCompletionChanged: (_, value) => completed.add(value),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(icv.EventsMonths), findsNothing);
    expect(find.text('Design review'), findsOneWidget);
    expect(find.text('Submit report'), findsOneWidget);
    Finder row(String title) => find.ancestor(
      of: find.text(title),
      matching: find.byType(shared_event.ScheduleEventBlock),
    );
    final event = row('Design review');
    final task = row('Submit report');
    final journal = row('Daily notes');
    for (final sibling in [task, journal]) {
      expect(tester.getRect(sibling).left, tester.getRect(event).left);
      expect(tester.getSize(sibling), tester.getSize(event));
    }
    double textStart(String title) => tester.getTopLeft(find.text(title)).dx;
    expect(textStart('Design review'), textStart('Submit report'));
    expect(textStart('Submit report'), textStart('Daily notes'));
    for (final chip in [task, event, journal]) {
      final leading = find.descendant(
        of: chip,
        matching: find.byType(ScheduleItemLeading),
      );
      expect(tester.getSize(leading), const Size.square(24));
    }
    expect(
      find.descendant(of: event, matching: find.byIcon(YaruIcons.calendar)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: journal, matching: find.byIcon(YaruIcons.book)),
      findsOneWidget,
    );
    final checkbox = find.descendant(
      of: task,
      matching: find.byType(YaruCheckbox),
    );
    final nativeCheckbox = tester.widget<YaruCheckbox>(checkbox);
    expect(nativeCheckbox.onChanged, isNotNull);
    final painted = find
        .descendant(of: checkbox, matching: find.byType(CustomPaint))
        .last;
    expect(tester.getRect(painted).size, const Size.square(16));
    expect(tester.getSize(task).height, 28);
    final entries = [
      tester.getRect(event),
      tester.getRect(task),
      tester.getRect(journal),
    ]..sort((a, b) => a.top.compareTo(b.top));
    for (var index = 1; index < entries.length; index++) {
      expect(entries[index].top - entries[index - 1].bottom, 2);
    }
    final journalIcon = find.descendant(
      of: journal,
      matching: find.byIcon(YaruIcons.book),
    );
    expect(tester.getSize(journalIcon), const Size.square(20));
    nativeCheckbox.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(completed, [true]);
    completed.clear();
    await tester.tap(checkbox, kind: PointerDeviceKind.mouse);
    await tester.pump(kDoubleTapTimeout);
    expect(completed, [true]);
    expect(opened, 0);
  });

  testWidgets(
    'narrow timed and compact Linux entries share the leading and title insets',
    (tester) async {
      final day = DateTime(2026, 11, 28);
      final journal = JournalScheduleItem(
        id: 'journal-with-draft',
        accountId: 'caldav:user',
        provider: BusyProvider.caldav,
        sourceId: 'journal',
        title: 'Daily notes',
        start: day,
        allDay: false,
        searchText: '',
        hasEditorDraft: true,
      );
      final items = [..._itemsFor(day), journal];
      await tester.pumpWidget(
        localizedTestApp(
          child: Scaffold(
            body: Row(
              children: [
                for (final item in items)
                  ScheduleItemChip(
                    item: item,
                    height: item is CalendarScheduleItem ? 54 : 28,
                    width: 60,
                    compact: item is! CalendarScheduleItem,
                  ),
              ],
            ),
          ),
        ),
      );

      final insets = <double>[];
      for (final item in items) {
        final label = find.text(item.title);
        final block = find.ancestor(
          of: label,
          matching: find.byType(shared_event.ScheduleEventBlock),
        );
        insets.add(tester.getTopLeft(label).dx - tester.getTopLeft(block).dx);
      }
      expect(insets.toSet(), hasLength(1));
      expect(find.byTooltip('Draft saved on this device'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('compact Month preserves the checkbox target in narrow cells', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(336, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final day = DateTime(2026, 1, 1);
    final changes = <bool>[];
    var opened = 0;
    var rescheduled = 0;
    var completed = false;
    var writable = true;
    late StateSetter update;
    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return ScheduleMonthView(
                range: ScheduleRange.month(day, firstWeekday: DateTime.monday),
                selectedDate: day,
                firstWeekday: DateTime.monday,
                items: [
                  TaskScheduleItem(
                    id: 'narrow',
                    title: 'Narrow task',
                    accountId: 'test',
                    sourceId: 'tasks',
                    provider: BusyProvider.caldav,
                    start: day,
                    allDay: true,
                    completed: completed,
                    capabilities: writable
                        ? ScheduleItemCapabilities.editable
                        : ScheduleItemCapabilities.readOnly,
                  ),
                ],
                onDaySelected: (_) {},
                onCreateAtDay: (_, {anchorContext}) {},
                onItemSelected: (_, _, [_]) => opened++,
                onReschedule: (_, _) async {
                  rescheduled++;
                },
                onTaskCompletionChanged: (_, value) => setState(() {
                  changes.add(value);
                  completed = value;
                }),
              );
            },
          ),
        ),
      ),
    );
    final leading = find.byType(ScheduleTaskLeading).hitTestable();
    expect(leading, findsOneWidget);
    expect(tester.getSize(leading), const Size.square(24));
    expect(
      tester.getTopLeft(find.text('Narrow task')).dy,
      greaterThanOrEqualTo(tester.getRect(leading).bottom),
    );
    expect(tester.widget<ScheduleTaskLeading>(leading).onCompleted, isNotNull);
    final target = tester.getRect(leading).centerLeft + const Offset(1, 0);
    await tester.tapAt(target);
    await tester.pump(kDoubleTapTimeout);
    await tester.pumpAndSettle();
    expect(changes, [true]);
    await tester.tap(leading);
    await tester.pump(kDoubleTapTimeout);
    await tester.pumpAndSettle();
    expect(changes, [true, false]);
    update(() => writable = false);
    await tester.pumpAndSettle();
    await tester.tapAt(target);
    await tester.longPress(leading);
    await tester.pumpAndSettle();
    expect(changes, [true, false]);
    expect(opened, 0);
    expect(rescheduled, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('month create button reports its own popover anchor', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    DateTime? createdAt;
    BuildContext? createAnchor;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 720,
            child: ScheduleMonthView(
              range: ScheduleRange.month(
                selectedDate,
                firstWeekday: DateTime.monday,
              ),
              selectedDate: selectedDate,
              firstWeekday: DateTime.monday,
              items: const [],
              onDaySelected: (_) {},
              onCreateAtDay: (day, {anchorContext}) {
                createdAt = day;
                createAnchor = anchorContext;
              },
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );

    final createButton = find.byType(YaruIconButton);
    expect(createButton, findsOneWidget);
    tester.widget<YaruIconButton>(createButton).onPressed!();
    await tester.pump();

    expect(createdAt, selectedDate);
    expect(createAnchor, isNotNull);
    final renderObject = createAnchor!.findRenderObject()! as RenderBox;
    final anchorRect =
        renderObject.localToGlobal(Offset.zero) & renderObject.size;
    expect(anchorRect, tester.getRect(createButton));

    createdAt = null;
    createAnchor = null;
    final selectedCell = find
        .ancestor(
          of: find.byKey(
            ValueKey('month-day-marker-${selectedDate.toIso8601String()}'),
          ),
          matching: find.byType(InkWell),
        )
        .first;
    tester.widget<InkWell>(selectedCell).onDoubleTap!();
    await tester.pump();

    expect(createdAt, selectedDate);
    expect(createAnchor, isNotNull);
    final cellRenderObject = createAnchor!.findRenderObject()! as RenderBox;
    final cellAnchorRect =
        cellRenderObject.localToGlobal(Offset.zero) & cellRenderObject.size;
    expect(cellAnchorRect, tester.getRect(selectedCell));
  });

  testWidgets('month and year days share accessible date semantics', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final selectedDate = DateTime(2026, 1, 15);
    DateTime? activatedDay;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 720,
            child: ScheduleMonthView(
              range: ScheduleRange.month(
                selectedDate,
                firstWeekday: DateTime.monday,
              ),
              selectedDate: selectedDate,
              firstWeekday: DateTime.monday,
              items: const [],
              onDaySelected: (day) => activatedDay = day,
              onCreateAtDay: (_, {anchorContext}) {},
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );

    var selectedDay = find.text('15');
    var selectedNode = tester.getSemantics(selectedDay);
    expect(selectedNode.flagsCollection.isSelected, ui.Tristate.isTrue);
    expect(selectedNode.label, contains('January 15, 2026'));
    var selectedMarker = tester.widget<Container>(
      find.byKey(
        ValueKey('month-day-marker-${selectedDate.toIso8601String()}'),
      ),
    );
    expect(
      (selectedMarker.decoration! as BoxDecoration).color,
      Theme.of(tester.element(selectedDay)).colorScheme.primary,
    );
    tester.semantics.tap(
      find.semantics.byPredicate((node) => node.id == selectedNode.id),
    );
    await tester.pump();
    expect(activatedDay, selectedDate);

    activatedDay = null;
    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 720,
            child: ScheduleYearView(
              selectedDate: selectedDate,
              firstWeekday: DateTime.monday,
              items: const [],
              onDaySelected: (day) => activatedDay = day,
              onMonthSelected: (_) {},
              onWeekSelected: (_) {},
              onCreateAtDay: (_) {},
            ),
          ),
        ),
      ),
    );

    selectedDay = find.text('15').first;
    selectedNode = tester.getSemantics(selectedDay);
    expect(selectedNode.flagsCollection.isSelected, ui.Tristate.isTrue);
    expect(selectedNode.label, contains('January 15, 2026'));
    final yearMarker = tester.widget<DecoratedBox>(
      find
          .ancestor(
            of: selectedDay,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is DecoratedBox &&
                  widget.decoration is BoxDecoration &&
                  (widget.decoration as BoxDecoration).shape == BoxShape.circle,
            ),
          )
          .first,
    );
    expect(
      (yearMarker.decoration as BoxDecoration).color,
      Theme.of(tester.element(selectedDay)).colorScheme.primary,
    );
    tester.semantics.tap(
      find.semantics.byPredicate((node) => node.id == selectedNode.id),
    );
    await tester.pump();
    expect(activatedDay, selectedDate);
    semantics.dispose();
  });

  testWidgets('calendar date changes replace native tooltip state', (
    tester,
  ) async {
    var day = DateTime(2026, 1, 15);
    late StateSetter updateDay;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              updateDay = setState;
              return Center(
                child: BusyMaxCalendarDaySemantics(
                  day: day,
                  selected: false,
                  onTap: () {},
                  child: const SizedBox.square(dimension: 32),
                ),
              );
            },
          ),
        ),
      ),
    );

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(
      tester.getCenter(find.byType(BusyMaxCalendarDaySemantics)),
    );
    await tester.pump(const Duration(milliseconds: 200));

    final originalState = tester.state<RawTooltipState>(
      find.byType(RawTooltip),
    );
    updateDay(() => day = DateTime(2026, 2, 15));
    await tester.pump();
    final updatedState = tester.state<RawTooltipState>(find.byType(RawTooltip));

    expect(updatedState, isNot(same(originalState)));
    expect(find.byType(Tooltip), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('month view avoids overflow in very short cells', (tester) async {
    final selectedDate = DateTime(2026, 1, 15);

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 700,
            height: 120,
            child: ScheduleMonthView(
              range: ScheduleRange.month(
                selectedDate,
                firstWeekday: DateTime.monday,
              ),
              selectedDate: selectedDate,
              firstWeekday: DateTime.monday,
              items: _sameSlotItemsFor(selectedDate),
              onDaySelected: (_) {},
              onCreateAtDay: (_, {anchorContext}) {},
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('month More waits for dismissal and returns a stable anchor', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    BuildContext? selectedAnchor;
    ScheduleItem? selectedItem;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 700,
            height: 720,
            child: ScheduleMonthView(
              range: ScheduleRange.month(
                selectedDate,
                firstWeekday: DateTime.monday,
              ),
              selectedDate: selectedDate,
              firstWeekday: DateTime.monday,
              items: _manyAllDayItemsFor(selectedDate),
              onDaySelected: (_) {},
              onCreateAtDay: (_, {anchorContext}) {},
              onItemSelected: (anchor, item, [_]) {
                selectedAnchor = anchor;
                selectedItem = item;
              },
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );

    final moreButton = find.ancestor(
      of: find.textContaining('more'),
      matching: find.byType(TextButton),
    );
    expect(moreButton, findsOneWidget);
    tester.widget<TextButton>(moreButton).onPressed!();
    await tester.pumpAndSettle();
    expect(find.byType(BusyMaxPopoverSurface), findsOneWidget);
    expect(find.byType(ListView), findsOneWidget);
    final popoverChips = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(ScheduleItemChip),
    );
    expect(popoverChips, findsWidgets);
    // Scope/sibling order can group accounts without changing which row was
    // selected. Keep this anchor regression attached to the same actual item.
    final selectedChip = find.descendant(
      of: find.byType(ListView),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is ScheduleItemChip && widget.item.id == 'all-day-task:1',
      ),
    );
    await tester.scrollUntilVisible(
      selectedChip,
      100,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    await Scrollable.ensureVisible(tester.element(selectedChip), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(selectedChip.hitTestable());
    await tester.pumpAndSettle();

    expect(selectedItem?.id, 'all-day-task:1');
    expect(selectedAnchor, isNotNull);
    expect(selectedAnchor!.mounted, isTrue);
  });

  testWidgets('calendar schedule chip invokes calendar item tap', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    ScheduleItem? selectedItem;
    Offset? pointerPosition;
    final event = _itemsFor(selectedDate)
        .whereType<CalendarScheduleItem>()
        .first;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Center(
            child: ScheduleItemChip(
              item: event,
              height: 34,
              onTap: (_, [globalPosition]) {
                selectedItem = event;
                pointerPosition = globalPosition;
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(
      find
          .byWidgetPredicate(
            (widget) => widget is shared_event.ScheduleEventBlock,
          )
          .first,
    );

    expect(selectedItem, isA<CalendarScheduleItem>());
    expect(pointerPosition, isNotNull);

    selectedItem = null;
    pointerPosition = null;
    final center = tester.getCenter(
      find
          .byWidgetPredicate(
            (widget) => widget is shared_event.ScheduleEventBlock,
          )
          .first,
    );
    final secondaryClick = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await secondaryClick.addPointer(location: center);
    await secondaryClick.down(center);
    await secondaryClick.up();

    expect(selectedItem, isA<CalendarScheduleItem>());
    expect(pointerPosition, center);
  });

  testWidgets('schedule item details popover offers export, edit, and delete', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    final event = _itemsFor(selectedDate)
        .whereType<CalendarScheduleItem>()
        .first;
    Future<ScheduleItemDetailsAction?>? action;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () {
                  action = showScheduleItemDetailsPopover(
                    context: context,
                    anchorContext: context,
                    item: event,
                  );
                },
                child: const Text('Open details'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();

    expect(find.text('Design review'), findsOneWidget);
    expect(find.byIcon(YaruIcons.share), findsOneWidget);
    expect(find.byIcon(YaruIcons.pen), findsOneWidget);
    expect(find.byIcon(YaruIcons.trash), findsOneWidget);
    expect(find.byIcon(YaruIcons.window_close), findsOneWidget);
    expect(find.text('Export'), findsNothing);
    expect(find.text('Edit event'), findsNothing);
    expect(find.text('Delete'), findsNothing);
    expect(find.byType(BusyMaxPopoverIconButton), findsNWidgets(4));

    final detailButtons = find.descendant(
      of: find.byType(BusyMaxPopoverIconButton),
      matching: find.byType(BusyMaxHeaderIconButton),
    );
    expect(detailButtons, findsNWidgets(4));
    for (final button in tester.widgetList<BusyMaxHeaderIconButton>(
      detailButtons,
    )) {
      expect(button.iconSize, BusyMaxSizes.popoverActionIcon);
      expect(
        button.fixedSize,
        const Size.square(BusyMaxSizes.popoverActionButton),
      );
      expect(button.shape, isNot(isA<CircleBorder>()));
    }

    await tester.tap(find.byIcon(YaruIcons.share));
    await tester.pumpAndSettle();

    expect(await action, ScheduleItemDetailsAction.export);
  });

  testWidgets('event, task and journal details share compact aligned rows', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final start = DateTime(2026, 1, 15, 10, 30);
    final entries = <(ScheduleItem, IconData, String)>[
      (
        CalendarScheduleItem(
          id: 'event',
          accountId: 'account',
          sourceId: 'calendar',
          providerCalendarId: 'calendar',
          provider: BusyProvider.caldav,
          title: 'Event fixture',
          allDay: false,
          start: start,
          sourceName: 'Source fixture',
          accountDisplayName: 'Account fixture',
        ),
        YaruIcons.calendar,
        'Event',
      ),
      (
        TaskScheduleItem(
          id: 'task',
          accountId: 'account',
          sourceId: 'tasks',
          provider: BusyProvider.caldav,
          completed: false,
          title: 'Task fixture',
          allDay: false,
          start: start,
          sourceName: 'Source fixture',
          accountDisplayName: 'Account fixture',
        ),
        YaruIcons.task_list,
        'Task',
      ),
      (
        JournalScheduleItem(
          id: 'journal',
          accountId: 'account',
          sourceId: 'journal',
          provider: BusyProvider.caldav,
          title: 'Journal fixture',
          allDay: false,
          start: start,
          sourceName: 'Source fixture',
          accountDisplayName: 'Account fixture',
          searchText: '',
        ),
        YaruIcons.book,
        'Journal entry',
      ),
    ];
    final component = JournalComponent(
      IcalDocument.parse(
        'BEGIN:VCALENDAR\r\nBEGIN:VJOURNAL\r\n'
        'STATUS:FINAL\r\nDESCRIPTION:First notes\r\nDESCRIPTION:More notes\r\n'
        'END:VJOURNAL\r\nEND:VCALENDAR\r\n',
      ).calendarComponents.single,
    );
    for (final (item, sourceIcon, kind) in entries) {
      await tester.pumpWidget(
        localizedTestApp(
          child: Scaffold(
            body: Center(
              child: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showScheduleItemDetailsPopover(
                    context: context,
                    anchorContext: context,
                    item: item,
                    journal: item is JournalScheduleItem
                        ? JournalItemDetails(
                            component: component,
                            canEdit: true,
                            canDelete: true,
                          )
                        : null,
                  ),
                  child: const Text('Open details'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open details'));
      await tester.pumpAndSettle();

      final scroll = find.byKey(const ValueKey('schedule-item-details-scroll'));
      expect(
        tester.widget<SingleChildScrollView>(scroll).padding,
        const EdgeInsets.fromLTRB(12, 0, 12, 12),
      );
      expect(
        tester
            .state<ScrollableState>(
              find
                  .descendant(of: scroll, matching: find.byType(Scrollable))
                  .first,
            )
            .position
            .maxScrollExtent,
        0,
      );
      final heading = tester.getRect(find.text(item.title));
      final type = tester.getRect(find.text(kind));
      final clock = tester.getRect(find.byIcon(YaruIcons.clock));
      final source = tester.getRect(find.byIcon(sourceIcon));
      final account = tester.getRect(find.byIcon(YaruIcons.user));
      final close = tester.getRect(find.byIcon(YaruIcons.window_close));
      final actions = find.byType(BusyMaxPopoverIconButton);
      expect(actions, findsNWidgets(4));
      expect(
        tester.getRect(actions.at(1)).left -
            tester.getRect(actions.first).right,
        4,
      );
      expect(type.top - heading.bottom, 2);
      final actionsBottom = tester.getRect(actions.first).bottom;
      expect(
        clock.top - (type.bottom > actionsBottom ? type.bottom : actionsBottom),
        8,
      );
      Rect row(IconData icon) => tester.getRect(
        find.ancestor(of: find.byIcon(icon), matching: find.byType(Row)).first,
      );
      expect(source.top - row(YaruIcons.clock).bottom, 4);
      expect(account.top - row(sourceIcon).bottom, 4);
      expect(clock.left, source.left);
      expect(source.left, account.left);
      expect(heading.left, source.right + 8);
      expect(close.left, greaterThan(heading.right));
      if (item is JournalScheduleItem) {
        expect(find.text('Status: Final'), findsOneWidget);
        expect(find.text('FINAL'), findsNothing);
        expect(find.text('First notes'), findsOneWidget);
        expect(find.text('More notes'), findsOneWidget);
        expect(find.byTooltip('Edit journal entry'), findsOneWidget);
      }
      await tester.tap(find.byIcon(YaruIcons.window_close));
      await tester.pumpAndSettle();
      expect(scroll, findsNothing);
    }
  });

  testWidgets(
    'narrow scaled journal details keep title and permission message readable',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(285, 645));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      const title = 'A long title wrapping over more than one line';
      const message =
          'The source changed. Refresh the account to reload the current permissions.';
      await tester.pumpWidget(
        localizedTestApp(
          child: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: Size(285, 645),
                textScaler: TextScaler.linear(1.8),
              ),
              child: Center(
                child: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showScheduleItemDetailsPopover(
                      context: context,
                      anchorContext: context,
                      item: const JournalScheduleItem(
                        id: 'journal',
                        accountId: 'account',
                        sourceId: 'journal',
                        provider: BusyProvider.caldav,
                        title: title,
                        allDay: false,
                        start: null,
                        sourceName: 'Source fixture',
                        searchText: '',
                      ),
                      journal: const JournalItemDetails(loadError: message),
                    ),
                    child: const Text('Open details'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open details'));
      await tester.pumpAndSettle();
      final heading = tester.getRect(find.text(title));
      final close = tester.getRect(find.byType(BusyMaxPopoverIconButton).last);
      expect(close.bottom, lessThanOrEqualTo(heading.top));
      expect(close.size, const Size.square(BusyMaxSizes.popoverActionButton));
      expect(find.text('No date'), findsOneWidget);
      expect(find.byTooltip('Edit journal entry'), findsNothing);
      expect(find.byIcon(YaruIcons.trash), findsNothing);
      expect(tester.widget<Text>(find.text(message)).maxLines, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  test('rich details preserve explicit breaks and neighboring formatting', () {
    const event = CalendarScheduleItem(
      id: 'event',
      accountId: 'account',
      sourceId: 'calendar',
      providerCalendarId: 'calendar',
      provider: BusyProvider.microsoft,
      title: 'Formatted event',
      allDay: false,
      descriptionContentType: 'html',
      descriptionHtml: '<div><br><b>First</b><br><br><br><i>Last</i><br></div>',
    );
    final description = scheduleEventDescriptionSpan(event);
    expect(description.toPlainText(), '\nFirst\n\n\nLast\n');
    final spans = description.children!.whereType<TextSpan>();
    expect(
      spans.singleWhere((span) => span.text == 'First').style?.fontWeight,
      FontWeight.bold,
    );
    expect(
      spans.singleWhere((span) => span.text == 'Last').style?.fontStyle,
      FontStyle.italic,
    );
  });

  testWidgets('read-only details wrap, scroll and copy their full contents', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final url = 'https://example.invalid/${'longPath' * 25}';
    final location = 'North entrance\nBuilding ${'B' * 90}';
    final notes =
        'First paragraph\n\n$url\n${'Another line.\n' * 8}Last paragraph';
    final title = 'Read-only entry\n${'LongTitle' * 22}';
    final permission =
        '${'The current permissions allow reading only. ' * 8}Refresh the source.';
    const readOnly = ScheduleItemCapabilities.readOnly;
    final component = JournalComponent(
      IcalDocument.parse(
        'BEGIN:VCALENDAR\r\nBEGIN:VJOURNAL\r\n'
        'DESCRIPTION:${notes.replaceAll('\n', r'\n')}\r\n'
        'DESCRIPTION:An additional description\\nLast journal line\r\n'
        'END:VJOURNAL\r\nEND:VCALENDAR\r\n',
      ).calendarComponents.single,
    );
    final items = [
      CalendarScheduleItem(
        id: 'event',
        accountId: 'account',
        sourceId: 'calendar',
        providerCalendarId: 'calendar',
        provider: BusyProvider.caldav,
        title: title,
        allDay: false,
        start: null,
        location: location,
        descriptionContentType: 'html',
        descriptionHtml:
            '<b>First paragraph</b><br><br>${notes.split('\n').skip(2).join('<br>')}',
        capabilities: readOnly,
      ),
      TaskScheduleItem(
        id: 'task',
        accountId: 'account',
        sourceId: 'tasks',
        provider: BusyProvider.caldav,
        completed: false,
        title: title,
        allDay: false,
        start: null,
        location: location,
        notes: notes,
        capabilities: readOnly,
      ),
      JournalScheduleItem(
        id: 'journal',
        accountId: 'account',
        sourceId: 'journal',
        provider: BusyProvider.caldav,
        title: title,
        allDay: false,
        start: null,
        searchText: '',
        capabilities: readOnly,
      ),
    ];

    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    for (final item in items) {
      await tester.pumpWidget(
        localizedTestApp(
          child: Scaffold(
            body: Center(
              child: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showScheduleItemDetailsPopover(
                    context: context,
                    anchorContext: context,
                    item: item,
                    journal: item is JournalScheduleItem
                        ? JournalItemDetails(
                            component: component,
                            loadError: permission,
                          )
                        : null,
                  ),
                  child: const Text('Open details'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open details'));
      await tester.pumpAndSettle();

      final body = find.byKey(const ValueKey('schedule-item-details-scroll'));
      final close = find.byTooltip('Close');
      final closePosition = tester.getRect(close);
      final surface = tester.getRect(find.byType(BusyMaxContentPopoverSurface));
      expect(surface.left, greaterThanOrEqualTo(0));
      expect(surface.right, lessThanOrEqualTo(320));
      expect(surface.top, greaterThanOrEqualTo(0));
      expect(surface.bottom, lessThanOrEqualTo(640));
      expect(find.byIcon(YaruIcons.trash), findsNothing);
      expect(find.byIcon(YaruIcons.pen), findsNothing);
      for (final text in [
        title,
        notes,
        if (item is JournalScheduleItem) ...[
          permission,
          'An additional description\nLast journal line',
        ] else
          location,
      ]) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find
              .descendant(of: find.text(text), matching: find.byType(RichText))
              .first,
        );
        final boxes = RegExp(r'\S+')
            .allMatches(text)
            .expand(
              (part) => paragraph.getBoxesForSelection(
                TextSelection(baseOffset: part.start, extentOffset: part.end),
              ),
            )
            .toList();
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(boxes.last.bottom, greaterThan(boxes.first.bottom));
        expect(
          boxes.every((box) => box.right <= paragraph.size.width + 1),
          isTrue,
          reason: 'Visible characters fit the details column (${item.kind}).',
        );
      }
      if (item is CalendarScheduleItem) {
        final span =
            tester.widget<Text>(find.text(notes)).textSpan! as TextSpan;
        expect(
          (span.children!.first as TextSpan).style?.fontWeight,
          FontWeight.bold,
        );
      }

      final scroll = tester.state<ScrollableState>(
        find.descendant(of: body, matching: find.byType(Scrollable)).first,
      );
      expect(scroll.position.axis, Axis.vertical);
      expect(scroll.position.maxScrollExtent, greaterThan(0));
      await tester.drag(body, const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, greaterThan(0));
      expect(tester.getRect(close), closePosition);

      final selectionContext = tester.element(find.text(title));
      Actions.invoke(
        selectionContext,
        const SelectAllTextIntent(SelectionChangedCause.keyboard),
      );
      Actions.invoke(selectionContext, CopySelectionTextIntent.copy);
      await tester.pumpAndSettle();
      expect(copied, contains(title));
      expect(copied, contains(notes));
      if (item is JournalScheduleItem) {
        expect(
          copied,
          contains('An additional description\nLast journal line'),
        );
        expect(copied, contains(permission));
      }
      copied = null;
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(body, findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('invitation details show people, RSVP, and Join meeting', (
    tester,
  ) async {
    const event = CalendarScheduleItem(
      id: 'event-1',
      accountId: 'google-account',
      provider: BusyProvider.google,
      sourceId: 'calendar-1',
      providerCalendarId: 'calendar-1',
      title: 'Design review',
      allDay: false,
      organizer: {
        'displayName': 'Ada Organizer',
        'email': 'ada@example.com',
        'self': false,
      },
      attendees: [
        {
          'email': 'me@example.com',
          'self': true,
          'responseStatus': 'needsAction',
        },
        {
          'displayName': 'Grace Guest',
          'email': 'grace@example.com',
          'optional': true,
          'responseStatus': 'accepted',
        },
      ],
      isOrganizer: false,
      currentUserResponse: 'needsAction',
      joinMeetingUrl: 'https://meet.google.com/abc-defg-hij',
    );
    Future<ScheduleItemDetailsAction?>? action;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                action = showScheduleItemDetailsPopover(
                  context: context,
                  anchorContext: context,
                  item: event,
                );
              },
              child: const Text('Open details'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();

    expect(find.text('Join meeting'), findsOneWidget);
    expect(find.text('Accept'), findsOneWidget);
    expect(find.text('Tentative'), findsOneWidget);
    expect(find.text('Decline'), findsOneWidget);
    expect(find.text('Organizer: Ada Organizer'), findsOneWidget);
    expect(find.text('Your response: Awaiting response'), findsOneWidget);
    expect(
      find.textContaining('Grace Guest — Accepted · Optional'),
      findsOneWidget,
    );
    expect(find.textContaining('me@example.com —'), findsNothing);

    await tester.tap(find.text('Join meeting'));
    await tester.pumpAndSettle();
    expect(await action, ScheduleItemDetailsAction.joinMeeting);
  });

  testWidgets(
    'detail interval labels the displayed local time, not event zones',
    (tester) async {
      final event = CalendarScheduleItem(
        id: 'zoned-event',
        accountId: 'account',
        provider: BusyProvider.microsoft,
        sourceId: 'calendar',
        providerCalendarId: 'calendar',
        title: 'Cross-zone meeting',
        allDay: false,
        start: DateTime.utc(2026, 7, 1, 12).toLocal(),
        end: DateTime.utc(2026, 7, 1, 13).toLocal(),
        startTimeZone: 'Pacific/Honolulu',
        endTimeZone: 'Asia/Tokyo',
        capabilities: ScheduleItemCapabilities.readOnly,
      );
      await tester.pumpWidget(
        localizedTestApp(
          child: Builder(
            builder: (context) =>
                Text(scheduleEventIntervalLabel(context, event)),
          ),
        ),
      );
      final label = tester.widget<Text>(find.byType(Text)).data!;
      expect(label, contains('UTC'));
      expect(label, isNot(contains('Pacific/Honolulu')));
      expect(label, isNot(contains('Asia/Tokyo')));
    },
  );

  testWidgets('floating DAV detail without TZID uses the local offset', (
    tester,
  ) async {
    final event = CalendarScheduleItem(
      id: 'floating-event',
      accountId: 'account',
      provider: BusyProvider.nextcloud,
      sourceId: 'calendar',
      providerCalendarId: 'calendar',
      title: 'Floating event',
      allDay: false,
      start: DateTime(2026, 3, 8, 1, 30),
      end: DateTime(2026, 3, 8, 3, 30),
      capabilities: ScheduleItemCapabilities.readOnly,
    );
    await tester.pumpWidget(
      localizedTestApp(
        child: Builder(
          builder: (context) =>
              Text(scheduleEventIntervalLabel(context, event)),
        ),
      ),
    );
    expect(tester.widget<Text>(find.byType(Text)).data, contains('UTC'));
  });

  testWidgets('all-day details end on the last included day and expose links', (
    tester,
  ) async {
    final event = CalendarScheduleItem(
      id: 'event-link',
      accountId: 'account',
      provider: BusyProvider.nextcloud,
      sourceId: 'calendar',
      providerCalendarId: 'calendar',
      title: 'Conference',
      allDay: true,
      start: DateTime(2026, 3, 8),
      end: DateTime(2026, 3, 10),
      description: 'Read https://example.com/agenda',
      eventLinkUrl: 'https://example.com/event',
      attachmentLinks: const [
        EventAttachmentLink(
          url: 'https://example.com/notes',
          name: 'Notes attachment',
        ),
      ],
      attachmentsLoaded: true,
      attachmentsMayExist: true,
      capabilities: ScheduleItemCapabilities.readOnly,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          davEventAttachmentsProvider(event.id)
              .overrideWith((ref) => Stream.value(const [])),
        ],
        child: localizedTestApp(
          child: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showScheduleItemDetailsPopover(
                  context: context,
                  anchorContext: context,
                  item: event,
                ),
                child: const Text('Open details'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Mar 8, 2026 – Mar 9, 2026'), findsOneWidget);
    expect(find.textContaining('Mar 10, 2026'), findsNothing);
    expect(find.text('Event link'), findsOneWidget);
    expect(find.text('Notes attachment'), findsOneWidget);
    expect(find.text('https://example.com/agenda'), findsOneWidget);
    expect(find.text('Join meeting'), findsNothing);
    expect(find.byTooltip('Edit Event'), findsNothing);
  });

  testWidgets('invitation RSVP returns the selected response action', (
    tester,
  ) async {
    const event = CalendarScheduleItem(
      id: 'event-1',
      accountId: 'microsoft-account',
      provider: BusyProvider.microsoft,
      sourceId: 'calendar-1',
      providerCalendarId: 'calendar-1',
      title: 'Planning',
      allDay: false,
      isOrganizer: false,
      currentUserResponse: 'notResponded',
    );
    Future<ScheduleItemDetailsAction?>? action;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                action = showScheduleItemDetailsPopover(
                  context: context,
                  anchorContext: context,
                  item: event,
                );
              },
              child: const Text('Open details'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tentative'));
    await tester.pumpAndSettle();

    expect(await action, ScheduleItemDetailsAction.tentativeInvitation);
  });

  for (final baseline in const [
    (
      brightness: Brightness.light,
      interior: Color(0xFFFAFAFA),
      outline: Color.fromRGBO(0, 0, 0, 0.14),
    ),
    (
      brightness: Brightness.dark,
      interior: Color(0xFF3E3E3E),
      outline: Color.fromRGBO(0, 0, 0, 0.14),
    ),
  ]) {
    testWidgets(
      'details popover paints the reviewed ${baseline.brightness.name} '
      'popover surface and native floating edge',
      (tester) async {
        tester.view
          ..physicalSize = const Size(800, 600)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final selectedDate = DateTime(2026, 1, 15);
        final event = _itemsFor(selectedDate)
            .whereType<CalendarScheduleItem>()
            .first;
        final theme = BusyMaxYaruTheme.build(
          brightness: baseline.brightness,
          accentColor: const Color(0xFF3584E4),
        );

        await tester.pumpWidget(
          localizedTestApp(
            theme: theme,
            child: Builder(
              builder: (context) {
                final mediaQuery = MediaQuery.of(context)
                    .copyWith(disableAnimations: true);
                return MediaQuery(
                  data: mediaQuery,
                  child: Scaffold(
                    body: Align(
                      alignment: Alignment.topCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: Builder(
                          builder: (anchorContext) {
                            return TextButton(
                              onPressed: () {
                                showScheduleItemDetailsPopover(
                                  context: anchorContext,
                                  anchorContext: anchorContext,
                                  item: event,
                                );
                              },
                              child: const Text('Open details palette probe'),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );

        await tester.tap(find.text('Open details palette probe'));
        await tester.pumpAndSettle();

        final shapeFinder = _popoverDecorationFinder(
          find.byType(BusyMaxContentPopoverSurface),
        );
        final popoverFinder = find.descendant(
          of: find.byType(BusyMaxContentPopoverSurface),
          matching: find.byType(BusyMaxPopoverSurface),
        );
        expect(shapeFinder, findsOneWidget);
        expect(popoverFinder, findsOneWidget);

        final shapeContext = tester.element(shapeFinder);
        expect(ModalRoute.of(shapeContext), isNotNull);
        final popover = tester.widget<BusyMaxPopoverSurface>(popoverFinder);
        expect(popover.color, baseline.interior);
        expect(popover.outlineColor, baseline.outline);
      },
    );
  }

  for (final brightness in Brightness.values) {
    testWidgets('popover action uses the standard button hover treatment '
        'in $brightness mode', (tester) async {
      final theme = BusyMaxYaruTheme.build(
        brightness: brightness,
        accentColor: const Color(0xFF3584E4),
      );
      final colors = theme.extension<BusyMaxSurfaceColors>()!;
      final boundaryKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Center(
            child: RepaintBoundary(
              key: boundaryKey,
              child: ColoredBox(
                color: colors.card,
                child: SizedBox.square(
                  dimension: 50,
                  child: Center(
                    child: BusyMaxPopoverIconButton(
                      icon: YaruIcons.share,
                      tooltip: 'Export',
                      onPressed: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final restingPixels = await _capturePixels(tester, boundaryKey);
      final background = _pixelAt(restingPixels, x: 2, y: 2);
      final restingFace = _pixelAt(restingPixels, x: 25, y: 10);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(
        tester.getCenter(find.byType(BusyMaxPopoverIconButton)),
      );
      await tester.pumpAndSettle();

      final hoveredPixels = await _capturePixels(tester, boundaryKey);
      final hoveredBackground = _pixelAt(hoveredPixels, x: 2, y: 2);
      final hoveredFace = _pixelAt(hoveredPixels, x: 25, y: 10);
      expect(hoveredBackground, background);
      expect(hoveredFace, isNot(restingFace));
      expect(
        _luminanceDistance(hoveredFace, background),
        greaterThan(_luminanceDistance(restingFace, background)),
      );
    });

    testWidgets(
      'Delete matches the other popover glyphs and meets contrast in $brightness',
      (tester) async {
        final theme = BusyMaxYaruTheme.build(
          brightness: brightness,
          accentColor: const Color(0xFF3584E4),
        );
        final boundary = GlobalKey();
        final background = theme.extension<BusyMaxSurfaceColors>()!.popover;
        var presses = 0;
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RepaintBoundary(
                    key: boundary,
                    child: ColoredBox(
                      color: background,
                      child: SizedBox.square(
                        dimension: 50,
                        child: Center(
                          child: BusyMaxPopoverIconButton(
                            icon: YaruIcons.trash,
                            tooltip: 'Delete',
                            onPressed: () => presses++,
                          ),
                        ),
                      ),
                    ),
                  ),
                  BusyMaxPopoverIconButton(
                    icon: YaruIcons.share,
                    tooltip: 'Export',
                    onPressed: () {},
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final delete = find.byTooltip('Delete');
        expect(delete, findsOneWidget);
        expect(
          tester
              .getSemantics(delete)
              .getSemanticsData()
              .hasAction(ui.SemanticsAction.tap),
          isTrue,
        );
        Color glyphColor(IconData icon) {
          final theme = IconTheme.of(tester.element(find.byIcon(icon)));
          final color = theme.color!;
          return color.withValues(alpha: color.a * (theme.opacity ?? 1));
        }

        Future<void> verifyContrast() async {
          final pixels = await _capturePixels(tester, boundary);
          final face = _pixelAt(pixels, x: 25, y: 10);
          final glyph = glyphColor(YaruIcons.trash);
          expect(glyph, glyphColor(YaruIcons.share));
          final luminances = [
            Color.alphaBlend(glyph, face).computeLuminance(),
            face.computeLuminance(),
          ]..sort();
          expect(
            (luminances.last + 0.05) / (luminances.first + 0.05),
            greaterThanOrEqualTo(3),
          );
        }

        await verifyContrast();
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: tester.getCenter(delete));
        await tester.pumpAndSettle();
        await verifyContrast();
        await mouse.moveTo(Offset.zero);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        await verifyContrast();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(presses, 1);
        semantics.dispose();
      },
    );
  }

  testWidgets('popover action retains Yaru keyboard-focus treatment', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: YaruTheme(
          data: const YaruThemeData(focusBorders: true),
          child: Scaffold(
            body: Center(
              child: BusyMaxPopoverIconButton(
                icon: YaruIcons.share,
                tooltip: 'Export',
                onPressed: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final action = find.byType(BusyMaxPopoverIconButton);
    expect(
      find.descendant(of: action, matching: find.byType(YaruFocusBorder)),
      findsOneWidget,
    );
    expect(
      tester.getSize(action),
      const Size.square(BusyMaxSizes.popoverActionButton),
    );
  });

  testWidgets('direct details popover registers for native-header dismissal', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    final event = _itemsFor(selectedDate)
        .whereType<CalendarScheduleItem>()
        .first;
    final controller = ScheduleAnchoredPopoverController();

    await tester.pumpWidget(
      localizedTestApp(
        child: ScheduleAnchoredPopoverScope(
          controller: controller,
          child: Scaffold(
            body: Builder(
              builder: (anchorContext) => TextButton(
                onPressed: () {
                  showScheduleItemDetailsPopover(
                    context: anchorContext,
                    anchorContext: anchorContext,
                    item: event,
                  );
                },
                child: const Text('Open coordinated details'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open coordinated details'));
    await tester.pumpAndSettle();
    expect(controller.isOpen, isTrue);

    final dismissal = controller.dismiss();
    await tester.pumpAndSettle();
    await dismissal;

    expect(controller.isOpen, isFalse);
    expect(find.byIcon(YaruIcons.window_close), findsNothing);
  });

  testWidgets('schedule item details popover delete button returns delete', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    final event = _itemsFor(selectedDate)
        .whereType<CalendarScheduleItem>()
        .first;
    Future<ScheduleItemDetailsAction?>? action;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () {
                  action = showScheduleItemDetailsPopover(
                    context: context,
                    anchorContext: context,
                    item: event,
                  );
                },
                child: const Text('Open details'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(YaruIcons.trash));
    await tester.pumpAndSettle();

    expect(await action, ScheduleItemDetailsAction.delete);
  });

  testWidgets('read-only event details omit mutation actions', (tester) async {
    final event = CalendarScheduleItem(
      id: 'event:read-only',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'calendar:shared',
      providerCalendarId: 'shared',
      title: 'Shared calendar event',
      allDay: false,
      start: DateTime(2026, 1, 15, 9),
      end: DateTime(2026, 1, 15, 10),
      capabilities: ScheduleItemCapabilities.readOnly,
    );

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showScheduleItemDetailsPopover(
                context: context,
                anchorContext: context,
                item: event,
              ),
              child: const Text('Open details'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();

    expect(find.byIcon(YaruIcons.share), findsOneWidget);
    expect(find.byIcon(YaruIcons.window_close), findsOneWidget);
    expect(find.byIcon(YaruIcons.pen), findsNothing);
    expect(find.byIcon(YaruIcons.trash), findsNothing);
  });

  testWidgets('read-only coordinate-only event exposes one location action', (
    tester,
  ) async {
    final event = CalendarScheduleItem(
      id: 'event:coordinate-only',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'calendar:shared',
      providerCalendarId: 'shared',
      title: 'Coordinate only',
      allDay: false,
      locationPoint: GeographicPoint(latitude: 0, longitude: 0),
      capabilities: ScheduleItemCapabilities.readOnly,
    );
    Future<ScheduleItemDetailsAction?>? action;
    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                action = showScheduleItemDetailsPopover(
                  context: context,
                  anchorContext: context,
                  item: event,
                );
              },
              child: const Text('Open details'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();
    expect(find.text('Show on map'), findsOneWidget);
    expect(find.byIcon(YaruIcons.pen), findsNothing);
    await tester.tap(find.text('Show on map'));
    await tester.pumpAndSettle();
    expect(await action, ScheduleItemDetailsAction.openLocation);
  });

  testWidgets(
    'complete HTTP location exposes Open link instead of map search',
    (tester) async {
      final event = CalendarScheduleItem(
        id: 'event:link',
        accountId: 'google:g',
        provider: BusyProvider.google,
        sourceId: 'calendar:shared',
        providerCalendarId: 'shared',
        title: 'Linked venue',
        allDay: false,
        location: ' https://intranet/room?a=1%202&b=two#desk ',
        locationPoint: GeographicPoint(latitude: 49, longitude: -123),
        capabilities: ScheduleItemCapabilities.readOnly,
      );
      Future<ScheduleItemDetailsAction?>? action;
      await tester.pumpWidget(
        localizedTestApp(
          child: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  action = showScheduleItemDetailsPopover(
                    context: context,
                    anchorContext: context,
                    item: event,
                  );
                },
                child: const Text('Open details'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open details'));
      await tester.pumpAndSettle();
      expect(find.text('Open link'), findsOneWidget);
      expect(find.text('Show on map'), findsNothing);
      await tester.tap(find.text('Open link'));
      await tester.pumpAndSettle();
      expect(await action, ScheduleItemDetailsAction.openLocation);
    },
  );

  testWidgets('location actions are limited to location-capable tasks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var task = TaskScheduleItem(
      id: 'task:unsupported-location',
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      sourceId: 'tasks:inbox',
      title: 'Unsupported stale location',
      completed: false,
      allDay: true,
      location: 'Stale room',
    );
    late BuildContext anchor;
    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Builder(
            builder: (context) {
              anchor = context;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );

    var completion = showScheduleItemDetailsPopover(
      context: anchor,
      anchorContext: anchor,
      item: task,
    );
    await tester.pumpAndSettle();
    expect(find.text('Show on map'), findsNothing);
    Navigator.of(anchor, rootNavigator: true).pop();
    await tester.pumpAndSettle();
    await completion;

    task = TaskScheduleItem(
      id: 'task:supported-location',
      accountId: 'nextcloud:n',
      provider: BusyProvider.nextcloud,
      sourceId: 'tasks:calendar',
      title: 'Supported task location',
      completed: false,
      allDay: true,
      location: 'Meeting room 3',
    );
    completion = showScheduleItemDetailsPopover(
      context: anchor,
      anchorContext: anchor,
      item: task,
    );
    await tester.pumpAndSettle();
    expect(find.text('Show on map'), findsOneWidget);
    Navigator.of(anchor, rootNavigator: true).pop();
    await tester.pumpAndSettle();
    await completion;
  });

  testWidgets('details popover constrains long content without animation', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(480, 300);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final event = CalendarScheduleItem(
      id: 'event:long',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'calendar:primary',
      providerCalendarId: 'primary',
      title: 'A detailed event with a deliberately long title for sizing',
      allDay: false,
      start: DateTime(2026, 1, 15, 9),
      end: DateTime(2026, 1, 15, 10),
      location: 'A long location that still belongs inside the popover',
      description: List.filled(20, 'Detailed agenda notes').join(' '),
      categories: List.generate(20, (index) => 'Category $index'),
    );

    await tester.pumpWidget(
      localizedTestApp(
        child: MediaQuery(
          data: const MediaQueryData(
            size: Size(480, 300),
            disableAnimations: true,
          ),
          child: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showScheduleItemDetailsPopover(
                  context: context,
                  anchorContext: context,
                  item: event,
                ),
                child: const Text('Open details'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open details'));
    await tester.pump();

    final popover = find
        .descendant(
          of: find.byType(BusyMaxContentPopoverSurface),
          matching: find.byType(BusyMaxPopoverSurface),
        )
        .first;
    expect(popover, findsOneWidget);
    expect(tester.getSize(popover).height, lessThanOrEqualTo(276));
    expect(
      find.byKey(const ValueKey('schedule-item-details-scroll')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('anchored popover keeps nonzero layout in a tiny viewport', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(20, 20);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    late BuildContext hostContext;
    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );

    final completion = showScheduleAnchoredPopover<void>(
      context: hostContext,
      anchorContext: hostContext,
      anchorPoint: const Offset(10, 10),
      semanticLabel: 'Tiny popover',
      builder: (_, _, _) =>
          const SizedBox(key: Key('tiny-popover-child'), height: 1),
    );
    await tester.pumpAndSettle();

    final childRect = tester.getRect(
      find.byKey(const Key('tiny-popover-child')),
    );
    final viewport = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(childRect.width, greaterThan(0));
    expect(childRect.height, greaterThan(0));
    expect(childRect.left, greaterThanOrEqualTo(0));
    expect(childRect.top, greaterThanOrEqualTo(0));
    expect(childRect.right, lessThanOrEqualTo(viewport.width));
    expect(childRect.bottom, lessThanOrEqualTo(viewport.height));
    expect(tester.takeException(), isNull);

    Navigator.of(hostContext, rootNavigator: true).pop();
    await tester.pumpAndSettle();
    await completion;
  });

  testWidgets('schedule item details popover shows categories', (tester) async {
    final selectedDate = DateTime(2026, 1, 15);
    final task = TaskScheduleItem(
      id: 'task:1',
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      sourceId: 'tasks:inbox',
      title: 'Submit report',
      completed: false,
      allDay: true,
      start: selectedDate,
      end: selectedDate.add(const Duration(days: 1)),
      categories: const ['Home', 'Work'],
    );

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () {
                  showScheduleItemDetailsPopover(
                    context: context,
                    anchorContext: context,
                    item: task,
                  );
                },
                child: const Text('Open details'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();

    expect(find.text('Categories: Home, Work'), findsOneWidget);
  });

  testWidgets('schedule event details popover shows reminders and categories', (
    tester,
  ) async {
    final event = CalendarScheduleItem(
      id: 'event:1',
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      sourceId: 'calendar:primary',
      providerCalendarId: 'cal-1',
      title: 'Design review',
      allDay: false,
      start: DateTime(2026, 1, 15, 9),
      end: DateTime(2026, 1, 15, 10),
      categories: const ['Blue category', 'Work'],
      reminderMinutesBeforeStart: const [10, 60],
    );

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () {
                  showScheduleItemDetailsPopover(
                    context: context,
                    anchorContext: context,
                    item: event,
                  );
                },
                child: const Text('Open details'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();

    expect(
      find.text('Reminder: 10 minutes before, 1 hour before'),
      findsOneWidget,
    );
    expect(find.text('Categories: Blue category, Work'), findsOneWidget);
  });

  testWidgets(
    'Google status detail exposes provider type and actual settings',
    (tester) async {
      final event = CalendarScheduleItem(
        id: 'event:status',
        accountId: 'google:g',
        provider: BusyProvider.google,
        sourceId: 'calendar:primary',
        providerCalendarId: 'primary',
        title: 'Focus',
        allDay: false,
        start: DateTime(2026, 1, 15, 9),
        end: DateTime(2026, 1, 15, 10),
        eventType: 'focusTime',
        googleStatusProperties: const {
          'autoDeclineMode': 'declineOnlyNewConflictingInvitations',
          'chatStatus': 'doNotDisturb',
        },
      );
      await tester.pumpWidget(
        localizedTestApp(
          child: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showScheduleItemDetailsPopover(
                  context: context,
                  anchorContext: context,
                  item: event,
                ),
                child: const Text('Open details'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open details'));
      await tester.pumpAndSettle();
      expect(find.text('Focus time'), findsOneWidget);
      expect(
        find.text('Decline overlapping invitations: Decline new invitations'),
        findsOneWidget,
      );
      expect(find.text('Chat status: Do not disturb'), findsOneWidget);
    },
  );

  testWidgets('event reminder details use locale-aware labels', (tester) async {
    final event = CalendarScheduleItem(
      id: 'event:localized-reminders',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'calendar:primary',
      providerCalendarId: 'primary',
      title: 'Termin',
      allDay: false,
      start: DateTime(2026, 1, 15, 9),
      end: DateTime(2026, 1, 15, 10),
      reminderMinutesBeforeStart: const [0, 60, 1440],
    );

    await tester.pumpWidget(
      localizedTestApp(
        locale: const Locale('de'),
        child: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showScheduleItemDetailsPopover(
                context: context,
                anchorContext: context,
                item: event,
              ),
              child: const Text('Öffnen'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Öffnen'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Erinnerung: Zum Startzeitpunkt, 1 Stunde vorher, 1 Tag vorher',
      ),
      findsOneWidget,
    );
  });

  testWidgets('schedule task details popover shows reminder', (tester) async {
    final selectedDate = DateTime(2026, 1, 15);
    final task = TaskScheduleItem(
      id: 'task:1',
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      sourceId: 'tasks:inbox',
      title: 'Submit report',
      completed: false,
      allDay: true,
      start: selectedDate,
      end: selectedDate.add(const Duration(days: 1)),
      reminder: DateTime(2026, 1, 15, 8, 30),
    );

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () {
                  showScheduleItemDetailsPopover(
                    context: context,
                    anchorContext: context,
                    item: task,
                  );
                },
                child: const Text('Open details'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Reminder:'), findsOneWidget);
    expect(find.textContaining('8:30'), findsOneWidget);
  });

  testWidgets('schedule item details popover anchors near click point', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    final event = _itemsFor(selectedDate)
        .whereType<CalendarScheduleItem>()
        .first;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: Builder(
              builder: (context) {
                return TextButton(
                  onPressed: () {
                    showScheduleItemDetailsPopover(
                      context: context,
                      anchorContext: context,
                      anchorPoint: const Offset(700, 120),
                      item: event,
                    );
                  },
                  child: const Text('Open details'),
                );
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();

    final popover = find
        .descendant(
          of: find.byType(BusyMaxContentPopoverSurface),
          matching: find.byType(BusyMaxPopoverSurface),
        )
        .first;
    final rect = tester.getRect(popover);
    final viewport = tester.view.physicalSize / tester.view.devicePixelRatio;

    expect(rect.left, greaterThan(300));
    expect(rect.top, greaterThan(100));
    expect(
      rect.left,
      greaterThanOrEqualTo(BusyMaxShadow.nativePopoverPaintMargin),
    );
    expect(
      rect.right,
      lessThanOrEqualTo(
        viewport.width - BusyMaxShadow.nativePopoverPaintMargin,
      ),
    );
    expect(
      rect.top,
      greaterThanOrEqualTo(BusyMaxShadow.nativePopoverPaintMargin),
    );
    expect(
      rect.bottom,
      lessThanOrEqualTo(
        viewport.height - BusyMaxShadow.nativePopoverPaintMargin,
      ),
    );
  });

  testWidgets('schedule item details popover shown above stays near click', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    final event = _itemsFor(selectedDate)
        .whereType<CalendarScheduleItem>()
        .first;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: Builder(
              builder: (context) {
                return TextButton(
                  onPressed: () {
                    showScheduleItemDetailsPopover(
                      context: context,
                      anchorContext: context,
                      anchorPoint: const Offset(700, 540),
                      item: event,
                    );
                  },
                  child: const Text('Open details'),
                );
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();

    final popover = find
        .descendant(
          of: find.byType(BusyMaxContentPopoverSurface),
          matching: find.byType(BusyMaxPopoverSurface),
        )
        .first;
    final rect = tester.getRect(popover);

    expect(rect.bottom, greaterThan(500));
    expect(rect.bottom, lessThan(545));
  });

  testWidgets('schedule item details popover closes from empty space', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    final event = _itemsFor(selectedDate)
        .whereType<CalendarScheduleItem>()
        .first;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () {
                  showScheduleItemDetailsPopover(
                    context: context,
                    anchorContext: context,
                    item: event,
                  );
                },
                child: const Text('Open details'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();
    expect(find.text('Design review'), findsOneWidget);

    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();

    expect(find.text('Design review'), findsNothing);
  });

  test('schedule item export writes event and task iCalendar payloads', () {
    final event = CalendarScheduleItem(
      id: 'event:1',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'calendar:primary',
      providerCalendarId: 'primary',
      title: 'Review, plan',
      allDay: false,
      start: DateTime.utc(2026, 1, 15, 16),
      end: DateTime.utc(2026, 1, 15, 17),
      location: 'Room 1',
      description: 'Line 1\nLine 2',
    );
    final task = TaskScheduleItem(
      id: 'task:1',
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      sourceId: 'tasks:inbox',
      title: 'Submit report',
      completed: true,
      allDay: true,
      start: DateTime.utc(2026, 1, 16),
      notes: 'Done',
    );

    final eventPayload = scheduleItemToICalendar(
      event,
      nowUtc: DateTime.utc(2026, 1, 1),
    );
    final taskPayload = scheduleItemToICalendar(
      task,
      nowUtc: DateTime.utc(2026, 1, 1),
    );

    expect(eventPayload, contains('BEGIN:VEVENT'));
    expect(eventPayload, contains(r'SUMMARY:Review\, plan'));
    expect(eventPayload, contains('DTSTART:20260115T160000Z'));
    expect(eventPayload, contains('DTEND:20260115T170000Z'));
    expect(eventPayload, contains(r'DESCRIPTION:Line 1\nLine 2'));
    expect(taskPayload, contains('BEGIN:VTODO'));
    expect(taskPayload, contains('DUE;VALUE=DATE:20260116'));
    expect(taskPayload, contains('STATUS:COMPLETED'));
    expect(scheduleExportFileName(event), endsWith('.ics'));
  });

  test('month weekday header uses the semantic window background', () {
    final source = File('lib/src/ui/common/schedule/schedule_month_view.dart')
        .readAsStringSync();

    expect(source, contains('ColoredBox('));
    expect(source, contains('color: workspaceColor'));
  });

  testWidgets('agenda view is custom and keeps no-date tasks', (tester) async {
    final selectedDate = DateTime(2026, 1, 15);
    final yesterday = selectedDate.subtract(const Duration(days: 1));

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 720,
            child: ScheduleAgendaView(
              range: ScheduleRange(
                start: selectedDate,
                end: selectedDate.add(const Duration(days: 7)),
              ),
              items: [
                CalendarScheduleItem(
                  id: 'event:past',
                  accountId: 'google:g',
                  provider: BusyProvider.google,
                  sourceId: 'calendar:primary',
                  providerCalendarId: 'primary',
                  title: 'Yesterday event',
                  allDay: false,
                  start: DateTime(
                    yesterday.year,
                    yesterday.month,
                    yesterday.day,
                    9,
                  ),
                  end: DateTime(
                    yesterday.year,
                    yesterday.month,
                    yesterday.day,
                    10,
                  ),
                  sourceName: 'Work',
                ),
                TaskScheduleItem(
                  id: 'task:overdue',
                  accountId: 'microsoft:m',
                  provider: BusyProvider.microsoft,
                  sourceId: 'tasks:inbox',
                  title: 'Pay invoice',
                  completed: false,
                  allDay: true,
                  start: yesterday,
                  due: yesterday,
                  sourceName: 'Inbox',
                ),
                TaskScheduleItem(
                  id: 'task:completed-overdue',
                  accountId: 'microsoft:m',
                  provider: BusyProvider.microsoft,
                  sourceId: 'tasks:inbox',
                  title: 'Completed old task',
                  completed: true,
                  allDay: true,
                  start: yesterday,
                  due: yesterday,
                  sourceName: 'Inbox',
                ),
                ..._itemsFor(selectedDate),
                const TaskScheduleItem(
                  id: 'task:no-date',
                  accountId: 'google:g',
                  provider: BusyProvider.google,
                  sourceId: 'tasks:inbox',
                  title: 'Plan someday',
                  completed: false,
                  allDay: true,
                  sourceName: 'Inbox',
                ),
              ],
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );

    expect(find.byType(icv.EventsList), findsNothing);
    expect(find.text('Overdue'), findsOneWidget);
    expect(find.text('Pay invoice'), findsOneWidget);
    expect(find.text('Completed old task'), findsNothing);
    expect(find.text('Yesterday event'), findsNothing);
    expect(find.text('Design review'), findsOneWidget);
    expect(find.text('Submit report'), findsOneWidget);
    expect(find.text('No date'), findsOneWidget);
    expect(find.text('Plan someday'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Overdue')).dy,
      lessThan(tester.getTopLeft(find.text('No date')).dy),
    );
    expect(
      tester.getTopLeft(find.text('No date')).dy,
      lessThan(tester.getTopLeft(find.text('Design review')).dy),
    );
  });

  testWidgets(
    'search results reuse Agenda groups and use task due dates without an overdue bucket',
    (tester) async {
      final criteria = ScheduleSearchCriteria(
        referenceDate: DateTime(2040, 6, 15),
        firstWeekday: DateTime.monday,
        sourceIds: const {'calendar'},
        taskListKeys: {
          const ScheduleTaskListKey(
            accountId: 'microsoft:m',
            taskListId: 'tasks',
          ),
        },
      );
      final dueFirstTask = TaskScheduleItem(
        id: 'due-first',
        accountId: 'microsoft:m',
        provider: BusyProvider.microsoft,
        sourceId: 'tasks',
        title: 'Due-first task',
        completed: false,
        allDay: true,
        start: DateTime(2040, 6, 20),
        due: DateTime(2040, 6, 12),
        sourceName: 'Tasks',
      );
      final startFallbackTask = TaskScheduleItem(
        id: 'start-fallback',
        accountId: 'microsoft:m',
        provider: BusyProvider.microsoft,
        sourceId: 'tasks',
        title: 'Start fallback task',
        completed: false,
        allDay: true,
        start: DateTime(2040, 6, 14),
        sourceName: 'Tasks',
      );
      const undatedTask = TaskScheduleItem(
        id: 'undated',
        accountId: 'microsoft:m',
        provider: BusyProvider.microsoft,
        sourceId: 'tasks',
        title: 'Undated task',
        completed: false,
        allDay: true,
        sourceName: 'Tasks',
      );

      await tester.pumpWidget(
        localizedTestApp(
          child: Scaffold(
            body: ScheduleAgendaView(
              range: ScheduleRange.week(
                criteria.referenceDate,
                firstWeekday: DateTime.monday,
              ),
              items: [undatedTask, startFallbackTask, dueFirstTask],
              searchCriteria: criteria,
              searchQuery: 'task',
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      );

      expect(
        find.byKey(const ValueKey('schedule-search-results')),
        findsOneWidget,
      );
      expect(find.byType(BusyMaxGroupedList), findsNWidgets(3));
      final dueGroup = tester.widget<BusyMaxGroupedList>(
        find.ancestor(
          of: find.text('Due-first task'),
          matching: find.byType(BusyMaxGroupedList),
        ),
      );
      final startGroup = tester.widget<BusyMaxGroupedList>(
        find.ancestor(
          of: find.text('Start fallback task'),
          matching: find.byType(BusyMaxGroupedList),
        ),
      );
      final undatedGroup = tester.widget<BusyMaxGroupedList>(
        find.ancestor(
          of: find.text('Undated task'),
          matching: find.byType(BusyMaxGroupedList),
        ),
      );
      expect(
        dueGroup.title,
        DateFormat.yMMMMEEEEd('en').format(DateTime(2040, 6, 12)),
      );
      expect(
        startGroup.title,
        DateFormat.yMMMMEEEEd('en').format(DateTime(2040, 6, 14)),
      );
      expect(undatedGroup.title, 'No date');
      expect(find.text('Overdue'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Due-first task')).dy,
        lessThan(tester.getTopLeft(find.text('Start fallback task')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Start fallback task')).dy,
        lessThan(tester.getTopLeft(find.text('Undated task')).dy),
      );
    },
  );

  testWidgets('search Agenda keeps matched task hierarchy and context', (
    tester,
  ) async {
    final day = DateTime(2040, 6, 12);
    final criteria = ScheduleSearchCriteria(
      referenceDate: day,
      firstWeekday: DateTime.monday,
      sourceIds: const {},
      taskListKeys: {
        const ScheduleTaskListKey(accountId: 'google:g', taskListId: 'tasks'),
      },
    );
    final parent = TaskScheduleItem(
      id: 'parent',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'tasks',
      title: 'Matching parent',
      completed: false,
      allDay: true,
      start: day,
      due: day,
      hasSubtasks: true,
      sourceName: 'Projects',
    );
    final child = TaskScheduleItem(
      id: 'child',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'tasks',
      title: 'Matching child',
      completed: false,
      allDay: true,
      start: day,
      due: day,
      notes: 'Needle appears in child notes',
      parentId: 'parent',
      parentTitle: 'Matching parent',
      hierarchyDepth: 1,
      sourceName: 'Projects',
    );

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: ScheduleAgendaView(
            range: ScheduleRange.day(day),
            items: [child, parent],
            searchCriteria: criteria,
            searchQuery: 'needle',
            onItemSelected: (_, _, [_]) {},
            onTaskCompletionChanged: (_, _) {},
          ),
        ),
      ),
    );

    final group = find.byKey(
      const ValueKey('agenda-task-group-google:g-tasks-parent'),
    );
    final childRow = find.byKey(
      const ValueKey('agenda-subtask-google:g-tasks-child'),
    );
    expect(group, findsOneWidget);
    expect(find.descendant(of: group, matching: childRow), findsOneWidget);
    expect(
      find.textContaining('Needle appears in child notes'),
      findsOneWidget,
    );
  });

  testWidgets('search Agenda keeps cross-date children in their own section', (
    tester,
  ) async {
    final parentDay = DateTime(2040, 6, 12);
    final childDay = DateTime(2040, 6, 20);
    final criteria = ScheduleSearchCriteria(
      referenceDate: parentDay,
      firstWeekday: DateTime.monday,
      sourceIds: const {},
      taskListKeys: {
        const ScheduleTaskListKey(accountId: 'google:g', taskListId: 'tasks'),
      },
    );
    final parent = TaskScheduleItem(
      id: 'parent',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'tasks',
      title: 'June parent',
      completed: false,
      allDay: true,
      start: parentDay,
      due: parentDay,
      hasSubtasks: true,
      sourceName: 'Projects',
    );
    final child = TaskScheduleItem(
      id: 'child',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'tasks',
      title: 'Later child',
      completed: false,
      allDay: true,
      start: childDay,
      due: childDay,
      parentId: 'parent',
      parentTitle: 'June parent',
      hierarchyDepth: 1,
      sourceName: 'Projects',
    );

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: ScheduleAgendaView(
            range: ScheduleRange.day(parentDay),
            items: [child, parent],
            searchCriteria: criteria,
            onItemSelected: (_, _, [_]) {},
            onTaskCompletionChanged: (_, _) {},
          ),
        ),
      ),
    );

    final parentGroup = tester.widget<BusyMaxGroupedList>(
      find.ancestor(
        of: find.text('June parent'),
        matching: find.byType(BusyMaxGroupedList),
      ),
    );
    final childGroup = tester.widget<BusyMaxGroupedList>(
      find.ancestor(
        of: find.text('Later child'),
        matching: find.byType(BusyMaxGroupedList),
      ),
    );
    expect(parentGroup.title, DateFormat.yMMMMEEEEd('en').format(parentDay));
    expect(childGroup.title, DateFormat.yMMMMEEEEd('en').format(childDay));
    expect(find.text('Parent: June parent'), findsOneWidget);
  });

  testWidgets('agenda nests task children and Microsoft checklist steps', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    bool? checklistCompleted;
    String? selectedTaskId;
    const googleParent = TaskScheduleItem(
      id: 'parent',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'google-list',
      title: 'Parent task',
      completed: false,
      allDay: true,
      hasSubtasks: true,
      sourceName: 'Inbox',
    );
    const googleChild = TaskScheduleItem(
      id: 'child',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'google-list',
      title: 'Child task',
      completed: false,
      allDay: true,
      parentId: 'parent',
      parentTitle: 'Parent task',
      hierarchyDepth: 1,
      hasSubtasks: true,
      sourceName: 'Inbox',
    );
    const googleGrandchild = TaskScheduleItem(
      id: 'grandchild',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'google-list',
      title: 'Grandchild task',
      completed: false,
      allDay: true,
      parentId: 'child',
      parentTitle: 'Child task',
      hierarchyDepth: 2,
      sourceName: 'Inbox',
    );
    const checklistItem = TaskChecklistItemEntity(
      id: 'step-1',
      title: 'Checklist step',
      completed: false,
      rawJson: {
        'id': 'step-1',
        'displayName': 'Checklist step',
        'isChecked': false,
      },
    );
    const microsoftParent = TaskScheduleItem(
      id: 'ms-parent',
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      sourceId: 'microsoft-list',
      title: 'Microsoft parent',
      completed: false,
      allDay: true,
      hasSubtasks: true,
      checklistItems: [checklistItem],
      sourceName: 'Tasks',
    );

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 800,
            height: 700,
            child: ScheduleAgendaView(
              range: ScheduleRange.week(
                selectedDate,
                firstWeekday: DateTime.monday,
              ),
              items: const [
                googleGrandchild,
                googleChild,
                microsoftParent,
                googleParent,
              ],
              onItemSelected: (_, item, [_]) {
                if (item is TaskScheduleItem) {
                  selectedTaskId = item.id;
                }
              },
              onTaskCompletionChanged: (_, _) {},
              onChecklistItemCompletionChanged: (_, _, completed) {
                checklistCompleted = completed;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final googleGroup = find.byKey(
      const ValueKey('agenda-task-group-google:g-google-list-parent'),
    );
    final googleChildRow = find.byKey(
      const ValueKey('agenda-subtask-google:g-google-list-child'),
    );
    final googleGrandchildRow = find.byKey(
      const ValueKey('agenda-subtask-google:g-google-list-grandchild'),
    );
    final microsoftGroup = find.byKey(
      const ValueKey('agenda-task-group-microsoft:m-microsoft-list-ms-parent'),
    );
    final checklistRow = find.byKey(
      const ValueKey('agenda-checklist-ms-parent-step-1'),
    );

    expect(googleGroup, findsOneWidget);
    expect(
      find.descendant(of: googleGroup, matching: googleChildRow),
      findsOneWidget,
    );
    expect(
      find.descendant(of: googleGroup, matching: googleGrandchildRow),
      findsOneWidget,
    );
    expect(
      find.descendant(of: microsoftGroup, matching: checklistRow),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.text('Parent task')).dy,
      lessThan(tester.getTopLeft(find.text('Child task')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Child task')).dx,
      greaterThan(tester.getTopLeft(find.text('Parent task')).dx),
    );
    expect(
      tester.getTopLeft(find.text('Grandchild task')).dx,
      greaterThan(tester.getTopLeft(find.text('Child task')).dx),
    );
    expect(find.textContaining('Parent: Parent task'), findsNothing);
    expect(find.text('Checklist step'), findsOneWidget);

    await tester.tap(find.text('Child task'));
    await tester.pump();
    expect(selectedTaskId, 'child');

    await tester.tap(
      find.descendant(of: checklistRow, matching: find.byType(YaruCheckbox)),
    );
    await tester.pump();
    expect(checklistCompleted, isTrue);
  });

  testWidgets('agenda groups detached siblings under one parent context', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    const firstChild = TaskScheduleItem(
      id: 'child-1',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'google-list',
      title: 'First child',
      completed: false,
      allDay: true,
      parentId: 'parent',
      parentTitle: 'Parent outside this section',
      hierarchyDepth: 1,
      sourceName: 'Inbox',
    );
    const secondChild = TaskScheduleItem(
      id: 'child-2',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'google-list',
      title: 'Second child',
      completed: false,
      allDay: true,
      parentId: 'parent',
      parentTitle: 'Parent outside this section',
      hierarchyDepth: 1,
      sourceName: 'Inbox',
    );

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 800,
            height: 700,
            child: ScheduleAgendaView(
              range: ScheduleRange.week(
                selectedDate,
                firstWeekday: DateTime.monday,
              ),
              items: const [firstChild, secondChild],
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final detachedGroup = find.byKey(
      const ValueKey('agenda-detached-task-group-google:g-google-list-parent'),
    );
    expect(detachedGroup, findsOneWidget);
    expect(
      find.descendant(of: detachedGroup, matching: find.text('First child')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: detachedGroup, matching: find.text('Second child')),
      findsOneWidget,
    );
    expect(
      find.textContaining('Parent: Parent outside this section'),
      findsOneWidget,
    );
  });

  testWidgets('agenda keeps an undated Google child under its overdue parent', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    final parent = TaskScheduleItem(
      id: 'dated-parent',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'google-list',
      title: 'Dated parent',
      completed: false,
      allDay: true,
      start: selectedDate.subtract(const Duration(days: 1)),
      due: selectedDate.subtract(const Duration(days: 1)),
      hasSubtasks: true,
      sourceName: 'Projects',
    );
    const child = TaskScheduleItem(
      id: 'undated-child',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'google-list',
      title: 'Undated child',
      completed: false,
      allDay: true,
      parentId: 'dated-parent',
      parentTitle: 'Dated parent',
      hierarchyDepth: 1,
      sourceName: 'Projects',
    );

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 800,
            height: 700,
            child: ScheduleAgendaView(
              range: ScheduleRange(
                start: selectedDate,
                end: selectedDate.add(const Duration(days: 7)),
              ),
              items: [child, parent],
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final parentGroup = find.byKey(
      const ValueKey('agenda-task-group-google:g-google-list-dated-parent'),
    );
    final childRow = find.byKey(
      const ValueKey('agenda-subtask-google:g-google-list-undated-child'),
    );
    expect(parentGroup, findsOneWidget);
    expect(
      find.descendant(of: parentGroup, matching: childRow),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('agenda-task-group-google:g-google-list-undated-child'),
      ),
      findsNothing,
    );
    expect(
      find.byKey(
        const ValueKey(
          'agenda-detached-task-group-google:g-google-list-dated-parent',
        ),
      ),
      findsNothing,
    );
    expect(find.text('No date'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Dated parent')).dy,
      lessThan(tester.getTopLeft(find.text('Undated child')).dy),
    );
  });

  testWidgets('agenda view stays blank instead of showing empty-state card', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 720,
            child: ScheduleAgendaView(
              range: ScheduleRange.week(
                selectedDate,
                firstWeekday: DateTime.monday,
              ),
              items: const [],
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('No events, tasks, or journal entries'), findsNothing);
    expect(find.text('New event'), findsNothing);
    expect(find.text('New task'), findsNothing);
  });

  testWidgets('agenda view reports row anchors for command popovers', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    final anchors = <String, BuildContext>{};

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 720,
            child: ScheduleAgendaView(
              range: ScheduleRange.week(
                selectedDate,
                firstWeekday: DateTime.monday,
              ),
              items: _itemsFor(selectedDate),
              onItemSelected: (_, _, [_]) {},
              onItemAnchorAvailable: (item, context) {
                anchors[item.id] = context;
              },
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(anchors.keys, containsAll(['event:1', 'task:1']));
    final renderObject = anchors['event:1']!.findRenderObject();
    expect(renderObject, isA<RenderBox>());
    expect((renderObject! as RenderBox).hasSize, isTrue);
  });

  testWidgets('agenda view asks for more items at the bottom', (tester) async {
    final selectedDate = DateTime(2026, 1, 15);
    var loadMoreCount = 0;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 420,
            height: 360,
            child: ScheduleAgendaView(
              range: ScheduleRange(
                start: selectedDate,
                end: selectedDate.add(const Duration(days: 30)),
              ),
              items: [
                for (var index = 0; index < 45; index++)
                  TaskScheduleItem(
                    id: 'task:$index',
                    accountId: 'google:g',
                    provider: BusyProvider.google,
                    sourceId: 'tasks:inbox',
                    title: 'Task $index',
                    completed: false,
                    allDay: true,
                    start: selectedDate.add(Duration(days: index)),
                    sourceName: 'Inbox',
                  ),
              ],
              onLoadMore: () => loadMoreCount++,
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );

    await tester.drag(find.byType(ListView), const Offset(0, -5000));
    await tester.pump();

    expect(loadMoreCount, 1);
  });

  testWidgets('agenda view renders load-more rows for bounded buckets', (
    tester,
  ) async {
    final selectedDate = DateTime(2026, 1, 15);
    var overdueLoads = 0;
    var noDateLoads = 0;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 640,
            height: 520,
            child: ScheduleAgendaView(
              range: ScheduleRange(
                start: selectedDate,
                end: selectedDate.add(const Duration(days: 30)),
              ),
              items: [
                TaskScheduleItem(
                  id: 'task:overdue',
                  accountId: 'google:g',
                  provider: BusyProvider.google,
                  sourceId: 'tasks:inbox',
                  title: 'Pay invoice',
                  completed: false,
                  allDay: true,
                  start: selectedDate.subtract(const Duration(days: 1)),
                  sourceName: 'Inbox',
                ),
                const TaskScheduleItem(
                  id: 'task:no-date',
                  accountId: 'google:g',
                  provider: BusyProvider.google,
                  sourceId: 'tasks:inbox',
                  title: 'Plan someday',
                  completed: false,
                  allDay: true,
                  sourceName: 'Inbox',
                ),
              ],
              hasMoreOverdueTasks: true,
              hasMoreNoDateTasks: true,
              onLoadMoreOverdue: () => overdueLoads += 1,
              onLoadMoreNoDate: () => noDateLoads += 1,
              onItemSelected: (_, _, [_]) {},
              onTaskCompletionChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Load more overdue tasks'));
    await tester.tap(find.text('Load more no-date tasks'));

    expect(overdueLoads, 1);
    expect(noDateLoads, 1);
  });

  test('schedule presentation does not use banned package final UI', () {
    final files = Directory('lib/src/features/schedule/presentation')
        .listSync()
        .whereType<File>();
    for (final file in files) {
      final source = file.readAsStringSync();
      expect(source, isNot(contains('EventsMonths')));
      expect(source, isNot(contains('EventsList')));
      expect(source, isNot(contains('DefaultDayEvent')));
    }
  });

  test('Today toolbar action preserves current display mode', () {
    final source = File(
      'lib/src/features/schedule/presentation/schedule_workspace.dart',
    ).readAsStringSync();
    expect(source, contains('onToday: _goToToday'));
    expect(source, contains('BusyMaxHeaderAction.today'));
    expect(
      source,
      isNot(contains('onToday: () => _selectScope(ScheduleScope.today)')),
    );
  });

  test('schedule workspace uses the canonical Flutter page header', () {
    final source = File(
      'lib/src/features/schedule/presentation/schedule_workspace.dart',
    ).readAsStringSync();

    expect(source, contains('LinuxPageFrame('));
    expect(source, contains('ScheduleToolbar('));
    expect(source, contains('onMenuSelected: _handleToolbarMenu'));
    expect(source, isNot(contains('linuxHeaderBarServiceProvider')));
    expect(source, isNot(contains('showFallbackHeader')));
    expect(source, isNot(contains('BusyMaxHeaderBarState')));
    expect(source, isNot(contains('_headerBarSession')));
  });

  test('Flutter header actions are wired directly to schedule commands', () {
    final source = File(
      'lib/src/features/schedule/presentation/schedule_workspace.dart',
    ).readAsStringSync();
    final toolbar = File(
      'lib/src/features/schedule/presentation/schedule_toolbar.dart',
    ).readAsStringSync();
    expect(source, contains('BusyMaxHeaderAction.previous'));
    expect(source, contains('BusyMaxHeaderAction.next'));
    expect(source, contains('BusyMaxHeaderAction.viewModeDay'));
    expect(source, contains('BusyMaxHeaderAction.viewModeWeek'));
    expect(source, contains('BusyMaxHeaderAction.viewModeMonth'));
    expect(source, contains('BusyMaxHeaderAction.viewModeYear'));
    expect(source, contains('BusyMaxHeaderAction.viewModeAgenda'));
    expect(source, isNot(contains('BusyMaxHeaderAction.viewModeCompact')));
    expect(source, contains('BusyMaxHeaderAction.refresh'));
    expect(source, contains('setScheduleViewMode(mode)'));
    expect(source, contains('settings.scheduleViewMode'));
    expect(
      toolbar,
      contains('localizedScheduleHeading('),
      reason: 'the Flutter header uses the shared heading formatter',
    );
    expect(source, contains('ScheduleEmptyState'));
    expect(source, isNot(contains('BusyMaxHeaderAction.newItem')));
    expect(source, isNot(contains('BusyMaxHeaderAction.openMenu')));
  });

  test('schedule workspace wires navigation and view keyboard shortcuts', () {
    final source = File(
      'lib/src/features/schedule/presentation/schedule_workspace.dart',
    ).readAsStringSync();

    expect(source, isNot(contains('HardwareKeyboard.instance.addHandler')));
    expect(source, contains('return Shortcuts('));
    expect(source, contains('_ScheduleShortcutAction(this)'));
    expect(source, contains('route != null && !route.isCurrent'));
    expect(source, contains('BusyMaxShortcutActivators.search:'));
    expect(source, contains('BusyMaxShortcutActivators.sidebar:'));
    expect(source, contains('_ScheduleShortcut.sidebar'));
    expect(source, contains('_sidebarCollapsed = !_sidebarCollapsed'));
    expect(source, isNot(contains('BusyMaxShortcutActivators.create:')));
    expect(source, contains('LogicalKeyboardKey.arrowRight'));
    expect(source, contains('_next();'));
    expect(source, contains('LogicalKeyboardKey.arrowLeft'));
    expect(source, contains('_previous();'));
    expect(source, isNot(contains('LogicalKeyboardKey.keyJ')));
    expect(source, isNot(contains('LogicalKeyboardKey.keyN')));
    expect(source, isNot(contains('LogicalKeyboardKey.keyK')));
    expect(source, isNot(contains('LogicalKeyboardKey.keyP')));
    expect(source, contains('LogicalKeyboardKey.keyE'));
    expect(source, isNot(contains('LogicalKeyboardKey.keyC')));
    expect(source, contains('_openNewEvent(_latestWritableSources'));
    expect(source, contains('LogicalKeyboardKey.keyT'));
    expect(source, contains('_openNewTask(_latestAccounts'));
    expect(
      source,
      contains('SingleActivator(LogicalKeyboardKey.keyT, shift: true)'),
    );
    expect(source, contains('_goToToday();'));
    expect(source, contains('LogicalKeyboardKey.digit1'));
    expect(source, isNot(contains('LogicalKeyboardKey.keyD')));
    expect(source, contains('_setMode(ScheduleViewMode.day)'));
    expect(source, contains('LogicalKeyboardKey.digit2'));
    expect(source, isNot(contains('LogicalKeyboardKey.keyW')));
    expect(source, contains('_setMode(ScheduleViewMode.week)'));
    expect(source, contains('LogicalKeyboardKey.digit3'));
    expect(source, isNot(contains('LogicalKeyboardKey.keyM')));
    expect(source, contains('_setMode(ScheduleViewMode.month)'));
    expect(source, contains('LogicalKeyboardKey.digit4'));
    expect(source, isNot(contains('LogicalKeyboardKey.keyY')));
    expect(source, contains('_setMode(ScheduleViewMode.year)'));
    expect(source, contains('LogicalKeyboardKey.digit5'));
    expect(source, isNot(contains('LogicalKeyboardKey.keyA')));
    expect(source, contains('_setMode(ScheduleViewMode.agenda)'));
    expect(source, isNot(contains('LogicalKeyboardKey.digit0')));
    expect(source, isNot(contains('LogicalKeyboardKey.numpad0')));
    expect(source, isNot(contains('ScheduleViewMode.compact')));
    expect(source, contains('focusContext.widget is! EditableText'));
  });

  test('calendar event mutations request immediate account sync', () {
    final source = File(
      'lib/src/features/schedule/presentation/schedule_workspace.dart',
    ).readAsStringSync();

    expect(source, contains('await saveEventDraft('));
    expect(source, contains('_requestCalendarMutationSync(edited.accountId)'));
    expect(source, contains('.deleteLocalEvent('));
    expect(source, contains('recurringScope: recurringScope'));
    expect(source, contains('guestUpdatePolicy: guestUpdatePolicy'));
    expect(source, contains('_requestCalendarMutationSync(accountId)'));
    expect(source, contains('accountSyncOperationsProvider'));
    expect(source, isNot(contains('signedInSyncRunnerProvider)(accountId')));
  });

  test('schedule item clicks route through details popover before edit', () {
    final source = File(
      'lib/src/features/schedule/presentation/schedule_workspace.dart',
    ).readAsStringSync();

    expect(source, contains('showScheduleItemDetailsPopover('));
    expect(source, contains('ScheduleItemDetailsAction.export'));
    expect(source, contains('ScheduleItemDetailsAction.edit'));
    expect(source, contains('ScheduleItemDetailsAction.delete'));
    expect(source, contains('exportScheduleItemWithSaveDialog('));
    expect(source, contains('rawICalendar: rawICalendar'));
    expect(source, isNot(contains('exportScheduleItemToDownloads(item)')));
    expect(source, contains('Future<void> _editItem('));
    expect(source, contains('Future<void> _deleteItem('));
    expect(source, contains('.loadEventDetail(item.id)'));
    expect(source, contains('EventEditorDraft.fromEventDetail(detail)'));
  });

  test('month overflow uses the shared anchored popover route', () {
    final month = File('lib/src/ui/common/schedule/schedule_month_view.dart')
        .readAsStringSync();
    final more = File(
      'lib/src/features/schedule/presentation/schedule_more_popover.dart',
    ).readAsStringSync();

    expect(month, contains('.showMore('));
    expect(
      more,
      contains('showScheduleAnchoredPopover<ScheduleMorePopoverSelection>('),
    );
    expect(more, contains('BusyMaxPopoverSurface('));
    expect(more, isNot(contains('showDialog<void>(')));
    expect(more, isNot(contains('Dialog(')));
    expect(more, isNot(contains('elevation:')));
    expect(more, isNot(contains('BoxShadow(')));
  });

  test(
    'schedule item details actions use the standard Yaru header control',
    () {
      final design = File('lib/src/app/busymax_design.dart').readAsStringSync();
      final adapter = design.substring(
        design.indexOf('class BusyMaxPopoverIconButton'),
        design.indexOf('Color busyMaxSelectedBackground'),
      );
      final popover = File(
        'lib/src/features/schedule/presentation/schedule_item_details_popover.dart',
      ).readAsStringSync();

      expect(adapter, contains('class BusyMaxPopoverIconButton'));
      expect(adapter, contains('BusyMaxHeaderIconButton('));
      expect(adapter, isNot(contains('CircleBorder')));
      expect(design, contains('class BusyMaxHeaderIconButton'));
      expect(adapter, contains('iconSize: BusyMaxSizes.popoverActionIcon'));
      expect(adapter, isNot(contains('final button = IconButton(')));
      expect(
        adapter,
        isNot(contains('busyMaxHeaderButtonBackground(context)')),
      );
      expect(popover, contains('BusyMaxPopoverIconButton('));
      expect(popover, contains('BusyMaxContentPopoverSurface('));
      expect(popover, isNot(contains('surfaceColors.popover')));
      expect(adapter, isNot(contains('colorScheme.error')));
      expect(popover, isNot(contains('backgroundColor:')));
      expect(popover, isNot(contains('foregroundColor:')));
      expect(popover, isNot(contains('hoverColor:')));
      expect(popover, isNot(contains('elevation:')));
      expect(popover, isNot(contains('BoxShadow(')));
    },
  );

  test('agenda list groups use the shared grouped row surface', () {
    final agenda = File('lib/src/ui/common/schedule/schedule_agenda_view.dart')
        .readAsStringSync();
    final design = File('lib/src/app/busymax_design.dart').readAsStringSync();

    expect(agenda, contains('ScheduleGroupedList('));
    expect(agenda, isNot(contains('surfaceColor:')));
    expect(agenda, contains('ScheduleItemLeading('));
    final controls = File(
      'lib/src/ui/common/schedule/schedule_presentation.dart',
    ).readAsStringSync();
    expect(controls, contains('ScheduleProjection.colorForItem'));
    expect(design, isNot(contains('final Color? surfaceColor;')));
    expect(design, isNot(contains('color: color ?? surfaceColors.control')));
    expect(design, contains('CardTheme.of(context)'));
    expect(design, isNot(contains('lightSurfaceShadowMinimum')));
    expect(design, isNot(contains('class _BusyMaxRowTile')));
  });

  test('search results use each platform Agenda presentation', () {
    final linux = File('lib/src/ui/common/schedule/schedule_agenda_view.dart')
        .readAsStringSync();
    final windows = File('lib/src/ui/windows/windows_schedule_page.dart')
        .readAsStringSync();
    final android = File(
      'lib/src/android/presentation/android_schedule_screen.dart',
    ).readAsStringSync();

    expect(linux, isNot(contains('ListView.builder(')));
    expect('ScheduleGroupedList('.allMatches(linux), hasLength(1));
    expect(linux, contains('scheduleSearchResultDisplayDate(item)'));
    expect(windows, isNot(contains('groupByDate')));
    expect(windows, contains('scheduleSearchResultDisplayDate(item)'));
    expect(android, contains('ScheduleAgendaView('));
    expect(windows, isNot(contains('class _SearchResultList')));
    expect(android, isNot(contains('class _SearchResultList')));
  });

  test('sidebar does not render redundant provider group titles', () {
    final sidebar = File(
      'lib/src/features/schedule/presentation/schedule_sidebar.dart',
    ).readAsStringSync();
    final nativeRunner = File('linux/runner/my_application.cc')
        .readAsStringSync();

    final pageFrame = File('lib/src/app/linux/linux_page_frame.dart')
        .readAsStringSync();

    expect(pageFrame, contains('class BusyMaxLinuxBrandHeader'));
    expect(pageFrame, contains("'BusyMax'"));
    expect(nativeRunner, isNot(contains('header_sidebar_brand_box')));
    expect(
      nativeRunner,
      isNot(contains('gtk_label_new(kApplicationDisplayName)')),
    );
    expect(sidebar, isNot(contains('title: account.provider.displayName')));
    expect(sidebar, isNot(contains('YaruIcons.globe')));
    expect(sidebar, isNot(contains('Icons.account_circle_outlined')));
  });

  test('sidebar account rows are accordions', () {
    final sidebar = File(
      'lib/src/features/schedule/presentation/schedule_sidebar.dart',
    ).readAsStringSync();

    expect(sidebar, contains('class _AccountSourcesGroupState'));
    expect(sidebar, contains('var _expanded = true'));
    expect(sidebar, contains('class _AccountHeaderRow'));
    expect(
      sidebar,
      contains("key: ValueKey(('schedule-account', account.id))"),
    );
    expect(sidebar, contains("'schedule-calendar'"));
    expect(sidebar, contains("'schedule-task-list'"));
    expect(sidebar, contains('AnimationController _expansion'));
    expect(sidebar, contains('BusyMaxMotion.accountDisclosure * distance'));
    expect(sidebar, contains('heightFactor: _expansion.value'));
    expect(sidebar, contains('Transform.rotate'));
    expect(sidebar, contains('ExcludeFocus('));
    expect(sidebar, contains('ExcludeSemantics('));
    expect(sidebar, contains('BusyMaxGlyphs.collapsedFor'));
    expect(sidebar, isNot(contains('if (_expanded)')));
    expect(sidebar, contains('MiniCalendar('));
    expect(sidebar, isNot(contains('ScheduleGroupedList(')));
    expect(sidebar, isNot(contains('hoverColor: Colors.transparent')));
  });

  test('mini calendar keeps surface behavior outside the shared grid', () {
    final source = File('lib/src/ui/common/schedule/mini_calendar.dart')
        .readAsStringSync();

    expect(source, contains('class MiniCalendar extends StatefulWidget'));
    expect(source, contains('class YearMonthMiniCalendar'));
    expect(source, contains('class MiniCalendarGrid extends StatelessWidget'));
    expect(source, contains('class _MiniCalendarStepper'));
    expect(source, contains('miniCalendarMarkerColorsForItems'));
    expect(
      source,
      contains('final groupedItems = ScheduleProjection.groupByDay'),
    );
    expect(source, contains('onWeekSelected == null'));
  });

  testWidgets('mini calendar exposes and activates the selected day', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    DateTime? activatedDay;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 300,
            child: MiniCalendar(
              selectedDate: DateTime(2026, 1, 15),
              firstWeekday: DateTime.monday,
              onSelected: (day) => activatedDay = day,
              onMonthSelected: (_) {},
              onYearSelected: (_) {},
              onWeekSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final selectedDay = find.text('15');
    final selectedSemantics = tester.getSemantics(selectedDay);
    expect(selectedSemantics.flagsCollection.isSelected, ui.Tristate.isTrue);
    expect(selectedSemantics.label, contains('January 15, 2026'));

    await tester.tap(selectedDay);
    expect(activatedDay, DateTime(2026, 1, 15));
    semantics.dispose();
  });

  testWidgets('mini calendar day hover is larger and clearly visible', (
    tester,
  ) async {
    final theme = BusyMaxYaruTheme.build(
      brightness: Brightness.light,
      accentColor: const Color(0xFF3584E4),
    );
    final colors = theme.extension<BusyMaxSurfaceColors>()!;

    await tester.pumpWidget(
      localizedTestApp(
        theme: theme,
        child: Scaffold(
          body: SizedBox(
            width: 300,
            child: MiniCalendarGrid(
              displayedMonth: DateTime(2026, 1),
              selectedDate: DateTime(2026, 1, 15),
              firstWeekday: DateTime.monday,
              onDaySelected: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final day = find.text('14');
    final dayInkWell = tester.widget<InkWell>(
      find.ancestor(of: day, matching: find.byType(InkWell)),
    );
    expect(dayInkWell.hoverColor, Colors.transparent);
    final marker = find.ancestor(
      of: day,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).shape == BoxShape.circle,
      ),
    );
    expect(marker, findsOneWidget);
    final restingSize = tester.getSize(marker);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(day));
    await tester.pumpAndSettle();

    final hoveredSize = tester.getSize(marker);
    final hoveredMarker = tester.widget<DecoratedBox>(marker);
    final decoration = hoveredMarker.decoration as BoxDecoration;
    expect(hoveredSize.width, greaterThan(restingSize.width));
    expect(hoveredSize.width, 32);
    expect(
      (decoration.color!.computeLuminance() - colors.card.computeLuminance())
          .abs(),
      greaterThan(0.05),
    );
  });

  testWidgets('mini calendar header controls are compact hover-only circles', (
    tester,
  ) async {
    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 300,
            child: MiniCalendar(
              selectedDate: DateTime(2026, 1, 15),
              firstWeekday: DateTime.monday,
              onSelected: (_) {},
              onMonthSelected: (_) {},
              onYearSelected: (_) {},
              onWeekSelected: (_) {},
            ),
          ),
        ),
      ),
    );

    final headerButtons = tester.widgetList<BusyMaxHeaderIconButton>(
      find.byType(BusyMaxHeaderIconButton),
    );
    expect(headerButtons, hasLength(4));
    for (final button in headerButtons) {
      expect(button.fixedSize, const Size.square(28));
      expect(button.shape, const CircleBorder());
      expect(button.backgroundColor!.resolve({}), isNull);
      expect(button.backgroundColor!.resolve({WidgetState.hovered}), isNotNull);
    }

    final monthLabel = tester.widget<Text>(find.text('January'));
    final yearLabel = tester.widget<Text>(find.text('2026'));
    expect(monthLabel.style?.fontSize, lessThan(14));
    expect(monthLabel.style?.fontWeight, FontWeight.w600);
    expect(yearLabel.style?.fontSize, lessThan(14));
    expect(yearLabel.style?.fontWeight, FontWeight.w600);

    final monthButton = find.ancestor(
      of: find.text('January'),
      matching: find.byType(TextButton),
    );
    final yearButton = find.ancestor(
      of: find.text('2026'),
      matching: find.byType(TextButton),
    );
    expect(
      tester.getSize(monthButton).width,
      greaterThan(tester.getSize(yearButton).width),
    );

    final weekButton = find.descendant(
      of: find.byTooltip('Week 3'),
      matching: find.byType(TextButton),
    );
    expect(
      tester.getSize(weekButton).height,
      tester.getSize(monthButton).height,
    );
  });

  testWidgets('mini calendar uses a capitalized standalone Russian month', (
    tester,
  ) async {
    await tester.pumpWidget(
      localizedTestApp(
        locale: const Locale('ru'),
        child: Scaffold(
          body: SizedBox(
            width: 300,
            child: MiniCalendar(
              selectedDate: DateTime(2026, 7, 15),
              firstWeekday: DateTime.monday,
              onSelected: (_) {},
              onMonthSelected: (_) {},
              onYearSelected: (_) {},
              onWeekSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Июль'), findsOneWidget);
    expect(find.text('июль'), findsNothing);
    expect(find.text('июля'), findsNothing);
  });

  for (final direction in ui.TextDirection.values) {
    testWidgets(
      'mini calendar arrows page in $direction without selecting a date',
      (tester) async {
        final selectedDates = <DateTime>[];

        await tester.pumpWidget(
          localizedTestApp(
            child: Scaffold(
              body: Directionality(
                textDirection: direction,
                child: SizedBox(
                  width: 300,
                  child: MiniCalendar(
                    selectedDate: DateTime(2026, 1, 15),
                    firstWeekday: DateTime.monday,
                    onSelected: selectedDates.add,
                    onMonthSelected: (_) {},
                    onYearSelected: (_) {},
                    onWeekSelected: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );

        final rtl = direction == ui.TextDirection.rtl;
        for (final unit in ['month', 'year']) {
          final previous = find.byTooltip('Previous $unit');
          final next = find.byTooltip('Next $unit');
          expect(
            find.descendant(
              of: previous,
              matching: find.byIcon(
                rtl ? YaruIcons.pan_end : YaruIcons.pan_start,
              ),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: next,
              matching: find.byIcon(
                rtl ? YaruIcons.pan_start : YaruIcons.pan_end,
              ),
            ),
            findsOneWidget,
          );
          expect(
            tester.getCenter(previous).dx,
            rtl
                ? greaterThan(tester.getCenter(next).dx)
                : lessThan(tester.getCenter(next).dx),
          );
        }
        await tester.tap(find.byTooltip('Next month'));
        await tester.pump();
        expect(find.text('February'), findsOneWidget);
        expect(find.text('2026'), findsOneWidget);

        await tester.tap(find.byTooltip('Next year'));
        await tester.pump();
        expect(find.text('February'), findsOneWidget);
        expect(find.text('2027'), findsOneWidget);

        await tester.tap(find.byTooltip('Previous month'));
        await tester.pump();
        expect(find.text('January'), findsOneWidget);
        expect(find.text('2027'), findsOneWidget);

        await tester.tap(find.byTooltip('Previous year'));
        await tester.pump();
        expect(find.text('January'), findsOneWidget);
        expect(find.text('2026'), findsOneWidget);
        expect(selectedDates, isEmpty);
      },
    );
  }

  testWidgets('mini calendar week number selects that week', (tester) async {
    DateTime? selectedWeek;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 300,
            child: MiniCalendar(
              selectedDate: DateTime(2026, 1, 15),
              firstWeekday: DateTime.monday,
              onSelected: (_) {},
              onMonthSelected: (_) {},
              onYearSelected: (_) {},
              onWeekSelected: (weekStart) => selectedWeek = weekStart,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Week 3'));

    expect(selectedWeek, DateTime(2026, 1, 12));
  });

  testWidgets('year view week number selects that week', (tester) async {
    DateTime? selectedWeek;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 720,
            child: ScheduleYearView(
              selectedDate: DateTime(2026, 1, 15),
              items: const [],
              firstWeekday: DateTime.monday,
              onDaySelected: (_) {},
              onMonthSelected: (_) {},
              onWeekSelected: (weekStart) => selectedWeek = weekStart,
              onCreateAtDay: (_) {},
            ),
          ),
        ),
      ),
    );

    final january = find
        .byWidgetPredicate(
          (widget) => widget is shared_calendar.YearMonthMiniCalendar,
        )
        .first;
    await tester.tap(
      find.descendant(of: january, matching: find.byTooltip('Week 3')),
    );

    expect(selectedWeek, DateTime(2026, 1, 12));
  });

  testWidgets(
    'mini calendar numbers Sunday-first rows from their displayed start date',
    (tester) async {
      await tester.pumpWidget(
        localizedTestApp(
          child: Scaffold(
            body: SizedBox(
              width: 300,
              child: MiniCalendar(
                selectedDate: DateTime(2027, 1, 15),
                firstWeekday: DateTime.sunday,
                onSelected: (_) {},
                onMonthSelected: (_) {},
                onYearSelected: (_) {},
                onWeekSelected: (_) {},
              ),
            ),
          ),
        ),
      );

      expect(find.byTooltip('Week 52'), findsOneWidget);
      expect(find.byTooltip('Week 53'), findsOneWidget);
      expect(find.byTooltip('Week 1'), findsOneWidget);
    },
  );

  testWidgets('mini calendar week buttons have hover-only backgrounds', (
    tester,
  ) async {
    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 300,
            child: MiniCalendar(
              selectedDate: DateTime(2026, 1, 15),
              firstWeekday: DateTime.monday,
              onSelected: (_) {},
              onMonthSelected: (_) {},
              onYearSelected: (_) {},
              onWeekSelected: (_) {},
            ),
          ),
        ),
      ),
    );

    final weekButton = tester.widget<TextButton>(
      find.descendant(
        of: find.byTooltip('Week 3'),
        matching: find.byType(TextButton),
      ),
    );
    expect(weekButton.style?.backgroundColor?.resolve({}), isNull);
    expect(
      weekButton.style?.backgroundColor?.resolve({WidgetState.hovered}),
      isNotNull,
    );
  });

  testWidgets('mini calendar can render week numbers as labels', (
    tester,
  ) async {
    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 300,
            child: MiniCalendarGrid(
              displayedMonth: DateTime(2026, 1),
              selectedDate: DateTime(2026, 1, 15),
              firstWeekday: DateTime.monday,
              onDaySelected: (_) {},
            ),
          ),
        ),
      ),
    );

    expect(find.byTooltip('Week 3'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byTooltip('Week 3'),
        matching: find.byType(TextButton),
      ),
      findsNothing,
    );
    await tester.tap(find.byTooltip('Week 3'));
  });

  testWidgets('mini calendar week number honors first weekday', (tester) async {
    DateTime? selectedWeek;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 300,
            child: MiniCalendar(
              selectedDate: DateTime(2026, 1, 15),
              firstWeekday: DateTime.sunday,
              onSelected: (_) {},
              onMonthSelected: (_) {},
              onYearSelected: (_) {},
              onWeekSelected: (weekStart) => selectedWeek = weekStart,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Week 1'));

    expect(selectedWeek, DateTime(2026, 1, 4));
  });

  testWidgets('January 2026 Sunday rows use ISO weeks 52 and 1', (
    tester,
  ) async {
    final selectedWeeks = <DateTime>[];

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 300,
            child: MiniCalendar(
              selectedDate: DateTime(2026, 1, 15),
              firstWeekday: DateTime.sunday,
              onSelected: (_) {},
              onMonthSelected: (_) {},
              onYearSelected: (_) {},
              onWeekSelected: selectedWeeks.add,
            ),
          ),
        ),
      ),
    );

    expect(find.byTooltip('Week 52'), findsOneWidget);
    expect(find.byTooltip('Week 1'), findsOneWidget);

    await tester.tap(find.byTooltip('Week 52'));
    await tester.tap(find.byTooltip('Week 1'));

    expect(selectedWeeks, <DateTime>[
      DateTime(2025, 12, 28),
      DateTime(2026, 1, 4),
    ]);
  });

  testWidgets(
    'mini calendar shows previous month day for Sunday-first Monday starts',
    (tester) async {
      await tester.pumpWidget(
        localizedTestApp(
          child: Scaffold(
            body: SizedBox(
              width: 300,
              child: MiniCalendar(
                selectedDate: DateTime(2027, 11, 15),
                firstWeekday: DateTime.sunday,
                onSelected: (_) {},
                onMonthSelected: (_) {},
                onYearSelected: (_) {},
                onWeekSelected: (_) {},
              ),
            ),
          ),
        ),
      );

      expect(find.text('31'), findsOneWidget);
      expect(find.byTooltip('Sunday, October 31, 2027'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byTooltip('Sunday, October 31, 2027'),
          matching: find.text('31'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byTooltip('Sunday, October 31, 2027'),
          matching: find.text('1'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byTooltip('Monday, November 1, 2027'),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      final previousMonthDay = tester.widget<Text>(
        find.descendant(
          of: find.byTooltip('Sunday, October 31, 2027'),
          matching: find.text('31'),
        ),
      );
      final currentMonthDay = tester.widget<Text>(
        find.descendant(
          of: find.byTooltip('Monday, November 1, 2027'),
          matching: find.text('1'),
        ),
      );
      expect(previousMonthDay.style?.color, isNotNull);
      expect(previousMonthDay.style!.color!.a, lessThan(1));
      expect(currentMonthDay.style?.color, isNull);
    },
  );

  testWidgets('mini calendar advances dates across DST fallback days', (
    tester,
  ) async {
    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 300,
            child: MiniCalendar(
              selectedDate: DateTime(2026, 11, 1),
              firstWeekday: DateTime.sunday,
              onSelected: (_) {},
              onMonthSelected: (_) {},
              onYearSelected: (_) {},
              onWeekSelected: (_) {},
            ),
          ),
        ),
      ),
    );

    expect(
      find.descendant(
        of: find.byTooltip('Sunday, November 1, 2026'),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byTooltip('Monday, November 2, 2026'),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('Monday, November 1, 2026'), findsNothing);
  });

  testWidgets('mini calendar keeps two-digit days inside narrow cells', (
    tester,
  ) async {
    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 128,
            child: MiniCalendar(
              selectedDate: DateTime(2027, 11, 1),
              firstWeekday: DateTime.sunday,
              onSelected: (_) {},
              onMonthSelected: (_) {},
              onYearSelected: (_) {},
              onWeekSelected: (_) {},
            ),
          ),
        ),
      ),
    );

    final sundayCell = tester.getRect(
      find.byTooltip('Sunday, October 31, 2027'),
    );
    final dayLabel = tester.getRect(find.text('31'));

    expect(dayLabel.left, greaterThanOrEqualTo(sundayCell.left - 0.1));
    expect(dayLabel.right, lessThanOrEqualTo(sundayCell.right + 0.1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('mini calendar month label selects that month', (tester) async {
    DateTime? selectedMonth;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 300,
            child: MiniCalendar(
              selectedDate: DateTime(2026, 5, 15),
              firstWeekday: DateTime.monday,
              onSelected: (_) {},
              onMonthSelected: (month) => selectedMonth = month,
              onYearSelected: (_) {},
              onWeekSelected: (_) {},
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Open month view'));

    expect(selectedMonth, DateTime(2026, 5));
  });

  testWidgets('mini calendar year label selects that year', (tester) async {
    DateTime? selectedYear;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 300,
            child: MiniCalendar(
              selectedDate: DateTime(2026, 5, 15),
              firstWeekday: DateTime.monday,
              onSelected: (_) {},
              onMonthSelected: (_) {},
              onYearSelected: (year) => selectedYear = year,
              onWeekSelected: (_) {},
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Open year view'));

    expect(selectedYear, DateTime(2026));
  });

  test('sidebar mini calendar opens day, month, year, and week modes', () {
    final sidebar = File(
      'lib/src/features/schedule/presentation/schedule_sidebar.dart',
    ).readAsStringSync();
    final workspace = File(
      'lib/src/features/schedule/presentation/schedule_workspace.dart',
    ).readAsStringSync();
    expect(sidebar, contains('required this.firstWeekday'));
    expect(sidebar, contains('firstWeekday: firstWeekday'));
    expect(workspace, contains('firstWeekday: _firstWeekday(context)'));
    expect(workspace, contains('final miniCalendarItemsFuture ='));
    expect(workspace, contains('ScheduleRange.month('));
    expect(workspace, contains('showNoDateTasks: false'));
    expect(workspace, contains('items: miniCalendarItems'));
    expect(sidebar, contains('required this.onMonthSelected'));
    expect(sidebar, contains('required this.onYearSelected'));
    expect(sidebar, contains('required this.onWeekSelected'));
    expect(sidebar, contains('onMonthSelected: onMonthSelected'));
    expect(sidebar, contains('onYearSelected: onYearSelected'));
    expect(sidebar, contains('onWeekSelected: onWeekSelected'));
    expect(workspace, contains('onDateSelected: _openDay'));
    expect(workspace, contains('onMonthSelected: _setMonth'));
    expect(workspace, contains('onYearSelected: _setYear'));
    expect(workspace, contains('onWeekSelected: _setWeek'));
    expect(workspace, contains('void _openDay(DateTime date)'));
    expect(workspace, contains('void _setMonth(DateTime month)'));
    expect(workspace, contains('void _setYear(DateTime year)'));
    expect(workspace, contains('void _setWeek(DateTime weekStart)'));
    expect(workspace, contains('_mode = ScheduleViewMode.day'));
    expect(workspace, contains('_mode = ScheduleViewMode.month'));
    expect(workspace, contains('_mode = ScheduleViewMode.year'));
    expect(workspace, contains('_mode = ScheduleViewMode.week'));
    expect(workspace, contains('setScheduleViewMode(ScheduleViewMode.day)'));
    expect(workspace, contains('setScheduleViewMode(ScheduleViewMode.month)'));
    expect(workspace, contains('setScheduleViewMode(ScheduleViewMode.year)'));
    expect(workspace, contains('setScheduleViewMode(ScheduleViewMode.week)'));
  });

  test('year view day and week clicks open their matching modes', () {
    final workspace = File(
      'lib/src/features/schedule/presentation/schedule_workspace.dart',
    ).readAsStringSync();

    expect(workspace, contains('required this.onYearDaySelected'));
    expect(workspace, contains('onYearDaySelected: _openDay'));
    expect(workspace, contains('onDaySelected: onYearDaySelected'));
    expect(workspace, contains('required this.onWeekSelected'));
    expect(workspace, contains('onWeekSelected: _setWeek'));
    expect(workspace, contains('onWeekSelected: onWeekSelected'));
  });

  test('sidebar does not expose the one-time calendar import action', () {
    final sidebar = File(
      'lib/src/features/schedule/presentation/schedule_sidebar.dart',
    ).readAsStringSync();

    expect(sidebar, isNot(contains("ValueKey('import-ics-file')")));
    expect(sidebar, isNot(contains('showIcsImportFlow')));
  });

  test(
    'schedule Create uses the shared Flutter header menu before refresh',
    () {
      final workspace = File(
        'lib/src/features/schedule/presentation/schedule_workspace.dart',
      ).readAsStringSync();
      final nativeRunner = File('linux/runner/my_application.cc')
          .readAsStringSync();
      final headerActions = File('lib/src/app/busymax_header_actions.dart')
          .readAsStringSync();
      final sidebar = File(
        'lib/src/features/schedule/presentation/schedule_sidebar.dart',
      ).readAsStringSync();
      final toolbar = File(
        'lib/src/features/schedule/presentation/schedule_toolbar.dart',
      ).readAsStringSync();

      expect(workspace, isNot(contains('floatingActionButtonLocation')));
      expect(workspace, isNot(contains('FloatingActionButton(')));
      expect(workspace, contains('BusyMaxHeaderAction.createEvent'));
      expect(workspace, contains('BusyMaxHeaderAction.createTask'));
      expect(workspace, isNot(contains('void _openCreateAtSelectedDate()')));
      expect(headerActions, contains('enum BusyMaxHeaderAction'));
      expect(headerActions, isNot(contains('MethodChannel')));
      expect(nativeRunner, isNot(contains('header_create_event_label')));
      expect(nativeRunner, isNot(contains('show_header_create_menu')));
      expect(sidebar, isNot(contains('title: context.l10n.create,')));
      expect(sidebar, contains('title: context.l10n.newCalendar'));
      expect(sidebar, contains('actionLabel: context.l10n.create'));
      expect(sidebar, isNot(contains('PushButton.filled')));
      expect(toolbar, isNot(contains('BusyMaxShortcutLabels.create')));
      expect(toolbar, contains('tooltip: context.l10n.create'));
      expect(toolbar, contains('icon: BusyMaxLinuxHeaderIcon.create'));
      expect(toolbar, contains('tooltip: context.l10n.refreshAll'));
    },
  );

  test('day and week today tint stays subtle', () {
    final source = File(
      'lib/src/ui/common/schedule/schedule_day_week_view.dart',
    ).readAsStringSync();

    expect(
      source,
      contains(
        'final todayOverlayAlpha = widget.daysShowed == 1 ? 0.0 : 0.035',
      ),
    );
    expect(source, isNot(contains('alpha: 0.07')));
  });

  test('day mode removes weekday date header but keeps week headers', () {
    final source = File(
      'lib/src/ui/common/schedule/schedule_day_week_view.dart',
    ).readAsStringSync();

    expect(
      source,
      contains(
        'final daysHeaderHeight = widget.daysShowed == 1\n        ? 0.0',
      ),
    );
    expect(
      source,
      contains('widget.daysShowed == 1\n            ? const SizedBox.shrink()'),
    );
    expect(source, contains('_PlannerDayHeader(day: day, isToday: isToday)'));
  });

  test('schedule chips keep grid metadata out of inline text', () {
    final eventBlock = File(
      'lib/src/ui/common/schedule/schedule_event_block.dart',
    ).readAsStringSync();
    final taskChip = File('lib/src/ui/common/schedule/schedule_task_chip.dart')
        .readAsStringSync();

    expect(eventBlock, contains('showTime'));
    expect(eventBlock, contains('_tooltipDetails'));
    expect(eventBlock, isNot(contains('details,\n')));
    expect(taskChip, contains('Tooltip'));
    expect(taskChip, isNot(contains('if (!compact)')));
  });

  test('schedule item chips keep neutral surfaces with source accents', () {
    final eventBlock = File(
      'lib/src/ui/common/schedule/schedule_event_block.dart',
    ).readAsStringSync();
    final taskChip = File('lib/src/ui/common/schedule/schedule_task_chip.dart')
        .readAsStringSync();
    final projection = File('lib/src/schedule/schedule_projection.dart')
        .readAsStringSync();

    expect(eventBlock, contains('surfaceColors.control,'));
    expect(eventBlock, contains('sourceAccent'));
    expect(taskChip, contains('color: surfaceColors.control'));
    expect(taskChip, contains('color: surfaceColors.divider'));
    expect(taskChip, contains('ScheduleCompactItemContent('));
    expect(taskChip, isNot(contains('selectedColor:')));
    expect(taskChip, isNot(contains('checkmarkColor:')));
    expect(taskChip, isNot(contains('YaruCheckboxTheme')));
    expect(eventBlock, isNot(contains('Color.alphaBlend(')));
    expect(taskChip, isNot(contains('Color.alphaBlend(')));
    expect(
      projection,
      contains('sourceColor(item.sourceId, item.colorHex, brightness)'),
    );
    expect(
      projection,
      contains('_colorFromHex(colorHex) ?? deterministicSourceColor(id'),
    );
    expect(projection, isNot(contains('0xff4d7fa8')));
    expect(projection, isNot(contains('0xff8db3d9')));
    expect(projection, isNot(contains('0xff326b88')));
    expect(projection, isNot(contains('0xff81b9d7')));
  });

  test('day and week planner jumps when selected date changes', () {
    final source = File(
      'lib/src/ui/common/schedule/schedule_day_week_view.dart',
    ).readAsStringSync();

    expect(source, contains('_plannerKey = GlobalKey'));
    expect(
      source,
      contains(
        '_positionedForItems = widget.items.isNotEmpty;\n    _jumpToVisibleDayStart();',
      ),
    );
    expect(source, contains('_plannerKey.currentState?.jumpToDate(date)'));
    expect(source, contains('initialDate: _plannerOriginDate(widget)'));
  });

  test(
    'day and week all-day bar and time gutter use rendered planner state',
    () {
      final source = File(
        'lib/src/ui/common/schedule/schedule_day_week_view.dart',
      ).readAsStringSync();

      expect(source, contains('visibleRange: _visiblePlannerRange()'));
      expect(source, contains('SchedulePlannerEvents.fromItem('));
      expect(source, contains('_fullDayEventIntersectsRange'));
      expect(source, isNot(contains('_allDayItemIntersectsRange')));
      expect(source, contains('textAlign: TextAlign.center'));
    },
  );

  test('month and year views support horizontal paging gestures', () {
    final source = File(
      'lib/src/features/schedule/presentation/schedule_workspace.dart',
    ).readAsStringSync();

    expect(source, contains('class _HorizontalSchedulePager'));
    expect(source, contains('onHorizontalDragEnd'));
    expect(
      source,
      contains('ScheduleViewMode.month => _HorizontalSchedulePager'),
    );
    expect(
      source,
      contains('ScheduleViewMode.year => _HorizontalSchedulePager'),
    );
    expect(
      source,
      isNot(contains('ScheduleViewMode.agenda => _HorizontalSchedulePager')),
    );
    expect(source, contains('ScheduleViewMode.agenda => ScheduleAgendaView'));
    expect(source, contains('onPrevious: onPrevious'));
    expect(source, contains('onNext: onNext'));
  });

  test('agenda retains scrolling and task-bucket pagination wiring', () {
    final source = File(
      'lib/src/features/schedule/presentation/schedule_workspace.dart',
    ).readAsStringSync();
    final agendaSource = File(
      'lib/src/ui/common/schedule/schedule_agenda_view.dart',
    ).readAsStringSync();

    expect(source, contains('static const _agendaInitialDays = 30'));
    expect(source, contains('static const _agendaPageDays = 30'));
    expect(source, contains('static const _agendaInitialTaskBucketLimit = 8'));
    expect(source, contains('static const _agendaTaskBucketPageSize = 8'));
    expect(source, contains('var _agendaLoadedDays = _agendaInitialDays'));
    expect(
      source,
      contains('var _agendaOverdueTaskLimit = _agendaInitialTaskBucketLimit'),
    );
    expect(
      source,
      contains('var _agendaNoDateTaskLimit = _agendaInitialTaskBucketLimit'),
    );
    expect(
      source,
      contains('ScheduleViewMode.agenda => _agendaRangeFromToday()'),
    );
    expect(source, contains('ScheduleRange _agendaRangeFromToday()'));
    expect(source, contains('_selectedDate = _day(DateTime.now())'));
    expect(source, contains('void _loadMoreAgendaDays()'));
    expect(source, contains('_agendaLoadedDays += _agendaPageDays'));
    expect(source, contains('onLoadMore: onAgendaLoadMore'));
    expect(
      source,
      isNot(contains('ScheduleViewMode.agenda => ScheduleRange.week')),
    );
    expect(agendaSource, contains('notification.metrics.extentAfter > 1'));
    expect(source, isNot(contains('subtract(const Duration(days: 30))')));
    expect(source, contains('void _loadMoreAgendaOverdueTasks()'));
    expect(source, contains('void _loadMoreAgendaNoDateTasks()'));
    expect(source, isNot(contains('start: _day(_selectedDate)')));
    expect(
      source,
      isNot(
        contains(
          'end: _day(_selectedDate).add(Duration(days: _agendaLoadedDays))',
        ),
      ),
    );
  });

  test('explicit date commands open the day view, not agenda', () {
    final source = File(
      'lib/src/features/schedule/presentation/schedule_workspace.dart',
    ).readAsStringSync();

    expect(source, contains('void _openCommandDate(DateTime? date)'));
    expect(source, contains('_mode = ScheduleViewMode.day'));
    expect(source, contains('_lastSettingsMode = ScheduleViewMode.day'));
    expect(source, contains('.setScheduleViewMode(ScheduleViewMode.day)'));
  });

  test('agenda removes page controls from the Flutter header', () {
    final workspace = File(
      'lib/src/features/schedule/presentation/schedule_workspace.dart',
    ).readAsStringSync();
    final toolbar = File(
      'lib/src/features/schedule/presentation/schedule_toolbar.dart',
    ).readAsStringSync();
    final nativeRunner = File('linux/runner/my_application.cc')
        .readAsStringSync();

    expect(
      toolbar,
      contains('final showPaging = mode != ScheduleViewMode.agenda'),
    );
    expect(toolbar, contains('if (!searchActive && showPaging)'));
    expect(toolbar, contains('agendaLabel: context.l10n.viewAgenda'));
    expect(workspace, contains('_mode != ScheduleViewMode.agenda'));
    expect(workspace, contains('ScheduleToolbar('));
    expect(workspace, isNot(contains('_headerBarSession')));
    expect(nativeRunner, isNot(contains('set_header_bar_state')));
    expect(nativeRunner, isNot(contains('set_header_navigation_visible')));
  });

  test(
    'agenda uses native leading checkboxes and retains hierarchy markers',
    () {
      final agenda = File(
        'lib/src/ui/common/schedule/schedule_agenda_view.dart',
      ).readAsStringSync();

      expect(agenda, contains('leading: ScheduleItemLeading('));
      expect(agenda, contains('.subdirectoryIcon('));
      expect(agenda, contains('Icons.account_tree_outlined'));
      expect(agenda, contains('leading: ScheduleTaskLeading('));
      expect(agenda, isNot(contains('selectedColor:')));
      expect(agenda, isNot(contains('checkmarkColor:')));
      expect(agenda, isNot(contains('YaruCheckboxTheme')));
      expect(agenda, isNot(contains('YaruIcons.checkbox')));
    },
  );

  test('event editor loads the authoritative calendar event detail', () {
    final workspace = File(
      'lib/src/features/schedule/presentation/schedule_workspace.dart',
    ).readAsStringSync();
    final scheduleItem = File('lib/src/schedule/schedule_item.dart')
        .readAsStringSync();
    final repository = File(
      'lib/src/features/calendar/data/calendar_repository.dart',
    ).readAsStringSync();
    final detail = File(
      'lib/src/features/calendar/data/calendar_event_detail.dart',
    ).readAsStringSync();

    expect(detail, contains('final class CalendarEventDetail'));
    expect(detail, contains('factory CalendarEventDetail.fromRow('));
    expect(repository, contains('loadEventDetail(String eventId)'));
    expect(workspace, contains('.loadEventDetail(item.id)'));
    expect(workspace, contains('EventEditorDraft.fromEventDetail(detail)'));
    expect(scheduleItem, isNot(contains('final DateTime? editorStart;')));
    expect(workspace, isNot(contains('startTimeZone: item.startTimeZone')));
  });

  test('year mode uses existing schedule primitives', () {
    final mode = File('lib/src/schedule/schedule_view_mode.dart')
        .readAsStringSync();
    final range = File('lib/src/schedule/schedule_range.dart')
        .readAsStringSync();
    final workspace = File(
      'lib/src/features/schedule/presentation/schedule_workspace.dart',
    ).readAsStringSync();
    final toolbar = File(
      'lib/src/features/schedule/presentation/schedule_toolbar.dart',
    ).readAsStringSync();
    final yearView = File('lib/src/ui/common/schedule/schedule_year_view.dart')
        .readAsStringSync();

    expect(mode, contains('year'));
    expect(range, contains('factory ScheduleRange.year(DateTime day)'));
    expect(workspace, contains('ScheduleRange.year(_selectedDate)'));
    expect(
      toolbar,
      contains('localizedScheduleHeading('),
      reason: 'schedule headers use the centralized localized heading helper',
    );
    expect(workspace, contains('ScheduleYearView('));
    expect(yearView, contains('final monthWidth ='));
    expect(yearView, contains('Wrap('));
    expect(yearView, contains('children: ['));
    expect(yearView, contains('spacing: ScheduleSpacing.md'));
    expect(yearView, contains('runSpacing: ScheduleSpacing.md'));
    expect(yearView, contains('ColoredBox('));
    expect(
      yearView,
      contains('backgroundColor ?? BusyMaxSurfaceColors.of(context).window'),
    );
    expect(yearView, contains('ScheduleGroupedSurface('));
    expect(yearView, contains('YearMonthMiniCalendar('));
    expect(yearView, contains('displayedMonth: DateTime('));
    expect(yearView, contains('onDayDoubleTap: onCreateAtDay'));
    expect(yearView, contains('firstWeekday'));
    expect(yearView, contains('onMonthSelected: onMonthSelected'));
    expect(yearView, contains('onWeekSelected: onWeekSelected'));
    expect(
      yearView,
      contains('miniCalendarMarkerColorsForItems(context, items)'),
    );
    expect(yearView, isNot(contains('height: 142')));
    expect(yearView, contains('SingleChildScrollView('));
    expect(yearView, isNot(contains('class _YearMonthGrid')));
    expect(yearView, isNot(contains('class _YearDayCell')));
    expect(yearView, isNot(contains('ScheduleProjection.')));
    expect(yearView, isNot(contains('borderColor')));
    expect(yearView, isNot(contains('RoundedRectangleBorder(')));
    expect(yearView, isNot(contains('TextButton(')));
  });

  test('month view uses visible full cell borders', () {
    final source = File('lib/src/ui/common/schedule/schedule_month_view.dart')
        .readAsStringSync();

    expect(source, contains('scheduleGridColor(context)'));
    expect(source, contains('position: DecorationPosition.foreground'));
    expect(source, contains('left: BorderSide(color: border)'));
    expect(source, contains('bottom: row == rows - 1'));
  });
}

Finder _popoverDecorationFinder(Finder ancestor) {
  return find
      .descendant(
        of: ancestor,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox &&
              widget.decoration is ShapeDecoration &&
              ((widget.decoration as ShapeDecoration).shadows?.isNotEmpty ??
                  false),
        ),
      )
      .first;
}

Future<({Uint8List bytes, int width})> _capturePixels(
  WidgetTester tester,
  GlobalKey key,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = (await tester.binding.runAsync<ui.Image>(boundary.toImage))!;
  try {
    final byteData = (await tester.binding.runAsync<ByteData?>(
      () => image.toByteData(format: ui.ImageByteFormat.rawStraightRgba),
    ))!;
    return (
      bytes: byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      ),
      width: image.width,
    );
  } finally {
    image.dispose();
  }
}

Color _pixelAt(
  ({Uint8List bytes, int width}) pixels, {
  required int x,
  required int y,
}) {
  final offset = (y * pixels.width + x) * 4;
  return Color.fromARGB(
    pixels.bytes[offset + 3],
    pixels.bytes[offset],
    pixels.bytes[offset + 1],
    pixels.bytes[offset + 2],
  );
}

double _luminanceDistance(Color first, Color second) {
  return (first.computeLuminance() - second.computeLuminance()).abs();
}

const _recessedGtkDivider = Color.fromRGBO(0, 0, 6, 0.56);

ThemeData _darkCalendarGridTestTheme() {
  return BusyMaxYaruTheme.build(
    brightness: Brightness.dark,
    accentColor: const Color(0xFF3584E4),
    gtkThemeColors: const GtkThemeColors(
      brightness: Brightness.dark,
      divider: _recessedGtkDivider,
    ),
  );
}

List<ScheduleItem> _itemsFor(DateTime day) {
  return [
    CalendarScheduleItem(
      id: 'event:1',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'calendar:primary',
      providerCalendarId: 'primary',
      title: 'Design review',
      allDay: false,
      start: DateTime(day.year, day.month, day.day, 9),
      end: DateTime(day.year, day.month, day.day, 10),
      colorHex: '#3584e4',
      sourceName: 'Work',
    ),
    TaskScheduleItem(
      id: 'task:1',
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      sourceId: 'tasks:inbox',
      title: 'Submit report',
      completed: false,
      allDay: true,
      start: DateTime(day.year, day.month, day.day),
      end: DateTime(day.year, day.month, day.day + 1),
      sourceName: 'Inbox',
    ),
  ];
}

List<ScheduleItem> _sameSlotItemsFor(DateTime day) {
  final start = DateTime(day.year, day.month, day.day, 9);
  final end = DateTime(day.year, day.month, day.day, 10);
  return [
    CalendarScheduleItem(
      id: 'event:1',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'calendar:primary',
      providerCalendarId: 'primary',
      title: 'Design review',
      allDay: false,
      start: start,
      end: end,
      colorHex: '#3584e4',
      sourceName: 'Work',
    ),
    CalendarScheduleItem(
      id: 'event:2',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'calendar:primary',
      providerCalendarId: 'primary',
      title: 'Pairing session',
      allDay: false,
      start: start,
      end: end,
      colorHex: '#33d17a',
      sourceName: 'Work',
    ),
    TaskScheduleItem(
      id: 'task:1',
      accountId: 'microsoft:m',
      provider: BusyProvider.microsoft,
      sourceId: 'tasks:inbox',
      title: 'Submit report',
      completed: false,
      allDay: false,
      start: start,
      end: end,
      sourceName: 'Inbox',
    ),
    TaskScheduleItem(
      id: 'task:2',
      accountId: 'google:g',
      provider: BusyProvider.google,
      sourceId: 'tasks:inbox',
      title: 'Review notes',
      completed: false,
      allDay: false,
      start: start,
      end: end,
      sourceName: 'Inbox',
    ),
  ];
}

List<ScheduleItem> _manyAllDayItemsFor(DateTime day) {
  final start = DateTime(day.year, day.month, day.day);
  final end = start.add(const Duration(days: 1));
  return [
    for (var index = 0; index < 8; index++)
      TaskScheduleItem(
        id: 'all-day-task:$index',
        accountId: index.isEven ? 'google:g' : 'microsoft:m',
        provider: index.isEven ? BusyProvider.google : BusyProvider.microsoft,
        sourceId: 'tasks:inbox',
        title: 'All-day task ${index + 1}',
        completed: false,
        allDay: true,
        start: start,
        end: end,
        sourceName: 'Inbox',
      ),
  ];
}
