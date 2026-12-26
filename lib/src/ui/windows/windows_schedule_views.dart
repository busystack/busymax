import 'dart:async';
import 'dart:math' as math;

import 'package:busymax/src/l10n/time_format_scope.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:intl/intl.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../app/common/busymax_motion_widgets.dart';
import '../../app/common/busymax_mutation_list.dart';
import '../../features/schedule/presentation/schedule_search_result_text.dart';
import '../../schedule/schedule_event_rescheduling.dart';
import '../../schedule/schedule_item.dart';
import '../../schedule/schedule_navigation_intent.dart';
import '../../schedule/schedule_projection.dart';
import '../common/schedule/schedule_item_style.dart';
import '../../schedule/schedule_range.dart';
import '../../schedule/schedule_search_criteria.dart';
import '../../schedule/schedule_view_mode.dart';
import '../../schedule/task_list_mutation_intent.dart';
import '../common/busymax_glyph.dart';
import '../common/schedule/schedule_interactions.dart';
import '../common/schedule/schedule_live_item.dart';
import '../common/schedule/schedule_presentation.dart';
import '../common/schedule/schedule_preview_label.dart';
import 'windows_busymax_glyphs.dart';
import 'windows_schedule_day_week_view.dart';
import 'windows_schedule_presentation.dart';

class WindowsScheduleModeView extends StatelessWidget {
  const WindowsScheduleModeView({
    super.key,
    required this.mode,
    required this.firstWeekday,
    required this.selectedDate,
    required this.range,
    required this.items,
    this.coverageComplete = true,
    required this.locale,
    required this.onOpen,
    required this.onSelectDate,
    required this.onLoadMoreAgenda,
    required this.onVisibleDateChanged,
    required this.onEmptySlot,
    required this.onRangeCreated,
    required this.onReschedule,
    required this.onTaskCompletionChanged,
    required this.dayStartMinute,
    required this.dayEndMinute,
    this.navigationIntent,
    this.taskMutationIntent,
    this.onTaskMutationConsumed,
  });

  final ScheduleViewMode mode;
  final int firstWeekday;
  final DateTime selectedDate;
  final ScheduleRange range;
  final List<ScheduleItem> items;
  final bool? coverageComplete;
  final String locale;
  final ValueChanged<ScheduleItem> onOpen;
  final ValueChanged<DateTime> onSelectDate;
  final VoidCallback onLoadMoreAgenda;
  final ValueChanged<DateTime> onVisibleDateChanged;
  final ValueChanged<DateTime> onEmptySlot;
  final ValueChanged<ScheduleInterval>? onRangeCreated;
  final ScheduleRescheduleCallback onReschedule;
  final void Function(TaskScheduleItem, bool) onTaskCompletionChanged;
  final int dayStartMinute;
  final int dayEndMinute;
  final ScheduleNavigationIntent? navigationIntent;
  final TaskListMutationIntent? taskMutationIntent;
  final ValueChanged<TaskListMutationIntent>? onTaskMutationConsumed;

  @override
  Widget build(BuildContext context) {
    final view = switch (mode) {
      ScheduleViewMode.day ||
      ScheduleViewMode.week => WindowsScheduleDayWeekView(
        key: ValueKey('windows-${mode.name}-planner'),
        initialDate: mode == ScheduleViewMode.day ? selectedDate : range.start,
        daysShowed: mode == ScheduleViewMode.day ? 1 : 7,
        items: items,
        onOpen: onOpen,
        onSelectDate: onSelectDate,
        onVisibleDateChanged: onVisibleDateChanged,
        onEmptySlot: onEmptySlot,
        onRangeCreated: onRangeCreated,
        onReschedule: onReschedule,
        onTaskCompletionChanged: onTaskCompletionChanged,
        dayStartMinute: dayStartMinute,
        dayEndMinute: dayEndMinute,
        navigationIntent: navigationIntent,
      ),
      ScheduleViewMode.month => WindowsScheduleMonthView(
        firstWeekday: firstWeekday,
        onReschedule: onReschedule,
        selectedDate: selectedDate,
        range: range,
        items: items,
        locale: locale,
        onOpen: onOpen,
        onSelectDate: onSelectDate,
        onTaskCompletionChanged: onTaskCompletionChanged,
      ),
      ScheduleViewMode.year => WindowsScheduleYearView(
        firstWeekday: firstWeekday,
        selectedDate: selectedDate,
        items: items,
        locale: locale,
        onSelectDate: onSelectDate,
      ),
      ScheduleViewMode.agenda => WindowsScheduleAgendaList(
        items: items,
        emptyBuilder: coverageComplete != true
            ? (_) => const SizedBox.shrink()
            : null,
        locale: locale,
        onOpen: onOpen,
        onLoadMore: onLoadMoreAgenda,
        onTaskCompletionChanged: onTaskCompletionChanged,
        taskMutationIntent: taskMutationIntent,
        onTaskMutationConsumed: onTaskMutationConsumed,
      ),
    };
    final intent = navigationIntent;
    if (mode == ScheduleViewMode.month || mode == ScheduleViewMode.year) {
      final adjacent = intent?.cause == ScheduleNavigationCause.adjacentPeriod
          ? intent
          : null;
      return BusyMaxDirectionalSwitcher(
        generation: adjacent?.generation ?? 0,
        direction: adjacent?.direction ?? 0,
        child: view,
      );
    }
    return view;
  }
}

class WindowsScheduleAgendaList extends StatelessWidget {
  const WindowsScheduleAgendaList({
    super.key,
    this.searchCriteria,
    this.searchQuery = '',
    required this.items,
    required this.locale,
    required this.onOpen,
    this.onLoadMore,
    this.onTaskCompletionChanged,
    this.taskMutationIntent,
    this.onTaskMutationConsumed,
    this.emptyBuilder,
  });

  final ScheduleSearchCriteria? searchCriteria;
  final String searchQuery;
  final List<ScheduleItem> items;
  final String locale;
  final ValueChanged<ScheduleItem> onOpen;
  final VoidCallback? onLoadMore;
  final void Function(TaskScheduleItem, bool)? onTaskCompletionChanged;
  final TaskListMutationIntent? taskMutationIntent;
  final ValueChanged<TaskListMutationIntent>? onTaskMutationConsumed;
  final WidgetBuilder? emptyBuilder;

  @override
  Widget build(BuildContext context) {
    final agendaItems = searchCriteria == null
        ? items
        : (List<ScheduleItem>.of(items)
            ..sort(compareScheduleSearchResultPresentation));
    return BusyMaxMutationList<ScheduleItem>(
      items: agendaItems,
      mutation: taskMutationIntent,
      identityOf: (item) => item is TaskScheduleItem
          ? '${item.accountId}\u0000${item.sourceId}\u0000${item.id}'
          : 'event\u0000${item.accountId}\u0000${item.sourceId}\u0000${item.id}',
      mutationApplied: (item, mutation) =>
          item is! TaskScheduleItem ||
          mutation.completionSettled(
            currentCompleted: item.completed,
            currentOccurrenceKey: item.occurrenceKey,
          ),
      onMutationConsumed: onTaskMutationConsumed,
      emptyBuilder:
          emptyBuilder ??
          (context) =>
              Center(child: Text(AppLocalizations.of(context).noScheduleItems)),
      padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 24),
      footer: onLoadMore == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Button(
                onPressed: onLoadMore,
                child: Text(AppLocalizations.of(context).windowsAgendaLoadMore),
              ),
            ),
      itemBuilder: (context, item, index) {
        final displayDate = searchCriteria == null
            ? item.start
            : scheduleSearchResultDisplayDate(item);
        final day = displayDate == null
            ? null
            : ScheduleProjection.day(displayDate);
        final previousDisplayDate = index == 0 || index > agendaItems.length
            ? null
            : searchCriteria == null
            ? agendaItems[index - 1].start
            : scheduleSearchResultDisplayDate(agendaItems[index - 1]);
        final previousDay = previousDisplayDate == null
            ? null
            : ScheduleProjection.day(previousDisplayDate);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (index == 0 || day != previousDay)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(4, 14, 4, 6),
                child: Text(
                  day == null
                      ? AppLocalizations.of(context).noDate
                      : DateFormat.yMMMMEEEEd(locale).format(day),
                  style: FluentTheme.of(context).typography.subtitle,
                ),
              ),
            _ScheduleItemCard(
              item: item,
              searchCriteria: searchCriteria,
              searchQuery: searchQuery,
              locale: locale,
              animateCompletion: _animatesTaskCompletion(item),
              completedOverride: item is TaskScheduleItem
                  ? _displayedCompletion(item)
                  : null,
              onCompletion:
                  item is TaskScheduleItem &&
                      item.capabilities.canEdit &&
                      onTaskCompletionChanged != null
                  ? (value) => onTaskCompletionChanged!(item, value)
                  : null,
              onPressed: () => onOpen(item),
            ),
          ],
        );
      },
    );
  }

  bool _animatesTaskCompletion(ScheduleItem item) {
    final intent = taskMutationIntent;
    return item is TaskScheduleItem &&
        intent?.presentation == TaskListMutationPresentation.completion &&
        intent?.taskKey ==
            '${item.accountId}\u0000${item.sourceId}\u0000${item.id}' &&
        intent?.completed != null &&
        intent!.completionAppliesTo(item.occurrenceKey);
  }

  bool _displayedCompletion(TaskScheduleItem task) {
    final intent = taskMutationIntent;
    if (intent?.presentation == TaskListMutationPresentation.completion &&
        intent?.taskKey ==
            '${task.accountId}\u0000${task.sourceId}\u0000${task.id}' &&
        intent?.completed != null &&
        intent!.completionAppliesTo(task.occurrenceKey)) {
      return intent.completed!;
    }
    return task.completed;
  }
}

class WindowsScheduleMonthView extends StatelessWidget {
  const WindowsScheduleMonthView({
    super.key,
    required this.selectedDate,
    required this.firstWeekday,
    required this.onReschedule,
    required this.range,
    required this.items,
    required this.locale,
    required this.onOpen,
    required this.onSelectDate,
    this.onTaskCompletionChanged,
  });

  final DateTime selectedDate;
  final int firstWeekday;
  final ScheduleRescheduleCallback onReschedule;
  final ScheduleRange range;
  final List<ScheduleItem> items;
  final String locale;
  final ValueChanged<ScheduleItem> onOpen;
  final ValueChanged<DateTime> onSelectDate;
  final void Function(TaskScheduleItem, bool)? onTaskCompletionChanged;

  @override
  Widget build(BuildContext context) {
    final days = <DateTime>[];
    var cursor = range.start;
    while (cursor.isBefore(range.end)) {
      days.add(cursor);
      cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
    }
    return ScheduleInteractionRegion(
      onReschedule: onReschedule,
      previewColor: FluentTheme.of(context).accentColor
          .defaultBrushFor(FluentTheme.of(context).brightness),
      previewBuilder: (context, interval, allDay) => Text(
        schedulePreviewLabel(context, interval, allDay),
        style: FluentTheme.of(context).typography.caption,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 4),
            child: Row(
              children: [
                for (var index = 0; index < 7; index += 1)
                  Expanded(
                    child: Center(
                      child: Text(
                        DateFormat.E(locale).format(
                          DateTime(2026, 1, 5 + firstWeekday - 1 + index),
                        ),
                        style: FluentTheme.of(context).typography.caption,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(1);
                final contentWidth =
                    (constraints.maxWidth - 32) / DateTime.daysPerWeek - 12;
                final rowHeight =
                    ScheduleCompactItemContent.heightForWidth(
                      const WindowsSchedulePresentation(),
                      contentWidth,
                      18 * scale,
                    ) +
                    ScheduleSpacing.xs;
                final headingHeight = 32.0 * scale;
                final cellHeight = math.max(
                  headingHeight + rowHeight + 10,
                  (constraints.maxHeight - 16) / (days.length / 7),
                );
                return GridView.builder(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisExtent: cellHeight,
                  ),
                  itemCount: days.length,
                  itemBuilder: (context, index) {
                    final day = days[index];
                    final dayItems = items
                        .where((item) => _itemOccursOn(item, day))
                        .toList();
                    final capacity = math.max(
                      0,
                      ((cellHeight - headingHeight - 10) / rowHeight).floor(),
                    );
                    final visibleCount = dayItems.length > capacity
                        ? math.max(0, capacity - 1)
                        : capacity;
                    return ScheduleDateTarget(
                      date: day,
                      child: Card(
                        padding: const EdgeInsets.all(4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              height: headingHeight,
                              child: HyperlinkButton(
                                onPressed: () => onSelectDate(day),
                                child: Text(
                                  '${day.day}',
                                  style: day.month == selectedDate.month
                                      ? null
                                      : TextStyle(
                                          color: FluentTheme.of(context)
                                              .inactiveColor,
                                        ),
                                ),
                              ),
                            ),
                            for (final item in dayItems.take(visibleCount))
                              SizedBox(
                                height: rowHeight,
                                child: ScheduleEventInteraction(
                                  key: ValueKey(
                                    'windows-month-${item.accountId}-${item.sourceId}-${item.id}-$day',
                                  ),
                                  item: item,
                                  representedDate: day,
                                  dateOnly: true,
                                  child: _CompactScheduleItem(
                                    item: item,
                                    locale: locale,
                                    onCompletion:
                                        item is TaskScheduleItem &&
                                            item.capabilities.canEdit &&
                                            onTaskCompletionChanged != null
                                        ? (value) => onTaskCompletionChanged!(
                                            item,
                                            value,
                                          )
                                        : null,
                                    onPressed: () => onOpen(item),
                                  ),
                                ),
                              ),
                            if (dayItems.length > visibleCount)
                              SizedBox(
                                height: rowHeight,
                                child: Tooltip(
                                  message:
                                      '${DateFormat.yMMMMEEEEd(locale).format(day)} · ${AppLocalizations.of(context).scheduleItemCount(dayItems.length)}',
                                  child: Button(
                                    key: ValueKey(
                                      'month-overflow-${day.year}-${day.month}-${day.day}',
                                    ),
                                    onPressed: () =>
                                        _showDayItems(context, day, dayItems),
                                    child: Text(
                                      '+${dayItems.length - visibleCount}',
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showDayItems(
    BuildContext context,
    DateTime day,
    List<ScheduleItem> dayItems,
  ) => showDialog<void>(
    context: context,
    builder: (dialogContext) => ContentDialog(
      title: Text(DateFormat.yMMMMEEEEd(locale).format(day)),
      content: SizedBox(
        height: math.min(420, MediaQuery.sizeOf(context).height * .55),
        child: ListView(
          children: [
            for (final original in dayItems)
              ScheduleLiveItem(
                item: original,
                builder: (context, item) => _CompactScheduleItem(
                  item: item,
                  locale: locale,
                  onCompletion:
                      item is TaskScheduleItem &&
                          onTaskCompletionChanged != null
                      ? (value) => onTaskCompletionChanged!(item, value)
                      : null,
                  onPressed: () {
                    Navigator.pop(dialogContext);
                    onOpen(item);
                  },
                ),
              ),
          ],
        ),
      ),
      actions: [
        Button(
          onPressed: () {
            Navigator.pop(dialogContext);
            onSelectDate(day);
          },
          child: Text(AppLocalizations.of(context).viewDay),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(AppLocalizations.of(context).close),
        ),
      ],
    ),
  );
}

class WindowsScheduleYearView extends StatelessWidget {
  const WindowsScheduleYearView({
    super.key,
    required this.selectedDate,
    required this.firstWeekday,
    required this.items,
    required this.locale,
    required this.onSelectDate,
  });

  final DateTime selectedDate;
  final int firstWeekday;
  final List<ScheduleItem> items;
  final String locale;
  final ValueChanged<DateTime> onSelectDate;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (context, constraints) => GridView.builder(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 20),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: math.max(
            1,
            ((constraints.maxWidth - 40) / (260 * scale)).floor(),
          ),
          mainAxisExtent: 300 * scale,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
        ),
        itemCount: 12,
        itemBuilder: (context, index) {
          final month = DateTime(selectedDate.year, index + 1);
          final offset = (month.weekday - firstWeekday) % DateTime.daysPerWeek;
          final dayCount = DateTime(month.year, month.month + 1, 0).day;
          return Card(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                Text(
                  DateFormat.MMMM(locale).format(month),
                  style: FluentTheme.of(context).typography.subtitle,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (var weekday = 0; weekday < 7; weekday++)
                      Expanded(
                        child: Center(
                          child: Text(
                            DateFormat.E(locale).format(
                              DateTime(2026, 1, 5 + firstWeekday - 1 + weekday),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: FluentTheme.of(context).typography.caption,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, grid) => GridView.builder(
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 7,
                        mainAxisExtent: grid.maxHeight / 6,
                      ),
                      itemCount: 42,
                      itemBuilder: (context, cell) {
                        final number = cell - offset + 1;
                        if (number < 1 || number > dayCount) {
                          return const SizedBox.shrink();
                        }
                        final day = DateTime(month.year, month.month, number);
                        final dayItems = items
                            .where((item) => _itemOccursOn(item, day))
                            .toList();
                        final selected =
                            ScheduleProjection.day(selectedDate) == day;
                        final today =
                            ScheduleProjection.day(DateTime.now()) == day;
                        return Tooltip(
                          message:
                              '${DateFormat.yMMMMEEEEd(locale).format(day)} · ${AppLocalizations.of(context).scheduleItemCount(dayItems.length)}',
                          child: Button(
                            key: ValueKey(
                              'year-day-${day.year}-${day.month}-${day.day}',
                            ),
                            style: ButtonStyle(
                              padding: WidgetStateProperty.all(EdgeInsets.zero),
                            ),
                            onPressed: () => onSelectDate(day),
                            child: Container(
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                border: selected || today
                                    ? Border.all(
                                        color: FluentTheme.of(context)
                                            .accentColor
                                            .defaultBrushFor(
                                              FluentTheme.of(context)
                                                  .brightness,
                                            ),
                                        width: selected ? 2 : 1,
                                      )
                                    : null,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text('$number'),
                                  SizedBox(
                                    height: 5,
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        for (final item in dayItems.take(3))
                                          Container(
                                            width: 4,
                                            height: 4,
                                            margin: const EdgeInsets.symmetric(
                                              horizontal: 1,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _compactItemColor(
                                                context,
                                                item,
                                              ),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

Color _compactItemColor(BuildContext context, ScheduleItem item) =>
    item is TaskScheduleItem
    ? ScheduleItemStyle.deterministicSourceColor(
        '${item.accountId}/${item.sourceId}',
        FluentTheme.of(context).brightness,
      )
    : ScheduleItemStyle.colorForItem(item, FluentTheme.of(context).brightness);

class _CompactScheduleItem extends StatelessWidget {
  const _CompactScheduleItem({
    required this.item,
    required this.locale,
    required this.onPressed,
    this.onCompletion,
  });

  final ScheduleItem item;
  final String locale;
  final VoidCallback onPressed;
  final ValueChanged<bool>? onCompletion;

  @override
  Widget build(BuildContext context) {
    final start = item.start;
    final time = item.allDay || start == null
        ? null
        : BusyMaxTimeFormatScope.of(context).format(start);
    final label = time == null ? item.title : '$time ${item.title}';
    return Tooltip(
      message: [
        label,
        item.accountEmail ?? item.accountDisplayName,
        item.sourceName,
      ].whereType<String>().join(' · '),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Button(
          onPressed: onPressed,
          style: const ButtonStyle(
            padding: WidgetStatePropertyAll(
              EdgeInsets.all(ScheduleSpacing.xxs),
            ),
          ),
          child: ScheduleCompactItemContent(
            item: item,
            presentation: const WindowsSchedulePresentation(),
            titleStyle: FluentTheme.of(context).typography.caption,
            onCompleted: onCompletion,
            subtitle: time,
            subtitleStyle: FluentTheme.of(context).typography.caption,
          ),
        ),
      ),
    );
  }
}

class WindowsScheduleEmptyState extends StatelessWidget {
  const WindowsScheduleEmptyState({
    super.key,
    required this.searching,
    required this.noVisibleSources,
  });

  final bool searching;
  final bool noVisibleSources;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(windowsBusyMaxGlyph(BusyMaxGlyph.calendar), size: 40),
          const SizedBox(height: 12),
          Text(
            searching
                ? noVisibleSources
                      ? l10n.searchNoSources
                      : l10n.scheduleNoMatchingItems
                : noVisibleSources
                ? l10n.scheduleNoSources
                : l10n.noScheduleItems,
            style: FluentTheme.of(context).typography.subtitle,
          ),
          if (searching) ...[
            const SizedBox(height: 4),
            Text(l10n.scheduleNoSearchResultsDescription),
          ],
        ],
      ),
    );
  }
}

class _ScheduleItemCard extends StatelessWidget {
  const _ScheduleItemCard({
    this.searchCriteria,
    this.searchQuery = '',
    required this.item,
    required this.locale,
    required this.onPressed,
    this.animateCompletion = false,
    this.completedOverride,
    this.onCompletion,
  });

  final ScheduleSearchCriteria? searchCriteria;
  final String searchQuery;
  final ScheduleItem item;
  final String locale;
  final VoidCallback onPressed;
  final bool animateCompletion;
  final bool? completedOverride;
  final ValueChanged<bool>? onCompletion;

  @override
  Widget build(BuildContext context) {
    final task = item is TaskScheduleItem ? item as TaskScheduleItem : null;
    final completed = completedOverride ?? task?.completed == true;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          leading: ScheduleItemLeading(
            item: item,
            completed: completed,
            onCompleted: onCompletion,
            presentation: const WindowsSchedulePresentation(),
          ),
          title: AnimatedDefaultTextStyle(
            duration:
                MediaQuery.disableAnimationsOf(context) || !animateCompletion
                ? Duration.zero
                : BusyMaxMotion.taskCompletion,
            curve: BusyMaxMotion.presentationCurve,
            style:
                (FluentTheme.of(context).typography.body ?? const TextStyle())
                    .copyWith(
                      decoration: completed ? TextDecoration.lineThrough : null,
                      color: completed
                          ? FluentTheme.of(context).inactiveColor
                          : null,
                    ),
            child: Text(
              item is JournalScheduleItem && item.title.isEmpty
                  ? AppLocalizations.of(context).untitledJournal
                  : item.title,
            ),
          ),
          subtitle: Text(
            searchCriteria != null
                ? scheduleSearchResultText(
                    context,
                    item,
                    searchCriteria!,
                    searchQuery,
                  )
                : [
                    windowsItemDateLabel(context, item, locale),
                    ?item.sourceName,
                  ].where((value) => value.isNotEmpty).join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          onPressed: onPressed,
        ),
      ),
    );
  }
}

String windowsItemDateLabel(
  BuildContext context,
  ScheduleItem item,
  String locale,
) {
  final start = item.start;
  if (start == null) return '';
  return item.allDay
      ? DateFormat.yMMMd(locale).format(start)
      : formatClockDateTime(
          context,
          start,
          DateFormat.yMMMd(locale).format(start),
        );
}

bool _sameDay(DateTime left, DateTime right) =>
    left.year == right.year &&
    left.month == right.month &&
    left.day == right.day;

bool _itemOccursOn(ScheduleItem item, DateTime day) {
  final start = item.start;
  if (start == null) return false;
  if (item is! CalendarScheduleItem) return _sameDay(start, day);
  final dayStart = ScheduleProjection.day(day);
  final dayEnd = DateTime(dayStart.year, dayStart.month, dayStart.day + 1);
  final end = item.end ?? start;
  if (end.isAtSameMomentAs(start)) return _sameDay(start, day);
  return start.isBefore(dayEnd) && end.isAfter(dayStart);
}
