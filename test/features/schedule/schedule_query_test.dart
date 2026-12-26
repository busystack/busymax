import 'package:busymax/src/schedule/schedule_filters.dart';
import 'package:busymax/src/schedule/schedule_query.dart';
import 'package:busymax/src/schedule/schedule_range.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final day = DateTime(2026, 2, 10);
  final range = ScheduleRange.day(day);
  const first = ScheduleTaskListKey(accountId: 'a', taskListId: 'list');
  const second = ScheduleTaskListKey(accountId: 'b', taskListId: 'list');

  test('equal selections share a key regardless of insertion order', () {
    final ids = {'home', 'work'};
    final query = ScheduleQuery(
      range,
      ScheduleFilters(sourceIds: ids, taskListKeys: {first, second}),
    );
    final cache = {query: 'loaded'};
    ids.clear();
    final same = ScheduleQuery(
      ScheduleRange.day(day),
      ScheduleFilters(
        sourceIds: {'work', 'home'},
        taskListKeys: {second, first},
      ),
    );
    expect(cache[same], 'loaded');
    expect(query.filters.sourceIds, {'work', 'home'});
  });

  test('scope, search, date, and pagination select distinct reads', () {
    const filters = ScheduleFilters();
    final queries = [
      ScheduleQuery(range, filters),
      ScheduleQuery(range, const ScheduleFilters(sourceFilterActive: true)),
      ScheduleQuery(range, const ScheduleFilters(accountIds: {'a'})),
      ScheduleQuery(range, const ScheduleFilters(sourceIds: {'a,b'})),
      ScheduleQuery(range, const ScheduleFilters(sourceIds: {'a', 'b'})),
      ScheduleQuery(range, const ScheduleFilters(journalSourceIds: {'a'})),
      ScheduleQuery(range, ScheduleFilters(taskListKeys: {first})),
      ScheduleQuery(range, ScheduleFilters(taskListKeys: {second})),
      ScheduleQuery(range, const ScheduleFilters(query: 'work')),
      ScheduleQuery(range, ScheduleFilters(notificationDeadline: day)),
      ScheduleQuery(ScheduleRange.days(day, count: 2), filters),
      ScheduleQuery(range, filters, agenda: (overdue: 8, noDate: 8)),
      ScheduleQuery(range, filters, agenda: (overdue: 16, noDate: 8)),
      ScheduleQuery(range, filters, agenda: (overdue: 8, noDate: 16)),
    ];
    expect(queries.toSet(), hasLength(queries.length));
  });
}
