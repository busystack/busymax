import 'dart:async';

import 'package:busymax/src/core/secrets/secret_store.dart';
import 'package:busymax/src/features/tasks/domain/task_capabilities.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/auth/account_token_broker.dart';
import '../../core/auth/authorization_persistence.dart';
import '../../core/auth/oauth_registration.dart';
import '../../core/auth/registration_staging.dart';
import '../../features/accounts/data/accounts_repository.dart';
import '../../features/sync/account_sync_operations.dart';
import '../../google_tasks/http/authenticated_http_client.dart';
import '../../google_tasks/oauth/oauth_loopback_flow.dart';
import '../../google_tasks/oauth/oauth_service.dart';
import '../../microsoft_todo/oauth/microsoft_oauth_service.dart';
import 'runtime_providers.dart';

final registrationSummariesProvider =
    StreamProvider<Map<String, RegistrationSummary>>((ref) async* {
      final persistence = ref.watch(authorizationPersistenceProvider);
      await persistence.recover();
      final existing = await persistence.database
          .select(persistence.database.oAuthTransitionAccounts)
          .get();
      for (final row in existing) {
        final account = await (persistence.database.select(
          persistence.database.accounts,
        )..where((r) => r.id.equals(row.accountId))).getSingleOrNull();
        if (account == null) continue;
        final provider = BusyProviderCodec.requireStorageValue(
          account.provider,
        );
        final gateway = provider == BusyProvider.google
            ? ref.read(applicationOAuthGatewayProvider)
            : ref.read(applicationMicrosoftOAuthServiceProvider);
        if (gateway is RegistrationBindingResolver) {
          try {
            await gateway.establishExistingBinding(row.accountId, provider);
          } on Object {
            /* Unresolved records stay intact and have no retirement label. */
          }
        }
      }
      await for (final rows
          in persistence.database
              .select(persistence.database.accountAuthorizations)
              .watch()) {
        final summaries = <String, RegistrationSummary>{};
        for (final row in rows) {
          try {
            final record = await persistence.readCurrentCredential(
              row.accountId,
            );
            if (record is BoundOAuthSecretRecord &&
                record.generation == row.generation) {
              summaries[row.accountId] = record.registration.summary(
                transitionEligible: record.transitionEligible,
              );
            } else if (record is NativeOAuthCredential &&
                record.generation == row.generation) {
              summaries[row.accountId] = record.summary;
            }
          } on Object {
            /* Missing/corrupt credentials have unresolved provenance. */
          }
        }
        yield summaries;
      }
    });

final registrationStagingProvider = Provider<RegistrationStaging>((ref) {
  final staging = RegistrationStaging(ref.watch(buildConfigProvider));
  ref.onDispose(staging.dispose);
  return staging;
});
final authorizationPersistenceProvider = Provider<AuthorizationPersistence>(
  (ref) => AuthorizationPersistence(
    database: ref.watch(databaseProvider),
    secrets: ref.watch(secretStoreProvider),
    gate: ref.watch(crossEngineAccountGateProvider),
  ),
);

final authorizationGenerationReaderProvider =
    Provider<Future<int> Function(String)>(
      (ref) => ref.watch(authorizationPersistenceProvider).generation,
    );

final applicationOAuthServiceProvider = Provider<OAuthService>((ref) {
  return OAuthService(
    config: ref.watch(buildConfigProvider),
    httpClient: ref.watch(baseHttpClientProvider),
    tokenStore: ref.watch(secretStoreProvider),
    loopbackFlow: OAuthLoopbackFlow(),
    registrations: ref.watch(registrationStagingProvider),
    persistence: ref.watch(authorizationPersistenceProvider),
  );
});

final oAuthServiceProvider = applicationOAuthServiceProvider;

final applicationOAuthGatewayProvider = Provider<OAuthGateway>(
  (ref) => ref.watch(applicationOAuthServiceProvider),
);

final microsoftOAuthServiceProvider = Provider<MicrosoftOAuthService>((ref) {
  return MicrosoftOAuthService(
    config: ref.watch(buildConfigProvider),
    httpClient: ref.watch(baseHttpClientProvider),
    tokenStore: ref.watch(secretStoreProvider),
    loopbackFlow: OAuthLoopbackFlow(),
    registrations: ref.watch(registrationStagingProvider),
    persistence: ref.watch(authorizationPersistenceProvider),
  );
});

final applicationMicrosoftOAuthServiceProvider =
    Provider<MicrosoftOAuthGateway?>(
      (ref) => ref.watch(microsoftOAuthServiceProvider),
    );

final accountTokenBrokerProvider = Provider<AccountTokenBroker>((ref) {
  return DesktopAccountTokenBroker(
    google: ref.watch(applicationOAuthServiceProvider),
    microsoft: ref.watch(microsoftOAuthServiceProvider),
  );
});

final authenticatedHttpClientProvider = Provider<http.Client>((ref) {
  return AuthenticatedHttpClient(
    inner: ref.watch(retryingHttpClientProvider),
    oAuthService: ref.watch(applicationOAuthServiceProvider),
  );
});

final accountsRepositoryProvider = Provider<AccountsRepository>((ref) {
  return AccountsRepository(database: ref.watch(databaseProvider));
});

final accountsStreamProvider = StreamProvider<List<AccountEntity>>((ref) {
  return ref.watch(accountsRepositoryProvider).watchAccounts();
});

final accountManagementStreamProvider = StreamProvider<List<AccountEntity>>((
  ref,
) {
  return ref.watch(accountsRepositoryProvider).watchVisibleAccounts();
});

final selectedAccountIdProvider = StateProvider<String?>((ref) => null);

final selectedAccountProvider = Provider<AccountEntity?>((ref) {
  final accounts = (ref.watch(accountsStreamProvider).valueOrNull ?? const [])
      .where((account) => account.isTaskCapable)
      .toList(growable: false);
  final selectedId = ref.watch(selectedAccountIdProvider);
  if (selectedId != null) {
    for (final account in accounts) {
      if (account.id == selectedId) {
        return account;
      }
    }
  }
  if (accounts.isNotEmpty) {
    return accounts.first;
  }
  return null;
});

final selectedAccountCapabilitiesProvider =
    Provider<TaskCollectionCapabilities>((ref) {
      final account = ref.watch(selectedAccountProvider);
      return account == null
          ? noTaskCollectionCapabilities
          : adapterDefaultTaskCapabilities(account.provider);
    });

final accountSyncCoordinatorProvider = Provider<AccountSyncCoordinator>((ref) {
  final accountsRepository = ref.watch(accountsRepositoryProvider);
  final coordinator = AccountSyncCoordinator(
    restoreIncompleteTaskImports:
        accountsRepository.incompleteTaskImportAccountIds,
    persistTaskImportIncomplete: accountsRepository.setTaskImportIncomplete,
  );
  ref.onDispose(() => unawaited(coordinator.dispose()));
  return coordinator;
});
