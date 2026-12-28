import 'package:busymax/src/features/tasks/domain/task_capabilities.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/notifications/due_today_notification_scheduler.dart';
import '../../features/sync/sync_request.dart';
import '../../features/tray/data/tray_presentation_service.dart';
import '../app_settings.dart';
import 'account_providers.dart';
import 'dav_providers.dart';
import 'notification_providers.dart';
import 'repository_providers.dart';
import 'runtime_providers.dart';
import 'schedule_providers.dart';
import 'sync_providers.dart';

final trayPresentationServiceProvider =
    Provider<BusyMaxTrayPresentationService>((ref) {
      return BusyMaxTrayPresentationService(
        accountsRepository: ref.watch(accountsRepositoryProvider),
        calendarRepository: ref.watch(calendarRepositoryProvider),
        scheduleRepository: ref.watch(scheduleRepositoryProvider),
        listTaskLists: (account) => ref
            .read(taskListsRepositoryForAccountProvider(account.id))
            .listTaskLists(),
        canCreateTask: (account, taskList) async {
          if (account.provider == BusyProvider.google ||
              account.provider == BusyProvider.microsoft) {
            return adapterDefaultTaskCapabilities(account.provider)
                .canCreateTasks;
          }
          if (!account.provider.isDav) return false;
          final capabilities = await ref.read(
            davTaskCollectionCapabilitiesProvider((
              accountId: account.id,
              taskListId: taskList.id,
            )).future,
          );
          return capabilities?.canCreateTasks == true;
        },
        settings: () => ref.read(appSettingsControllerProvider),
        connectivity: () =>
            ref.read(networkConnectivityMonitorProvider).availability,
        synchronizationRunning: () =>
            ref.read(accountSyncActivityProvider).anyRunning,
        accountHasSyncIssues: (id) =>
            ref.read(accountSyncActivityProvider).accountNeedsAttention(id),
        accountRefreshTimes: () async {
          final database = ref.read(databaseProvider);
          final rows = await (database.select(
            database.domainSyncSchedules,
          )..where((row) => row.domain.equals(accountRefreshHistoryKey))).get();
          return {
            for (final row in rows)
              if (DateTime.tryParse(row.lastSuccessfulPullUtc ?? '')
                  case final time?)
                row.accountId: time,
          };
        },
      );
    });

final dueTodayNotificationProvider = Provider<DueTodayNotificationScheduler>((
  ref,
) {
  final scheduler = DueTodayNotificationScheduler(
    database: ref.watch(databaseProvider),
    settings: () => ref.read(appSettingsControllerProvider),
    notifications: () => ref.read(desktopNotificationServiceProvider),
    markNotified: (date) => ref
        .read(appSettingsControllerProvider.notifier)
        .markDueTodayNotified(date),
    syncBlocksDelivery: ref.read(accountSyncCoordinatorProvider).blocksDueToday,
    accountSyncChanges: ref.read(accountSyncCoordinatorProvider).runningChanges,
  );
  ref.listen(
    appSettingsControllerProvider,
    (_, _) => scheduler.inputsChanged(),
  );
  ref.listen(activeAccountProvider, (_, _) => scheduler.inputsChanged());
  scheduler.start();
  ref.onDispose(scheduler.stop);
  return scheduler;
});
