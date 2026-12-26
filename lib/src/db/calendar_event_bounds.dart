import 'package:drift/drift.dart';

/// Keep the expressions identical in the SQLite index and the Drift query.
/// The stored ISO prefixes are wall dates, including for floating and custom
/// VTIMEZONE values. Unknown formats need the regular Dart projection.
const _start =
    'CASE WHEN all_day THEN coalesce(start_date, start_date_time) '
    'ELSE start_date_time END';
const _end =
    'CASE WHEN all_day THEN coalesce(end_date, end_date_time) '
    'ELSE end_date_time END';
const _isoDay = "'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*'";
const _firstDay =
    'CASE WHEN ($_start) GLOB $_isoDay '
    "THEN substr(($_start), 1, 10) ELSE '' END";
const _lastDay =
    'CASE WHEN ($_start) GLOB $_isoDay '
    'AND coalesce(($_end), ($_start)) GLOB $_isoDay '
    "THEN substr(coalesce(($_end), ($_start)), 1, 10) ELSE '9999-12-31' END";

const calendarEventBoundsIndex =
    'CREATE INDEX IF NOT EXISTS idx_calendar_events_schedule '
    'ON calendar_events(account_id, is_deleted, is_cancelled, ($_lastDay), ($_firstDay))';

/// A UTC day and the corresponding provider wall day can differ by a day.
/// Retain those boundary dates, then check exact, half-open intervals in Dart.
Expression<bool> calendarEventCandidates(DateTime start, DateTime end) {
  final first = start.toUtc().subtract(const Duration(days: 1));
  final last = end.toUtc().add(const Duration(days: 1));
  if (first.year < 1 || last.year > 9999) return const Constant(true);
  String day(DateTime date) => date.toIso8601String().substring(0, 10);
  return const CustomExpression<String>('($_lastDay)')
          .isBiggerOrEqualValue(day(first)) &
      const CustomExpression<String>('($_firstDay)')
          .isSmallerOrEqualValue(day(last));
}
