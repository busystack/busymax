import 'schedule_item.dart';
import 'schedule_range.dart';
import 'schedule_scope.dart';
import 'schedule_sorting.dart';

class ScheduleProjection {
  const ScheduleProjection._();

  static List<ScheduleItem> filterByScope(
    List<ScheduleItem> items,
    ScheduleScope scope,
  ) {
    final filtered = switch (scope) {
      ScheduleScope.events =>
        items
            .where((item) => item.kind == ScheduleItemKind.calendarEvent)
            .toList(),
      ScheduleScope.tasks =>
        items.where((item) => item.kind == ScheduleItemKind.task).toList(),
      ScheduleScope.all ||
      ScheduleScope.today ||
      ScheduleScope.upcoming => List<ScheduleItem>.of(items),
    };
    filtered.sort(compareScheduleItems);
    return arrangeHierarchy(filtered);
  }

  static List<ScheduleItem> itemsForDay(
    List<ScheduleItem> items,
    DateTime day,
  ) {
    final range = ScheduleRange.day(day);
    final matches = items.where((item) => intersects(item, range)).toList();
    matches.sort(compareScheduleItems);
    return arrangeHierarchy(matches);
  }

  static Map<DateTime, List<ScheduleItem>> groupByDay(
    List<ScheduleItem> items, {
    ScheduleRange? visibleRange,
    bool repeatCalendarEvents = false,
  }) {
    final groups = <DateTime, List<ScheduleItem>>{};
    for (final item in items) {
      final start = item.start;
      if (start == null) {
        continue;
      }
      var key = day(start);
      if (item is CalendarScheduleItem && visibleRange != null) {
        if (!intersects(item, visibleRange)) continue;
        final firstVisibleDay = day(visibleRange.start);
        if (key.isBefore(firstVisibleDay)) key = firstVisibleDay;
        if (repeatCalendarEvents) {
          final end = item.end ?? start.add(const Duration(minutes: 1));
          while (key.isBefore(visibleRange.end) && key.isBefore(end)) {
            groups.putIfAbsent(key, () => <ScheduleItem>[]).add(item);
            key = DateTime(key.year, key.month, key.day + 1);
          }
          continue;
        }
      }
      groups.putIfAbsent(key, () => <ScheduleItem>[]).add(item);
    }
    for (final key in groups.keys.toList()) {
      groups[key]!.sort(compareScheduleItems);
      groups[key] = arrangeHierarchy(groups[key]!);
    }
    return groups;
  }

  static List<ScheduleItem> noDateTasks(List<ScheduleItem> items) {
    final result = items
        .where(
          (item) => item.kind == ScheduleItemKind.task && item.start == null,
        )
        .toList();
    result.sort(compareScheduleItems);
    return arrangeHierarchy(result);
  }

  static List<T> arrangeHierarchy<T extends ScheduleItem>(List<T> items) {
    if (items.length < 2) return List<T>.of(items);
    final tasks = <String, TaskScheduleItem>{};
    for (final item in items) {
      if (item is TaskScheduleItem) {
        tasks[_taskHierarchyKey(item)] = item;
      }
    }
    if (tasks.isEmpty) return List<T>.of(items);

    final children = <String, List<TaskScheduleItem>>{};
    for (final task in tasks.values) {
      final parentId = task.parentId;
      if (parentId == null) continue;
      final parentKey = _taskHierarchyKeyFor(
        accountId: task.accountId,
        sourceId: task.sourceId,
        taskId: parentId,
      );
      if (!tasks.containsKey(parentKey)) continue;
      children.putIfAbsent(parentKey, () => []).add(task);
    }

    final result = <T>[];
    final emitted = <String>{};
    void emitTask(TaskScheduleItem task, Set<String> ancestors) {
      final key = _taskHierarchyKey(task);
      if (!emitted.add(key)) return;
      result.add(task as T);
      if (!ancestors.add(key)) return;
      for (final child in children[key] ?? const <TaskScheduleItem>[]) {
        emitTask(child, ancestors);
      }
      ancestors.remove(key);
    }

    for (final item in items) {
      if (item is! TaskScheduleItem) {
        result.add(item);
        continue;
      }
      final parentId = item.parentId;
      final parentIsPresent =
          parentId != null &&
          tasks.containsKey(
            _taskHierarchyKeyFor(
              accountId: item.accountId,
              sourceId: item.sourceId,
              taskId: parentId,
            ),
          );
      if (!parentIsPresent) emitTask(item, <String>{});
    }
    for (final task in tasks.values) {
      emitTask(task, <String>{});
    }
    return result;
  }

  static bool intersects(ScheduleItem item, ScheduleRange range) {
    final start = item.start;
    if (item is JournalScheduleItem) {
      if (start == null) return false;
      if (!item.allDay) return range.contains(start);
      return start.isBefore(range.end) &&
          DateTime(start.year, start.month, start.day + 1).isAfter(range.start);
    }
    if (start == null) {
      return true;
    }
    final end = item.end ?? start.add(const Duration(minutes: 1));
    return end.isAfter(range.start) && start.isBefore(range.end);
  }

  static DateTime day(DateTime value) {
    return DateTime(value.year, value.month, value.day);
  }
}

String _taskHierarchyKey(TaskScheduleItem task) => _taskHierarchyKeyFor(
  accountId: task.accountId,
  sourceId: task.sourceId,
  taskId: task.id,
);

String _taskHierarchyKeyFor({
  required String accountId,
  required String sourceId,
  required String taskId,
}) => '$accountId\u0000$sourceId\u0000$taskId';
