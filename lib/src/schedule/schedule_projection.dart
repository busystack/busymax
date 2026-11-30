import 'package:busymax/src/ui/common/flutter_material.dart';

import 'package:busymax/src/providers/busy_provider.dart';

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

  static String sourceLabelForScheduleItem(ScheduleItem item) {
    if (item is JournalScheduleItem) {
      return _cleanLabel(item.sourceName) ?? 'Journals';
    }
    if (item is CalendarScheduleItem) {
      return _cleanLabel(item.sourceName) ?? 'Calendar';
    }
    if (item is TaskScheduleItem) {
      final listName = _cleanLabel(item.sourceName) ?? 'Tasks';
      return switch (item.provider) {
        BusyProvider.google => _dedupeProvider('Google Tasks', listName),
        BusyProvider.microsoft => _dedupeProvider('Microsoft To Do', listName),
        BusyProvider.appleICloud => _dedupeProvider('Apple iCloud', listName),
        BusyProvider.nextcloud => _dedupeProvider('Nextcloud Tasks', listName),
        BusyProvider.caldav => _dedupeProvider('CalDAV', listName),
        BusyProvider.webCal => listName,
      };
    }
    return 'BusyMax';
  }

  static Color colorForItem(ScheduleItem item, Brightness brightness) {
    if (item is JournalScheduleItem) {
      return sourceColor(item.sourceId, item.colorHex, brightness);
    }
    if (item is CalendarScheduleItem) {
      return sourceColor(item.sourceId, item.colorHex, brightness);
    }
    if (item is TaskScheduleItem && item.completed) {
      return brightness == Brightness.dark
          ? const Color(0xff949494)
          : const Color(0xff808080);
    }
    return brightness == Brightness.dark
        ? const Color(0xffc8c8c8)
        : const Color(0xff6b6b6b);
  }

  static Color sourceColor(
    String id,
    String? colorHex,
    Brightness brightness,
  ) => _colorFromHex(colorHex) ?? deterministicSourceColor(id, brightness);

  static Color deterministicSourceColor(String seed, Brightness brightness) {
    const lightPalette = <Color>[
      Color(0xff7b5f1c),
      Color(0xff5e7f3f),
      Color(0xff8f4e5b),
      Color(0xff7d6d8f),
      Color(0xff8a633e),
      Color(0xff6f7041),
      Color(0xff855c50),
      Color(0xff707070),
    ];
    const darkPalette = <Color>[
      Color(0xffd4b35f),
      Color(0xffa3c57a),
      Color(0xffd8999f),
      Color(0xffc5afd5),
      Color(0xffd3a87b),
      Color(0xffb4bd72),
      Color(0xffd28f75),
      Color(0xffc8c8c8),
    ];
    final palette = brightness == Brightness.dark ? darkPalette : lightPalette;
    return palette[seed.hashCode.abs() % palette.length];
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

Color? _colorFromHex(String? value) {
  if (value == null) {
    return null;
  }
  final normalized = value.trim().replaceFirst('#', '');
  if (normalized.length != 6) {
    return null;
  }
  final parsed = int.tryParse(normalized, radix: 16);
  return parsed == null ? null : Color(0xff000000 | parsed);
}

String? _cleanLabel(String? label) {
  final value = label?.trim();
  if (value == null || value.isEmpty) {
    return null;
  }
  final lower = value.toLowerCase();
  if (lower.startsWith('google-') ||
      lower.startsWith('microsoft-') ||
      lower.startsWith('local-') ||
      lower.contains('@generated')) {
    return null;
  }
  return value;
}

String _dedupeProvider(String provider, String listName) {
  final lowerProvider = provider.toLowerCase();
  final lowerList = listName.toLowerCase();
  if (lowerList == lowerProvider ||
      lowerList == 'google' ||
      lowerList == 'microsoft') {
    return provider;
  }
  return '$provider · $listName';
}
