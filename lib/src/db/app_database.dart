import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../dav/dav_errors.dart';
import '../dav/ical/ical_document.dart';
import '../dav/ical/ical_recurrence.dart';
import '../dav/ical/ical_semantics.dart';
import '../dav/ical/journal_search_text.dart';
import '../features/maps/domain/geographic_point.dart';
import 'calendar_event_bounds.dart';
import 'native_database_connection.dart';
import 'tables.dart';

part 'app_database.g.dart';
part 'migrations.dart';
part 'location_migration.dart';
part 'journal_migration.dart';
part 'dav_projection_rows.dart';
part 'daos/pending_ops_dao.dart';
part 'daos/sync_runs_dao.dart';
part 'daos/task_lists_dao.dart';
part 'daos/tasks_dao.dart';

@DriftDatabase(
  tables: [
    Accounts,
    OAuthTransitionAccounts,
    AccountAuthorizations,
    AuthorizationCommits,
    AuthorizationGenerations,
    DomainSyncSchedules,
    DavAccountServices,
    DavCollectionCreations,
    DavCollectionCreationAcknowledgments,
    DavCollections,
    DavObjects,
    DavObjectComponents,
    DavJournalEntries,
    DavJournalDrafts,
    DavConflictSnapshots,
    TaskLists,
    Tasks,
    PendingOps,
    SyncRuns,
    CalendarSources,
    CalendarEvents,
    IcalImportReceipts,
    CreationReceipts,
    WebCalSubscriptions,
    CalendarEventAttendees,
    CalendarEventReminders,
    SyncCursors,
    CalendarColors,
    ScheduleItemOverrides,
    NotificationSchedule,
    AndroidNotificationMappings,
    AndroidDailySummarySchedules,
    NotificationIssues,
    DailySummaryHistory,
    LocationResolutions,
  ],
  daos: [TaskListsDao, TasksDao, PendingOpsDao, SyncRunsDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor, {this.notificationSynchronization});

  /// Lock order on Android: account/authorization lease, notification gate,
  /// then a SQLite transaction. Callers finish data transactions before asking
  /// for a notification rebuild. Other platforms retain their existing path.
  final Future<T> Function<T>(Future<T> Function())?
  notificationSynchronization;

  Future<T> synchronizeNotifications<T>(Future<T> Function() operation) =>
      notificationSynchronization?.call<T>(operation) ?? operation();

  factory AppDatabase.open({
    Future<T> Function<T>(Future<T> Function())? notificationSynchronization,
  }) => AppDatabase(
    openBusyMaxDatabase(),
    notificationSynchronization: notificationSynchronization,
  );

  factory AppDatabase.memoryForTests({QueryInterceptor? interceptor}) {
    final memory = NativeDatabase.memory(setup: configureBusyMaxDatabase);
    return AppDatabase(
      DatabaseConnection(
        interceptor == null ? memory : memory.interceptWith(interceptor),
        closeStreamsSynchronously: true,
      ),
    );
  }

  bool _hasTaskTitleKeys = false;

  Expression<Object> get taskTitleOrder =>
      _hasTaskTitleKeys ? tasks.titleSortKey : tasks.title.lower();

  Expression<bool> get taskTitleNeedsProjection {
    if (_hasTaskTitleKeys) return tasks.titleSortKey.isNull();
    // Plain Drift executors lack our native key function. SQLite lower()
    // still orders BMP titles exactly if no further case mapping is needed.
    return tasks.title.lower().regexp(
      r'[\p{Changes_When_Lowercased}\u{10000}-\u{10FFFF}\x00]',
      unicode: true,
    );
  }

  @override
  int get schemaVersion => latestSchemaVersion;

  @override
  MigrationStrategy get migration => busyMaxMigrationStrategy(this);
}

LazyDatabase openBusyMaxDatabase() {
  return LazyDatabase(() async {
    final dir = await getApplicationSupportDirectory();
    final file = File(p.join(dir.path, 'busymax.sqlite'));
    return openNativeDatabase(file, android: Platform.isAndroid);
  });
}
