import 'package:busymax/l10n/generated/app_localizations.dart';
import 'package:busymax/src/app/busymax_design.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_search_filters.dart';
import 'package:busymax/src/features/tasks/presentation/desktop_date_time_fields.dart';
import 'package:busymax/src/platform/native_menu_service.dart';
import 'package:busymax/src/schedule/schedule_filters.dart';
import 'package:busymax/src/schedule/schedule_search_criteria.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaru/yaru.dart';

import '../../../test_localized_app.dart';

void main() {
  testWidgets('shows structured controls without a second resource inventory', (
    tester,
  ) async {
    final state = _FilterState(
      _criteria(
        date: ScheduleSearchDate.custom,
        sourceIds: {'calendar'},
        taskListKeys: {
          ScheduleTaskListKey(accountId: 'account', taskListId: 'tasks'),
        },
      ),
    );
    await _pumpFilters(tester, state: state);

    expect(find.byType(BusyMaxSidebarSurface), findsNothing);
    expect(find.byType(BusyMaxGroupedList), findsNWidgets(3));
    expect(
      tester
          .widget<BusyMaxMenuButton<ScheduleSearchType>>(
            find.byKey(const ValueKey('schedule-content-type-filter')),
          )
          .entries
          .map((entry) => entry.role),
      everyElement(BusyMaxMenuEntryRole.toggle),
    );
    expect(find.byType(BusyMaxComboRow<ScheduleSearchDate>), findsOneWidget);
    expect(
      find.byType(BusyMaxComboRow<ScheduleTaskCompletion>),
      findsOneWidget,
    );
    expect(find.byType(BusyMaxComboRow<ScheduleTaskDueState>), findsOneWidget);
    expect(find.byType(DesktopDateValueRow), findsNWidgets(2));
    expect(find.byType(BusyMaxSwitchRow), findsNothing);
    expect(
      find.byKey(const ValueKey('schedule-search-clear-filters')),
      findsOneWidget,
    );
    expect(find.text('Deleted calendar'), findsNothing);
    expect(find.text('Deleted task list'), findsNothing);
  });

  testWidgets('uses grouped editor fields and conditional filter rows', (
    tester,
  ) async {
    final state = _FilterState(
      _criteria(
        sourceIds: {'calendar'},
        taskListKeys: {
          ScheduleTaskListKey(accountId: 'account', taskListId: 'tasks'),
        },
      ),
    );
    await _pumpFilters(tester, state: state);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ScheduleFilterControls)),
    );

    final personField = find.descendant(
      of: find.byKey(const ValueKey('schedule-search-person')),
      matching: find.byType(TextField),
    );
    final locationField = find.descendant(
      of: find.byKey(const ValueKey('schedule-search-location')),
      matching: find.byType(TextField),
    );
    expect(personField, findsOneWidget);
    expect(locationField, findsOneWidget);
    expect(tester.widget<TextField>(personField).decoration, isNotNull);

    await tester.enterText(personField, 'Taylor');
    await tester.enterText(locationField, 'Office');
    await tester.pump();
    expect(state.value.person, 'Taylor');
    expect(state.value.location, 'Office');

    await _toggleContentType(tester, l10n.calendarEvents);
    expect(find.byKey(const ValueKey('schedule-search-person')), findsNothing);
    expect(state.value.person, 'Taylor');
    expect(_comboFinder(l10n.searchTaskStatus), findsOneWidget);
    expect(_comboFinder(l10n.searchTaskDue), findsOneWidget);

    await _toggleContentType(tester, l10n.calendarEvents);
    await _toggleContentType(tester, l10n.tasks);
    expect(
      find.byKey(const ValueKey('schedule-search-person')),
      findsOneWidget,
    );
    expect(_comboFinder(l10n.searchTaskStatus), findsNothing);
    expect(_comboFinder(l10n.searchTaskDue), findsNothing);
    expect(find.text('Work tasks'), findsNothing);
    expect(find.text('Work calendar'), findsNothing);
  });

  testWidgets(
    'type selections are independent and Clear preserves resource IDs',
    (tester) async {
      final state = _FilterState(_criteria(sourceIds: {'calendar'}));
      var cleared = false;
      await _pumpFilters(tester, state: state, onClear: () => cleared = true);
      final labels = AppLocalizations.of(
        tester.element(find.byType(ScheduleFilterControls)),
      );

      await _toggleContentType(tester, labels.calendarEvents);
      expect(state.value.includesEvents, isFalse);
      expect(state.value.includesTasks, isTrue);
      expect(state.value.includesJournals, isTrue);
      expect(state.value.sourceIds, {'calendar'});

      await tester.tap(
        find.byKey(const ValueKey('schedule-search-clear-filters')),
      );
      expect(cleared, isTrue);
    },
  );

  testWidgets('Linux custom range uses the BusyMax calendar popover', (
    tester,
  ) async {
    final state = _FilterState(
      _criteria(
        date: ScheduleSearchDate.custom,
        customStart: DateTime(2026, 6, 12),
        customEnd: DateTime(2026, 6, 14),
      ),
    );
    await _pumpFilters(tester, state: state);
    expect(find.byType(DesktopDateField), findsNWidgets(2));
    final labels = AppLocalizations.of(
      tester.element(find.byType(ScheduleFilterControls)),
    );

    Future<void> openPicker(String label) async {
      final field = find.byWidgetPredicate(
        (widget) => widget is DesktopDateField && widget.label == label,
      );
      final button = find.descendant(
        of: field,
        matching: find.byType(YaruIconButton),
      );
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(BusyMaxContentPopoverSurface), findsOneWidget);
      expect(find.byType(DatePickerDialog), findsNothing);
    }

    Future<void> pickDate(String label, int day) async {
      await openPicker(label);
      final popover = find.byType(BusyMaxContentPopoverSurface);
      final dayButton = find.descendant(
        of: popover,
        matching: find.text('$day'),
      );
      expect(dayButton, findsOneWidget);
      await tester.tap(dayButton);
      await tester.pumpAndSettle();
    }

    await pickDate(labels.startDate, 15);
    expect(state.value.customStart, DateTime(2026, 6, 15));
    expect(state.value.customEnd, DateTime(2026, 6, 15));
    expect(state.value.range!.end, DateTime(2026, 6, 16));

    await pickDate(labels.endDate, 12);
    expect(state.value.customStart, DateTime(2026, 6, 12));
    expect(state.value.customEnd, DateTime(2026, 6, 12));
    expect(state.value.range!.end, DateTime(2026, 6, 13));

    final beforeCancel = state.value;
    await openPicker(labels.endDate);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(state.value, beforeCancel);
    expect(find.byType(BusyMaxContentPopoverSurface), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _toggleContentType(WidgetTester tester, String label) async {
  const channel = MethodChannel(nativeMenuChannelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  var opened = false;
  messenger.setMockMethodCallHandler(channel, (call) async {
    expect(call.method, 'show');
    final entries = (call.arguments as Map)['entries'] as List;
    final index = entries.indexWhere((entry) => entry['label'] == label);
    expect(index, greaterThanOrEqualTo(0));
    expect(entries[index]['role'], 'toggle');
    opened = true;
    return index;
  });
  final row = find.byKey(const ValueKey('schedule-content-type-filter'));
  try {
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(opened, isTrue);
  } finally {
    messenger.setMockMethodCallHandler(channel, null);
  }
}

Finder _comboFinder(String title) => find.byWidgetPredicate(
  (widget) => widget is BusyMaxComboRow<dynamic> && widget.title == title,
);

Future<void> _pumpFilters(
  WidgetTester tester, {
  required _FilterState state,
  VoidCallback? onClear,
}) async {
  tester.view
    ..physicalSize = const Size(400, 1600)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    localizedTestApp(
      child: Scaffold(
        body: SizedBox(
          width: BusyMaxSizes.sidebarWidth,
          child: StatefulBuilder(
            builder: (context, setState) => ScheduleFilterControls(
              value: state.value,
              onChanged: (value) => setState(() => state.value = value),
              onClear: onClear ?? () {},
              applicableTypes: ScheduleSearchCriteria.allContentTypes,
              searching: true,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

ScheduleSearchCriteria _criteria({
  ScheduleSearchDate date = ScheduleSearchDate.any,
  DateTime? customStart,
  DateTime? customEnd,
  Set<String> sourceIds = const {},
  Set<ScheduleTaskListKey> taskListKeys = const {},
}) => ScheduleSearchCriteria(
  referenceDate: DateTime(2026, 6, 12),
  firstWeekday: DateTime.monday,
  sourceIds: sourceIds,
  taskListKeys: taskListKeys,
  date: date,
  customStart: customStart,
  customEnd: customEnd,
);

class _FilterState {
  _FilterState(this.value);

  ScheduleSearchCriteria value;
}
