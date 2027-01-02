import 'dart:async';
import 'dart:convert';

import 'package:busymax/src/app/busymax_design.dart';
import 'package:busymax/src/app/linux/linux_header_style.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_toolbar.dart';
import 'package:busymax/src/platform/gtk_header_icon_service.dart';
import 'package:busymax/src/platform/native_menu_service.dart';
import 'package:busymax/src/schedule/schedule_range.dart';
import 'package:busymax/src/schedule/schedule_view_mode.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaru/yaru.dart';

import '../../../test_localized_app.dart';

const _nativeMenuChannel = MethodChannel(nativeMenuChannelName);

String _viewLabel(int index) =>
    const ['Day', 'Week', 'Month', 'Year', 'Agenda'][index];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          _nativeMenuChannel,
          (_) async => throw MissingPluginException(),
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_nativeMenuChannel, null);
  });

  testWidgets('fallback toolbar uses the semantic header title style', (
    tester,
  ) async {
    const inheritedBodyStyle = TextStyle(
      color: Color(0xFF123456),
      fontFamily: 'Body family',
      fontSize: 13,
      fontWeight: FontWeight.normal,
    );
    const unrelatedTitleStyle = TextStyle(
      color: Color(0xFFABCDEF),
      fontFamily: 'Title family',
      fontSize: 27,
    );

    await tester.pumpWidget(
      localizedTestApp(
        theme: ThemeData(
          textTheme: const TextTheme(
            bodyMedium: inheritedBodyStyle,
            titleMedium: unrelatedTitleStyle,
          ),
        ),
        child: Scaffold(
          body: SizedBox(
            width: 1200,
            child: ScheduleToolbar(
              mode: ScheduleViewMode.agenda,
              range: ScheduleRange.week(
                DateTime(2026, 7, 22),
                firstWeekday: DateTime.monday,
              ),
              selectedDate: DateTime(2026, 7, 22),
              onToday: () {},
              onPrevious: () {},
              onNext: () {},
              onModeChanged: (_) {},
              canCreateEvent: true,
              canCreateTask: true,
              onCreateEvent: () {},
              onCreateTask: () {},
              onRefresh: () {},
            ),
          ),
        ),
      ),
    );

    final titleFinder = find.byWidgetPredicate(
      (widget) => widget is Text && widget.data == 'Agenda',
    );
    expect(titleFinder, findsOneWidget);
    final title = tester.widget<Text>(titleFinder);
    expect(title.style?.color, inheritedBodyStyle.color);
    expect(title.style?.fontFamily, inheritedBodyStyle.fontFamily);
    expect(title.style?.fontSize, inheritedBodyStyle.fontSize);
    expect(title.style?.fontSize, isNot(unrelatedTitleStyle.fontSize));
    expect(title.style?.fontWeight, FontWeight.bold);
  });

  testWidgets('day toolbar uses a localized standalone date heading', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1600, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      localizedTestApp(
        locale: const Locale('ru'),
        child: Scaffold(
          body: SizedBox(
            width: 2000,
            child: ScheduleToolbar(
              mode: ScheduleViewMode.day,
              range: ScheduleRange.day(DateTime(2026, 9, 7)),
              selectedDate: DateTime(2026, 9, 7),
              onToday: () {},
              onPrevious: () {},
              onNext: () {},
              onModeChanged: (_) {},
              canCreateEvent: false,
              canCreateTask: false,
              onCreateEvent: () {},
              onCreateTask: () {},
              onRefresh: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('Понедельник, 7 сентября 2026 г.'), findsOneWidget);
  });

  testWidgets('Today is an accessible icon-only action', (tester) async {
    final semantics = tester.ensureSemantics();
    var activations = 0;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            child: ScheduleToolbar(
              mode: ScheduleViewMode.week,
              range: ScheduleRange.week(
                DateTime(2026, 7, 22),
                firstWeekday: DateTime.monday,
              ),
              selectedDate: DateTime(2026, 7, 22),
              onToday: () => activations++,
              onPrevious: () {},
              onNext: () {},
              onModeChanged: (_) {},
              canCreateEvent: true,
              canCreateTask: true,
              onCreateEvent: () {},
              onCreateTask: () {},
              onRefresh: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('Today'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is BusyMaxGtkHeaderIcon &&
            widget.icon == BusyMaxLinuxHeaderIcon.today,
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('Today (Shift+T)'), findsOneWidget);
    expect(find.bySemanticsLabel('Today'), findsOneWidget);

    await tester.tap(find.byTooltip('Today (Shift+T)'));
    expect(activations, 1);
    semantics.dispose();
  });

  testWidgets(
    'View trigger and all native rows share one resolved icon presentation',
    (tester) async {
      const semanticIcons = <ScheduleViewMode, BusyMaxLinuxHeaderIcon>{
        ScheduleViewMode.day: BusyMaxLinuxHeaderIcon.viewDay,
        ScheduleViewMode.week: BusyMaxLinuxHeaderIcon.viewWeek,
        ScheduleViewMode.month: BusyMaxLinuxHeaderIcon.viewMonth,
        ScheduleViewMode.year: BusyMaxLinuxHeaderIcon.viewYear,
        ScheduleViewMode.agenda: BusyMaxLinuxHeaderIcon.viewAgenda,
      };
      const resolvedNames = <BusyMaxLinuxHeaderIcon, String>{
        BusyMaxLinuxHeaderIcon.viewDay: 'resolved-view-continuous-symbolic',
        BusyMaxLinuxHeaderIcon.viewWeek: 'resolved-calendar-week-symbolic',
        BusyMaxLinuxHeaderIcon.viewMonth: 'resolved-calendar-month-symbolic',
        BusyMaxLinuxHeaderIcon.viewYear: 'resolved-view-app-grid-symbolic',
        BusyMaxLinuxHeaderIcon.viewAgenda: 'resolved-view-list-symbolic',
      };
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScL1WQAAAABJRU5ErkJggg==',
      );
      final service = GtkHeaderIconService.testing(
        initialCatalog: GtkHeaderIconCatalog({
          for (final entry in resolvedNames.entries)
            '${entry.key.name}.ltr': GtkHeaderIconAsset(
              bytes: png,
              resolvedName: entry.value,
              scale: 1,
              pixelWidth: 16,
              pixelHeight: 16,
            ),
        }, revision: 1),
      );
      addTearDown(service.dispose);
      MethodCall? nativeCall;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_nativeMenuChannel, (call) async {
            nativeCall = call;
            return null;
          });

      for (final mode in ScheduleViewMode.values) {
        await tester.pumpWidget(
          GtkHeaderIconScope(
            service: service,
            child: localizedTestApp(
              child: Scaffold(
                body: SizedBox(
                  width: 1200,
                  child: ScheduleToolbar(
                    mode: mode,
                    range: ScheduleRange.week(
                      DateTime(2026, 7, 22),
                      firstWeekday: DateTime.monday,
                    ),
                    selectedDate: DateTime(2026, 7, 22),
                    onToday: () {},
                    onPrevious: () {},
                    onNext: () {},
                    onModeChanged: (_) {},
                    canCreateEvent: true,
                    canCreateTask: true,
                    onCreateEvent: () {},
                    onCreateTask: () {},
                    onRefresh: () {},
                  ),
                ),
              ),
            ),
          ),
        );

        final trigger = find.byKey(const ValueKey('schedule-view-button'));
        final triggerIcons = tester.widgetList<BusyMaxGtkHeaderIcon>(
          find.descendant(
            of: trigger,
            matching: find.byType(BusyMaxGtkHeaderIcon),
          ),
        );
        expect(triggerIcons.first.icon, semanticIcons[mode]);
        expect(find.byTooltip('View'), findsOneWidget);
        for (var index = 0; index < ScheduleViewMode.values.length; index++) {
          expect(
            find.byTooltip('${_viewLabel(index)} (${index + 1})'),
            findsNothing,
          );
        }

        nativeCall = null;
        await tester.tap(trigger);
        await tester.pumpAndSettle();
        expect(nativeCall?.method, 'show');
        final entries =
            (nativeCall!.arguments as Map<Object?, Object?>)['entries']!
                as List<Object?>;
        expect(entries, hasLength(ScheduleViewMode.values.length));
        for (var index = 0; index < entries.length; index++) {
          final entry = entries[index]! as Map<Object?, Object?>;
          final semantic = semanticIcons[ScheduleViewMode.values[index]]!;
          expect(entry['icon'], resolvedNames[semantic]);
          expect(entry['shortcut'], '${index + 1}');
        }
      }
    },
  );

  testWidgets('Linux application controls use native header geometry', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1200, 200);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1200,
            child: ScheduleToolbar(
              mode: ScheduleViewMode.week,
              range: ScheduleRange.week(
                DateTime(2026, 7, 22),
                firstWeekday: DateTime.monday,
              ),
              selectedDate: DateTime(2026, 7, 22),
              onToday: () {},
              onPrevious: () {},
              onNext: () {},
              onModeChanged: (_) {},
              canCreateEvent: true,
              canCreateTask: true,
              onCreateEvent: () {},
              onCreateTask: () {},
              onRefresh: () {},
              canShowSidebar: true,
              sidebarVisible: true,
              onToggleSidebar: () {},
              onSearch: () {},
              onMenuSelected: (_) {},
            ),
          ),
        ),
      ),
    );

    expect(
      tester.getSize(find.byType(ScheduleToolbar)).height,
      BusyMaxSizes.toolbarHeight,
    );
    const squareControlKeys = [
      'schedule-sidebar-button',
      'schedule-today-button',
      'schedule-previous-button',
      'schedule-next-button',
      'schedule-create-button',
      'schedule-refresh-button',
      'schedule-search-button',
      'busymax-main-menu-button',
    ];
    for (final key in squareControlKeys) {
      expect(
        tester.getSize(find.byKey(ValueKey(key))),
        const Size.square(BusyMaxSizes.headerIconButton),
      );
    }
    final view = find.byKey(const ValueKey('schedule-view-button'));
    expect(tester.getSize(view).height, BusyMaxSizes.headerIconButton);
    expect(
      tester.getSize(view).width,
      greaterThan(BusyMaxSizes.headerIconButton),
    );
    final viewIcons = find.descendant(
      of: view,
      matching: find.byType(BusyMaxGtkHeaderIcon),
    );
    expect(viewIcons, findsNWidgets(2));
    final viewIconWidgets = tester
        .widgetList<BusyMaxGtkHeaderIcon>(viewIcons)
        .toList();
    expect(viewIconWidgets.first.icon, BusyMaxLinuxHeaderIcon.viewWeek);
    expect(viewIconWidgets.last.icon, BusyMaxLinuxHeaderIcon.viewMenuArrow);
    for (final icon in tester.widgetList<BusyMaxGtkHeaderIcon>(
      find.byType(BusyMaxGtkHeaderIcon),
    )) {
      expect(
        tester.getSize(find.byWidget(icon)),
        const Size.square(BusyMaxLinuxHeaderStyle.symbolicIconSize),
      );
    }
    final firstViewIcon = tester.getRect(viewIcons.at(0));
    final secondViewIcon = tester.getRect(viewIcons.at(1));
    expect(
      secondViewIcon.left - firstViewIcon.right,
      BusyMaxLinuxHeaderStyle.viewIconGap,
    );

    Rect rect(String key) => tester.getRect(find.byKey(ValueKey(key)));
    expect(rect('schedule-sidebar-button').left, BusyMaxSpacing.headerInset);
    expect(
      rect('schedule-today-button').left -
          rect('schedule-sidebar-button').right,
      BusyMaxSpacing.headerInset,
    );
    expect(
      rect('schedule-previous-button').left -
          rect('schedule-today-button').right,
      BusyMaxSpacing.headerInset,
    );
    expect(
      rect('schedule-next-button').left -
          rect('schedule-previous-button').right,
      BusyMaxSpacing.headerInset,
    );
    expect(
      1200 - rect('busymax-main-menu-button').right,
      BusyMaxSpacing.headerInset,
    );
    expect(
      rect('schedule-create-button').left - rect('schedule-view-button').right,
      BusyMaxSpacing.headerInset,
    );

    void expectHeaderIcon(String key, BusyMaxLinuxHeaderIcon icon) {
      final icons = find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(BusyMaxGtkHeaderIcon),
      );
      expect(tester.widget<BusyMaxGtkHeaderIcon>(icons.first).icon, icon);
    }

    expectHeaderIcon('schedule-sidebar-button', BusyMaxLinuxHeaderIcon.sidebar);
    expectHeaderIcon('schedule-today-button', BusyMaxLinuxHeaderIcon.today);
    expectHeaderIcon(
      'schedule-previous-button',
      BusyMaxLinuxHeaderIcon.previous,
    );
    expectHeaderIcon('schedule-next-button', BusyMaxLinuxHeaderIcon.next);
    expectHeaderIcon('schedule-create-button', BusyMaxLinuxHeaderIcon.create);
    expectHeaderIcon('schedule-refresh-button', BusyMaxLinuxHeaderIcon.refresh);
    expectHeaderIcon('schedule-search-button', BusyMaxLinuxHeaderIcon.search);
    expectHeaderIcon(
      'busymax-main-menu-button',
      BusyMaxLinuxHeaderIcon.mainMenu,
    );
  });

  testWidgets('open header menus retain neutral checked foreground', (
    tester,
  ) async {
    Completer<int?>? pendingSelection;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_nativeMenuChannel, (call) async {
          if (call.method == 'show') {
            pendingSelection = Completer<int?>();
            return pendingSelection!.future;
          }
          if (call.method == 'dismiss') {
            final selection = pendingSelection;
            if (selection != null && !selection.isCompleted) {
              selection.complete();
            }
            return true;
          }
          throw MissingPluginException();
        });

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1200,
            child: ScheduleToolbar(
              mode: ScheduleViewMode.week,
              range: ScheduleRange.week(
                DateTime(2026, 7, 22),
                firstWeekday: DateTime.monday,
              ),
              selectedDate: DateTime(2026, 7, 22),
              onToday: () {},
              onPrevious: () {},
              onNext: () {},
              onModeChanged: (_) {},
              canCreateEvent: true,
              canCreateTask: true,
              onCreateEvent: () {},
              onCreateTask: () {},
              onRefresh: () {},
              onMenuSelected: (_) {},
            ),
          ),
        ),
      ),
    );

    for (final key in const [
      'schedule-create-button',
      'busymax-main-menu-button',
    ]) {
      final menu = find.byKey(ValueKey(key));
      await tester.tap(menu);
      await tester.pump();

      final triggerFinder = find.descendant(
        of: menu,
        matching: find.byType(BusyMaxLinuxHeaderIconButton),
      );
      final trigger = tester.widget<BusyMaxLinuxHeaderIconButton>(
        triggerFinder,
      );
      final button = tester.widget<IconButton>(
        find.descendant(of: triggerFinder, matching: find.byType(IconButton)),
      );
      final triggerContext = tester.element(triggerFinder);
      final foreground = button.style!.foregroundColor!.resolve(const {
        WidgetState.selected,
      });
      expect(trigger.selected, isTrue);
      expect(foreground, busyMaxLinuxHeaderForeground(triggerContext));
      expect(foreground, isNot(Theme.of(triggerContext).colorScheme.primary));

      pendingSelection!.complete();
      await tester.pumpAndSettle();
      pendingSelection = null;
    }

    final viewMenu = find.byKey(const ValueKey('schedule-view-button'));
    await tester.tap(viewMenu);
    await tester.pump();
    final viewButton = tester.widget<TextButton>(
      find.descendant(of: viewMenu, matching: find.byType(TextButton)),
    );
    final viewContext = tester.element(viewMenu);
    final foreground = viewButton.style!.foregroundColor!.resolve(const {});
    expect(foreground, busyMaxLinuxHeaderForeground(viewContext));
    expect(foreground, isNot(Theme.of(viewContext).colorScheme.primary));
    pendingSelection!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('toolbar delegates create selection to the native menu host', (
    tester,
  ) async {
    MethodCall? nativeCall;
    var events = 0;
    var tasks = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_nativeMenuChannel, (call) async {
          nativeCall = call;
          return 1;
        });

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            child: ScheduleToolbar(
              mode: ScheduleViewMode.week,
              range: ScheduleRange.week(
                DateTime(2026, 7, 22),
                firstWeekday: DateTime.monday,
              ),
              selectedDate: DateTime(2026, 7, 22),
              onToday: () {},
              onPrevious: () {},
              onNext: () {},
              onModeChanged: (_) {},
              canCreateEvent: true,
              canCreateTask: true,
              onCreateEvent: () => events++,
              onCreateTask: () => tasks++,
              onRefresh: () {},
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Create'));
    await tester.pumpAndSettle();

    expect(events, 0);
    expect(tasks, 1);
    expect(nativeCall?.method, 'show');
    expect((nativeCall?.arguments as Map<Object?, Object?>)['entries'], [
      {
        'label': 'Event',
        'icon': 'x-office-calendar-symbolic',
        'enabled': true,
        'role': 'command',
        'selected': false,
        'shortcut': 'E',
      },
      {
        'label': 'Task',
        'icon': 'checkbox-checked-symbolic',
        'enabled': true,
        'role': 'command',
        'selected': false,
        'shortcut': 'T',
      },
      {
        'label': 'Journal Entry',
        'icon': 'accessories-text-editor-symbolic',
        'enabled': false,
        'role': 'command',
        'selected': false,
        'shortcut': 'J',
      },
    ]);
    expect(
      find.byWidgetPredicate((widget) => widget is PopupMenuItem<int>),
      findsNothing,
    );
  });

  testWidgets('main header menu uses the pre-migration GTK icon names', (
    tester,
  ) async {
    MethodCall? nativeCall;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_nativeMenuChannel, (call) async {
          nativeCall = call;
          return null;
        });

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: BusyMaxMainMenuButton(
            includeRefresh: true,
            canRefresh: true,
            onSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Main Menu'));
    await tester.pumpAndSettle();

    final entries =
        (nativeCall!.arguments as Map<Object?, Object?>)['entries']!
            as List<Object?>;
    expect(
      [for (final entry in entries) (entry! as Map<Object?, Object?>)['icon']],
      const [
        'view-refresh-symbolic',
        'document-open-symbolic',
        'preferences-system-symbolic',
        'input-keyboard-symbolic',
        'dialog-warning-symbolic',
        'help-about-symbolic',
      ],
    );
  });

  testWidgets('fallback toolbar hides a range title that does not fit', (
    tester,
  ) async {
    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 600,
            child: ScheduleToolbar(
              mode: ScheduleViewMode.week,
              range: ScheduleRange.week(
                DateTime(2026, 7, 22),
                firstWeekday: DateTime.monday,
              ),
              selectedDate: DateTime(2026, 7, 22),
              onToday: () {},
              onPrevious: () {},
              onNext: () {},
              onModeChanged: (_) {},
              canCreateEvent: true,
              canCreateTask: true,
              onCreateEvent: () {},
              onCreateTask: () {},
              onRefresh: () {},
            ),
          ),
        ),
      ),
    );

    expect(
      find.byWidgetPredicate(
        (widget) => widget is Text && (widget.data?.contains('2026') ?? false),
      ),
      findsNothing,
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Text && widget.overflow == TextOverflow.ellipsis,
      ),
      findsNothing,
    );
  });

  testWidgets('fallback toolbar exposes the complete shell command set', (
    tester,
  ) async {
    var sidebarToggles = 0;
    var searches = 0;
    var events = 0;
    var tasks = 0;
    var sidebarVisible = true;
    ScheduleViewMode? selectedMode;
    ScheduleToolbarMenuAction? selectedMenuAction;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            child: StatefulBuilder(
              builder: (context, setToolbarState) => ScheduleToolbar(
                mode: ScheduleViewMode.week,
                range: ScheduleRange.week(
                  DateTime(2026, 7, 22),
                  firstWeekday: DateTime.monday,
                ),
                selectedDate: DateTime(2026, 7, 22),
                onToday: () {},
                onPrevious: () {},
                onNext: () {},
                onModeChanged: (value) => selectedMode = value,
                canCreateEvent: true,
                canCreateTask: true,
                onCreateEvent: () => events++,
                onCreateTask: () => tasks++,
                onRefresh: () {},
                canShowSidebar: true,
                sidebarVisible: sidebarVisible,
                onToggleSidebar: () {
                  sidebarToggles++;
                  setToolbarState(() => sidebarVisible = !sidebarVisible);
                },
                onSearch: () => searches++,
                onMenuSelected: (value) => selectedMenuAction = value,
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      tester.getCenter(find.byTooltip('Refresh all')).dx,
      lessThan(tester.getCenter(find.byTooltip('Search (Ctrl+F)')).dx),
    );
    expect(
      tester.getCenter(find.byTooltip('Search (Ctrl+F)')).dx,
      lessThan(tester.getCenter(find.byTooltip('Main Menu')).dx),
    );

    await tester.tap(find.byTooltip('Hide sidebar panel (F9)'));
    await tester.pump();
    expect(find.byTooltip('Show sidebar panel (F9)'), findsOneWidget);
    await tester.tap(find.byTooltip('Search (Ctrl+F)'));
    expect(sidebarToggles, 1);
    expect(searches, 1);

    await tester.tap(find.byTooltip('Create'));
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate((widget) => widget is PopupMenuItem<int>),
      findsNWidgets(3),
    );
    expect(find.byType(YaruRadio<int>), findsNothing);
    expect(find.text('Event'), findsOneWidget);
    expect(find.text('Task'), findsOneWidget);
    await tester.tap(find.text('Event'));
    await tester.pumpAndSettle();
    expect(events, 1);
    expect(tasks, 0);

    await tester.tap(find.byTooltip('View'));
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate((widget) => widget is PopupMenuItem<int>),
      findsNWidgets(ScheduleViewMode.values.length),
    );
    expect(
      find.byType(YaruRadio<int>),
      findsNWidgets(ScheduleViewMode.values.length),
    );
    expect(find.text('Compact'), findsNothing);
    for (var shortcut = 1; shortcut <= 5; shortcut++) {
      expect(find.text('$shortcut'), findsOneWidget);
    }
    await tester.tap(
      find.ancestor(
        of: find.text('Month'),
        matching: find.byWidgetPredicate(
          (widget) => widget is PopupMenuItem<int>,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(selectedMode, ScheduleViewMode.month);

    await tester.tap(find.byTooltip('Main Menu'));
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate((widget) => widget is PopupMenuItem<int>),
      findsNWidgets(5),
    );
    expect(find.byType(YaruRadio<int>), findsNothing);
    expect(find.text('Import .ics file…'), findsOneWidget);
    expect(find.text('Report an issue'), findsOneWidget);
    expect(find.text('Journals'), findsNothing);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(selectedMenuAction, ScheduleToolbarMenuAction.settings);

    await tester.tap(find.byTooltip('Main Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report an issue'));
    await tester.pumpAndSettle();
    expect(selectedMenuAction, ScheduleToolbarMenuAction.reportIssue);
  });

  testWidgets('compact fallback moves refresh into the main menu', (
    tester,
  ) async {
    var refreshes = 0;
    ScheduleToolbarMenuAction? selectedMenuAction;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 700,
            child: ScheduleToolbar(
              mode: ScheduleViewMode.agenda,
              range: ScheduleRange.day(DateTime(2026, 7, 22)),
              selectedDate: DateTime(2026, 7, 22),
              onToday: () {},
              onPrevious: () {},
              onNext: () {},
              onModeChanged: (_) {},
              canCreateEvent: true,
              canCreateTask: true,
              onCreateEvent: () {},
              onCreateTask: () {},
              onRefresh: () => refreshes++,
              onMenuSelected: (value) {
                selectedMenuAction = value;
                if (value == ScheduleToolbarMenuAction.refresh) {
                  refreshes++;
                }
              },
            ),
          ),
        ),
      ),
    );

    expect(find.byTooltip('Refresh all'), findsNothing);
    await tester.tap(find.byTooltip('Main Menu'));
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate((widget) => widget is PopupMenuItem<int>),
      findsNWidgets(6),
    );
    expect(find.text('Journals'), findsNothing);
    expect(find.text('Import .ics file…'), findsOneWidget);
    await tester.tap(find.text('Refresh all'));
    await tester.pumpAndSettle();

    expect(selectedMenuAction, ScheduleToolbarMenuAction.refresh);
    expect(refreshes, 1);
  });

  testWidgets('fallback create menu keeps actions capability-aware', (
    tester,
  ) async {
    var events = 0;
    var tasks = 0;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            child: ScheduleToolbar(
              mode: ScheduleViewMode.week,
              range: ScheduleRange.week(
                DateTime(2026, 7, 22),
                firstWeekday: DateTime.monday,
              ),
              selectedDate: DateTime(2026, 7, 22),
              onToday: () {},
              onPrevious: () {},
              onNext: () {},
              onModeChanged: (_) {},
              canCreateEvent: false,
              canCreateTask: true,
              onCreateEvent: () => events++,
              onCreateTask: () => tasks++,
              onRefresh: () {},
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Create'));
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate((widget) => widget is PopupMenuItem<int>),
      findsNWidgets(3),
    );
    expect(find.byType(YaruRadio<int>), findsNothing);
    final eventItem = tester.widget<PopupMenuItem<int>>(
      find.ancestor(
        of: find.text('Event'),
        matching: find.byWidgetPredicate(
          (widget) => widget is PopupMenuItem<int>,
        ),
      ),
    );
    final taskItem = tester.widget<PopupMenuItem<int>>(
      find.ancestor(
        of: find.text('Task'),
        matching: find.byWidgetPredicate(
          (widget) => widget is PopupMenuItem<int>,
        ),
      ),
    );
    expect(eventItem.enabled, isFalse);
    expect(taskItem.enabled, isTrue);

    await tester.tap(find.text('Task'));
    await tester.pumpAndSettle();
    expect(events, 0);
    expect(tasks, 1);
  });

  testWidgets(
    'keyboard controller opens and focuses the fallback create menu',
    (tester) async {
      final controller = BusyMaxMenuController();

      await tester.pumpWidget(
        localizedTestApp(
          child: Scaffold(
            body: SizedBox(
              width: 1000,
              child: ScheduleToolbar(
                mode: ScheduleViewMode.week,
                range: ScheduleRange.week(
                  DateTime(2026, 7, 22),
                  firstWeekday: DateTime.monday,
                ),
                selectedDate: DateTime(2026, 7, 22),
                onToday: () {},
                onPrevious: () {},
                onNext: () {},
                onModeChanged: (_) {},
                canCreateEvent: true,
                canCreateTask: true,
                onCreateEvent: () {},
                onCreateTask: () {},
                onRefresh: () {},
                createMenuController: controller,
              ),
            ),
          ),
        ),
      );

      expect(controller.openForKeyboard(), isTrue);
      expect(controller.isOpen, isTrue);
      await tester.pumpAndSettle();

      expect(
        find.byWidgetPredicate((widget) => widget is PopupMenuItem<int>),
        findsNWidgets(3),
      );
      expect(find.text('Event'), findsOneWidget);
      expect(find.text('Task'), findsOneWidget);

      final trigger = tester.widget<BusyMaxLinuxHeaderIconButton>(
        find.ancestor(
          of: find.byTooltip('Create'),
          matching: find.byType(BusyMaxLinuxHeaderIconButton),
        ),
      );
      expect(trigger.focusNode, isNotNull);
      expect(Focus.of(tester.element(find.text('Event'))).hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(controller.isOpen, isFalse);
      expect(
        find.byWidgetPredicate((widget) => widget is PopupMenuItem<int>),
        findsNothing,
      );
      expect(find.text('Event'), findsNothing);
      expect(find.text('Task'), findsNothing);
    },
  );

  testWidgets('controller close dismisses a pending native menu', (
    tester,
  ) async {
    final controller = BusyMaxMenuController();
    final nativeSelection = Completer<int?>();
    var showCalls = 0;
    var dismissCalls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_nativeMenuChannel, (call) async {
          switch (call.method) {
            case 'show':
              showCalls += 1;
              return nativeSelection.future;
            case 'dismiss':
              dismissCalls += 1;
              if (!nativeSelection.isCompleted) {
                nativeSelection.complete();
              }
              return true;
          }
          throw MissingPluginException();
        });

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            child: ScheduleToolbar(
              mode: ScheduleViewMode.week,
              range: ScheduleRange.week(
                DateTime(2026, 7, 22),
                firstWeekday: DateTime.monday,
              ),
              selectedDate: DateTime(2026, 7, 22),
              onToday: () {},
              onPrevious: () {},
              onNext: () {},
              onModeChanged: (_) {},
              canCreateEvent: true,
              canCreateTask: true,
              onCreateEvent: () {},
              onCreateTask: () {},
              onRefresh: () {},
              createMenuController: controller,
            ),
          ),
        ),
      ),
    );

    expect(controller.openForKeyboard(), isTrue);
    await tester.pump();

    expect(controller.isOpen, isTrue);
    expect(showCalls, 1);
    expect(
      find.byWidgetPredicate((widget) => widget is PopupMenuItem<int>),
      findsNothing,
    );

    controller.close();
    await tester.pumpAndSettle();

    expect(dismissCalls, 1);
    expect(controller.isOpen, isFalse);
    expect(
      find.byWidgetPredicate((widget) => widget is PopupMenuItem<int>),
      findsNothing,
    );
  });

  testWidgets('keyboard controller follows a responsive toolbar replacement', (
    tester,
  ) async {
    final controller = BusyMaxMenuController();
    final nestToolbar = ValueNotifier(false);
    addTearDown(nestToolbar.dispose);

    Widget buildToolbar() {
      return ScheduleToolbar(
        mode: ScheduleViewMode.week,
        range: ScheduleRange.week(
          DateTime(2026, 7, 22),
          firstWeekday: DateTime.monday,
        ),
        selectedDate: DateTime(2026, 7, 22),
        onToday: () {},
        onPrevious: () {},
        onNext: () {},
        onModeChanged: (_) {},
        canCreateEvent: true,
        canCreateTask: true,
        onCreateEvent: () {},
        onCreateTask: () {},
        onRefresh: () {},
        createMenuController: controller,
      );
    }

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            child: ValueListenableBuilder(
              valueListenable: nestToolbar,
              builder: (context, nested, child) {
                final toolbar = buildToolbar();
                return nested
                    ? Row(children: [Expanded(child: toolbar)])
                    : toolbar;
              },
            ),
          ),
        ),
      ),
    );
    expect(controller.isAttached, isTrue);

    nestToolbar.value = true;
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(controller.isAttached, isTrue);
    expect(controller.openForKeyboard(), isTrue);
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate((widget) => widget is PopupMenuItem<int>),
      findsNWidgets(3),
    );
    expect(find.text('Event'), findsOneWidget);
    expect(find.text('Task'), findsOneWidget);
    expect(Focus.of(tester.element(find.text('Event'))).hasFocus, isTrue);

    controller.close();
    await tester.pumpAndSettle();
    expect(controller.isOpen, isFalse);
    expect(
      find.byWidgetPredicate((widget) => widget is PopupMenuItem<int>),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox.shrink());

    expect(controller.isAttached, isFalse);
    expect(controller.openForKeyboard(), isFalse);
  });

  testWidgets('create trigger disables when no creation kind is available', (
    tester,
  ) async {
    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: SizedBox(
            width: 1000,
            child: ScheduleToolbar(
              mode: ScheduleViewMode.week,
              range: ScheduleRange.week(
                DateTime(2026, 7, 22),
                firstWeekday: DateTime.monday,
              ),
              selectedDate: DateTime(2026, 7, 22),
              onToday: () {},
              onPrevious: () {},
              onNext: () {},
              onModeChanged: (_) {},
              canCreateEvent: false,
              canCreateTask: false,
              onCreateEvent: () {},
              onCreateTask: () {},
              onRefresh: () {},
            ),
          ),
        ),
      ),
    );

    final trigger = tester.widget<BusyMaxLinuxHeaderIconButton>(
      find.ancestor(
        of: find.byTooltip('Create'),
        matching: find.byType(BusyMaxLinuxHeaderIconButton),
      ),
    );
    expect(trigger.onPressed, isNull);
    await tester.tap(find.byTooltip('Create'));
    await tester.pumpAndSettle();
    expect(find.text('Event'), findsNothing);
    expect(find.text('Task'), findsNothing);
  });
}
