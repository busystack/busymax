import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/app_settings.dart';
import '../app/providers/account_providers.dart';
import '../app/providers/dav_providers.dart';
import '../dav/storage/dav_settings_repository.dart';
import '../features/task_lists/data/task_lists_repository.dart';
import '../app/providers/repository_providers.dart';
import '../app/providers/runtime_providers.dart';
import '../app/providers/schedule_providers.dart';
import '../app/providers/webcal_providers.dart';
import '../db/app_database.dart' show DavCollection;
import '../features/accounts/data/accounts_repository.dart';
import '../features/calendar/data/calendar_repository.dart';
import '../journal/journal_repository.dart';
import '../providers/busy_provider.dart';
import 'schedule_filters.dart';
import 'schedule_item.dart';
import 'schedule_range.dart';
import 'schedule_sidebar_order.dart';
import 'schedule_source_visibility.dart';

final scheduleJournalSourcesProvider =
    StreamProvider.autoDispose<List<DavCollection>>(
      (ref) => JournalRepository(ref.watch(databaseProvider)).watchSources(),
    );

String? scheduleAccountSecondaryLabel(AccountEntity account) {
  final secondaryLabel = account.secondaryLabel;
  if (secondaryLabel != null && secondaryLabel.isNotEmpty) {
    return secondaryLabel;
  }
  if (account.provider != BusyProvider.nextcloud && !account.isSubscription) {
    return null;
  }

  final authority = Uri.tryParse(account.authority);
  if (authority == null || authority.host.isEmpty) return null;
  final scheme = authority.scheme.toLowerCase();
  final hasDefaultPort =
      (scheme == 'https' && authority.port == 443) ||
      (scheme == 'http' && authority.port == 80);
  if (!authority.hasPort || hasDefaultPort) return authority.host;
  final host = authority.host.contains(':')
      ? '[${authority.host}]'
      : authority.host;
  return '$host:${authority.port}';
}

final sidebarCalendarSourcesProvider = StreamProvider.autoDispose
    .family<List<CalendarSourceEntity>, String>(
      (ref, accountId) => ref
          .watch(calendarRepositoryProvider)
          .watchSourcesForAccounts([accountId]),
    );

final sidebarSubscriptionSourcesProvider =
    StreamProvider.autoDispose<List<CalendarSourceEntity>>((ref) {
      final accounts =
          ref.watch(accountsStreamProvider).valueOrNull ?? const [];
      return ref.watch(calendarRepositoryProvider).watchSourcesForAccounts([
        for (final account in accounts)
          if (account.isSubscription) account.id,
      ]);
    });

typedef SubscriptionVisibilityChange = Future<void> Function(
  Iterable<({String sourceId, String accountId})> subscriptions, {
  required bool visible,
});

final setSubscriptionVisibilityProvider =
    Provider<SubscriptionVisibilityChange>((ref) {
      final service = ref.watch(webCalSubscriptionServiceProvider);
      final settings = ref.watch(appSettingsControllerProvider.notifier);
      return (subscriptions, {required visible}) async {
        final sources = subscriptions.toList(growable: false);
        await service.setVisibilityForSubscriptions(
          sources.map((source) => source.sourceId),
          visible: visible,
        );
        if (visible) {
          // Earlier desktop builds allowed an account-level hide for WebCal.
          // An explicit Show action clears that legacy gate.
          await settings.setAccountsVisibleInSchedule(
            sources.map((source) => source.accountId),
            visible: true,
          );
        }
      };
    });

/// The first projection supplies the existing sidebar position. The collection
/// ID stays canonical even if a projection is disabled.
typedef DavSidebarCollection = ({
  DavCollectionSettingsEntity collection,
  SidebarOrderSection section,
  String itemId,
  bool visible,
});

Map<String, DavSidebarCollection> mixedDavSidebarCollections({
  required Iterable<DavCollectionSettingsEntity> collections,
  required Iterable<CalendarSourceEntity> calendars,
  required Iterable<TaskListEntity> taskLists,
  required Iterable<DavCollection> journals,
  required AppSettings settings,
}) => {
  for (final collection in collections)
    if ([
          collection.supportsEvents,
          collection.supportsTasks,
          collection.supportsJournals,
        ].where((supported) => supported).length >
        1)
      collection.id: _mixedDavSidebarCollection(
        collection,
        calendars,
        taskLists,
        journals,
        settings,
      ),
};

DavSidebarCollection _mixedDavSidebarCollection(
  DavCollectionSettingsEntity collection,
  Iterable<CalendarSourceEntity> calendars,
  Iterable<TaskListEntity> taskLists,
  Iterable<DavCollection> journals,
  AppSettings settings,
) {
  final calendar = calendars
      .where((source) => source.davCollectionId == collection.id)
      .firstOrNull;
  final tasks = taskLists
      .where((list) => list.davCollectionId == collection.id)
      .firstOrNull;
  final journal = journals
      .where((source) => source.id == collection.id)
      .firstOrNull;
  final (section, itemId) = switch ((calendar, tasks)) {
    (final calendar?, _) => (SidebarOrderSection.calendars, calendar.id),
    (_, final tasks?) => (SidebarOrderSection.taskLists, tasks.id),
    _ => (SidebarOrderSection.journals, collection.id),
  };
  return (
    collection: collection,
    section: section,
    itemId: itemId,
    visible:
        calendar?.selected == true ||
        (tasks != null &&
            settings.isTaskListVisibleInSchedule(tasks.accountId, tasks.id)) ||
        journal?.journalsSelected == true,
  );
}

typedef DavSidebarVisibilityChange = Future<void> Function(
  DavCollectionSettingsEntity collection,
  bool visible,
);

final setDavSidebarVisibilityProvider = Provider<DavSidebarVisibilityChange>((
  ref,
) {
  final dav = ref.watch(davSettingsRepositoryProvider);
  final settings = ref.watch(appSettingsControllerProvider.notifier);
  final database = ref.watch(databaseProvider);
  return (collection, visible) async {
    await dav.setAllContentSelected(collection.id, visible);
    if (visible && collection.supportsTasks) {
      final lists = await database.taskListsDao.listTaskLists(
        collection.accountId,
      );
      for (final list in lists) {
        if (list.davCollectionId == collection.id) {
          await settings.setTaskListVisibleInSchedule(
            accountId: list.accountId,
            taskListId: list.id,
            visible: true,
          );
        }
      }
    }
  };
});

/// Calendar sources that belong in a desktop schedule sidebar.
///
/// Provider-hidden sources remain cached so they can reappear if the provider
/// makes them visible again, but they are not actionable schedule sources and
/// must not be presented as locally togglable rows.
List<CalendarSourceEntity> calendarSourcesShownInSidebar(
  Iterable<CalendarSourceEntity> sources, {
  String? accountId,
}) => [
  for (final source in sources)
    if ((accountId == null || source.accountId == accountId) &&
        isScheduleCalendarAvailable(source))
      source,
];

/// Kept alive by the sidebar, independently of expanded or visible rows.
final sidebarOrderRegistrationProvider = Provider.autoDispose<void>((ref) {
  final controller = ref.watch(appSettingsControllerProvider.notifier);
  final accounts = ref.watch(accountsStreamProvider);
  ref.listen(accountsStreamProvider, (_, snapshot) {
    if (snapshot case AsyncData(value: final items)) {
      unawaited(
        controller.registerSidebarIds(
          SidebarOrderSection.accounts,
          items.map((account) => account.id),
        ),
      );
    }
  }, fireImmediately: true);
  for (final account in accounts.valueOrNull ?? const []) {
    ref.listen(sidebarCalendarSourcesProvider(account.id), (_, snapshot) {
      if (snapshot case AsyncData(value: final items)) {
        unawaited(
          controller.registerSidebarIds(
            SidebarOrderSection.calendars,
            items.map((source) => source.id),
            accountId: account.id,
          ),
        );
      }
    }, fireImmediately: true);
    if (!account.isSubscription) {
      ref.listen(scheduleTaskListsForAccountProvider(account.id), (
        _,
        snapshot,
      ) {
        if (snapshot case AsyncData(value: final items)) {
          unawaited(
            controller.registerSidebarIds(
              SidebarOrderSection.taskLists,
              items.map((list) => list.id),
              accountId: account.id,
            ),
          );
        }
      }, fireImmediately: true);
    }
  }
  ref.listen(sidebarSubscriptionSourcesProvider, (_, snapshot) {
    if (snapshot case AsyncData(value: final items)) {
      unawaited(
        controller.registerSidebarIds(
          SidebarOrderSection.subscriptions,
          items.map((source) => source.id),
        ),
      );
    }
  }, fireImmediately: true);
});

// A mini-calendar always draws six weeks, independently of full Month's
// actual week count. Fetch precisely the dates that its markers represent.
final scheduleMiniCalendarItemsProvider = FutureProvider.autoDispose
    .family<List<ScheduleItem>, ({DateTime month, int firstWeekday})>((
      ref,
      key,
    ) async {
      ref.watch(scheduleDataRevisionProvider);
      final sources = await ref.watch(calendarSourcesStreamProvider.future);
      final lists = await ref.watch(scheduleTaskListsProvider.future);
      final visibility = ScheduleSourceVisibility.fromSources(
        calendarSources: sources,
        taskLists: lists,
        journals: await ref.watch(scheduleJournalSourcesProvider.future),
        settings: ref.watch(appSettingsControllerProvider),
      );
      final start = ScheduleRange.month(
        key.month,
        firstWeekday: key.firstWeekday,
      ).start;
      return ref
          .watch(scheduleRepositoryProvider)
          .listItems(
            range: ScheduleRange.days(start, count: 42),
            filters: ScheduleFilters(
              sourceIds: visibility.visibleCalendarSourceIds,
              taskListKeys: visibility.visibleTaskListKeys,
              journalSourceIds: visibility.visibleJournalSourceIds,
              sourceFilterActive: true,
              taskListFilterActive: true,
              journalSourceFilterActive: true,
              includeJournals: true,
              taskCompletion: ScheduleTaskCompletion.all,
              showNoDateTasks: false,
            ),
          );
    });
