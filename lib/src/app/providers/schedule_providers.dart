import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../db/app_database.dart';
import '../../features/calendar/data/calendar_repository.dart';
import '../../features/sync/cloud_calendar_range_coverage_service.dart';
import '../../features/task_lists/data/task_lists_repository.dart';
import '../../schedule/schedule_agenda_query.dart';
import '../../schedule/schedule_query.dart';
import '../../schedule/schedule_repository.dart';
import 'account_providers.dart';
import 'dav_providers.dart';
import 'repository_providers.dart';
import 'runtime_providers.dart';
import 'sync_providers.dart';
import 'webcal_providers.dart';

/// One invalidation source for all presentations, including background sync.
final scheduleDataRevisionProvider = StreamProvider<int>((ref) async* {
  final changes = ref.watch(scheduleRepositoryProvider).watchChanges();
  var revision = 0;
  yield revision;
  await for (final _ in changes) {
    yield ++revision;
  }
});

final blockedOperationsProvider = StreamProvider.autoDispose<List<PendingOp>>(
  (ref) => ref.watch(databaseProvider).pendingOpsDao.watchAllBlockedOps(),
);

final scheduleCalendarSourcesProvider =
    StreamProvider.autoDispose<List<CalendarSourceEntity>>((ref) {
      final accounts =
          ref.watch(accountsStreamProvider).valueOrNull ?? const [];
      return ref.watch(calendarRepositoryProvider).watchSourcesForAccounts([
        for (final account in accounts) account.id,
      ]);
    });

// The initial stream emission represents the already-loaded revision.
final _scheduleRevision = scheduleDataRevisionProvider.select(
  (state) => state.valueOrNull ?? 0,
);

final schedulePageProvider = FutureProvider.autoDispose
    .family<ScheduleAgendaPage, ScheduleQuery>((ref, query) {
      ref.watch(_scheduleRevision);
      return query.load(ref.watch(scheduleRepositoryProvider));
    });

/// The sidebar, editors and combined schedule observe the same inventory.
/// Drift already tracks both list rows and DAV selection for this account.
final scheduleTaskListsForAccountProvider = StreamProvider.autoDispose
    .family<List<TaskListEntity>, String>(
      (ref, accountId) => ref
          .watch(taskListsRepositoryForAccountProvider(accountId))
          .watchTaskLists(),
    );

final scheduleTaskListsProvider = FutureProvider<List<TaskListEntity>>((
  ref,
) async {
  final accounts = await ref.watch(accountsStreamProvider.future);
  final groups = await Future.wait([
    for (final account in accounts.where((account) => account.isTaskCapable))
      ref.watch(scheduleTaskListsForAccountProvider(account.id).future),
  ]);
  return [for (final group in groups) ...group];
});

final scheduleRepositoryProvider = Provider<ScheduleRepository>((ref) {
  final repository = ScheduleRepository(
    ref.watch(databaseProvider),
    ensureCloudCoverage: (range, filters) => ref
        .read(cloudCalendarRangeCoverageServiceProvider)
        .ensureRange(
          range.start.toUtc(),
          range.end.toUtc(),
          accountIds: filters.accountIds,
          sourceIds: filters.sourceIds,
          sourceFilterActive: filters.sourceFilterActive,
        ),
    ensureProjectionCoverage: (range, filters) async {
      final start = range.start.toUtc();
      final end = range.end.toUtc();
      await Future.wait([
        ref
            .read(webCalSubscriptionServiceProvider)
            .ensureProjectionCoverage(rangeStartUtc: start, rangeEndUtc: end),
        ref
            .read(davProjectionCoverageServiceProvider)
            .ensureProjectionCoverage(
              rangeStartUtc: start,
              rangeEndUtc: end,
              accountIds: filters.accountIds,
              sourceIds: filters.sourceIds,
              sourceFilterActive: filters.sourceFilterActive,
            ),
      ]);
    },
  );
  ref.onDispose(repository.dispose);
  return repository;
});

final cloudCalendarRangeCoverageServiceProvider =
    Provider<CloudCalendarRangeCoverageService>((ref) {
      return CloudCalendarRangeCoverageService(
        database: ref.watch(databaseProvider),
        retrieveMonth: ref.watch(calendarMonthRetrieverProvider),
      );
    });

final calendarVisibilityOperationProvider =
    StreamProvider.family<PendingOp?, String>((ref, id) {
      final db = ref.watch(databaseProvider);
      return (db.select(db.pendingOps)..where(
            (r) =>
                r.calendarSourceId.equals(id) &
                r.operationType.equals('calendar.patch'),
          ))
          .watch()
          .map(
            (rows) => rows.where((r) {
              try {
                return (jsonDecode(r.requestJson) as Map).containsKey('hidden');
              } on Object {
                return false;
              }
            }).firstOrNull,
          );
    });
