import 'schedule_agenda_query.dart';
import 'schedule_filters.dart';
import 'schedule_range.dart';
import 'schedule_repository.dart';

/// The inputs that affect a local read, independent of view and platform.
final class ScheduleQuery {
  ScheduleQuery(this.range, ScheduleFilters filters, {this.agenda})
    : filters = filters.snapshot();

  final ScheduleRange range;
  final ScheduleFilters filters;
  final ({int overdue, int noDate})? agenda;

  @override
  bool operator ==(Object other) =>
      other is ScheduleQuery &&
      other.range.start == range.start &&
      other.range.end == range.end &&
      other.filters == filters &&
      other.agenda == agenda;

  @override
  int get hashCode => Object.hash(range.start, range.end, filters, agenda);

  Future<ScheduleAgendaPage> load(ScheduleRepository repository) async {
    if (filters.notificationDeadline != null) {
      return ScheduleAgendaPage(
        items: await repository.listAllTasks(filters: filters),
      );
    }
    if (agenda case final limits?) {
      return queryScheduleAgenda(
        repository,
        range: range,
        sourceIds: filters.sourceIds,
        taskListKeys: filters.taskListKeys,
        journalSourceIds: filters.journalSourceIds,
        accountIds: filters.accountIds,
        includeEvents: filters.includeCalendarEvents,
        includeTasks: filters.includeTasks,
        includeJournals: filters.includeJournals,
        overdueLimit: limits.overdue,
        noDateLimit: limits.noDate,
      );
    }
    return ScheduleAgendaPage(
      items: await repository.listItems(range: range, filters: filters),
    );
  }
}
