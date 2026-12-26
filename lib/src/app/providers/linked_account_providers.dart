import 'dart:async';
import 'dart:convert';

import 'package:busymax/src/core/secrets/secret_store.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busystack_contacts/busystack_contacts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../contacts/busymax_contacts_controller.dart';
import '../../contacts/busymax_contacts_store.dart';
import '../../core/auth/account_token_broker.dart';
import '../../core/http/authorization_leased_http_client.dart';
import '../../core/http/native_terminating_http_client.dart';
import '../../dav/auth/dav_account_onboarding_service.dart';
import '../../dav/auth/nextcloud_app_password_revoker.dart';
import '../../dav/auth/nextcloud_login_flow_v2.dart';
import '../../dav/dav_errors.dart';
import '../../dav/dav_provider_profile.dart';
import '../../dav/discovery/dav_discovery_service.dart';
import '../../dav/http/dav_account_http_client.dart';
import '../../dav/http/dav_http_transport.dart';
import '../../dav/trust/nextcloud_http_client_factory.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/connectivity/network_connectivity_service.dart';
import 'account_providers.dart';
import 'runtime_providers.dart';

final nextcloudHttpClientFactoryProvider = Provider<NextcloudHttpClientFactory>(
  (ref) {
    final factory = NextcloudHttpClientFactory(
      requireNetwork: ref
          .watch(networkConnectivityMonitorProvider)
          .requireNetwork,
    );
    final stopObserving = ref
        .watch(authorizationPersistenceProvider)
        .observeNextcloudInvalidation(factory.invalidate);
    ref.onDispose(() {
      stopObserving();
      factory.close();
    });
    return factory;
  },
);

final davServerAccessCheckProvider = Provider<Future<void> Function(Uri)?>(
  (ref) => null,
);

final davAccountHttpClientProvider = Provider.family<http.Client, String>((
  ref,
  id,
) {
  final client = DavAccountHttpClient(
    accountId: id,
    persistence: ref.watch(authorizationPersistenceProvider),
    requireServerAccess: ref.watch(davServerAccessCheckProvider),
    createClient: (credential) => switch (credential) {
      NextcloudSecretRecord() =>
        ref
            .read(nextcloudHttpClientFactoryProvider)
            .create(
              owner: id,
              authority: credential.canonicalServer,
              policy: credential.trustPolicy,
              reuseConnections: true,
            ),
      CalDavSecretRecord() =>
        ref
            .read(nextcloudHttpClientFactoryProvider)
            .create(
              owner: id,
              authority: credential.serviceAuthority,
              caldavService: true,
              policy: credential.trustPolicy,
              reuseConnections: true,
            ),
      AppleICloudSecretRecord() => ConnectivityAwareHttpClient(
        inner: NativeTerminatingHttpClient(reuseConnections: true),
        requireNetwork: ref
            .read(networkConnectivityMonitorProvider)
            .requireNetwork,
      ),
      _ => throw StateError('DAV credential required.'),
    },
  );
  ref.onDispose(client.close);
  return client;
});

final nextcloudLoginFlowV2Provider = Provider<NextcloudLoginFlowV2>((ref) {
  final flow = NextcloudLoginFlowV2(client: ref.watch(baseHttpClientProvider));
  ref.onDispose(flow.cancel);
  return flow;
});

final Provider<DavAccountOnboardingService>
davAccountOnboardingServiceProvider = Provider<DavAccountOnboardingService>((
  ref,
) {
  final client = ref.watch(baseHttpClientProvider);
  DavOnboardingDiscovery certificateDiscovery(
    DavCertificateCredential secret,
    int generation,
    bool requireExisting,
  ) =>
      ({
        required accountId,
        required provider,
        required accountAuthority,
        required credential,
        cancellationToken,
      }) async {
        final raw = ref
            .read(nextcloudHttpClientFactoryProvider)
            .create(
              owner: accountId,
              authority: accountAuthority,
              caldavService: secret is CalDavSecretRecord,
              policy: secret.trustPolicy,
            );
        final scoped = AuthorizationLeasedHttpClient(
          delegate: raw,
          runLease: (work) => ref
              .read(authorizationPersistenceProvider)
              .runShared(accountId, work),
          validate: () async {
            final persistence = ref.read(authorizationPersistenceProvider);
            final account = await ref
                .read(accountsRepositoryProvider)
                .accountById(accountId);
            if (await persistence.generation(accountId) != generation ||
                (account != null) != requireExisting) {
              throw const DavException(
                kind: DavErrorKind.cancelled,
                code: 'NextcloudStaleDiscovery',
                safeMessage:
                    'The account changed during certificate validation.',
              );
            }
          },
        );
        try {
          final profile = davProviderProfile(
            provider,
            nextcloudServer: provider == BusyProvider.nextcloud
                ? accountAuthority
                : null,
            caldavServer: provider == BusyProvider.caldav
                ? accountAuthority
                : null,
          );
          return await DavDiscoveryService(
            transport: DavHttpTransport(
              client: scoped,
              profile: profile,
              accountAuthority: accountAuthority,
            ),
            profile: profile,
            accountAuthority: accountAuthority,
            accountId: accountId,
            credential: credential,
          ).discover(
            correlationId: const Uuid().v4(),
            cancellationToken: cancellationToken,
          );
        } finally {
          scoped.close();
        }
      };
  return DavAccountOnboardingService(
    database: ref.watch(databaseProvider),
    secretStore: ref.watch(secretStoreProvider),
    authorizationPersistence: ref.watch(authorizationPersistenceProvider),
    accountGate: ref.watch(crossEngineAccountGateProvider),
    syncCoordinator: ref.watch(accountSyncCoordinatorProvider),
    onAccountRemovalStarting: (id) => ref
        .read(busyMaxContactsControllerProvider)
        .beginLinkedAccountRemoval(id),
    onAccountRemoving: (id) => ref
        .read(busyMaxContactsControllerProvider)
        .prepareLinkedAccountRemoval(id),
    persistLinkedAccountRemoval: (id) => ref
        .read(busyMaxContactsControllerProvider)
        .persistLinkedAccountRemoval(id),
    onAccountRemovalFailed: (id) => ref
        .read(busyMaxContactsControllerProvider)
        .restoreLinkedAccountAfterFailedRemoval(id),
    onAccountRemoved: () => ref
        .read(busyMaxContactsControllerProvider)
        .linkedAccountRemovalCommitted(),
    onAccountRemovalFinished: (id) => ref
        .read(busyMaxContactsControllerProvider)
        .finishLinkedAccountRemoval(id),
    accountsRepository: ref.watch(accountsRepositoryProvider),
    nextcloudLoginFlow: ref.watch(nextcloudLoginFlowV2Provider),
    nextcloudClients: ref.watch(nextcloudHttpClientFactoryProvider),
    nextcloudDiscovery: certificateDiscovery,
    caldavDiscovery: certificateDiscovery,
    discover:
        ({
          required accountId,
          required provider,
          required accountAuthority,
          required credential,
          cancellationToken,
        }) {
          final profile = davProviderProfile(
            provider,
            nextcloudServer: provider == BusyProvider.nextcloud
                ? accountAuthority
                : null,
            caldavServer: provider == BusyProvider.caldav
                ? accountAuthority
                : null,
          );
          final transport = DavHttpTransport(
            client: client,
            profile: profile,
            accountAuthority: accountAuthority,
          );
          return DavDiscoveryService(
            transport: transport,
            profile: profile,
            accountAuthority: accountAuthority,
            accountId: accountId,
            credential: credential,
          ).discover(
            correlationId: const Uuid().v4(),
            cancellationToken: cancellationToken,
          );
        },
    nextcloudCredentialRevoker: ({required accountId, required credential}) async {
      // Removal owns an immutable snapshot, never a lookup of deleted secrets.
      final owner = 'revocation:${const Uuid().v4()}';
      final scoped = ref
          .read(nextcloudHttpClientFactoryProvider)
          .create(
            owner: owner,
            authority: credential.canonicalServer,
            policy: credential.trustPolicy?.bind(owner),
          );
      final profile = davProviderProfile(
        BusyProvider.nextcloud,
        nextcloudServer: credential.canonicalServer,
      );
      try {
        await NextcloudAppPasswordRevoker(
          transport: DavHttpTransport(
            client: scoped,
            profile: profile,
            accountAuthority: credential.canonicalServer,
          ),
        ).revoke(
          accountId: accountId,
          credential: credential,
          correlationId: const Uuid().v4(),
        );
      } finally {
        scoped.close();
      }
    },
  );
});

final busyMaxContactsStoreProvider = Provider<BusyMaxContactsStore>((ref) {
  return BusyMaxContactsStore(ref.watch(databaseProvider));
});

final busyMaxContactsControllerProvider = Provider<BusyMaxContactsController>((
  ref,
) {
  final broker = ref.watch(accountTokenBrokerProvider);
  if (broker is! ContactsAuthorizationBroker) {
    throw StateError('Contacts authorization is unavailable.');
  }
  final storage = ref.watch(secureStorageProvider);
  String key(String accountId) =>
      'busymax.contacts.dav.${base64UrlEncode(utf8.encode(accountId))}';
  final controller = BusyMaxContactsController(
    store: ref.watch(busyMaxContactsStoreProvider),
    accounts: ref.watch(accountsRepositoryProvider),
    authorization: broker as ContactsAuthorizationBroker,
    readAuthorizationGeneration: ref.watch(
      authorizationGenerationReaderProvider,
    ),
    httpClient: ref.watch(baseHttpClientProvider),
    nextcloudClients: ref.watch(nextcloudHttpClientFactoryProvider),
    requireDavServerAccess: ref.watch(davServerAccessCheckProvider),
    accountGate: ref.watch(crossEngineAccountGateProvider),
    linkedNextcloudClient: (id) => ref.read(davAccountHttpClientProvider(id)),
    readDavSecret: (accountId) => storage.read(key: key(accountId)),
    writeDavSecret: (accountId, value) =>
        storage.write(key: key(accountId), value: value),
    deleteDavSecret: (accountId) => storage.delete(key: key(accountId)),
    readLinkedDavCredential: (accountId) async {
      final credential = await ref
          .read(authorizationPersistenceProvider)
          .readCurrentCredential(accountId);
      return credential is NextcloudSecretRecord
          ? BusyMaxLinkedDavCredential(
              server: credential.canonicalServer,
              username: credential.loginName,
              password: credential.appPassword,
            )
          : null;
    },
    reconnectLinkedDavAccount: (id, cancellation) async {
      final account = await ref
          .read(accountsRepositoryProvider)
          .accountById(id);
      if (account == null) {
        throw const ContactsException(
          ContactsFailure.authentication,
          'linked-parent-removed',
        );
      }
      final token = DavCancellationToken();
      if (cancellation.isCancelled) token.cancel();
      unawaited(cancellation.signal.then((_) => token.cancel()));
      await ref
          .read(davAccountOnboardingServiceProvider)
          .reconnectNextcloud(
            accountId: id,
            enteredServer: account.authority,
            cancellationToken: token,
          );
      cancellation.committed();
    },
    launchBrowser: (uri) =>
        launchUrl(uri, mode: LaunchMode.externalApplication),
  );
  controller.startInBackground();
  ref.onDispose(() => unawaited(controller.close()));
  return controller;
});

Stream<T> _contactsConfigurationStream<T>(
  BusyMaxContactsController controller,
  Future<T> Function() read,
) => Stream<T>.multi((output) {
  var disposed = false;
  var generation = 0;
  void reload() {
    final captured = ++generation;
    unawaited(
      Future<T>.sync(read).then<void>(
        (value) {
          if (!disposed && captured == generation) output.add(value);
        },
        onError: (Object error, StackTrace stack) {
          if (!disposed && captured == generation) {
            output.addError(error, stack);
          }
        },
      ),
    );
  }

  final subscription = controller.changes.listen(
    (_) => reload(),
    onError: output.addError,
  );
  output.onCancel = () {
    disposed = true;
    generation++;
    return subscription.cancel();
  };
  reload();
});

final busyMaxContactAccountsProvider = StreamProvider<List<ContactAccount>>((
  ref,
) {
  final controller = ref.watch(busyMaxContactsControllerProvider);
  return _contactsConfigurationStream(
    controller,
    () => controller.store.read((tx) => tx.accounts()),
  );
});

final busyMaxContactSourceSettingsProvider =
    StreamProvider<List<BusyMaxContactSourceSetting>>((ref) {
      final controller = ref.watch(busyMaxContactsControllerProvider);
      return _contactsConfigurationStream(
        controller,
        controller.sourceSettings,
      );
    });

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    oAuth: ref.watch(applicationOAuthGatewayProvider),
    authorizationPersistence: ref.watch(authorizationPersistenceProvider),
    database: ref.watch(databaseProvider),
    accountsRepository: ref.watch(accountsRepositoryProvider),
    microsoftOAuth: ref.watch(applicationMicrosoftOAuthServiceProvider),
    onAccountRemovalStarting: (accountId) => ref
        .read(busyMaxContactsControllerProvider)
        .beginLinkedAccountRemoval(accountId),
    onAccountRemoving: (accountId) => ref
        .read(busyMaxContactsControllerProvider)
        .prepareLinkedAccountRemoval(accountId),
    persistLinkedAccountRemoval: (accountId) => ref
        .read(busyMaxContactsControllerProvider)
        .persistLinkedAccountRemoval(accountId),
    onAccountRemovalFailed: (accountId) => ref
        .read(busyMaxContactsControllerProvider)
        .restoreLinkedAccountAfterFailedRemoval(accountId),
    onAccountRemoved: () => ref
        .read(busyMaxContactsControllerProvider)
        .linkedAccountRemovalCommitted(),
    onAccountRemovalFinished: (accountId) => ref
        .read(busyMaxContactsControllerProvider)
        .finishLinkedAccountRemoval(accountId),
  );
});

final independentNextcloudContactProvider = FutureProvider.autoDispose
    .family<bool, String>((ref, id) {
      ref.watch(busyMaxContactAccountsProvider);
      return ref
          .watch(busyMaxContactsControllerProvider)
          .isIndependentNextcloud(id);
    });

final independentContactServerProvider = FutureProvider.family<Uri?, String>(
  (ref, id) =>
      ref.watch(busyMaxContactsControllerProvider).independentServer(id),
);

final independentContactAccountIdsProvider = FutureProvider<Set<String>>((ref) {
  ref.watch(busyMaxContactAccountsProvider);
  return ref.watch(busyMaxContactsStoreProvider).independentAccountIds();
});
