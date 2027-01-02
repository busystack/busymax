import 'package:collection/collection.dart';

import 'schedule_filters.dart';
import 'schedule_range.dart';

enum ScheduleSearchType { all, events, tasks, journals }

enum ScheduleSearchDate {
  any,
  dated,
  undated,
  today,
  tomorrow,
  thisWeek,
  custom,
}

/// One immutable snapshot of a temporary search session. Set contents have
/// value equality, so providers and caches invalidate for every criterion.
class ScheduleSearchCriteria {
  ScheduleSearchCriteria({
    this.type = ScheduleSearchType.all,
    Set<ScheduleSearchType>? contentTypes,
    this.date = ScheduleSearchDate.any,
    this.taskCompletion = ScheduleTaskCompletion.all,
    this.taskDueState = ScheduleTaskDueState.any,
    this.person = '',
    this.location = '',
    this.customStart,
    this.customEnd,
    required this.referenceDate,
    required this.firstWeekday,
    required Set<String> sourceIds,
    required Set<ScheduleTaskListKey> taskListKeys,
    Set<String> journalSourceIds = const {},
  }) : contentTypes = Set.unmodifiable(
         contentTypes ??
             (type == ScheduleSearchType.all ? allContentTypes : {type}),
       ),
       sourceIds = Set.unmodifiable(sourceIds),
       taskListKeys = Set.unmodifiable(taskListKeys),
       journalSourceIds = Set.unmodifiable(journalSourceIds);

  static const allContentTypes = {
    ScheduleSearchType.events,
    ScheduleSearchType.tasks,
    ScheduleSearchType.journals,
  };

  final ScheduleSearchType type;
  final Set<ScheduleSearchType> contentTypes;
  final ScheduleSearchDate date;
  final ScheduleTaskCompletion taskCompletion;
  final ScheduleTaskDueState taskDueState;
  final String person;
  final String location;
  final DateTime? customStart;
  final DateTime? customEnd;
  final DateTime referenceDate;
  final int firstWeekday;
  final Set<String> sourceIds;
  final Set<ScheduleTaskListKey> taskListKeys;
  final Set<String> journalSourceIds;
  bool get includesEvents => contentTypes.contains(ScheduleSearchType.events);
  bool get includesTasks => contentTypes.contains(ScheduleSearchType.tasks);
  bool get includesJournals =>
      contentTypes.contains(ScheduleSearchType.journals);

  int activeCount(Set<ScheduleSearchType> applicableTypes) {
    final events =
        includesEvents && applicableTypes.contains(ScheduleSearchType.events);
    final tasks =
        includesTasks && applicableTypes.contains(ScheduleSearchType.tasks);
    return [
      !applicableTypes.every(contentTypes.contains),
      date != ScheduleSearchDate.any,
      events && person.trim().isNotEmpty,
      (events || tasks) && location.trim().isNotEmpty,
      tasks && taskCompletion != ScheduleTaskCompletion.all,
      tasks && taskDueState != ScheduleTaskDueState.any,
    ].where((active) => active).length;
  }

  ScheduleSearchCriteria toggleContentType(
    ScheduleSearchType type,
    bool selected,
  ) => copyWith(
    contentTypes: {
      ...contentTypes.where((old) => old != type),
      if (selected) type,
    },
  );

  ScheduleRange? within(ScheduleRange view) {
    final filter = range;
    if (filter == null) return view;
    final start = view.start.isAfter(filter.start) ? view.start : filter.start;
    final end = view.end.isBefore(filter.end) ? view.end : filter.end;
    return end.isAfter(start) ? ScheduleRange(start: start, end: end) : null;
  }

  bool get hasSources =>
      (includesEvents && sourceIds.isNotEmpty) ||
      (includesTasks && taskListKeys.isNotEmpty) ||
      (includesJournals && journalSourceIds.isNotEmpty);

  ScheduleRange? get range => switch (date) {
    ScheduleSearchDate.any ||
    ScheduleSearchDate.dated ||
    ScheduleSearchDate.undated => null,
    ScheduleSearchDate.today => ScheduleRange.day(referenceDate),
    ScheduleSearchDate.tomorrow => ScheduleRange.day(
      DateTime(referenceDate.year, referenceDate.month, referenceDate.day + 1),
    ),
    ScheduleSearchDate.thisWeek => ScheduleRange.week(
      referenceDate,
      firstWeekday: firstWeekday,
    ),
    ScheduleSearchDate.custom => ScheduleRange(
      start: customStart ?? ScheduleRange.day(referenceDate).start,
      end: DateTime(
        (customEnd ?? referenceDate).year,
        (customEnd ?? referenceDate).month,
        (customEnd ?? referenceDate).day + 1,
      ),
    ),
  };

  ScheduleFilters filters(
    String query, {
    bool searching = true,
    bool showNoDateTasks = true,
  }) => ScheduleFilters(
    query: query,
    sourceIds: sourceIds,
    taskListKeys: taskListKeys,
    journalSourceIds: journalSourceIds,
    sourceFilterActive: true,
    taskListFilterActive: true,
    journalSourceFilterActive: true,
    includeCalendarEvents: includesEvents,
    includeTasks: includesTasks,
    includeJournals: includesJournals,
    ignoreDateRange: searching && range == null,
    datePresence: switch (date) {
      ScheduleSearchDate.dated => ScheduleDatePresence.dated,
      ScheduleSearchDate.undated => ScheduleDatePresence.undated,
      _ => ScheduleDatePresence.any,
    },
    useTaskDueDate: searching,
    showNoDateTasks: showNoDateTasks,
    taskCompletion: taskCompletion,
    taskDueState: taskDueState,
    referenceDate: referenceDate,
    person: includesEvents ? person : '',
    location: includesEvents || includesTasks ? location : '',
  );

  ScheduleSearchCriteria remapTaskLists(
    Map<ScheduleTaskListKey, ScheduleTaskListKey> replacements,
  ) {
    if (!taskListKeys.any(replacements.containsKey)) return this;
    return copyWith(
      taskListKeys: {for (final key in taskListKeys) replacements[key] ?? key},
    );
  }

  ScheduleSearchCriteria copyWith({
    ScheduleSearchType? type,
    Set<ScheduleSearchType>? contentTypes,
    ScheduleSearchDate? date,
    ScheduleTaskCompletion? taskCompletion,
    ScheduleTaskDueState? taskDueState,
    String? person,
    String? location,
    DateTime? customStart,
    DateTime? customEnd,
    int? firstWeekday,
    DateTime? referenceDate,
    Set<String>? sourceIds,
    Set<ScheduleTaskListKey>? taskListKeys,
    Set<String>? journalSourceIds,
  }) => ScheduleSearchCriteria(
    type: type ?? this.type,
    contentTypes: contentTypes ?? (type == null ? this.contentTypes : null),
    date: date ?? this.date,
    taskCompletion: taskCompletion ?? this.taskCompletion,
    taskDueState: taskDueState ?? this.taskDueState,
    person: person ?? this.person,
    location: location ?? this.location,
    customStart: customStart ?? this.customStart,
    customEnd: customEnd ?? this.customEnd,
    referenceDate: referenceDate ?? this.referenceDate,
    firstWeekday: firstWeekday ?? this.firstWeekday,
    sourceIds: sourceIds ?? this.sourceIds,
    taskListKeys: taskListKeys ?? this.taskListKeys,
    journalSourceIds: journalSourceIds ?? this.journalSourceIds,
  );

  Object get _values => (
    type,
    date,
    taskCompletion,
    taskDueState,
    person,
    location,
    customStart,
    customEnd,
    referenceDate,
    firstWeekday,
  );
  @override
  bool operator ==(Object other) =>
      other is ScheduleSearchCriteria &&
      _values == other._values &&
      const SetEquality<ScheduleSearchType>().equals(
        contentTypes,
        other.contentTypes,
      ) &&
      const SetEquality<String>().equals(sourceIds, other.sourceIds) &&
      const SetEquality<String>().equals(
        journalSourceIds,
        other.journalSourceIds,
      ) &&
      const SetEquality<ScheduleTaskListKey>().equals(
        taskListKeys,
        other.taskListKeys,
      );
  @override
  int get hashCode => Object.hash(
    _values,
    const SetEquality<ScheduleSearchType>().hash(contentTypes),
    const SetEquality<String>().hash(sourceIds),
    const SetEquality<String>().hash(journalSourceIds),
    const SetEquality<ScheduleTaskListKey>().hash(taskListKeys),
  );
}
