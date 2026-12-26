import 'package:busymax/src/ui/common/flutter_material.dart';

import '../../calendar_providers/calendar_colors.dart';
import '../../features/calendar/data/calendar_repository.dart';
import '../../features/calendar/domain/event_editor_draft.dart';
import '../../l10n/l10n.dart';
import '../../l10n/localized_formatters.dart';
import '../../l10n/week_preferences_scope.dart';
import '../../ui/common/schedule/schedule_item_style.dart';
import '../../schedule/schedule_range.dart';
import '../../schedule/schedule_view_mode.dart';

ScheduleRange androidRangeFor(
  DateTime anchor,
  ScheduleViewMode mode, {
  required int firstWeekday,
}) => switch (mode) {
  ScheduleViewMode.day => ScheduleRange.day(anchor),
  ScheduleViewMode.week => ScheduleRange.week(
    anchor,
    firstWeekday: firstWeekday,
  ),
  ScheduleViewMode.month => androidMonthGridRange(
    anchor,
    firstWeekday: firstWeekday,
  ),
  ScheduleViewMode.year => androidYearGridRange(
    anchor,
    firstWeekday: firstWeekday,
  ),
  ScheduleViewMode.agenda => ScheduleRange.days(DateTime.now(), count: 30),
};

/// Full Month renders only the civil weeks required by that month.
ScheduleRange androidMonthGridRange(
  DateTime month, {
  required int firstWeekday,
}) => ScheduleRange.month(month, firstWeekday: firstWeekday);

/// Covers every leading and trailing date drawn by all twelve year miniatures.
ScheduleRange androidYearGridRange(DateTime year, {required int firstWeekday}) {
  final january = androidMonthGridRange(
    DateTime(year.year),
    firstWeekday: firstWeekday,
  );
  final december = androidMonthGridRange(
    DateTime(year.year, DateTime.december),
    firstWeekday: firstWeekday,
  );
  return ScheduleRange(
    start: january.start,
    end: DateTime(
      december.start.year,
      december.start.month,
      december.start.day + 42,
    ),
  );
}

String androidPeriodLabel(
  BuildContext context,
  DateTime date,
  ScheduleViewMode mode,
) => localizedScheduleHeading(
  Localizations.localeOf(context).toLanguageTag(),
  mode,
  ScheduleRange.week(date, firstWeekday: androidFirstWeekday(context)),
  date,
  agendaLabel: context.l10n.viewAgenda,
);

String androidModeLabel(BuildContext context, ScheduleViewMode mode) =>
    switch (mode) {
      ScheduleViewMode.day => context.l10n.viewDay,
      ScheduleViewMode.week => context.l10n.viewWeek,
      ScheduleViewMode.month => context.l10n.viewMonth,
      ScheduleViewMode.year => context.l10n.viewYear,
      ScheduleViewMode.agenda => context.l10n.viewAgenda,
    };

int androidFirstWeekday(BuildContext context) {
  return BusyMaxWeekPreferencesScope.firstWeekdayOf(context);
}

Color androidSourceColor(CalendarSourceEntity source, Brightness brightness) {
  final color = calendarSourceBackgroundColorHex(
    provider: source.provider,
    colorId: source.colorId,
    backgroundColor: source.backgroundColor,
  );
  final value = int.tryParse((color ?? '').replaceFirst('#', ''), radix: 16);
  return value == null
      ? ScheduleItemStyle.deterministicSourceColor(source.id, brightness)
      : Color(0xff000000 | value);
}

String androidScopeLabel(
  BuildContext context,
  RecurringEventMutationScope scope,
) => switch (scope) {
  RecurringEventMutationScope.entireSeries => context.l10n.entireSeries,
  RecurringEventMutationScope.singleOccurrence => context.l10n.singleOccurrence,
  RecurringEventMutationScope.thisAndFuture =>
    context.l10n.thisAndFollowingEvents,
};
