import 'dart:async';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../app/common/busymax_motion_widgets.dart';
import '../../features/tasks/domain/task_checklist_item.dart';
import '../../l10n/l10n.dart';
import '../../providers/busy_provider.dart';
import '../../schedule/schedule_agenda_query.dart';
import '../../schedule/schedule_item.dart';
import '../../schedule/schedule_navigation_intent.dart';
import '../../schedule/schedule_range.dart';
import '../../schedule/schedule_search_criteria.dart';
import '../../schedule/schedule_view_mode.dart';
import '../../schedule/task_list_mutation_intent.dart';
import '../../ui/common/schedule/schedule_agenda_view.dart';
import '../../ui/common/schedule/schedule_day_week_view.dart';
import '../../ui/common/schedule/schedule_interactions.dart';
import '../../ui/common/schedule/schedule_month_view.dart';
import '../../ui/common/schedule/schedule_presentation.dart';
import '../../ui/common/schedule/schedule_year_view.dart';
import 'android_schedule_format.dart';
import 'android_schedule_query.dart';

class AndroidScheduleBody extends StatelessWidget {
  const AndroidScheduleBody({
    super.key,
    required this.anchor,
    required this.mode,
    required this.items,
    required this.onSelectDate,
    required this.onModeChanged,
    required this.onOpen,
    required this.onTaskCompletionChanged,
    required this.onCreate,
    required this.onToggleChecklist,
    required this.dayStartMinute,
    required this.dayEndMinute,
    required this.onReschedule,
    this.taskMutationIntent,
    this.taskMutationsInFlight = const {},
    this.onTaskMutationConsumed,
    this.agendaEmptyBuilder,
    this.agendaPage,
    this.agendaRange,
    required this.canCreateEvent,
    required this.canCreateTask,
    this.onLoadMore,
    this.onLoadMoreOverdue,
    this.onLoadMoreNoDate,
  });
  final DateTime anchor;
  final ScheduleViewMode mode;
  final List<ScheduleItem> items;
  final ValueChanged<DateTime> onSelectDate;
  final ValueChanged<ScheduleViewMode> onModeChanged;
  final ValueChanged<ScheduleItem> onOpen;
  final void Function(TaskScheduleItem, bool) onTaskCompletionChanged;
  final void Function(DateTime start, DateTime? end) onCreate;
  final void Function(TaskScheduleItem, TaskChecklistItemEntity)
  onToggleChecklist;
  final int dayStartMinute, dayEndMinute;
  final ScheduleRescheduleCallback onReschedule;
  final TaskListMutationIntent? taskMutationIntent;
  final Set<String> taskMutationsInFlight;
  final ValueChanged<TaskListMutationIntent>? onTaskMutationConsumed;
  final WidgetBuilder? agendaEmptyBuilder;
  final ScheduleAgendaPage? agendaPage;
  final ScheduleRange? agendaRange;
  final bool canCreateEvent, canCreateTask;
  final VoidCallback? onLoadMore, onLoadMoreOverdue, onLoadMoreNoDate;

  @override
  Widget build(BuildContext context) => BusyMaxKeyedCrossfade(
    transitionKey: mode,
    child: switch (mode) {
      ScheduleViewMode.month => GestureDetector(
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity.abs() < 150) {
            return;
          }
          onSelectDate(
            adjacentScheduleDate(anchor, mode, velocity < 0 ? 1 : -1),
          );
        },
        child: ScheduleMonthView(
          key: const ValueKey('android-month-grid'),
          range: ScheduleRange.month(
            anchor,
            firstWeekday: androidFirstWeekday(context),
          ),
          selectedDate: anchor,
          items: items,
          firstWeekday: androidFirstWeekday(context),
          onDaySelected: onSelectDate,
          onCreateAtDay: (date, {anchorContext}) =>
              onCreate(DateTime(date.year, date.month, date.day, 9), null),
          onItemSelected: (_, item, [position]) => onOpen(item),
          onTaskCompletionChanged: onTaskCompletionChanged,
          onReschedule: onReschedule,
          onShowMore: (context, day, items) => _showAndroidDayItems(
            context,
            day,
            items,
            onOpen,
            onTaskCompletionChanged,
          ),
        ),
      ),
      ScheduleViewMode.year => GestureDetector(
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity.abs() >= 150) {
            onSelectDate(
              adjacentScheduleDate(anchor, mode, velocity < 0 ? 1 : -1),
            );
          }
        },
        child: ScheduleYearView(
          key: const ValueKey('android-year-grid'),
          selectedDate: anchor,
          items: items,
          firstWeekday: androidFirstWeekday(context),
          onDaySelected: (date) {
            onSelectDate(date);
            onModeChanged(ScheduleViewMode.day);
          },
          onMonthSelected: (date) {
            onSelectDate(date);
            onModeChanged(ScheduleViewMode.month);
          },
          onWeekSelected: (date) {
            onSelectDate(date);
            onModeChanged(ScheduleViewMode.week);
          },
          onCreateAtDay: (date) =>
              onCreate(DateTime(date.year, date.month, date.day, 9), null),
        ),
      ),
      ScheduleViewMode.week || ScheduleViewMode.day => ScheduleDayWeekView(
        key: ValueKey('android-${mode.name}-time-grid'),
        range: androidRangeFor(
          anchor,
          mode,
          firstWeekday: androidFirstWeekday(context),
        ),
        selectedDate: anchor,
        daysShowed: mode == ScheduleViewMode.day ? 1 : 7,
        items: items,
        onDaySelected: onSelectDate,
        onEmptySlot: (date) => onCreate(date, null),
        onRangeCreated: canCreateEvent
            ? (interval) => onCreate(interval.start, interval.end)
            : null,
        onItemSelected: (_, item, [position]) => onOpen(item),
        onTaskCompletionChanged: onTaskCompletionChanged,
        dayStartMinute: dayStartMinute,
        dayEndMinute: dayEndMinute,
        onReschedule: onReschedule,
      ),
      ScheduleViewMode.agenda => AndroidAgendaList(
        key: const PageStorageKey('android-agenda'),
        range: agendaRange,
        items: items,
        onOpen: onOpen,
        onTaskCompletionChanged: onTaskCompletionChanged,
        onToggleChecklist: onToggleChecklist,
        taskMutationIntent: taskMutationIntent,
        taskMutationsInFlight: taskMutationsInFlight,
        onTaskMutationConsumed: onTaskMutationConsumed,
        emptyBuilder: agendaEmptyBuilder,
        onLoadMore: onLoadMore,
        onLoadMoreOverdue: onLoadMoreOverdue,
        onLoadMoreNoDate: onLoadMoreNoDate,
        hasMoreOverdue: agendaPage?.hasMoreOverdueTasks ?? false,
        hasMoreNoDate: agendaPage?.hasMoreNoDateTasks ?? false,
      ),
    },
  );
}

class AndroidAgendaList extends StatelessWidget {
  const AndroidAgendaList({
    super.key,
    this.searchCriteria,
    this.searchQuery = '',
    this.range,
    required this.items,
    required this.onOpen,
    required this.onTaskCompletionChanged,
    this.taskMutationIntent,
    this.taskMutationsInFlight = const {},
    this.onTaskMutationConsumed,
    this.emptyBuilder,
    this.onToggleChecklist,
    this.onLoadMore,
    this.onLoadMoreOverdue,
    this.onLoadMoreNoDate,
    this.hasMoreOverdue = false,
    this.hasMoreNoDate = false,
  });
  final void Function(TaskScheduleItem, TaskChecklistItemEntity)?
  onToggleChecklist;
  final VoidCallback? onLoadMore, onLoadMoreOverdue, onLoadMoreNoDate;
  final bool hasMoreOverdue, hasMoreNoDate;
  final ScheduleRange? range;
  final ScheduleSearchCriteria? searchCriteria;
  final String searchQuery;
  final List<ScheduleItem> items;
  final ValueChanged<ScheduleItem> onOpen;
  final void Function(TaskScheduleItem, bool) onTaskCompletionChanged;
  final TaskListMutationIntent? taskMutationIntent;
  final Set<String> taskMutationsInFlight;
  final ValueChanged<TaskListMutationIntent>? onTaskMutationConsumed;
  final WidgetBuilder? emptyBuilder;
  @override
  Widget build(BuildContext context) => ScheduleAgendaView(
    range:
        searchCriteria?.range ??
        range ??
        ScheduleRange.days(DateTime.now(), count: 30),
    items: items,
    searchCriteria: searchCriteria,
    searchQuery: searchQuery,
    onItemSelected: (_, item, [position]) => onOpen(item),
    onTaskCompletionChanged: (task, completed) {
      if (task.completed != completed &&
          !taskMutationsInFlight.contains(
            '${task.accountId}\u0000${task.sourceId}\u0000${task.id}',
          )) {
        onTaskCompletionChanged(task, completed);
      }
    },
    onChecklistItemCompletionChanged: (parent, step, completed) {
      if (step.completed != completed) {
        onToggleChecklist?.call(parent, step);
      }
    },
    taskListMutationIntent: taskMutationIntent,
    onTaskListMutationConsumed: onTaskMutationConsumed,
    emptyBuilder:
        emptyBuilder ??
        (context) => Center(child: Text(context.l10n.noScheduleItems)),
    hasMoreOverdueTasks: hasMoreOverdue,
    hasMoreNoDateTasks: hasMoreNoDate,
    onLoadMore: onLoadMore,
    onLoadMoreOverdue: onLoadMoreOverdue,
    onLoadMoreNoDate: onLoadMoreNoDate,
  );
}

Future<void> _showAndroidDayItems(
  BuildContext context,
  DateTime day,
  List<ScheduleItem> items,
  ValueChanged<ScheduleItem> onOpen,
  void Function(TaskScheduleItem, bool) onTaskCompletionChanged,
) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (sheetContext) => SafeArea(
    child: SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * .7,
      child: Consumer(
        builder: (context, ref, _) {
          final current =
              ref
                  .watch(
                    androidScheduleItemsProvider((
                      anchor: day,
                      mode: ScheduleViewMode.day,
                      query: '',
                      filters: ScheduleSearchCriteria(
                        referenceDate: day,
                        firstWeekday: androidFirstWeekday(context),
                        sourceIds: const {},
                        taskListKeys: const {},
                      ),
                      searching: false,
                      taskList: null,
                      firstWeekday: androidFirstWeekday(context),
                      agendaDays: 30,
                      overdueLimit: 8,
                      noDateLimit: 8,
                      notificationDate: null,
                    )),
                  )
                  .valueOrNull
                  ?.items ??
              items;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  DateFormat.yMMMMEEEEd(
                    Localizations.localeOf(context).toLanguageTag(),
                  ).format(day),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: current.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = current[index];
                    return ListTile(
                      leading: ScheduleItemLeading(
                        item: item,
                        onCompleted: item is TaskScheduleItem
                            ? (completed) =>
                                  onTaskCompletionChanged(item, completed)
                            : null,
                      ),
                      title: Text(
                        item.title,
                        style: TextStyle(
                          decoration: item is TaskScheduleItem && item.completed
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      subtitle: Text(
                        item.sourceName ?? item.provider.displayName,
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        onOpen(item);
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    ),
  ),
);
