import 'package:busymax/src/features/tasks/domain/task_capabilities.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../dav/ical/dav_native_export.dart';
import '../../dav/mutation/dav_calendar_collection_mutation_service.dart';
import '../../dav/mutation/dav_collection_administration.dart';
import '../../dav/mutation/dav_conflict_repository.dart';
import '../../dav/mutation/dav_pending_operations.dart';
import '../../dav/mutation/dav_task_list_mutation_service.dart';
import '../../dav/nextcloud/nextcloud_federation_service.dart';
import '../../dav/nextcloud/nextcloud_scheduling_service.dart';
import '../../dav/nextcloud/nextcloud_sharing_service.dart';
import '../../dav/nextcloud/nextcloud_trash_service.dart';
import '../../dav/storage/dav_projection_coverage_service.dart';
import '../../dav/storage/dav_settings_repository.dart';
import '../../db/app_database.dart';
import '../../features/notifications/notification_schedule_service.dart';
import 'linked_account_providers.dart';
import 'notification_providers.dart';
import 'runtime_providers.dart';
import 'sync_providers.dart';

final davSettingsRepositoryProvider = Provider<DavSettingsRepository>((ref) {
  return DavSettingsRepository(
    database: ref.watch(databaseProvider),
    onVisibilityChanged: (_) =>
        ref.read(notificationReconcilerProvider).reconcile(),
  );
});

final davCollectionsStreamProvider =
    StreamProvider<List<DavCollectionSettingsEntity>>((ref) {
      return ref.watch(davSettingsRepositoryProvider).watchCollections();
    });

final davConflictRepositoryProvider = Provider<DavConflictRepository>((ref) {
  return DavConflictRepository(database: ref.watch(databaseProvider));
});

final davConflictsStreamProvider = StreamProvider<List<DavConflictEntity>>((
  ref,
) {
  return ref.watch(davConflictRepositoryProvider).watchUnresolved();
});

final davConflictResolutionServiceProvider =
    Provider<DavConflictResolutionService>((ref) {
      final database = ref.watch(databaseProvider);
      return DavConflictResolutionService(
        database: database,
        pendingQueue: DavPendingOperationQueue(database: database),
        rebuildNotifications: (accountId, _) async {
          await NotificationScheduleService(database: database)
              .rebuildUpcomingNotifications(accountId);
        },
      );
    });

final davTaskCollectionCapabilitiesProvider =
    StreamProvider.family<
      TaskCollectionCapabilities?,
      ({String accountId, String taskListId})
    >((ref, key) {
      return ref
          .watch(davSettingsRepositoryProvider)
          .watchCollectionByTaskListId(key.accountId, key.taskListId)
          .map((collection) => collection?.taskCapabilities);
    });

final davAccountDiscoveryProvider =
    StreamProvider.family<DavAccountService?, String>((ref, id) {
      final db = ref.watch(databaseProvider);
      return (db.select(
        db.davAccountServices,
      )..where((row) => row.accountId.equals(id))).watchSingleOrNull();
    });

final davCollectionAdministrationProvider =
    Provider.family<DavCollectionAdministration, String>(
      (ref, accountId) => DavCollectionAdministration(
        creationGate: ref.read(crossEngineAccountGateProvider),
        database: ref.read(databaseProvider),
        secrets: ref.read(secretStoreProvider),
        client: ref.read(davAccountHttpClientProvider(accountId)),
        accountId: accountId,
        refresh: () => ref.read(signedInSyncRunnerProvider)(accountId, true),
        requireNetwork: ref
            .read(networkConnectivityMonitorProvider)
            .requireNetwork,
      ),
    );

final davProjectionCoverageServiceProvider =
    Provider<DavProjectionCoverageService>((ref) {
      return DavProjectionCoverageService(
        database: ref.watch(databaseProvider),
      );
    });

final davTaskListMutationClientForAccountProvider =
    Provider.family<DavTaskListMutationClient, String>((ref, accountId) {
      return DavTaskListMutationService(
        creationGate: ref.read(crossEngineAccountGateProvider),
        database: ref.watch(databaseProvider),
        secretStore: ref.watch(secretStoreProvider),
        httpClient: ref.watch(davAccountHttpClientProvider(accountId)),
        accountId: accountId,
        refreshAfterMutation: () =>
            ref.read(signedInSyncRunnerProvider)(accountId, true),
        requireNetwork: ref
            .watch(networkConnectivityMonitorProvider)
            .requireNetwork,
      );
    });

final nextcloudNativeExportServiceProvider = Provider<DavNativeExportService>(
  (ref) => DavNativeExportService(ref.watch(databaseProvider)),
);
final nextcloudSharingServiceProvider =
    Provider.family<NextcloudSharingService, String>(
      (ref, accountId) => NextcloudSharingService(
        ref.watch(nextcloudCollectionServiceProvider(accountId)),
      ),
    );
final nextcloudTrashServiceProvider =
    Provider.family<NextcloudTrashService, String>(
      (ref, accountId) => NextcloudTrashService(
        ref.watch(nextcloudCollectionServiceProvider(accountId)),
      ),
    );

final nextcloudSchedulingServiceProvider =
    Provider.family<NextcloudSchedulingService, String>(
      (ref, accountId) => NextcloudSchedulingService(
        ref.watch(nextcloudCollectionServiceProvider(accountId)),
      ),
    );

final davCalendarCollectionMutationServiceForAccountProvider =
    Provider.family<DavCalendarCollectionMutationService, String>((
      ref,
      accountId,
    ) {
      return DavCalendarCollectionMutationService(
        creationGate: ref.read(crossEngineAccountGateProvider),
        database: ref.watch(databaseProvider),
        secretStore: ref.watch(secretStoreProvider),
        httpClient: ref.watch(davAccountHttpClientProvider(accountId)),
        accountId: accountId,
        refreshAfterMutation: () =>
            ref.read(signedInSyncRunnerProvider)(accountId, true),
        requireNetwork: ref
            .watch(networkConnectivityMonitorProvider)
            .requireNetwork,
      );
    });

final davCalendarCollectionMutationClientForAccountProvider =
    Provider.family<DavCalendarCollectionMutationClient, String>(
      (ref, accountId) => ref.watch(
        davCalendarCollectionMutationServiceForAccountProvider(accountId),
      ),
    );

final nextcloudPendingInvitationCountProvider =
    StreamProvider.family<int?, String>((ref, id) {
      final db = ref.watch(databaseProvider);
      final query = db.select(db.accounts).join([
        leftOuterJoin(
          db.authorizationGenerations,
          db.authorizationGenerations.accountId.equalsExp(db.accounts.id),
        ),
      ])..where(db.accounts.id.equals(id));
      return query.watch().map((rows) {
        if (rows.isEmpty) return null;
        final account = rows.single.readTable(db.accounts);
        if (account.provider != 'nextcloud') return null;
        final generation =
            rows.single
                .readTableOrNull(db.authorizationGenerations)
                ?.generation ??
            0;
        final summary = federationSummary(account.providerMetadataJson);
        return summary['available'] == true &&
                summary['generation'] == generation &&
                summary['count'] is int &&
                (summary['count'] as int) >= 0
            ? summary['count'] as int
            : null;
      });
    });

final nextcloudFederationAvailableProvider = Provider.family<bool, String>(
  (ref, id) =>
      ref.watch(nextcloudPendingInvitationCountProvider(id)).valueOrNull !=
      null,
);
