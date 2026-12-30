import 'dart:async';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../calendar_providers/cloud_calendar_client.dart';
import '../../core/http/request_dispatch_exception.dart';
import '../../dav/mutation/dav_collection_creation_failure.dart';
import '../../dav/nextcloud/nextcloud_collection_service.dart';
import '../../dav/nextcloud/nextcloud_federation_service.dart';
import '../../dav/storage/dav_collection_creation_notices.dart';
import '../../dav/sync/dav_account_sync_engine.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/connectivity/network_connectivity_service.dart';
import '../../features/notifications/notification_schedule_service.dart';
import '../../features/sync/account_sync_activity.dart';
import '../../features/sync/account_sync_operations.dart';
import '../../features/sync/account_synchronization_service.dart';
import '../../features/sync/all_accounts_sync_scheduler.dart';
import '../../features/sync/calendar_sync_engine.dart';
import '../../features/sync/domain_sync_schedule.dart';
import '../../features/sync/pending_mutation_sync_requester.dart';
import '../../features/sync/pending_op_resolution_service.dart';
import '../../features/sync/sync_engine.dart';
import '../../features/sync/sync_failure_notification_policy.dart';
import '../../features/sync/sync_request.dart';
import '../../schedule/schedule_filters.dart';
import '../../schedule/schedule_sidebar_order.dart';
import '../app_settings.dart';
import 'account_providers.dart';
import 'cloud_client_providers.dart';
import 'linked_account_providers.dart';
import 'notification_providers.dart';
import 'runtime_providers.dart';
import 'webcal_providers.dart';

/// Committed server identities, kept separate from source deletion. Retaining
/// aliases also covers filters restored while inventory is being refreshed.
final taskListIdReplacementsProvider =
    StateProvider<Map<ScheduleTaskListKey, ScheduleTaskListKey>>(
      (ref) => const {},
    );

typedef SyncEngineForAccountFactory = SyncEngine Function(
  String accountId,
  BusyProvider provider,
);

final syncEngineForAccountFactoryProvider =
    Provider<SyncEngineForAccountFactory>((ref) {
      return (accountId, provider) {
        final apiClient = switch (provider) {
          BusyProvider.microsoft => ref.read(
            microsoftTodoTaskRemoteClientForAccountProvider(accountId),
          ),
          BusyProvider.google => ref.read(
            googleTasksApiClientForAccountProvider(accountId),
          ),
          BusyProvider.appleICloud ||
          BusyProvider.nextcloud ||
          BusyProvider.caldav => throw StateError(
            'DAV task accounts must use DavSynchronizationEngine.',
          ),
          BusyProvider.deviceCalendars || BusyProvider.webCal =>
            throw StateError('WebCal subscriptions do not have a task client.'),
        };

        return SyncEngine(
          database: ref.read(databaseProvider),
          apiClient: apiClient,
          accountId: accountId,
          fullRefreshOnly: provider == BusyProvider.microsoft,
          trackCollection: (id, work) => ref
              .read(accountSyncActivityProvider.notifier)
              .resource([taskListSyncScope(accountId, id)], work),
          onTaskListIdReplaced: (oldId, newId) async {
            final oldKey = ScheduleTaskListKey(
              accountId: accountId,
              taskListId: oldId,
            );
            final newKey = ScheduleTaskListKey(
              accountId: accountId,
              taskListId: newId,
            );
            final replacements = ref.read(
              taskListIdReplacementsProvider.notifier,
            );
            replacements.state = Map.unmodifiable({
              for (final entry in replacements.state.entries)
                entry.key: entry.value == oldKey ? newKey : entry.value,
              oldKey: newKey,
            });
            await ref
                .read(appSettingsControllerProvider.notifier)
                .replaceSidebarId(
                  SidebarOrderSection.taskLists,
                  oldId,
                  newId,
                  accountId: accountId,
                );
          },
          onConflictBlocked: ref
              .read(operationalNotificationReporterProvider)
              .notifyConflict,
        );
      };
    });

typedef CalendarSyncEngineForAccountFactory = CalendarSyncEngine Function(
  String accountId,
  BusyProvider provider,
);

final calendarSyncEngineForAccountFactoryProvider =
    Provider<CalendarSyncEngineForAccountFactory>((ref) {
      return (accountId, provider) {
        final CloudCalendarClient client = switch (provider) {
          BusyProvider.microsoft => ref.read(
            microsoftCalendarApiClientForAccountProvider(accountId),
          ),
          BusyProvider.google => ref.read(
            googleCalendarApiClientForAccountProvider(accountId),
          ),
          BusyProvider.appleICloud ||
          BusyProvider.nextcloud ||
          BusyProvider.caldav => throw StateError(
            'DAV calendar accounts must use DavSynchronizationEngine.',
          ),
          BusyProvider.deviceCalendars ||
          BusyProvider.webCal => throw StateError(
            'WebCal subscriptions use WebCalSubscriptionService.',
          ),
        };
        return CalendarSyncEngine(
          database: ref.read(databaseProvider),
          client: client,
          accountId: accountId,
          trackCollection: (id, work) => ref
              .read(accountSyncActivityProvider.notifier)
              .resource([calendarSyncScope(accountId, id)], work),
          trackRangeCollection: (id, work) => ref
              .read(accountSyncActivityProvider.notifier)
              .resource(
                [calendarSyncScope(accountId, id)],
                work,
                resolveFailure: false,
              ),
          onCalendarSourceIdReplaced: (oldId, newId) => ref
              .read(appSettingsControllerProvider.notifier)
              .replaceSidebarId(
                SidebarOrderSection.calendars,
                oldId,
                newId,
                accountId: accountId,
              ),
          onConflictBlocked: ref
              .read(operationalNotificationReporterProvider)
              .notifyConflict,
          onNotificationScheduleChanged: () =>
              ref.read(notificationReconcilerProvider).reconcile(),
        );
      };
    });

typedef DavAccountSyncEngineFactory = DavAccountSyncEngine Function(
  String accountId,
);

final davAccountSyncEngineFactoryProvider =
    Provider<DavAccountSyncEngineFactory>((ref) {
      return (accountId) => DavAccountSyncEngine(
        creationGate: ref.read(crossEngineAccountGateProvider),
        database: ref.read(databaseProvider),
        secretStore: ref.read(secretStoreProvider),
        httpClient: ref.read(davAccountHttpClientProvider(accountId)),
        accountId: accountId,
        rebuildNotifications: (accountId, _) async {
          await NotificationScheduleService(
            database: ref.read(databaseProvider),
          ).rebuildUpcomingNotifications(accountId);
          await ref.read(notificationReconcilerProvider).reconcile();
        },
        reportPendingMutationFailure: (accountId, error) => ref
            .read(operationalNotificationReporterProvider)
            .notifySyncFailure(error, accountId: accountId),
      );
    });

/// Range snapshots share the account locks used by baseline sync and writes.
final calendarMonthRetrieverProvider = Provider<CalendarMonthRetriever>((ref) {
  final gate = ref.watch(crossEngineAccountGateProvider);
  final coordinator = ref.watch(accountSyncCoordinatorProvider);
  final connectivity = ref.watch(networkConnectivityMonitorProvider);
  final engineForAccount = ref.watch(
    calendarSyncEngineForAccountFactoryProvider,
  );
  final authorization = ref.watch(authorizationPersistenceProvider);
  return (accountId, provider, month, {required sourceIds}) async {
    final generation = await authorization.generation(accountId);
    await gate.run(
      accountId,
      () => coordinator.run(accountId, () async {
        if (generation != await authorization.generation(accountId)) return;
        await connectivity.requireNetwork();
        await engineForAccount(
          accountId,
          provider,
        ).retrieveMonth(month, sourceIds: sourceIds);
      }),
    );
  };
});

final accountSyncActivityProvider = ChangeNotifierProvider<AccountSyncActivity>(
  (ref) => AccountSyncActivity(),
);

final davCollectionCreationNoticesProvider =
    Provider<DavCollectionCreationNotices>(
      (ref) => DavCollectionCreationNotices(ref.watch(databaseProvider)),
    );

final storedDavCollectionCreationNoticesProvider = StreamProvider.autoDispose
    .family<List<DavCollectionCreationFailure>, String>(
      (ref, accountId) =>
          ref.watch(davCollectionCreationNoticesProvider).watch(accountId),
    );

/// Parents must observe persisted notices even before feedback is mounted.
final accountCollectionCreationFailuresProvider = Provider.autoDispose
    .family<Map<String, DavCollectionCreationFailure>, String>((
      ref,
      accountId,
    ) {
      final current = ref
          .watch(accountSyncActivityProvider)
          .collectionCreationFailures(accountId);
      final stored = ref
          .watch(storedDavCollectionCreationNoticesProvider(accountId))
          .value;
      // Once loaded, the journal is authoritative, including an empty result
      // after commitment or acknowledgment. Activity may predate a partial sync.
      if (stored == null) return current;
      return {for (final failure in stored) failure.operation.id: failure};
    });

typedef DavCollectionCreationNoticeAcknowledger = Future<bool> Function(
  String accountId,
  String operationId,
);

final acknowledgeDavCollectionCreationNoticeProvider =
    Provider<DavCollectionCreationNoticeAcknowledger>((ref) {
      final notices = ref.watch(davCollectionCreationNoticesProvider);
      final coordinator = ref.watch(accountSyncCoordinatorProvider);
      final activity = ref.watch(accountSyncActivityProvider.notifier);
      return (accountId, operationId) => coordinator.run(accountId, () async {
        final acknowledged = await notices.acknowledge(accountId, operationId);
        if (acknowledged) {
          activity.setCollectionCreationFailures(
            accountId,
            await notices.load(accountId),
          );
        }
        return acknowledged;
      });
    });

final accountDomainSyncTimesProvider =
    StreamProvider.family<Map<String, DateTime>, String>((ref, id) {
      final db = ref.watch(databaseProvider);
      return (db.select(
        db.domainSyncSchedules,
      )..where((r) => r.accountId.equals(id))).watch().map(
        (rows) => {
          for (final row in rows)
            if (DateTime.tryParse(row.lastSuccessfulPullUtc ?? '')
                case final time?)
              row.domain: time.toUtc(),
        },
      );
    });

final deviceCalendarRefreshProvider =
    Provider<Future<void> Function(String, String?)?>((ref) => null);

final accountSyncOperationsProvider = Provider<AccountSyncOperations>((ref) {
  return AccountSynchronizationService(
    refreshDeviceCalendars: ref.watch(deviceCalendarRefreshProvider),
    allowGoogle: ref.watch(buildConfigProvider).googleSetupAvailable,
    accounts: ref.watch(accountsRepositoryProvider),
    database: ref.watch(databaseProvider),
    requireNetwork: ref
        .watch(networkConnectivityMonitorProvider)
        .requireNetwork,
    coordinator: ref.watch(accountSyncCoordinatorProvider),
    gate: ref.watch(crossEngineAccountGateProvider),
    activity: ref.watch(accountSyncActivityProvider.notifier),
    authorization: ref.watch(authorizationPersistenceProvider),
    webCalService: () => ref.read(webCalSubscriptionServiceProvider),
    davEngine: (id) => ref.read(davAccountSyncEngineFactoryProvider)(id),
    tasksEngine: (id, provider) =>
        ref.read(syncEngineForAccountFactoryProvider)(id, provider),
    calendarEngine: (id, provider) =>
        ref.read(calendarSyncEngineForAccountFactoryProvider)(id, provider),
    loadDavCreationNotices: (id, errors) => ref
        .read(davCollectionCreationNoticesProvider)
        .load(id, currentErrors: errors),
    discoverFederation: (id, full) async {
      await ref
          .read(nextcloudFederationServiceProvider(id))
          .discoverPending(force: full);
    },
    onManualFailure: (id, error) async {
      await _markAccountReconnectRequiredForSyncError(ref, id, error);
      await ref
          .read(operationalNotificationReporterProvider)
          .notifySyncFailure(error, accountId: id);
    },
    clearAccountFailure: (id) => ref
        .read(operationalNotificationCoordinatorProvider)
        .clearAccountSyncFailure(id),
  ).operations;
});

typedef ManualSyncRunner = Future<SyncOutcome> Function(
  SyncScope scope, {
  SyncStrategy strategy,
});

final manualSyncRunnerProvider = Provider<ManualSyncRunner>((ref) {
  return (scope, {strategy = SyncStrategy.ordinary}) async {
    final operations = ref.read(accountSyncOperationsProvider);
    final request = (
      scope: scope,
      origin: SyncTrigger.manual,
      strategy: strategy,
    );
    if (operations is ScopedAccountSyncOperations) {
      return operations.execute(request);
    }
    // Legacy injected adapters can serve account and domain commands.
    switch (scope.kind) {
      case SyncScopeKind.all:
        await ref.read(allAccountsSyncRunnerProvider)();
      case SyncScopeKind.account:
        await withSyncTrigger(
          SyncTrigger.manual,
          () => operations.syncAccount(
            scope.accountId!,
            full: strategy == SyncStrategy.fullRecovery,
          ),
        );
      default:
        return SyncOutcome(request, SyncDisposition.disabled);
    }
    return SyncOutcome(request, SyncDisposition.deferred);
  };
});

typedef SignedInSyncRunner = Future<void> Function(
  String accountId,
  bool initial,
);

final signedInSyncRunnerProvider = Provider<SignedInSyncRunner>((ref) {
  return (accountId, initial) async {
    try {
      await _runAccountSyncIfEligible(
        ref,
        accountId,
        (operations) => withSyncTrigger(
          initial ? SyncTrigger.manual : SyncTrigger.foreground,
          () => operations.syncAccount(accountId, full: initial),
        ),
      );
    } on Object catch (error) {
      await _markAccountReconnectRequiredForSyncError(ref, accountId, error);
      rethrow;
    }
  };
});

typedef AllAccountsSyncRunner = Future<void> Function();

final allAccountsSyncRunnerProvider = Provider<AllAccountsSyncRunner>((ref) {
  Future<void> syncAccount(String accountId) async {
    await _runAccountSyncIfEligible(
      ref,
      accountId,
      (operations) => operations.syncAccount(accountId, full: false),
    );
  }

  return () async {
    // The device projection is also available offline. Remote transports
    // still check connectivity inside the coordinated operation.
    if (ref.read(deviceCalendarRefreshProvider) == null) {
      await ref.read(networkConnectivityMonitorProvider).requireNetwork();
    }
    await runAllSyncEligibleAccountSync(
      listSyncEligibleAccounts: ref
          .read(accountsRepositoryProvider)
          .listSyncEligibleAccounts,
      syncAccount: syncAccount,
      rethrowFirstFailure: true,
      onSyncFailure: ref
          .read(operationalNotificationReporterProvider)
          .notifySyncFailure,
      onAccountSyncFailure: (accountId, error) =>
          _markAccountReconnectRequiredForSyncError(ref, accountId, error),
    );
  };
});

final StateNotifierProvider<AuthSessionController, AuthSessionState>
authSessionControllerProvider =
    StateNotifierProvider<AuthSessionController, AuthSessionState>((ref) {
      final config = ref.watch(buildConfigProvider);
      return AuthSessionController(
        repository: ref.watch(authRepositoryProvider),
        isConfigured: config.hasAnyProviderConfigured,
        onSignedIn: ref.read(signedInSyncRunnerProvider),
      );
    });

final Provider<String?> activeAccountProvider = Provider<String?>((ref) {
  final selectedAccount = ref.watch(selectedAccountProvider);
  if (selectedAccount != null) {
    return selectedAccount.id;
  }
  final session = ref.watch(authSessionControllerProvider);
  return session.isSignedIn ? session.accountId : null;
});

final nextcloudCollectionServiceProvider =
    Provider.family<NextcloudCollectionService, String>(
      (ref, accountId) => NextcloudCollectionService(
        database: ref.watch(databaseProvider),
        secrets: ref.watch(secretStoreProvider),
        client: ref.watch(davAccountHttpClientProvider(accountId)),
        accountId: accountId,
        requireNetwork: ref
            .watch(networkConnectivityMonitorProvider)
            .requireNetwork,
        refresh: () => ref.read(signedInSyncRunnerProvider)(accountId, true),
      ),
    );

final nextcloudFederationServiceProvider =
    Provider.family<NextcloudFederationService, String>(
      (ref, accountId) => NextcloudFederationService(
        ref.watch(nextcloudCollectionServiceProvider(accountId)),
      ),
    );

final pendingMutationSyncRequesterForAccountProvider =
    Provider.family<PendingMutationSyncRequester, String>((ref, accountId) {
      final requester = PendingMutationSyncRequester(
        sync: () => _runAccountSyncIfEligible(
          ref,
          accountId,
          (operations) => operations.syncTasks(accountId, full: false),
        ),
        onSyncFailure: ref
            .watch(operationalNotificationReporterProvider)
            .notifySyncFailure,
        onSyncError: (error) =>
            _markAccountReconnectRequiredForSyncError(ref, accountId, error),
        canSync: ref.watch(networkConnectivityMonitorProvider).canUseNetwork,
      );
      ref.onDispose(requester.dispose);
      return requester;
    });

final pendingCalendarMutationSyncRequesterForAccountProvider =
    Provider.family<PendingMutationSyncRequester, String>((ref, accountId) {
      final requester = PendingMutationSyncRequester(
        sync: () => _runAccountSyncIfEligible(
          ref,
          accountId,
          (operations) => operations.syncCalendar(accountId, full: false),
        ),
        onSyncFailure: ref
            .watch(operationalNotificationReporterProvider)
            .notifySyncFailure,
        onSyncError: (error) =>
            _markAccountReconnectRequiredForSyncError(ref, accountId, error),
        canSync: ref.watch(networkConnectivityMonitorProvider).canUseNetwork,
      );
      ref.onDispose(requester.dispose);
      return requester;
    });

final pendingOpResolutionServiceForAccountProvider =
    Provider.family<PendingOpResolutionService, String>((ref, accountId) {
      return PendingOpResolutionService(
        database: ref.watch(databaseProvider),
        apiClient: ref.watch(taskRemoteApiClientForAccountProvider(accountId)),
        calendarClient: ref.watch(
          calendarRemoteApiClientForAccountProvider(accountId),
        ),
        accountId: accountId,
        syncTasks: () => _runAccountSyncIfEligible(
          ref,
          accountId,
          (operations) => operations.syncTasks(accountId, full: false),
        ),
        syncCalendar: () => _runAccountSyncIfEligible(
          ref,
          accountId,
          (operations) => operations.syncCalendar(accountId, full: false),
        ),
        syncJournal: (scope) => ref.read(manualSyncRunnerProvider)(scope),
        onNotificationScheduleChanged: () =>
            ref.read(notificationReconcilerProvider).reconcile(),
      );
    });

final pendingOpResolutionServiceProvider =
    Provider<PendingOpResolutionService?>((ref) {
      final accountId = ref.watch(activeAccountProvider);
      if (accountId == null) {
        return null;
      }
      return ref.watch(pendingOpResolutionServiceForAccountProvider(accountId));
    });

final syncSchedulerProvider = Provider<AllAccountsSyncScheduler>((ref) {
  Future<void> syncAccount(String accountId) async {
    await _runAccountSyncIfEligible(
      ref,
      accountId,
      (operations) => withSyncTrigger(
        SyncTrigger.background,
        () => operations.syncAccount(accountId, full: false),
      ),
    );
  }

  final scheduler = AllAccountsSyncScheduler(
    listSyncEligibleAccounts: ref
        .read(accountsRepositoryProvider)
        .listSyncEligibleAccounts,
    syncAccount: syncAccount,
    onSyncFailure: ref
        .watch(operationalNotificationReporterProvider)
        .notifySyncFailure,
    onAccountSyncFailure: (accountId, error) =>
        _markAccountReconnectRequiredForSyncError(ref, accountId, error),
    canSync: ref.watch(networkConnectivityMonitorProvider).canUseNetwork,
  );
  scheduler.start();
  ref.onDispose(() => unawaited(scheduler.dispose()));
  return scheduler;
});

final syncSchedulerRunningProvider = StreamProvider<bool>((ref) {
  return ref.watch(syncSchedulerProvider).watchRunning();
});

Future<void> _markAccountReconnectRequiredForSyncError(
  Ref ref,
  String accountId,
  Object error,
) async {
  final account = await ref
      .read(accountsRepositoryProvider)
      .accountById(accountId);
  if (account?.isAuthenticationAccount != true) return;
  if (syncFailureNotificationDisposition(error) !=
      SyncFailureNotificationDisposition.reconnectRequired) {
    return;
  }
  try {
    await ref
        .read(authRepositoryProvider)
        .markReconnectRequired(
          accountId,
          authorizationGeneration: failureAuthorizationGeneration(
            error,
            accountId,
          ),
        );
  } on Object {
    // Keep the original sync failure as the reported error.
  }
}

Future<void> _runAccountSyncIfEligible(
  Ref ref,
  String accountId,
  Future<void> Function(AccountSyncOperations operations) synchronize,
) async {
  final account = await ref
      .read(accountsRepositoryProvider)
      .accountById(accountId);
  if (account?.isSyncEligible != true) {
    return;
  }
  final generation = await ref
      .read(authorizationPersistenceProvider)
      .generation(accountId);
  try {
    await synchronize(ref.read(accountSyncOperationsProvider));
  } on AuthorizationScopedFailure {
    rethrow;
  } on Object catch (error) {
    throw AuthorizationScopedFailure(
      accountId: accountId,
      generation: generation,
      cause: error,
    );
  }
}

final networkReconnectSyncCoordinatorProvider =
    Provider<NetworkReconnectSyncCoordinator>((ref) {
      final coordinator = NetworkReconnectSyncCoordinator(
        monitor: ref.watch(networkConnectivityMonitorProvider),
        synchronize: () => ref.read(syncSchedulerProvider).runNow(),
      );
      coordinator.start();
      ref.onDispose(() => unawaited(coordinator.dispose()));
      return coordinator;
    });
