import '../../core/http/authorization_leased_http_client.dart';

import 'package:http/http.dart' as http;

import 'dart:async';

import 'package:drift/drift.dart';

import '../../core/auth/authorization_persistence.dart';
import '../../features/sync/account_sync_operations.dart';

import 'package:uuid/uuid.dart';

import '../../core/secrets/secret_store.dart';
import '../../db/app_database.dart';
import '../../features/accounts/data/accounts_repository.dart';
import '../../providers/account_authority.dart';
import '../../providers/busy_provider.dart';
import '../dav_errors.dart';
import '../discovery/dav_discovery_models.dart';
import '../discovery/dav_discovery_repository.dart';
import '../http/dav_http_transport.dart';
import '../mutation/dav_pending_operations.dart';
import '../storage/dav_object_repository.dart';
import 'nextcloud_login_flow_v2.dart';
import '../trust/nextcloud_http_client_factory.dart';
import '../trust/nextcloud_trust_policy.dart';

typedef NextcloudTrustReviewer = Future<NextcloudTrustPolicy?> Function(
  NextcloudCertificateException challenge,
  String sessionOwner,
);

typedef DavOnboardingDiscovery = Future<DavDiscoveryResult> Function({
  required String accountId,
  required BusyProvider provider,
  required Uri accountAuthority,
  required DavBasicCredential credential,
  DavCancellationToken? cancellationToken,
});

typedef NextcloudCredentialRevoker = Future<void> Function({
  required String accountId,
  required NextcloudSecretRecord credential,
});

final class DavAccountConnectionResult {
  const DavAccountConnectionResult({
    required this.accountId,
    required this.discovery,
  });

  final String accountId;
  final DavDiscoveryResult discovery;
}

final class DavAccountRemovalResult {
  const DavAccountRemovalResult({
    required this.remoteRevocationAttempted,
    required this.remoteRevocationSucceeded,
    required this.remoteFailureCode,
  });

  final bool remoteRevocationAttempted;
  final bool remoteRevocationSucceeded;
  final String? remoteFailureCode;
}

final class DavAccountOnboardingService {
  DavAccountOnboardingService({
    required AppDatabase database,
    required SecretStore secretStore,
    required DavOnboardingDiscovery discover,
    required NextcloudLoginFlowV2 nextcloudLoginFlow,
    AccountsRepository? accountsRepository,
    AuthorizationPersistence? authorizationPersistence,
    this.accountGate = const InProcessAccountGate(),
    this.syncCoordinator,
    this.nextcloudClients,
    this.nextcloudDiscovery,
    this.caldavDiscovery,
    this.onAccountRemovalStarting,
    this.onAccountRemoving,
    this.persistLinkedAccountRemoval,
    this.onAccountRemovalFailed,
    this.onAccountRemoved,
    this.onAccountRemovalFinished,
    DavDiscoveryRepository? discoveryRepository,
    NextcloudCredentialRevoker? nextcloudCredentialRevoker,
    String Function()? idFactory,
    DateTime Function()? nowUtc,
  }) : _persistence =
           authorizationPersistence ??
           AuthorizationPersistence(database: database, secrets: secretStore),
       _database = database,
       _secretStore = secretStore,
       _discover = discover,
       _nextcloudLoginFlow = nextcloudLoginFlow,
       _accountsRepository =
           accountsRepository ?? AccountsRepository(database: database),
       _discoveryRepository =
           discoveryRepository ?? DavDiscoveryRepository(database: database),
       _nextcloudCredentialRevoker = nextcloudCredentialRevoker,
       _idFactory = idFactory ?? const Uuid().v4,
       _nowUtc = nowUtc ?? (() => DateTime.now().toUtc());

  final AuthorizationPersistence _persistence;
  final CrossEngineAccountGate accountGate;
  final AccountSyncCoordinator? syncCoordinator;
  final void Function(String)? onAccountRemovalStarting;
  final Future<void> Function(String)? onAccountRemoving;
  final Future<void> Function(String)? persistLinkedAccountRemoval;
  final Future<void> Function(String)? onAccountRemovalFailed;
  final void Function()? onAccountRemoved;
  final void Function(String)? onAccountRemovalFinished;
  final Map<String, Future<DavAccountRemovalResult>> _removing = {};
  final Map<String, Set<DavCancellationToken>> _accountWork = {};

  Future<T> _serialized<T>(String id, Future<T> Function() work) =>
      accountGate.run(
        id,
        () => syncCoordinator == null ? work() : syncCoordinator!.run(id, work),
      );

  final AppDatabase _database;
  final SecretStore _secretStore;
  final DavOnboardingDiscovery _discover;
  final NextcloudLoginFlowV2 _nextcloudLoginFlow;
  final AccountsRepository _accountsRepository;
  final DavDiscoveryRepository _discoveryRepository;
  final NextcloudCredentialRevoker? _nextcloudCredentialRevoker;
  final String Function() _idFactory;
  final DateTime Function() _nowUtc;

  /// Reconnects keep the stored server and username.
  Future<DavAccountConnectionResult> connectCalDav({
    required String serverUrl,
    required String username,
    required String password,
    NextcloudTrustReviewer? reviewCertificate,
    String? reconnectingAccountId,
    DavCancellationToken? cancellationToken,
  }) {
    if (reconnectingAccountId != null) {
      return replaceCalDavPassword(
        accountId: reconnectingAccountId,
        password: password,
        reviewCertificate: reviewCertificate,
        cancellationToken: cancellationToken,
      );
    }
    final credential = CalDavSecretRecord(
      serviceAuthority: Uri.parse(normalizeCalDavAuthority(serverUrl)),
      username: username,
      password: password,
    );
    return _connectCalDav(
      reviewCertificate: reviewCertificate,
      provider: BusyProvider.caldav,
      authority: credential.serviceAuthority,
      providerAccountId: credential.username,
      credential: credential,
      basicCredential: DavBasicCredential(
        username: credential.username,
        password: credential.password,
      ),
      calendarsEnabled: true,
      tasksEnabled: true,
      displayName: credential.username,
      cancellationToken: cancellationToken,
    );
  }

  Future<DavAccountConnectionResult> replaceCalDavPassword({
    required String accountId,
    required String password,
    NextcloudTrustReviewer? reviewCertificate,
    DavCancellationToken? cancellationToken,
  }) async {
    await _persistence.recover();
    final account = await _accountsRepository.accountById(accountId);
    final generation = await _persistence.generation(accountId);
    final previous = await _persistence.readCurrentCredential(accountId);
    if (account == null ||
        account.provider != BusyProvider.caldav ||
        previous is! CalDavSecretRecord ||
        previous.serviceAuthority.toString() != account.authority) {
      throw const DavException(
        kind: DavErrorKind.authentication,
        code: 'DavCalDavAccountUnavailable',
        safeMessage: 'The CalDAV account could not be reconnected.',
      );
    }
    final credential = CalDavSecretRecord(
      serviceAuthority: previous.serviceAuthority,
      username: previous.username,
      password: password,
      trustPolicy: previous.trustPolicy,
    );
    return _connectCalDav(
      reviewCertificate: reviewCertificate,
      provider: BusyProvider.caldav,
      authority: credential.serviceAuthority,
      providerAccountId: account.providerAccountId,
      credential: credential,
      basicCredential: DavBasicCredential(
        username: credential.username,
        password: credential.password,
      ),
      calendarsEnabled: account.calendarsEnabled,
      tasksEnabled: account.tasksEnabled,
      displayName: account.displayName ?? credential.username,
      expectedAccountId: accountId,
      expectedGeneration: generation,
      activateAccount: false,
      cancellationToken: cancellationToken,
    );
  }

  /// Reconnects keep the email address of the existing account.
  Future<DavAccountConnectionResult> connectAppleICloud({
    required String email,
    required String appSpecificPassword,
    String? reconnectingAccountId,
    DavCancellationToken? cancellationToken,
  }) {
    if (reconnectingAccountId != null) {
      return replaceAppleAppSpecificPassword(
        accountId: reconnectingAccountId,
        appSpecificPassword: appSpecificPassword,
        cancellationToken: cancellationToken,
      );
    }
    final credential = AppleICloudSecretRecord(
      username: email,
      appSpecificPassword: appSpecificPassword,
    );
    return _connect(
      provider: BusyProvider.appleICloud,
      authority: Uri.parse(appleICloudAccountAuthority),
      providerAccountId: credential.username,
      credential: credential,
      basicCredential: DavBasicCredential(
        username: credential.username,
        password: credential.appSpecificPassword,
      ),
      calendarsEnabled: true,
      tasksEnabled: false,
      email: credential.username,
      displayName: credential.username,
      cancellationToken: cancellationToken,
    );
  }

  Future<DavAccountConnectionResult> _connectCalDav({
    required BusyProvider provider,
    required Uri authority,
    required String providerAccountId,
    required CalDavSecretRecord credential,
    required DavBasicCredential basicCredential,
    required bool calendarsEnabled,
    required bool tasksEnabled,
    required String displayName,
    String? expectedAccountId,
    int? expectedGeneration,
    bool activateAccount = true,
    NextcloudTrustReviewer? reviewCertificate,
    DavCancellationToken? cancellationToken,
  }) async {
    Future<DavAccountConnectionResult> attempt(CalDavSecretRecord candidate) =>
        _connect(
          provider: provider,
          authority: authority,
          providerAccountId: providerAccountId,
          credential: candidate,
          basicCredential: basicCredential,
          calendarsEnabled: calendarsEnabled,
          tasksEnabled: tasksEnabled,
          displayName: displayName,
          expectedAccountId: expectedAccountId,
          expectedGeneration: expectedGeneration,
          activateAccount: activateAccount,
          cancellationToken: cancellationToken,
        );
    try {
      return await attempt(credential);
    } on NextcloudCertificateException catch (challenge) {
      if (reviewCertificate == null) rethrow;
      final owner = expectedAccountId ?? 'onboarding:${_idFactory()}';
      cancellationToken?.throwIfCancelled();
      final approved = await reviewCertificate(challenge, owner);
      cancellationToken?.throwIfCancelled();
      if (approved == null) rethrow;
      approved.requireScope(owner, authority);
      // One explicit decision, then one fresh, fully validated discovery.
      return attempt(credential.withTrustPolicy(approved));
    }
  }

  final NextcloudHttpClientFactory? nextcloudClients;
  final DavOnboardingDiscovery Function(NextcloudSecretRecord, int, bool)?
  nextcloudDiscovery;
  final DavOnboardingDiscovery Function(CalDavSecretRecord, int, bool)?
  caldavDiscovery;
  NextcloudLoginFlowV2? _sessionFlow;

  Future<(NextcloudLoginFlowResult, NextcloudTrustPolicy?)> _login(
    String enteredServer,
    DavCancellationToken? cancellation,
    NextcloudTrustPolicy? previous,
    NextcloudTrustReviewer? review, {
    String? accountId,
    int? expectedGeneration,
    NextcloudCanonicalServerReviewer? reviewCanonicalServer,
  }) async {
    final factory = nextcloudClients;
    if (factory == null) {
      return (
        await _nextcloudLoginFlow.start(
          enteredServer,
          cancellationToken: cancellation,
          reviewCanonicalServer: reviewCanonicalServer,
        ),
        previous,
      );
    }
    final owner = 'onboarding:${_idFactory()}';
    final authority = normalizeNextcloudLoginServer(enteredServer);
    var policy = previous?.bind(owner);
    Future<NextcloudLoginFlowResult> attempt() async {
      http.Client client = factory.create(
        owner: owner,
        authority: authority,
        policy: policy,
      );
      if (accountId != null) {
        final id = accountId;
        client = AuthorizationLeasedHttpClient(
          delegate: client,
          runLease: (work) => _persistence.runShared(id, work),
          validate: () async {
            if (await _persistence.generation(id) != expectedGeneration ||
                await _accountsRepository.accountById(id) == null) {
              throw const DavException(
                kind: DavErrorKind.cancelled,
                code: 'NextcloudStaleLoginSession',
                safeMessage: 'The account changed during authorization.',
              );
            }
          },
        );
      }
      final flow = _nextcloudLoginFlow.withClient(client);
      _sessionFlow = flow;
      try {
        return await flow.start(
          enteredServer,
          cancellationToken: cancellation,
          reviewCanonicalServer: reviewCanonicalServer,
        );
      } finally {
        flow.cancel();
        client.close();
        _sessionFlow = null;
      }
    }

    try {
      try {
        final login = await attempt();
        return (login, login.canonicalServer == authority ? policy : null);
      } on NextcloudCertificateException catch (challenge) {
        if (previous != null || review == null) rethrow;
        policy = await review(challenge, owner);
        cancellation?.throwIfCancelled();
        if (policy == null) rethrow;
        policy.requireScope(owner, authority);
        return (
          await attempt(),
          policy,
        ); // one explicit approval, one new attempt
      }
    } finally {
      factory.invalidate(owner);
    }
  }

  /// Reconnects must verify the existing account against the new login.
  Future<DavAccountConnectionResult> connectNextcloud({
    required String enteredServer,
    NextcloudTrustReviewer? reviewCertificate,
    NextcloudCanonicalServerReviewer? reviewCanonicalServer,
    String? reconnectingAccountId,
    DavCancellationToken? cancellationToken,
  }) async {
    if (reconnectingAccountId != null) {
      return reconnectNextcloud(
        accountId: reconnectingAccountId,
        enteredServer: enteredServer,
        reviewCertificate: reviewCertificate,
        reviewCanonicalServer: reviewCanonicalServer,
        cancellationToken: cancellationToken,
      );
    }
    final (login, policy) = await _login(
      enteredServer,
      cancellationToken,
      null,
      reviewCertificate,
      reviewCanonicalServer: reviewCanonicalServer,
    );
    cancellationToken?.throwIfCancelled();
    return _connectNextcloudLogin(
      login,
      trustPolicy:
          login.canonicalServer == normalizeNextcloudLoginServer(enteredServer)
          ? policy
          : null,
      reviewCertificate: reviewCertificate,
      cancellationToken: cancellationToken,
    );
  }

  Future<DavAccountConnectionResult> reconnectNextcloud({
    required String accountId,
    required String enteredServer,
    NextcloudTrustReviewer? reviewCertificate,
    NextcloudCanonicalServerReviewer? reviewCanonicalServer,
    DavCancellationToken? cancellationToken,
  }) async {
    final account = await _accountsRepository.accountById(accountId);
    if (account == null || account.provider != BusyProvider.nextcloud) {
      throw const DavException(
        kind: DavErrorKind.authentication,
        code: 'DavNextcloudAccountUnavailable',
        safeMessage: 'The Nextcloud account could not be reconnected.',
      );
    }
    final generation = await _persistence.generation(accountId);
    final previous = await _persistence.readCurrentCredential(accountId);
    if (previous is! NextcloudSecretRecord) {
      throw const SecretStoreCorruptException(
        'Nextcloud credential unavailable.',
      );
    }
    final (login, policy) = await _login(
      enteredServer,
      cancellationToken,
      previous.trustPolicy,
      reviewCertificate,
      accountId: accountId,
      expectedGeneration: generation,
      reviewCanonicalServer: reviewCanonicalServer,
    );
    cancellationToken?.throwIfCancelled();
    final authority = normalizeAccountAuthority(
      BusyProvider.nextcloud,
      authority: login.canonicalServer.toString(),
    );
    final providerId = normalizeProviderAccountId(
      BusyProvider.nextcloud,
      login.loginName,
    );
    if (authority != account.authority ||
        providerId != account.providerAccountId) {
      throw const DavException(
        kind: DavErrorKind.authentication,
        code: 'DavNextcloudReconnectIdentityMismatch',
        safeMessage: 'Nextcloud returned a different account during reconnect.',
      );
    }
    final result = await _connectNextcloudLogin(
      login,
      trustPolicy:
          login.canonicalServer == normalizeNextcloudLoginServer(enteredServer)
          ? policy
          : null,
      reviewCertificate: reviewCertificate,
      cancellationToken: cancellationToken,
      expectedAccountId: accountId,
      expectedGeneration: generation,
    );
    if (result.accountId != accountId) {
      throw const DavException(
        kind: DavErrorKind.protocol,
        code: 'DavNextcloudReconnectAccountMismatch',
        safeMessage: 'The Nextcloud account identity could not be restored.',
      );
    }
    return result;
  }

  Future<DavAccountConnectionResult> _connectNextcloudLogin(
    NextcloudLoginFlowResult login, {
    NextcloudTrustPolicy? trustPolicy,
    NextcloudTrustReviewer? reviewCertificate,
    DavCancellationToken? cancellationToken,
    String? expectedAccountId,
    int? expectedGeneration,
  }) async {
    final credential = NextcloudSecretRecord(
      canonicalServer: login.canonicalServer,
      loginName: login.loginName,
      appPassword: login.appPassword,
      trustPolicy: trustPolicy,
    );
    Future<DavAccountConnectionResult> connect(
      NextcloudSecretRecord credential,
    ) => _connect(
      provider: BusyProvider.nextcloud,
      authority: credential.canonicalServer,
      providerAccountId: credential.loginName,
      credential: credential,
      basicCredential: DavBasicCredential(
        username: credential.loginName,
        password: credential.appPassword,
      ),
      calendarsEnabled: true,
      tasksEnabled: true,
      displayName: credential.loginName,
      expectedAccountId: expectedAccountId,
      expectedGeneration: expectedGeneration,
      cancellationToken: cancellationToken,
    );
    try {
      return await connect(credential);
    } on NextcloudCertificateException catch (challenge) {
      if (trustPolicy != null || reviewCertificate == null) rethrow;
      final owner = 'canonical:${_idFactory()}';
      final approved = await reviewCertificate(challenge, owner);
      cancellationToken?.throwIfCancelled();
      if (approved == null) rethrow;
      approved.requireScope(owner, login.canonicalServer);
      return connect(
        NextcloudSecretRecord(
          canonicalServer: login.canonicalServer,
          loginName: login.loginName,
          appPassword: login.appPassword,
          trustPolicy: approved,
        ),
      );
    }
  }

  void cancelNextcloudLogin() {
    _nextcloudLoginFlow.cancel();
    _sessionFlow?.cancel();
  }

  Future<void> replaceNextcloudTrust({
    required String accountId,
    required int expectedGeneration,
    required NextcloudTrustPolicy? policy,
  }) async {
    final account = await _accountsRepository.accountById(accountId);
    final previous = await _persistence.readCurrentCredential(accountId);
    if (account == null ||
        previous is! NextcloudSecretRecord ||
        await _persistence.generation(accountId) != expectedGeneration) {
      throw const DavException(
        kind: DavErrorKind.cancelled,
        code: 'NextcloudStaleCertificateApproval',
        safeMessage: 'The account changed during certificate review.',
      );
    }
    policy?.requireScope(accountId, previous.canonicalServer);
    final credential = NextcloudSecretRecord(
      canonicalServer: previous.canonicalServer,
      loginName: previous.loginName,
      appPassword: previous.appPassword,
      trustPolicy: policy,
    );
    await _connect(
      provider: BusyProvider.nextcloud,
      authority: credential.canonicalServer,
      providerAccountId: credential.loginName,
      credential: credential,
      basicCredential: DavBasicCredential(
        username: credential.loginName,
        password: credential.appPassword,
      ),
      calendarsEnabled: account.calendarsEnabled,
      tasksEnabled: account.tasksEnabled,
      displayName: account.displayName ?? credential.loginName,
      email: account.email,
      expectedAccountId: accountId,
      expectedGeneration: expectedGeneration,
      activateAccount: false,
    );
  }

  Future<void> replaceCalDavTrust({
    required String accountId,
    required int expectedGeneration,
    required NextcloudTrustPolicy? policy,
    bool revalidateConnection = false,
  }) async {
    final account = await _accountsRepository.accountById(accountId);
    final previous = await _persistence.readCurrentCredential(accountId);
    if (account?.provider != BusyProvider.caldav ||
        previous is! CalDavSecretRecord ||
        account!.authority != previous.serviceAuthority.toString() ||
        account.providerAccountId != previous.username ||
        await _persistence.generation(accountId) != expectedGeneration) {
      throw const DavException(
        kind: DavErrorKind.cancelled,
        code: 'DavStaleCertificateApproval',
        safeMessage: 'The account changed during certificate review.',
      );
    }
    policy?.requireScope(accountId, previous.serviceAuthority);
    // Removing private trust must take effect even while the old certificate
    // is still in use or the server is unreachable. Normal revalidation is
    // required before blocked work can resume.
    if (policy == null && !revalidateConnection) {
      await _serialized(
        accountId,
        () => _persistence.commit(
          accountId: accountId,
          expectedGeneration: expectedGeneration,
          candidate: previous.withTrustPolicy(null),
          requireExisting: true,
          activateAccount: false,
          persistAccount: () async {},
        ),
      );
      return;
    }
    await _connect(
      provider: BusyProvider.caldav,
      authority: previous.serviceAuthority,
      providerAccountId: previous.username,
      credential: previous.withTrustPolicy(policy),
      basicCredential: DavBasicCredential(
        username: previous.username,
        password: previous.password,
      ),
      calendarsEnabled: account.calendarsEnabled,
      tasksEnabled: account.tasksEnabled,
      displayName: account.displayName ?? previous.username,
      expectedAccountId: accountId,
      expectedGeneration: expectedGeneration,
      activateAccount: false,
    );
  }

  Future<DavAccountConnectionResult> replaceAppleAppSpecificPassword({
    required String accountId,
    required String appSpecificPassword,
    DavCancellationToken? cancellationToken,
  }) async {
    final account = await _accountsRepository.accountById(accountId);
    final previous = await _secretStore.readCredential(accountId);
    if (account == null ||
        account.provider != BusyProvider.appleICloud ||
        previous is! AppleICloudSecretRecord) {
      throw const DavException(
        kind: DavErrorKind.authentication,
        code: 'DavAppleAccountUnavailable',
        safeMessage: 'The Apple iCloud account could not be reconnected.',
      );
    }
    final replacement = AppleICloudSecretRecord(
      username: previous.username,
      appSpecificPassword: appSpecificPassword,
    );
    return _connect(
      provider: account.provider,
      authority: Uri.parse(account.authority),
      providerAccountId: account.providerAccountId,
      credential: replacement,
      basicCredential: DavBasicCredential(
        username: replacement.username,
        password: replacement.appSpecificPassword,
      ),
      calendarsEnabled: true,
      tasksEnabled: false,
      displayName: account.displayName ?? replacement.username,
      email: account.email,
      expectedAccountId: accountId,
      expectedGeneration: await _persistence.generation(accountId),
      activateAccount: false,
      cancellationToken: cancellationToken,
    );
  }

  Future<DavAccountRemovalResult> removeAccount(String accountId) {
    final running = _removing[accountId];
    if (running != null) return running;
    for (final token in _accountWork[accountId] ?? <DavCancellationToken>{}) {
      token.cancel();
    }
    onAccountRemovalStarting?.call(accountId);
    late final Future<DavAccountRemovalResult> operation;
    operation =
        _serialized(accountId, () async {
          try {
            return await _persistence.runRemoval(accountId, (snapshot) async {
              final account = await _accountsRepository.accountById(accountId);
              final credential = snapshot.credential;
              // The journal restores the secret and selection if SQLite deletion fails.
              // Revoke only after local commit so a failed removal keeps a usable account.
              await _persistence.removeCoherently(
                accountId,
                () async {},
                () async {
                  await persistLinkedAccountRemoval?.call(accountId);
                  await _accountsRepository.deleteAccount(accountId);
                },
                manageNativeBinding: false,
              );
              onAccountRemoved?.call();
              var attempted = false, succeeded = false;
              String? failureCode;
              if (account?.provider == BusyProvider.nextcloud &&
                  credential is NextcloudSecretRecord &&
                  _nextcloudCredentialRevoker != null) {
                attempted = true;
                try {
                  await _nextcloudCredentialRevoker(
                    accountId: accountId,
                    credential: credential,
                  );
                  succeeded = true;
                } on DavException catch (error) {
                  failureCode = error.code;
                } on Object {
                  failureCode = 'NextcloudAppPasswordRevocationFailed';
                }
              }
              return DavAccountRemovalResult(
                remoteRevocationAttempted: attempted,
                remoteRevocationSucceeded: succeeded,
                remoteFailureCode: failureCode,
              );
            }, prepare: () async => onAccountRemoving?.call(accountId));
          } on Object catch (error, stack) {
            // Preparation itself may have detached a worker before failing.
            try {
              final canRestore = await _persistence.run(
                accountId,
                () => _persistence.removalRecoveryAvailable(accountId),
              );
              // Retain the account gate and removal receipt while restoring,
              // but release authorization first: binding contacts reads the
              // verified credential through that same non-reentrant boundary.
              // The contacts lifecycle also checks identity and generation.
              if (canRestore) await onAccountRemovalFailed?.call(accountId);
            } on Object {
              /* retain original failure */
            }
            Error.throwWithStackTrace(error, stack);
          }
        }).whenComplete(() {
          _removing.remove(accountId);
          onAccountRemovalFinished?.call(accountId);
        });
    _removing[accountId] = operation;
    return operation;
  }

  /// Revalidate the saved credential without changing identity or registration.
  /// Discovery must succeed before blocked accounts or queued writes are enabled.
  Future<DavAccountConnectionResult> revalidateAccount(
    String accountId, {
    DavCancellationToken? cancellationToken,
  }) async {
    final account = await _accountsRepository.accountById(accountId);
    final generation = await _persistence.generation(accountId);
    final secret = await _persistence.readCurrentCredential(accountId);
    if (account?.provider == BusyProvider.caldav &&
        secret is CalDavSecretRecord &&
        secret.serviceAuthority.toString() == account!.authority &&
        secret.username == account.providerAccountId) {
      return _connect(
        provider: BusyProvider.caldav,
        authority: secret.serviceAuthority,
        providerAccountId: secret.username,
        credential: secret,
        basicCredential: DavBasicCredential(
          username: secret.username,
          password: secret.password,
        ),
        calendarsEnabled: account.calendarsEnabled,
        tasksEnabled: account.tasksEnabled,
        displayName: account.displayName ?? secret.username,
        cancellationToken: cancellationToken,
        expectedAccountId: accountId,
        expectedGeneration: generation,
        activateAccount: false,
      );
    }
    if (account == null ||
        secret is! NextcloudSecretRecord ||
        account.provider != BusyProvider.nextcloud ||
        secret.canonicalServer.toString() != account.authority ||
        secret.loginName != account.providerAccountId) {
      throw const DavException(
        kind: DavErrorKind.authentication,
        code: 'DavCredentialsRevoked',
        safeMessage: 'Reconnect this account to restore its credential.',
      );
    }
    return _connect(
      provider: account.provider,
      authority: secret.canonicalServer,
      providerAccountId: account.providerAccountId,
      credential: secret,
      basicCredential: DavBasicCredential(
        username: secret.loginName,
        password: secret.appPassword,
      ),
      calendarsEnabled: account.calendarsEnabled,
      tasksEnabled: account.tasksEnabled,
      displayName: account.displayName ?? secret.loginName,
      email: account.email,
      cancellationToken: cancellationToken,
      expectedAccountId: accountId,
      expectedGeneration: generation,
      activateAccount: false,
    );
  }

  Future<DavAccountConnectionResult> _connect({
    required BusyProvider provider,
    required Uri authority,
    required String providerAccountId,
    required SecretRecord credential,
    required DavBasicCredential basicCredential,
    required bool calendarsEnabled,
    required bool tasksEnabled,
    required String displayName,
    String? email,
    String? expectedAccountId,
    int? expectedGeneration,
    bool activateAccount = true,
    DavCancellationToken? cancellationToken,
  }) async {
    final normalizedAuthority = normalizeAccountAuthority(
      provider,
      authority: authority.toString(),
    );
    final normalizedProviderAccountId = normalizeProviderAccountId(
      provider,
      providerAccountId,
    );
    await _persistence.recover();
    cancellationToken?.throwIfCancelled();
    final existing =
        await (_database.select(_database.accounts)..where(
              (row) =>
                  row.provider.equals(provider.storageValue) &
                  row.authority.equals(normalizedAuthority) &
                  row.providerAccountId.equals(normalizedProviderAccountId),
            ))
            .getSingleOrNull();
    if ((provider == BusyProvider.nextcloud ||
            provider == BusyProvider.caldav) &&
        expectedAccountId == null &&
        existing != null) {
      throw const DavException(
        kind: DavErrorKind.conflict,
        code: 'DavAccountAlreadyConnected',
        safeMessage:
            'This account is already connected. Use its Reconnect action.',
      );
    }
    final accountId =
        existing?.id ?? '${provider.storageValue}:${_idFactory()}';
    if (expectedAccountId != null && existing?.id != expectedAccountId ||
        _removing.containsKey(accountId)) {
      throw const DavException(
        kind: DavErrorKind.cancelled,
        code: 'DavAccountChanged',
        safeMessage: 'The account changed during connection.',
      );
    }
    final generation =
        expectedGeneration ?? await _persistence.generation(accountId);
    final token = DavCancellationToken();
    final subscription = cancellationToken?.cancellations.listen(
      (_) => token.cancel(),
    );
    if (cancellationToken?.isCancelled == true) token.cancel();
    (_accountWork[accountId] ??= {}).add(token);
    try {
      token.throwIfCancelled();
      if (credential is NextcloudSecretRecord &&
          credential.trustPolicy != null) {
        credential = NextcloudSecretRecord(
          canonicalServer: credential.canonicalServer,
          loginName: credential.loginName,
          appPassword: credential.appPassword,
          trustPolicy: credential.trustPolicy!.bind(accountId),
        );
      }
      if (credential is CalDavSecretRecord && credential.trustPolicy != null) {
        final policy = credential.trustPolicy!;
        if (existing != null) policy.requireScope(accountId, authority);
        credential = credential.withTrustPolicy(policy.bind(accountId));
      }
      final discover = credential is NextcloudSecretRecord
          ? nextcloudDiscovery?.call(
                  credential,
                  generation,
                  existing != null,
                ) ??
                _discover
          : credential is CalDavSecretRecord
          ? caldavDiscovery?.call(credential, generation, existing != null) ??
                _discover
          : _discover;
      final discovery = await _waitForDiscovery(
        discover(
          accountId: accountId,
          provider: provider,
          accountAuthority: Uri.parse(normalizedAuthority),
          credential: basicCredential,
          cancellationToken: token,
        ),
        token,
      );
      _validateDiscovery(discovery, accountId: accountId, provider: provider);
      if (provider == BusyProvider.caldav) {
        await _validateCalDavIdentity(discovery, accountId);
      }
      var beganCommit = false;
      final committing = _serialized(accountId, () {
        beganCommit = true;
        return _persistence.commit(
          accountId: accountId,
          expectedGeneration: generation,
          candidate: credential,
          requireExisting: existing != null,
          activateAccount: activateAccount,
          validateCandidate: token.throwIfCancelled,
          persistAccount: () async {
            if (provider == BusyProvider.caldav) {
              await _validateCalDavIdentity(discovery, accountId);
            }
            final previousState =
                (await (_database.select(
                      _database.accounts,
                    )..where((r) => r.id.equals(accountId))).getSingleOrNull())
                    ?.authState;
            await _accountsRepository.upsertSignedInAccount(
              id: accountId,
              provider: provider,
              providerAccountId: normalizedProviderAccountId,
              authority: normalizedAuthority,
              credentialKind: credential.kind,
              displayName: displayName,
              email: email,
              grantedScopes: '',
              calendarsEnabled: calendarsEnabled,
              tasksEnabled: tasksEnabled,
            );
            await _discoveryRepository.commitSuccessfulInventory(discovery);
            if (previousState == accountAuthStatePermissionChanged) {
              await (_database.update(
                _database.accounts,
              )..where((r) => r.id.equals(accountId))).write(
                const AccountsCompanion(
                  authState: Value(accountAuthStatePermissionChanged),
                ),
              );
              await DavPendingOperationsReplayer(
                database: _database,
                accountId: accountId,
                objectRepository: DavObjectRepository(database: _database),
                serviceFactory:
                    ({required account, required collection}) async =>
                        throw StateError(
                          'Permission revalidation cannot dispatch mutations.',
                        ),
              ).revalidatePermissionsAfterDiscovery();
            }
            await _requeueAuthenticationBlockedOperations(accountId);
          },
        );
      });
      await Future.any<void>([
        committing,
        token.whenCancelled.then((_) async {
          // Queued work has no durable side effects. Let its caller finish so
          // parent removal can drain contacts without waiting on its own gate.
          if (!beganCommit) token.throwIfCancelled();
          // Once secure persistence starts, wait for its verified rollback or
          // commit. Returning early could let a late secret overwrite recovery.
          await committing;
        }),
      ]);
      // A late cancellation cannot undo the accepted SQLite/credential commit.
      return DavAccountConnectionResult(
        accountId: accountId,
        discovery: discovery,
      );
    } finally {
      await subscription?.cancel();
      _accountWork[accountId]?.remove(token);
      if (_accountWork[accountId]?.isEmpty == true) {
        _accountWork.remove(accountId);
      }
    }
  }

  Future<void> _validateCalDavIdentity(
    DavDiscoveryResult discovery,
    String accountId,
  ) async {
    // Aliases and redirects can reach the same principal/home from distinct
    // entered URLs. Reject a duplicate verified identity; never silently
    // replace another account's credentials or merge cached data.
    final identities =
        await (_database.select(_database.davAccountServices)..where(
              (row) =>
                  row.principalHref.equals(
                    discovery.service.principalHref.toString(),
                  ) &
                  row.calendarHomeHref.equals(
                    discovery.service.calendarHomeHref.toString(),
                  ) &
                  row.canonicalOrigin.equals(
                    discovery.service.canonicalOrigin.toString(),
                  ),
            ))
            .get();
    for (final identity in identities) {
      final remote = await _accountsRepository.accountById(identity.accountId);
      if (remote?.provider == BusyProvider.caldav &&
          identity.accountId != accountId) {
        throw const DavException(
          kind: DavErrorKind.conflict,
          code: 'DavAccountAlreadyConnected',
          safeMessage:
              'This account is already connected. Use its Reconnect action.',
        );
      }
    }
    {
      final old = await (_database.select(
        _database.davAccountServices,
      )..where((row) => row.accountId.equals(accountId))).getSingleOrNull();
      if (old != null &&
          (old.principalHref != discovery.service.principalHref.toString() ||
              old.calendarHomeHref !=
                  discovery.service.calendarHomeHref.toString())) {
        throw const DavException(
          kind: DavErrorKind.conflict,
          code: 'DavReconnectionIdentityChanged',
          safeMessage: 'The server returned a different account identity.',
        );
      }
    }
  }

  Future<DavDiscoveryResult> _waitForDiscovery(
    Future<DavDiscoveryResult> discovery,
    DavCancellationToken token,
  ) =>
      Future.any([
        discovery,
        token.whenCancelled.then<DavDiscoveryResult>((_) {
          token.throwIfCancelled();
          throw StateError('Unreachable cancellation');
        }),
      ]).then((result) {
        token.throwIfCancelled();
        return result;
      });

  Future<void> _requeueAuthenticationBlockedOperations(String accountId) async {
    await (_database.update(_database.pendingOps)..where(
          (row) =>
              row.accountId.equals(accountId) &
              row.operationType.like('dav.%') &
              row.state.equals('auth_blocked'),
        ))
        .write(
          PendingOpsCompanion(
            state: const Value('pending'),
            retryClassification: const Value('credential_replaced'),
            attemptCount: const Value(0),
            nextAttemptAtUtc: const Value(null),
            lastErrorCode: const Value(null),
            lastErrorMessage: const Value(null),
            lastError: const Value(null),
            updatedAtUtc: Value(_nowUtc().toUtc().toIso8601String()),
          ),
        );
  }
}

void _validateDiscovery(
  DavDiscoveryResult discovery, {
  required String accountId,
  required BusyProvider provider,
}) {
  if (discovery.accountId != accountId ||
      discovery.provider != provider ||
      !discovery.service.capabilities.hasPrincipal ||
      !discovery.service.capabilities.hasCalendarHome) {
    throw const DavException(
      kind: DavErrorKind.protocol,
      code: 'DavDiscoveryIdentityMismatch',
      safeMessage: 'DAV discovery returned an invalid account identity.',
    );
  }
}
