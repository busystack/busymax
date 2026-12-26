import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/calendar/data/calendar_collection_creation_service.dart';
import '../../features/calendar/data/calendar_repository.dart';
import '../../features/calendar/data/microsoft_shared_calendar_service.dart';
import '../../features/notifications/notification_schedule_service.dart';
import '../../features/task_lists/data/task_lists_repository.dart';
import '../../features/tasks/data/tasks_repository.dart';
import '../../ical/ical_import_service.dart';
import '../../microsoft_todo/oauth/microsoft_oauth_service.dart';
import 'account_providers.dart';
import 'cloud_client_providers.dart';
import 'dav_providers.dart';
import 'notification_providers.dart';
import 'runtime_providers.dart';
import 'sync_providers.dart';

final calendarRepositoryProvider = Provider<CalendarRepository>((ref) {
  return CalendarRepository(
    database: ref.watch(databaseProvider),
    localTimeZone: ref.watch(localTimeZoneProvider),
    nextcloudCollections: (accountId) =>
        ref.read(nextcloudCollectionServiceProvider(accountId)),
    genericCollections: (accountId) =>
        ref.read(davCollectionAdministrationProvider(accountId)),
    onNotificationScheduleChanged: () =>
        ref.read(notificationReconcilerProvider).reconcile(),
  );
});

final microsoftSharedCalendarServiceProvider =
    Provider<MicrosoftSharedCalendarService>((ref) {
      final gateway = ref.read(applicationMicrosoftOAuthServiceProvider);
      if (gateway is! MicrosoftSharedCalendarAuthorization) {
        throw StateError(
          'Microsoft shared-calendar authorization is unavailable.',
        );
      }
      return MicrosoftSharedCalendarService(
        authorization: gateway as MicrosoftSharedCalendarAuthorization,
        clientForAccount: (accountId) =>
            ref.read(microsoftCalendarApiClientForAccountProvider(accountId)),
        repository: ref.read(calendarRepositoryProvider),
        retrieveMonth: ref.watch(calendarMonthRetrieverProvider),
        now: DateTime.now,
      );
    });

final calendarSourcesStreamProvider =
    StreamProvider<List<CalendarSourceEntity>>((ref) {
      final accounts =
          ref.watch(accountManagementStreamProvider).valueOrNull ?? const [];
      return ref.watch(calendarRepositoryProvider).watchSourcesForAccounts([
        for (final account in accounts)
          if (account.calendarsEnabled) account.id,
      ]);
    });

final icalImportServiceProvider = Provider<IcalImportService>((ref) {
  return IcalImportService(
    database: ref.watch(databaseProvider),
    calendarRepository: ref.watch(calendarRepositoryProvider),
    onNativeImported: (accountId) async {
      try {
        await NotificationScheduleService(database: ref.read(databaseProvider))
            .rebuildUpcomingNotifications(accountId);
        await ref.read(notificationReconcilerProvider).reconcile();
      } finally {
        ref
            .read(
              pendingCalendarMutationSyncRequesterForAccountProvider(accountId),
            )
            .request();
      }
    },
  );
});

final calendarCollectionCreationServiceProvider =
    Provider<CalendarCollectionCreator>((ref) {
      return CalendarCollectionCreationService(
        accountsRepository: ref.watch(accountsRepositoryProvider),
        calendarRepository: ref.watch(calendarRepositoryProvider),
        davClientForAccount: (accountId) => ref.read(
          davCalendarCollectionMutationClientForAccountProvider(accountId),
        ),
        requestCloudSynchronization: (accountId) => ref
            .read(
              pendingCalendarMutationSyncRequesterForAccountProvider(accountId),
            )
            .request(),
      );
    });

final taskListsRepositoryForAccountProvider =
    Provider.family<TaskListsRepository, String>((ref, accountId) {
      return TaskListsRepository(
        database: ref.watch(databaseProvider),
        accountId: accountId,
        apiClient: ref.watch(taskRemoteApiClientForAccountProvider(accountId)),
        davMutationClient: ref.watch(
          davTaskListMutationClientForAccountProvider(accountId),
        ),
        onMutationQueued: ref
            .watch(pendingMutationSyncRequesterForAccountProvider(accountId))
            .request,
        onNotificationScheduleChanged: () =>
            ref.read(notificationReconcilerProvider).reconcile(),
      );
    });

final tasksRepositoryForAccountProvider =
    Provider.family<TasksRepository, String>((ref, accountId) {
      return TasksRepository(
        database: ref.watch(databaseProvider),
        accountId: accountId,
        apiClient: ref.watch(taskRemoteApiClientForAccountProvider(accountId)),
        onMutationQueued: ref
            .watch(pendingMutationSyncRequesterForAccountProvider(accountId))
            .request,
        onNotificationScheduleChanged: () =>
            ref.read(notificationReconcilerProvider).reconcile(),
        onAuxiliaryFailure: (error, _) => ref
            .read(operationalNotificationReporterProvider)
            .notifySyncFailure(error, accountId: accountId),
      );
    });
