import '../../core/auth/authorization_attempt.dart';
import '../../core/http/request_dispatch_exception.dart';
import '../../core/http/bounded_http.dart';
import '../../core/http/retry_after.dart';

import 'package:drift/drift.dart' show BooleanExpressionOperators, Value;

import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import '../../config/build_config.dart';
import '../../db/app_database.dart' show AccountsCompanion;
import '../../core/auth/oauth_registration.dart';
import '../../core/auth/registration_staging.dart';
import '../../core/auth/authorization_persistence.dart';
import '../../core/logging/redacting_logger.dart';
import '../../providers/busy_provider.dart';
import '../api/google_tasks_api_surface.dart';
import 'oauth_loopback_flow.dart';

import 'package:busymax/src/core/auth/oauth_models.dart';
import 'package:busymax/src/core/secrets/secret_store.dart';

abstract interface class OAuthGateway {
  Future<String?> get activeAccountId;

  Future<OAuthTokenSet?> readActiveTokenSet();

  Future<GoogleUserInfo?> fetchUserInfo(OAuthTokenSet tokenSet);

  Future<OAuthSignInResult> signIn({String? loginHint});

  Future<OAuthTokenSet> refreshActiveToken();

  Future<void> revokeAndSignOutAccount(String accountId);

  Future<void> revokeAuthorization(String accountId);

  Future<void> clearLocalSession({String? accountId});

  Future<void> cancelSignIn();
}

abstract interface class GoogleConnectionGateway {
  Future<OAuthSignInResult> connectGoogle(AuthorizationRequest request);
}

const googleContactsReadScope =
    'https://www.googleapis.com/auth/contacts.readonly';
const googleContactsWriteScope = 'https://www.googleapis.com/auth/contacts';

abstract interface class GoogleContactsAuthorization {
  Future<void> authorizeGoogleContacts(
    String accountId, {
    AuthorizationCancellation? cancellation,
    Future<void> Function()? persistContacts,
    bool forceAuthorization = false,
  });

  Future<String> googleContactsAuthorizationHeader(String accountId);
}

abstract interface class GoogleRemovalRevoker {
  Future<void> revokeSelectedAuthorization(
    AuthorizationRemovalSnapshot snapshot,
  );
}

class OAuthService
    implements
        OAuthGateway,
        GoogleConnectionGateway,
        GoogleContactsAuthorization,
        GoogleRemovalRevoker,
        RegistrationBindingResolver {
  OAuthService({
    required BuildConfig config,
    required http.Client httpClient,
    required SecretStore tokenStore,
    required OAuthLoopbackFlow loopbackFlow,
    DateTime Function()? nowUtc,
    RegistrationStaging? registrations,
    AuthorizationPersistence? persistence,
    Duration authorizationRevocationTimeout = const Duration(seconds: 10),
  }) : _registrations = registrations ?? RegistrationStaging(config),
       _persistence = persistence,
       _config = config,
       _httpClient = httpClient,
       _tokenStore = tokenStore,
       _loopbackFlow = loopbackFlow,
       _nowUtc = nowUtc ?? (() => DateTime.now().toUtc()),
       _authorizationRevocationTimeout = authorizationRevocationTimeout;

  final RegistrationStaging _registrations;
  final AuthorizationPersistence? _persistence;
  final Map<String, Future<OAuthTokenSet>> _refreshes = {};
  final AuthorizationAttemptOwner _attempts = AuthorizationAttemptOwner();
  final BuildConfig _config;
  final http.Client _httpClient;
  final SecretStore _tokenStore;
  final OAuthLoopbackFlow _loopbackFlow;
  final DateTime Function() _nowUtc;
  final Duration _authorizationRevocationTimeout;
  final RedactingLogger _logger = RedactingLogger(Logger('OAuthService'));
  final Map<String, int> _credentialGenerations = {};
  @override
  Future<String?> get activeAccountId => _tokenStore.readActiveAccountId();

  @override
  Future<OAuthTokenSet?> readActiveTokenSet() async {
    final accountId = await _tokenStore.readActiveAccountId();
    if (accountId == null) {
      return null;
    }
    return _readTokenSet(accountId);
  }

  Future<OAuthTokenSet?> readTokenSet(String accountId) {
    return _readTokenSet(accountId);
  }

  @override
  Future<GoogleUserInfo?> fetchUserInfo(
    OAuthTokenSet tokenSet, {
    Future<void>? cancellation,
  }) async {
    if (Platform.isAndroid || !_config.googleSetupAvailable) {
      throw const OAuthRegistrationUnavailableException();
    }
    if (tokenSet.accessToken.trim().isEmpty) {
      return null;
    }
    final response = await boundedHttpRequest(
      _httpClient,
      'GET',
      Uri.https('openidconnect.googleapis.com', '/v1/userinfo'),
      cancellation: cancellation,
      headers: {
        'Authorization': '${tokenSet.tokenType} ${tokenSet.accessToken}',
      },
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _logger.warning(
        'Google userinfo request failed with HTTP ${response.statusCode}.',
      );
      if (response.statusCode == 429 || response.statusCode >= 500) {
        throw OAuthAuthorizationException(
          'OAuthIdentityRequestFailed',
          'Account identity verification is temporarily unavailable. Try again.',
          kind: response.statusCode == 429
              ? OAuthFailureKind.throttled
              : OAuthFailureKind.temporary,
          statusCode: response.statusCode,
          retryAfter: parseHttpRetryAfter(
            response.headers['retry-after'],
            now: _nowUtc(),
          ),
        );
      }
      return null;
    }
    final decoded = decodeOAuthProviderObject(response.body);
    return GoogleUserInfo.fromJson(decoded);
  }

  Future<OAuthTokenSet> validTokenForAccount(String accountId) async {
    final tokenSet = await _readTokenSet(accountId);
    if (tokenSet == null) {
      throw const OAuthException(
        'OAuthMissingToken',
        'No OAuth token is available for this account.',
      );
    }
    if (!tokenSet.canRefresh) {
      throw const OAuthException(
        'OAuthMissingRefreshToken',
        'No refresh token is available for this account.',
      );
    }
    if (tokenSet.expiresWithin(const Duration(seconds: 60), _nowUtc())) {
      return refreshTokenForAccount(accountId);
    }
    return tokenSet;
  }

  Future<String> authorizationHeaderForAccount(String accountId) async {
    final tokenSet = await validTokenForAccount(accountId);
    return 'Bearer ${tokenSet.accessToken}';
  }

  @override
  Future<OAuthSignInResult> signIn({String? loginHint}) =>
      connectGoogle(const AuthorizationRequest.newConnection(null));

  @override
  Future<OAuthSignInResult> connectGoogle(AuthorizationRequest request) {
    final attempt = _attempts.begin(_nowUtc, request.cancellation);
    return _connectGoogle(request, attempt, const <String>{}).catchError((
      Object error,
      StackTrace stack,
    ) {
      attempt.cancel();
      _attempts.finish(attempt);
      if (request.registration case final handle?) {
        _registrations.discard(handle.id);
      }
      Error.throwWithStackTrace(error, stack);
    });
  }

  Future<OAuthSignInResult> _connectGoogle(
    AuthorizationRequest request,
    AuthorizationAttempt attempt,
    Set<String> optionalScopes,
  ) async {
    if (!_config.googleSetupAvailable) {
      throw const OAuthRegistrationUnavailableException();
    }
    final persistence = _persistence;
    if (persistence == null) {
      throw const OAuthException(
        'OAuthConfigurationRejected',
        'Account authorization storage is unavailable.',
      );
    }
    attempt.check();
    await attempt.wait(persistence.recover());
    final target = request.accountId;
    final previous = target == null
        ? null
        : request.intent == AuthorizationIntent.reconnect
        ? await attempt.wait(boundCredentialForAccount(target))
        : await attempt.wait(_existingBoundCredential(target));
    final intendedSubject = target == null
        ? null
        : previous?.subject ??
              await attempt.wait(_existingSubject(target, attempt));
    var expected = target == null
        ? 0
        : await attempt.wait(persistence.generation(target));
    attempt.check();
    final registration = request.intent == AuthorizationIntent.reconnect
        ? previous!.registration
        : request.registration == null
        ? null
        : _registrations.consume(request.registration!);
    if (registration is! GoogleDesktopRegistration) {
      throw const OAuthException(
        'OAuthSetupRequired',
        'Set up your Google Cloud project and import its Desktop OAuth JSON.',
      );
    }
    if (!_registrations.allowsGoogle(registration)) {
      throw const OAuthException(
        'OAuthConfigurationRejected',
        'This is the retiring shared client. Select a Desktop client from your own Google Cloud project.',
      );
    }
    attempt.check();
    final previousRecord = target == null
        ? null
        : await attempt.wait(persistence.readCurrentCredential(target));
    final previousScopes = previousRecord is OAuthSecretRecord
        ? previousRecord.tokenSet.scopes
        : const <String>{};
    final account = target == null
        ? null
        : await attempt.wait(
            (persistence.database.select(
              persistence.database.accounts,
            )..where((r) => r.id.equals(target))).getSingleOrNull(),
          );
    final calendar =
        account?.calendarsEnabled ?? request.registration?.calendar ?? true;
    final tasks = account?.tasksEnabled ?? request.registration?.tasks ?? true;
    if (!calendar && !tasks) {
      throw const OAuthException(
        'OAuthMissingRequiredScope',
        'Select Calendar or Tasks.',
      );
    }
    final requestedScopes = <String>{
      'openid',
      'email',
      'profile',
      if (tasks) googleTasksReadWriteScope,
      if (calendar) googleCalendarReadWriteScope,
      ...optionalScopes,
      for (final scope in previousScopes)
        if (scope == googleContactsReadScope ||
            scope == googleContactsWriteScope)
          googleContactsReadScope,
    };
    final result = await _loopbackFlow.start(
      attempt: attempt,
      authorizationEndpoint: Uri.https(
        'accounts.google.com',
        '/o/oauth2/v2/auth',
      ),
      clientId: registration.clientId,
      scope: requestedScopes.join(' '),
      extraAuthorizationParameters: const {
        'access_type': 'offline',
        'prompt': 'consent',
      },
      loginHint: previous?.subject,
    );
    attempt.check();
    final tokens = await exchangeAuthorizationCode(
      code: result.callback.code,
      codeVerifier: result.codeVerifier,
      redirectUri: result.redirectUri,
      fallbackScopeText: result.callback.scope,
      registration: registration,
      cancellation: attempt.cancellation,
    );
    if (tasks && !tokens.scopes.contains(googleTasksReadWriteScope) ||
        calendar && !tokens.scopes.contains(googleCalendarReadWriteScope)) {
      throw const OAuthException(
        'OAuthMissingRequiredScope',
        'Grant the selected Google permissions.',
      );
    }
    if (!optionalScopes.every(
      (scope) =>
          tokens.scopes.contains(scope) ||
          scope == googleContactsReadScope &&
              tokens.scopes.contains(googleContactsWriteScope),
    )) {
      throw const OAuthException(
        'OAuthMissingRequiredScope',
        'The requested Google Contacts permission was not granted.',
      );
    }
    attempt.check();
    final user = await fetchUserInfo(
      tokens,
      cancellation: attempt.cancellation,
    );
    final subject = user?.subject;
    if (subject == null || subject.isEmpty) {
      throw const OAuthException(
        'OAuthIdentityUnavailable',
        'Google account identity could not be verified. Try again.',
      );
    }
    if (target != null && intendedSubject != subject) {
      throw const OAuthException(
        'OAuthWrongAccount',
        'Authorize the account selected for reconnection.',
      );
    }
    attempt.check();
    final id = target ?? 'google:$subject';
    if (target == null) {
      expected = await persistence.generation(id);
      final matches =
          await (persistence.database.select(persistence.database.accounts)
                ..where(
                  (r) =>
                      r.provider.equals('google') &
                      r.providerAccountId.equals(subject),
                ))
              .get();
      if (matches.isNotEmpty ||
          await (_persistence?.readCurrentCredential(id) ??
                  _tokenStore.readCredential(id)) !=
              null) {
        throw const OAuthException(
          'OAuthAccountAlreadyConnected',
          'This account already exists. Use its Reconnect or Migrate action.',
        );
      }
    }
    final candidate = GoogleDesktopCredential(
      registration: registration,
      tokenSet: tokens,
      subject: subject,
      generation: expected + 1,
      transitionEligible:
          request.intent == AuthorizationIntent.reconnect &&
          previous!.transitionEligible,
    );
    return OAuthSignInResult(
      accountId: id,
      tokenSet: tokens,
      user: user,
      commit: (persistAccount) async {
        try {
          attempt.check();
          await persistence.commit(
            accountId: id,
            expectedGeneration: expected,
            candidate: candidate,
            onCommitted: attempt.committed,
            validateCandidate: () {
              attempt.check();
            },
            requireExisting: target != null,
            persistAccount: persistAccount,
          );
          attempt.committed();
        } finally {
          _attempts.finish(attempt);
        }
      },
    );
  }

  @override
  Future<void> authorizeGoogleContacts(
    String accountId, {
    AuthorizationCancellation? cancellation,
    Future<void> Function()? persistContacts,
    bool forceAuthorization = false,
  }) async {
    final attempt = _attempts.begin(_nowUtc, cancellation);
    GoogleDesktopCredential? current;
    const scope = googleContactsReadScope;
    try {
      current = await attempt.wait(boundCredentialForAccount(accountId));
      if (current == null) {
        throw const OAuthException(
          'OAuthAccountMissing',
          'The selected Google account is no longer available.',
        );
      }
      final parent = await (_persistence!.database.select(
        _persistence.database.accounts,
      )..where((r) => r.id.equals(accountId))).getSingleOrNull();
      if (!forceAuthorization &&
          parent?.authState == 'signed_in' &&
          (current.tokenSet.scopes.contains(googleContactsWriteScope) ||
              current.tokenSet.scopes.contains(scope))) {
        final usable = await attempt.wait(validTokenForAccount(accountId));
        if (!usable.scopes.contains(scope) &&
            !usable.scopes.contains(googleContactsWriteScope)) {
          throw const OAuthException(
            'OAuthContactsConsentRequired',
            'Reconnect to restore contacts permission.',
          );
        }
        if (persistContacts != null) {
          final persistence = _persistence;
          final generation = current.generation;
          await persistence.run(accountId, () async {
            attempt.check();
            if (await persistence.generation(accountId) != generation) {
              throw const OAuthException(
                'OAuthStaleAuthorization',
                'The account changed while contacts were being enabled.',
              );
            }
            await persistence.database.transaction(() async {
              attempt.check();
              await (_persistence.database.update(
                _persistence.database.accounts,
              )..where((r) => r.id.equals(accountId))).write(
                AccountsCompanion(
                  grantedScopes: Value(usable.scopes.join(' ')),
                ),
              );
              await persistContacts();
              attempt.check();
            });
          });
        }
        attempt.committed();
        return;
      }
      final result = await _connectGoogle(
        AuthorizationRequest.reconnect(accountId),
        attempt,
        <String>{scope},
      );
      await result.commit!(() async {
        // Grant metadata and the linked account share the credential commit.
        // The controller validates against the accepted grant inside this
        // transaction, rather than the parent's previous scope set.
        await (_persistence.database.update(
          _persistence.database.accounts,
        )..where((row) => row.id.equals(accountId))).write(
          AccountsCompanion(
            grantedScopes: Value(result.tokenSet.scopes.join(' ')),
            authState: const Value('signed_in'),
          ),
        );
        await persistContacts?.call();
      });
    } on OAuthException catch (error) {
      if (current == null) rethrow;
      throw AuthorizationScopedOAuthException(
        accountId: accountId,
        generation: current.generation,
        cause: error,
      );
    } finally {
      _attempts.finish(attempt);
    }
  }

  @override
  Future<String> googleContactsAuthorizationHeader(String accountId) async {
    final tokenSet = await validTokenForAccount(accountId);
    if (!tokenSet.scopes.contains(googleContactsReadScope) &&
        !tokenSet.scopes.contains(googleContactsWriteScope)) {
      throw const OAuthException(
        'OAuthContactsConsentRequired',
        'Google Contacts permission must be granted for this account.',
      );
    }
    return 'Bearer ${tokenSet.accessToken}';
  }

  Future<GoogleDesktopCredential?> _existingBoundCredential(String id) async {
    final record =
        await (_persistence?.readCurrentCredential(id) ??
            _tokenStore.readCredential(id));
    return record is GoogleDesktopCredential ? record : null;
  }

  Future<String> _existingSubject(
    String id,
    AuthorizationAttempt attempt,
  ) async {
    final account = await (_persistence!.database.select(
      _persistence.database.accounts,
    )..where((r) => r.id.equals(id))).getSingleOrNull();
    if (account == null || account.provider != 'google') {
      throw const OAuthException(
        'OAuthStaleAuthorization',
        'The selected account is unavailable.',
      );
    }
    // A previously verified provider subject is independent of its local key.
    if (account.providerAccountId.isNotEmpty &&
        account.providerAccountId != id) {
      return account.providerAccountId;
    }
    throw const OAuthException(
      'OAuthIdentityUnverified',
      'The identity of this older Google connection could not be verified. Its calendars, tasks and pending changes are preserved. Add a separate Google connection to synchronize safely; existing pending changes will remain with this account.',
    );
  }

  @override
  Future<void> establishExistingBinding(
    String id,
    BusyProvider provider,
  ) async {
    if (provider == BusyProvider.google) await boundCredentialForAccount(id);
  }

  Future<void> retireSharedAccounts() async {
    final store = _persistence;
    if (store == null || _config.useFakeProviderData) return;
    final fingerprints = await store.database
        .customSelect('SELECT fingerprint FROM retired_google_clients')
        .get();
    _registrations.restoreRetiringClients(
      fingerprints.map((row) => row.read<String>('fingerprint')),
    );
    final table = store.database.accounts;
    final rows = await (store.database.select(
      table,
    )..where((a) => a.provider.equals('google'))).get();
    for (final row in rows) {
      await store.run(row.id, () async {
        SecretRecord? saved;
        try {
          saved = await _tokenStore.readCredential(row.id);
        } on Object {
          // A locked or unavailable keyring cannot establish retirement.
          // Ordinary access independently checks the accepted credential.
          return;
        }
        if (saved is GoogleDesktopCredential) {
          if (_registrations.allowsGoogle(saved.registration)) return;
          final fingerprint = _registrations.rememberRetiringClient(
            saved.registration.clientId,
          );
          await store.database.customStatement(
            'INSERT OR IGNORE INTO retired_google_clients (fingerprint) VALUES (?)',
            [fingerprint],
          );
        } else if (saved is! OAuthSecretRecord &&
            !await store.wasPreexisting(row.id)) {
          return;
        }
        if (row.authState == 'signed_out' ||
            row.authState == 'reauth_required') {
          return;
        }
        await (store.database.update(table)..where(
              (r) => r.id.equals(row.id) & r.authState.equals(row.authState),
            ))
            .write(
              const AccountsCompanion(authState: Value('reauth_required')),
            );
      });
    }
  }

  Future<GoogleDesktopCredential> boundCredentialForAccount(String id) async {
    final record = await _existingBoundCredential(id);
    if (record != null && _registrations.allowsGoogle(record.registration)) {
      return record;
    }
    if (record != null) {
      _registrations.rememberRetiringClient(record.registration.clientId);
    }
    throw const OAuthRegistrationUnavailableException();
  }

  @override
  Future<void> cancelSignIn() async {
    final attempt = _attempts.current;
    if (attempt == null) return;
    attempt.cancel();
    await _loopbackFlow.cancelFor(attempt);
  }

  Future<OAuthTokenSet> exchangeAuthorizationCode({
    required String code,
    required String codeVerifier,
    required String redirectUri,
    String? fallbackScopeText,
    GoogleDesktopRegistration? registration,
    Future<void>? cancellation,
  }) async {
    if (registration == null || !_registrations.allowsGoogle(registration)) {
      throw const OAuthRegistrationUnavailableException();
    }
    final clientId = registration.clientId;
    final clientSecret = registration.clientSecret ?? '';
    _validateTokenExchangeParameters(
      clientId: clientId,
      code: code,
      codeVerifier: codeVerifier,
      redirectUri: redirectUri,
    );
    final tokenEndpoint = Uri.https('oauth2.googleapis.com', '/token');
    _logger.info(
      'OAuth token exchange request: '
      'endpoint=${_tokenEndpointLabel(tokenEndpoint)} '
      'redirect_uri=$redirectUri '
      'grant_type=authorization_code '
      'has_code=${code.isNotEmpty} '
      'has_code_verifier=${codeVerifier.isNotEmpty} '
      'has_client_secret=${clientSecret.isNotEmpty} '
      'client_id_suffix=${_clientIdSuffix(clientId)}',
    );

    final response = await boundedHttpRequest(
      _httpClient,
      'POST',
      tokenEndpoint,
      cancellation: cancellation,
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'client_id': clientId,
        'code': code,
        'code_verifier': codeVerifier,
        'grant_type': 'authorization_code',
        'redirect_uri': redirectUri,
        if (clientSecret.isNotEmpty) 'client_secret': clientSecret,
      },
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw codeExchangeFailure(
        'OAuthTokenExchangeFailed',
        response.body,
        response.statusCode,
        parseHttpRetryAfter(response.headers['retry-after'], now: _nowUtc()),
      );
    }

    final json = decodeOAuthProviderObject(response.body);
    return OAuthTokenSet.fromTokenEndpointJson(
      json,
      issuedAtUtc: _nowUtc(),
      fallbackScopeText: fallbackScopeText,
    );
  }

  @override
  Future<OAuthTokenSet> refreshActiveToken() async {
    final accountId = await _tokenStore.readActiveAccountId();
    if (accountId == null) {
      throw const OAuthException('OAuthMissingToken', 'No active account.');
    }

    return refreshTokenForAccount(accountId);
  }

  Future<OAuthTokenSet> refreshTokenForAccount(String accountId) {
    final running = _refreshes[accountId];
    if (running != null) return running;
    final operation = _refreshBound(accountId);
    _refreshes[accountId] = operation;
    unawaited(
      operation.then<void>(
        (_) => _refreshes.remove(accountId),
        onError: (Object _, StackTrace _) {
          _refreshes.remove(accountId);
        },
      ),
    );
    return operation;
  }

  Future<OAuthTokenSet> _refreshBound(String id) async {
    final current = await boundCredentialForAccount(id);
    await _persistence!.checkTokenCooldown(
      id,
      current.registration.clientId,
      _nowUtc(),
    );
    late final OAuthTokenSet refreshed;
    try {
      refreshed = await refreshToken(
        current.tokenSet,
        registration: current.registration,
      );
    } on OAuthRefreshException catch (error) {
      await _persistence.recordTokenCooldown(id, current, error, _nowUtc());
      rethrow;
    }
    await _persistence.writeRefresh(
      id,
      current.generation,
      current.withTokens(refreshed),
      expectedRefreshToken: current.tokenSet.refreshToken,
    );
    return refreshed;
  }

  Future<OAuthTokenSet> refreshToken(
    OAuthTokenSet current, {
    GoogleDesktopRegistration? registration,
  }) async {
    if (registration == null || !_registrations.allowsGoogle(registration)) {
      throw const OAuthRegistrationUnavailableException();
    }
    final clientId = registration.clientId;
    final clientSecret = registration.clientSecret ?? '';
    _validateTokenRefreshParameters(
      clientId: clientId,
      refreshToken: current.refreshToken,
    );
    final tokenEndpoint = Uri.https('oauth2.googleapis.com', '/token');
    _logger.info(
      'OAuth token refresh request: '
      'endpoint=${_tokenEndpointLabel(tokenEndpoint)} '
      'grant_type=refresh_token '
      'has_refresh_token=${current.refreshToken?.isNotEmpty ?? false} '
      'has_client_secret=${clientSecret.isNotEmpty} '
      'client_id_suffix=${_clientIdSuffix(clientId)}',
    );

    final response = await boundedHttpRequest(
      _httpClient,
      'POST',
      tokenEndpoint,
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'client_id': clientId,
        'grant_type': 'refresh_token',
        'refresh_token': current.refreshToken!,
        if (clientSecret.isNotEmpty) 'client_secret': clientSecret,
      },
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final details = _tokenEndpointFailureDetails(response.body);
      throw OAuthRefreshException(
        'OAuthRefreshFailed',
        _tokenEndpointFailureMessage(
          operation: 'refresh',
          response: response,
          details: details,
        ),
        statusCode: response.statusCode,
        oauthError: response.statusCode == 400 || response.statusCode == 401
            ? details?.oauthError
            : null,
        oauthErrorDescription: null,
        retryAfter: parseHttpRetryAfter(
          response.headers['retry-after'],
          now: _nowUtc(),
        ),
      );
    }

    final json = decodeOAuthProviderObject(response.body);
    return OAuthTokenSet.fromTokenEndpointJson(
      json,
      issuedAtUtc: _nowUtc(),
      existingRefreshToken: current.refreshToken,
      existingIdToken: current.idToken,
      existingScopes: current.scopes,
    );
  }

  @override
  Future<void> revokeAndSignOutAccount(String accountId) async {
    try {
      await revokeAuthorization(accountId);
    } finally {
      await clearLocalSession(accountId: accountId);
    }
  }

  @override
  Future<void> revokeAuthorization(String accountId) async {
    final tokenSet = await _readTokenSet(accountId);
    await _revokeTokenSet(tokenSet);
  }

  @override
  Future<void> revokeSelectedAuthorization(
    AuthorizationRemovalSnapshot snapshot,
  ) async {
    final record = snapshot.credential;
    // Revocation requires the token, not discovery of its issuing client or a
    // refresh. In particular an unbound preserved record needs no new login.
    await _revokeTokenSet(
      record is OAuthSecretRecord && record.provider == BusyProvider.google
          ? record.tokenSet
          : null,
    );
  }

  Future<void> _revokeTokenSet(OAuthTokenSet? tokenSet) async {
    if (Platform.isAndroid || !_config.googleSetupAvailable) {
      throw const OAuthRegistrationUnavailableException();
    }
    final token = tokenSet?.refreshToken ?? tokenSet?.accessToken;
    if (token == null || token.isEmpty) {
      throw const OAuthException(
        'OAuthRevocationUnavailable',
        'No local Google authorization is available to revoke.',
      );
    }

    late final http.Response response;
    try {
      response = await boundedHttpRequest(
        _httpClient,
        'POST',
        Uri.https('oauth2.googleapis.com', '/revoke'),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {'token': token},
        timeout: _authorizationRevocationTimeout,
      );
    } on OAuthException catch (error) {
      if (error.classification != OAuthFailureKind.timeout) rethrow;
      throw const OAuthException(
        'OAuthRevocationTimedOut',
        'Google authorization revocation timed out.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw OAuthException(
        'OAuthRevocationFailed',
        'Google authorization revocation failed '
            '(HTTP ${response.statusCode}).',
      );
    }
  }

  @override
  Future<void> clearLocalSession({String? accountId}) async {
    final targetAccountId =
        accountId ?? await _tokenStore.readActiveAccountId();
    if (targetAccountId != null) {
      _invalidateCredentialWrites(targetAccountId);
      await _tokenStore.deleteCredential(targetAccountId);
    }
    if (targetAccountId == null ||
        await _tokenStore.readActiveAccountId() == targetAccountId) {
      await _tokenStore.clearActiveAccount();
    }
  }

  void _invalidateCredentialWrites(String accountId) {
    _credentialGenerations[accountId] =
        (_credentialGenerations[accountId] ?? 0) + 1;
  }

  Future<OAuthTokenSet?> _readTokenSet(String accountId) async {
    await _tokenStore.migrateLegacyOAuthCredential(
      accountId,
      BusyProvider.google,
    );
    return (await boundCredentialForAccount(accountId)).tokenSet;
  }
}

class OAuthSignInResult {
  const OAuthSignInResult({
    required this.accountId,
    required this.tokenSet,
    this.user,
    this.commit,
  });

  final GoogleUserInfo? user;
  final AuthorizationCommit? commit;

  final String accountId;
  final OAuthTokenSet tokenSet;
}

class GoogleUserInfo {
  const GoogleUserInfo({
    this.subject,
    this.name,
    this.email,
    required this.rawJson,
  });

  factory GoogleUserInfo.fromJson(Map<String, Object?> json) {
    return GoogleUserInfo(
      subject: _nonBlankString(json['sub']),
      name: _nonBlankString(json['name']),
      email: _nonBlankString(json['email']),
      rawJson: json,
    );
  }

  final String? subject;
  final String? name;
  final String? email;
  final Map<String, Object?> rawJson;
}

String deriveAccountId(OAuthTokenSet tokenSet) {
  final subject = googleIdTokenClaims(tokenSet)['sub']?.toString().trim();
  if (subject != null && subject.isNotEmpty) {
    return 'google:$subject';
  }
  final stableInput = tokenSet.refreshToken ?? tokenSet.accessToken;
  final digest = sha256.convert(utf8.encode(stableInput)).toString();
  return 'google:${digest.substring(0, 24)}';
}

Map<String, Object?> googleIdTokenClaims(OAuthTokenSet tokenSet) {
  final idToken = tokenSet.idToken;
  if (idToken == null || idToken.isEmpty) {
    return const {};
  }
  final parts = idToken.split('.');
  if (parts.length < 2) {
    return const {};
  }
  try {
    final normalized = base64Url.normalize(parts[1]);
    final payload = utf8.decode(base64Url.decode(normalized));
    final decoded = jsonDecode(payload);
    if (decoded is Map<String, Object?>) {
      return decoded;
    }
    if (decoded is Map) {
      return decoded.cast<String, Object?>();
    }
  } on Object {
    return const {};
  }
  return const {};
}

String? _nonBlankString(Object? value) {
  final text = value is String ? value.trim() : null;
  return text == null || text.isEmpty ? null : text;
}

void _validateTokenExchangeParameters({
  required String clientId,
  required String code,
  required String codeVerifier,
  required String redirectUri,
}) {
  if (clientId.trim().isEmpty) {
    throw const OAuthException(
      'OAuthMissingClientId',
      'The imported Google Desktop OAuth configuration has no client ID.',
    );
  }
  if (code.trim().isEmpty) {
    throw const OAuthException(
      'OAuthTokenExchangeInvalidRequest',
      'OAuth token exchange is missing an authorization code.',
    );
  }
  if (codeVerifier.trim().isEmpty) {
    throw const OAuthException(
      'OAuthTokenExchangeInvalidRequest',
      'OAuth token exchange is missing the PKCE code verifier.',
    );
  }
  if (redirectUri.trim().isEmpty) {
    throw const OAuthException(
      'OAuthTokenExchangeInvalidRequest',
      'OAuth token exchange is missing the redirect URI.',
    );
  }

  final parsedRedirectUri = Uri.tryParse(redirectUri);
  if (parsedRedirectUri == null ||
      !_isAllowedLoopbackRedirectUri(parsedRedirectUri)) {
    throw const OAuthException(
      'OAuthTokenExchangeInvalidRequest',
      'OAuth token exchange redirect URI must be loopback HTTP.',
    );
  }
}

void _validateTokenRefreshParameters({
  required String clientId,
  required String? refreshToken,
}) {
  if (clientId.trim().isEmpty) {
    throw const OAuthException(
      'OAuthMissingClientId',
      'The imported Google Desktop OAuth configuration has no client ID.',
    );
  }
  if (refreshToken == null || refreshToken.trim().isEmpty) {
    throw const OAuthException(
      'OAuthMissingRefreshToken',
      'No refresh token is available.',
    );
  }
}

bool _isAllowedLoopbackRedirectUri(Uri redirectUri) {
  return redirectUri.scheme == 'http' &&
      (redirectUri.host == '127.0.0.1' || redirectUri.host == 'localhost') &&
      redirectUri.hasPort &&
      redirectUri.port > 0 &&
      redirectUri.path == '/' &&
      !redirectUri.hasQuery &&
      redirectUri.fragment.isEmpty;
}

String _tokenEndpointLabel(Uri endpoint) {
  final port = endpoint.hasPort ? ':${endpoint.port}' : '';
  return '${endpoint.scheme}://${endpoint.host}$port${endpoint.path}';
}

String _clientIdSuffix(String clientId) {
  final trimmed = clientId.trim();
  if (trimmed.isEmpty) {
    return '<empty>';
  }
  const googleClientIdSuffix = '.apps.googleusercontent.com';
  if (trimmed.endsWith(googleClientIdSuffix)) {
    return '...apps.googleusercontent.com';
  }

  final suffixLength = trimmed.length < 12 ? trimmed.length : 12;
  return '...${trimmed.substring(trimmed.length - suffixLength)}';
}

String _tokenEndpointFailureMessage({
  required String operation,
  required http.Response response,
  _TokenEndpointFailureDetails? details,
}) {
  return 'Google token $operation failed (HTTP ${response.statusCode}). Check the registration or try again after a temporary outage.';
}

_TokenEndpointFailureDetails? _tokenEndpointFailureDetails(String body) {
  final trimmedBody = body.trim();
  if (trimmedBody.isEmpty) {
    return null;
  }

  try {
    final decoded = jsonDecode(trimmedBody);
    if (decoded is Map<String, Object?>) {
      final error = redactForLog(decoded['error']).trim();
      final description = redactForLog(decoded['error_description']).trim();
      if (error.isNotEmpty && description.isNotEmpty) {
        return _TokenEndpointFailureDetails(
          '$error - $description',
          isJson: true,
          oauthError: error,
          oauthErrorDescription: description,
        );
      }
      if (error.isNotEmpty) {
        return _TokenEndpointFailureDetails(
          error,
          isJson: true,
          oauthError: error,
        );
      }
      if (description.isNotEmpty) {
        return _TokenEndpointFailureDetails(
          description,
          isJson: true,
          oauthErrorDescription: description,
        );
      }
    }
  } on FormatException {
    return _TokenEndpointFailureDetails(
      redactForLog(trimmedBody),
      isJson: false,
    );
  }

  return _TokenEndpointFailureDetails(redactForLog(trimmedBody), isJson: false);
}

class _TokenEndpointFailureDetails {
  const _TokenEndpointFailureDetails(
    this.text, {
    required this.isJson,
    this.oauthError,
    this.oauthErrorDescription,
  });

  final String text;
  final bool isJson;
  final String? oauthError;
  final String? oauthErrorDescription;
}
