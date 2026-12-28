import 'package:collection/collection.dart';

enum ScheduleTaskCompletion { open, all, completed }

enum ScheduleTaskDueState { any, overdue, noDueDate }

enum ScheduleDatePresence { any, dated, undated }

class ScheduleTaskListKey {
  const ScheduleTaskListKey({
    required this.accountId,
    required this.taskListId,
  });

  final String accountId;
  final String taskListId;

  @override
  bool operator ==(Object other) {
    return other is ScheduleTaskListKey &&
        other.accountId == accountId &&
        other.taskListId == taskListId;
  }

  @override
  int get hashCode => Object.hash(accountId, taskListId);
}

class ScheduleFilters {
  const ScheduleFilters({
    this.accountIds = const {},
    this.sourceIds = const {},
    this.taskListKeys = const {},
    this.journalSourceIds = const {},
    this.sourceFilterActive = false,
    this.taskListFilterActive = false,
    this.journalSourceFilterActive = false,
    this.includeCalendarEvents = true,
    this.includeTasks = true,
    this.includeJournals = false,
    this.query = '',
    this.taskCompletion = ScheduleTaskCompletion.open,
    this.ignoreDateRange = false,
    this.useTaskDueDate = false,
    this.taskDueState = ScheduleTaskDueState.any,
    this.referenceDate,
    this.person = '',
    this.location = '',
    this.showNoDateTasks = true,
    this.datePresence = ScheduleDatePresence.any,
    this.notificationDeadline,
  });

  final Set<String> accountIds;
  final Set<String> sourceIds;
  final Set<ScheduleTaskListKey> taskListKeys;
  final Set<String> journalSourceIds;
  final bool sourceFilterActive;
  final bool taskListFilterActive;
  final bool journalSourceFilterActive;
  final bool includeCalendarEvents;
  final bool includeTasks;
  final bool includeJournals;
  final String query;
  final ScheduleTaskCompletion taskCompletion;

  /// Query every locally projected record without extending provider history.
  final bool ignoreDateRange;

  /// Only bounded queries with an event source need calendar range coverage.
  bool get requiresCalendarCoverage =>
      includeCalendarEvents &&
      !ignoreDateRange &&
      (!sourceFilterActive || sourceIds.isNotEmpty);

  /// Search dates describe due dates; normal Schedule dates describe scheduling.
  final bool useTaskDueDate;
  final ScheduleTaskDueState taskDueState;
  final DateTime? referenceDate;
  final String person;
  final String location;
  final bool showNoDateTasks;
  final ScheduleDatePresence datePresence;

  /// Temporary notification destination; ordinary browsing filters are retained.
  final DateTime? notificationDeadline;

  /// Query keys must stay stable if a selection changes in place.
  ScheduleFilters snapshot() => ScheduleFilters(
    accountIds: Set.unmodifiable(accountIds),
    sourceIds: Set.unmodifiable(sourceIds),
    taskListKeys: Set.unmodifiable(taskListKeys),
    journalSourceIds: Set.unmodifiable(journalSourceIds),
    sourceFilterActive: sourceFilterActive,
    taskListFilterActive: taskListFilterActive,
    journalSourceFilterActive: journalSourceFilterActive,
    includeCalendarEvents: includeCalendarEvents,
    includeTasks: includeTasks,
    includeJournals: includeJournals,
    query: query,
    taskCompletion: taskCompletion,
    ignoreDateRange: ignoreDateRange,
    useTaskDueDate: useTaskDueDate,
    taskDueState: taskDueState,
    referenceDate: referenceDate,
    person: person,
    location: location,
    showNoDateTasks: showNoDateTasks,
    datePresence: datePresence,
    notificationDeadline: notificationDeadline,
  );

  static const _ids = SetEquality<String>();
  static const _lists = SetEquality<ScheduleTaskListKey>();

  Record get _options => (
    sourceFilterActive,
    taskListFilterActive,
    journalSourceFilterActive,
    includeCalendarEvents,
    includeTasks,
    includeJournals,
    query,
    taskCompletion,
    ignoreDateRange,
    useTaskDueDate,
    taskDueState,
    referenceDate,
    person,
    location,
    showNoDateTasks,
    datePresence,
    notificationDeadline,
  );

  @override
  bool operator ==(Object other) =>
      other is ScheduleFilters &&
      _options == other._options &&
      _ids.equals(accountIds, other.accountIds) &&
      _ids.equals(sourceIds, other.sourceIds) &&
      _ids.equals(journalSourceIds, other.journalSourceIds) &&
      _lists.equals(taskListKeys, other.taskListKeys);

  @override
  int get hashCode => Object.hash(
    _options,
    _ids.hash(accountIds),
    _ids.hash(sourceIds),
    _ids.hash(journalSourceIds),
    _lists.hash(taskListKeys),
  );
}
