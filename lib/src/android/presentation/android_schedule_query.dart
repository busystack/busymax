import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_bootstrap.dart';
import '../../schedule/schedule_agenda_query.dart';
import '../../schedule/schedule_filters.dart';
import '../../schedule/schedule_query.dart';
import '../../schedule/schedule_range.dart';
import '../../schedule/schedule_search_criteria.dart';
import '../../schedule/schedule_sidebar_sources.dart';
import '../../schedule/schedule_source_visibility.dart';
import '../../schedule/schedule_view_mode.dart';
import 'android_schedule_format.dart';

final androidScheduleItemsProvider = FutureProvider.autoDispose
    .family<
      ScheduleAgendaPage,
      ({
        DateTime anchor,
        ScheduleViewMode mode,
        String query,
        int firstWeekday,
        ScheduleSearchCriteria? search,
        int agendaDays,
        int overdueLimit,
        int noDateLimit,
        DateTime? notificationDate,
      })
    >((ref, key) async {
      final sourceState = ref.watch(calendarSourcesStreamProvider);
      final listState = ref.watch(scheduleTaskListsProvider);
      final sources = sourceState.hasError && sourceState.hasValue
          ? sourceState.requireValue
          : await ref.watch(calendarSourcesStreamProvider.future);
      final lists = listState.hasError && listState.hasValue
          ? listState.requireValue
          : await ref.watch(scheduleTaskListsProvider.future);
      final settings = ref.watch(appSettingsControllerProvider);
      final visibility = ScheduleSourceVisibility.fromSources(
        calendarSources: sources,
        taskLists: lists,
        journals: await ref.watch(scheduleJournalSourcesProvider.future),
        settings: settings,
      );
      if (key.notificationDate case final deadline?) {
        return ref.watch(
          schedulePageProvider(
            ScheduleQuery(
              ScheduleRange.day(deadline),
              ScheduleFilters(
                includeCalendarEvents: false,
                notificationDeadline: deadline,
              ),
            ),
          ).future,
        );
      }
      final agenda = key.search == null && key.mode == ScheduleViewMode.agenda;
      final range = agenda
          ? ScheduleRange.days(DateTime.now(), count: key.agendaDays)
          : key.search?.range ??
                androidRangeFor(
                  key.anchor,
                  key.mode,
                  firstWeekday: key.firstWeekday,
                );
      final filters =
          (key.search == null
              ? null
              : visibility.maskSearch(key.search!).filters(key.query)) ??
          ScheduleFilters(
            query: key.query,
            sourceIds: visibility.visibleCalendarSourceIds,
            taskListKeys: visibility.visibleTaskListKeys,
            journalSourceIds: visibility.visibleJournalSourceIds,
            sourceFilterActive: true,
            taskListFilterActive: true,
            journalSourceFilterActive: true,
            includeJournals: true,
            taskCompletion: ScheduleTaskCompletion.all,
            showNoDateTasks: false,
          );
      return ref.watch(
        schedulePageProvider(
          ScheduleQuery(
            range,
            filters,
            agenda: agenda
                ? (overdue: key.overdueLimit, noDate: key.noDateLimit)
                : null,
          ),
        ).future,
      );
    });
