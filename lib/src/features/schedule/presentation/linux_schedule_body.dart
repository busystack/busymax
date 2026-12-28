import 'package:busymax/src/ui/common/flutter_material.dart';

import '../../../app/common/busymax_motion_widgets.dart';
import '../../../l10n/l10n.dart';
import '../../../schedule/schedule_event_rescheduling.dart';
import '../../../schedule/schedule_item.dart';
import '../../../schedule/schedule_navigation_intent.dart';
import '../../../schedule/schedule_range.dart';
import '../../../schedule/schedule_search_criteria.dart';
import '../../../schedule/schedule_view_mode.dart';
import '../../../schedule/task_list_mutation_intent.dart';
import '../../../ui/common/schedule/schedule_interactions.dart';
import '../../tasks/domain/task_checklist_item.dart';
import 'schedule_agenda_view.dart';
import 'schedule_day_week_view.dart';
import 'schedule_empty_states.dart';
import 'schedule_item_selection.dart';
import 'schedule_month_view.dart';
import 'schedule_year_view.dart';

class LinuxScheduleBody extends StatelessWidget {
  const LinuxScheduleBody({
    super.key,
    required this.isLoading,
    required this.coverageComplete,
    required this.isUnavailable,
    required this.mode,
    required this.range,
    required this.selectedDate,
    required this.firstWeekday,
    required this.dayStartMinute,
    required this.dayEndMinute,
    required this.hasAnySources,
    required this.hasAccounts,
    required this.items,
    required this.onOpenSettings,
    required this.onRetry,
    required this.onRefresh,
    required this.onDaySelected,
    required this.onYearDaySelected,
    required this.onMonthSelected,
    required this.onWeekSelected,
    required this.onEmptySlot,
    required this.onRangeCreated,
    required this.onReschedule,
    required this.onCreateAtDay,
    required this.onNewEvent,
    required this.onNewTask,
    required this.onPrevious,
    required this.onNext,
    required this.onAgendaLoadMore,
    required this.hasMoreAgendaOverdueTasks,
    required this.hasMoreAgendaNoDateTasks,
    required this.onAgendaLoadMoreOverdue,
    required this.onAgendaLoadMoreNoDate,
    required this.onItemSelected,
    required this.onItemAnchorAvailable,
    required this.onTaskCompletionChanged,
    required this.onChecklistItemCompletionChanged,
    required this.canCreateEvent,
    required this.canCreateTask,
    required this.searchActive,
    this.navigationIntent,
    this.taskListMutationIntent,
    this.onTaskListMutationConsumed,
    this.searchCriteria,
    this.searchQuery = '',
  });

  final bool isLoading;
  final bool? coverageComplete;
  final bool isUnavailable;
  final ScheduleViewMode mode;
  final ScheduleRange range;
  final DateTime selectedDate;
  final int firstWeekday;
  final int dayStartMinute;
  final int dayEndMinute;
  final bool hasAnySources;
  final bool hasAccounts;
  final List<ScheduleItem> items;
  final VoidCallback onOpenSettings;
  final VoidCallback onRetry;
  final VoidCallback? onRefresh;
  final ValueChanged<DateTime> onDaySelected;
  final ValueChanged<DateTime> onYearDaySelected;
  final ValueChanged<DateTime> onMonthSelected;
  final ValueChanged<DateTime> onWeekSelected;
  final ValueChanged<DateTime> onEmptySlot;
  final ValueChanged<ScheduleInterval>? onRangeCreated;
  final ScheduleRescheduleCallback onReschedule;
  final ScheduleDayCreateCallback onCreateAtDay;
  final VoidCallback onNewEvent;
  final VoidCallback onNewTask;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback? onAgendaLoadMore;
  final bool hasMoreAgendaOverdueTasks;
  final bool hasMoreAgendaNoDateTasks;
  final VoidCallback? onAgendaLoadMoreOverdue;
  final VoidCallback? onAgendaLoadMoreNoDate;
  final ScheduleItemSelectionCallback onItemSelected;
  final ScheduleItemAnchorCallback onItemAnchorAvailable;
  final void Function(TaskScheduleItem item, bool completed)
  onTaskCompletionChanged;
  final void Function(
    TaskScheduleItem parent,
    TaskChecklistItemEntity item,
    bool completed,
  )
  onChecklistItemCompletionChanged;
  final bool canCreateEvent;
  final bool canCreateTask;
  final bool searchActive;
  final ScheduleNavigationIntent? navigationIntent;
  final TaskListMutationIntent? taskListMutationIntent;
  final ValueChanged<TaskListMutationIntent>? onTaskListMutationConsumed;
  final ScheduleSearchCriteria? searchCriteria;
  final String searchQuery;

  @override
  Widget build(BuildContext context) {
    if (isUnavailable) {
      return ScheduleUnavailableState(onRetry: onRetry);
    }
    if (isLoading) {
      return const ScheduleLoadingState();
    }
    if (hasAccounts && !hasAnySources && !searchActive) {
      return ScheduleNoSourcesState(
        onOpenSettings: onOpenSettings,
        onRefresh: onRefresh,
      );
    }
    final modeView = BusyMaxKeyedCrossfade(
      transitionKey: mode,
      child: switch (mode) {
        ScheduleViewMode.day => ScheduleDayWeekView(
          key: const ValueKey('schedule-day-planner'),
          range: range,
          selectedDate: selectedDate,
          daysShowed: 1,
          dayStartMinute: dayStartMinute,
          dayEndMinute: dayEndMinute,
          items: items,
          onDaySelected: onDaySelected,
          onEmptySlot: onEmptySlot,
          onRangeCreated: onRangeCreated,
          onReschedule: onReschedule,
          onItemSelected: onItemSelected,
          onTaskCompletionChanged: onTaskCompletionChanged,
          navigationIntent: navigationIntent,
        ),
        ScheduleViewMode.week => ScheduleDayWeekView(
          key: const ValueKey('schedule-week-planner'),
          range: range,
          selectedDate: selectedDate,
          daysShowed: 7,
          dayStartMinute: dayStartMinute,
          dayEndMinute: dayEndMinute,
          items: items,
          onDaySelected: onDaySelected,
          onEmptySlot: onEmptySlot,
          onRangeCreated: onRangeCreated,
          onReschedule: onReschedule,
          onItemSelected: onItemSelected,
          onTaskCompletionChanged: onTaskCompletionChanged,
          navigationIntent: navigationIntent,
        ),
        ScheduleViewMode.month => _HorizontalSchedulePager(
          onPrevious: onPrevious,
          onNext: onNext,
          child: ScheduleMonthView(
            range: range,
            selectedDate: selectedDate,
            items: items,
            firstWeekday: firstWeekday,
            onDaySelected: onDaySelected,
            onCreateAtDay: onCreateAtDay,
            onReschedule: onReschedule,
            onItemSelected: onItemSelected,
            onTaskCompletionChanged: onTaskCompletionChanged,
          ),
        ),
        ScheduleViewMode.year => _HorizontalSchedulePager(
          onPrevious: onPrevious,
          onNext: onNext,
          child: ScheduleYearView(
            selectedDate: selectedDate,
            items: items,
            firstWeekday: firstWeekday,
            onDaySelected: onYearDaySelected,
            onMonthSelected: onMonthSelected,
            onWeekSelected: onWeekSelected,
            onCreateAtDay: (day) => onCreateAtDay(day),
          ),
        ),
        ScheduleViewMode.agenda => ScheduleAgendaView(
          searchCriteria: searchCriteria,
          searchQuery: searchQuery,
          range: range,
          items: items,
          hasMoreOverdueTasks: hasMoreAgendaOverdueTasks,
          hasMoreNoDateTasks: hasMoreAgendaNoDateTasks,
          onLoadMore: onAgendaLoadMore,
          onLoadMoreOverdue: onAgendaLoadMoreOverdue,
          onLoadMoreNoDate: onAgendaLoadMoreNoDate,
          onItemSelected: onItemSelected,
          onItemAnchorAvailable: onItemAnchorAvailable,
          onTaskCompletionChanged: onTaskCompletionChanged,
          onChecklistItemCompletionChanged: onChecklistItemCompletionChanged,
          taskListMutationIntent: taskListMutationIntent,
          onTaskListMutationConsumed: onTaskListMutationConsumed,
          emptyBuilder: coverageComplete != true
              ? (_) => const SizedBox.shrink()
              : searchActive
              ? (context) => searchCriteria?.hasSources == false
                    ? Center(child: Text(context.l10n.searchNoSources))
                    : const ScheduleSearchEmptyState()
              : (context) => const ScheduleEmptyState(),
        ),
      },
    );
    final intent = navigationIntent;
    if (mode == ScheduleViewMode.month || mode == ScheduleViewMode.year) {
      final adjacent = intent?.cause == ScheduleNavigationCause.adjacentPeriod
          ? intent
          : null;
      return BusyMaxDirectionalSwitcher(
        generation: adjacent?.generation ?? 0,
        direction: adjacent?.direction ?? 0,
        child: modeView,
      );
    }
    return modeView;
  }
}

class _HorizontalSchedulePager extends StatelessWidget {
  const _HorizontalSchedulePager({
    required this.child,
    required this.onPrevious,
    required this.onNext,
  });

  final Widget child;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity;
        if (velocity == null || velocity.abs() < 250) {
          return;
        }
        if (velocity < 0) {
          onNext();
        } else {
          onPrevious();
        }
      },
      child: child,
    );
  }
}
