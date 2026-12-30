import 'package:busymax/src/core/auth/authorization_attempt.dart';

import '../../support/oauth_binding_fixture.dart';

import 'package:busymax/src/core/auth/oauth_registration.dart';
import 'package:busymax/src/core/auth/registration_staging.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:logging/logging.dart';
import 'package:busymax/src/config/build_config.dart';
import 'package:busymax/src/google_tasks/api/google_tasks_api_surface.dart';
import 'package:busymax/src/google_tasks/oauth/oauth_loopback_flow.dart';
import 'package:busymax/src/core/auth/oauth_models.dart';
import 'package:busymax/src/google_tasks/oauth/oauth_service.dart';
import 'package:busymax/src/core/secrets/secret_store.dart';
import 'package:busymax/src/providers/busy_provider.dart';

void main() {
  for (final scenario in [
    (400, 'invalid_client', OAuthFailureKind.clientRejected),
    (429, 'invalid_grant', OAuthFailureKind.throttled),
    (503, 'invalid_grant', OAuthFailureKind.temporary),
  ]) {
    test(
      'refresh HTTP ${scenario.$1} safely classifies ${scenario.$2}',
      () async {
        final store = InMemorySecretStore();
        await store.saveOAuthTokenSet(
          'google-a',
          BusyProvider.google,
          const OAuthTokenSetFixture().tokenSet,
        );
        final persistence = await seedBoundFixtures(store);
        var requests = 0;
        final service = OAuthService(
          config: _config,
          tokenStore: store,
          persistence: persistence,
          loopbackFlow: OAuthLoopbackFlow(),
          httpClient: MockClient((request) async {
            requests++;
            return http.Response(
              jsonEncode({
                'error': scenario.$2,
                'error_description': 'synthetic-sensitive-provider-description',
              }),
              scenario.$1,
              headers: {'retry-after': '7200'},
            );
          }),
        );
        await expectLater(
          service.refreshTokenForAccount('google-a'),
          throwsA(
            isA<OAuthRefreshException>()
                .having((error) => error.classification, 'kind', scenario.$3)
                .having(
                  (error) => error.toString(),
                  'safe error',
                  isNot(contains('synthetic-sensitive-provider-description')),
                ),
          ),
        );
        expect(requests, 1);
        expect(await persistence.generation('google-a'), 1);
        expect(
          await store.readCredential('google-a'),
          isA<GoogleDesktopCredential>(),
        );
        if (scenario.$1 >= 429) {
          final rows = await persistence.database
              .select(persistence.database.domainSyncSchedules)
              .get();
          expect(rows, hasLength(1));
          expect(
            DateTime.parse(rows.single.cooldownUntilUtc!)
                .difference(DateTime.now().toUtc()),
            greaterThan(const Duration(minutes: 119)),
          );
        }
      },
    );
  }

  test('fetchUserInfo reads Google profile from OpenID userinfo', () async {
    late http.Request captured;
    final service = OAuthService(
      config: _config,
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'sub': 'google-subject',
            'name': 'Google User',
            'email': 'google@example.com',
          }),
          200,
        );
      }),
      tokenStore: InMemorySecretStore(),
      loopbackFlow: OAuthLoopbackFlow(),
      nowUtc: () => DateTime.utc(2026, 6, 4),
    );

    final userInfo = await service.fetchUserInfo(
      OAuthTokenSet(
        accessToken: 'access-token',
        expiresAtUtc: DateTime.utc(2026, 6, 4, 1),
        tokenType: 'Bearer',
        scopes: Set<String>.of(googleBusyMaxOAuthScopes),
      ),
    );

    expect(captured.url.host, 'openidconnect.googleapis.com');
    expect(captured.url.path, '/v1/userinfo');
    expect(captured.headers['Authorization'], 'Bearer access-token');
    expect(userInfo?.subject, 'google-subject');
    expect(userInfo?.name, 'Google User');
    expect(userInfo?.email, 'google@example.com');
  });

  test('existing Google contacts grant enables contacts without replacing the credential', () async {
    final store = InMemorySecretStore();
    final tokenSet = const OAuthTokenSetFixture().tokenSet.copyWith(
      scopes: {...googleBusyMaxOAuthScopes, googleContactsWriteScope},
    );
    await store.saveOAuthTokenSet(
      'google:subject',
      BusyProvider.google,
      tokenSet,
    );
    final persistence = await seedBoundFixtures(store);
    final service = OAuthService(
      config: _config,
      tokenStore: store,
      persistence: persistence,
      loopbackFlow: OAuthLoopbackFlow(),
      httpClient: MockClient(
        (_) async => throw StateError('No network request allowed'),
      ),
      nowUtc: () => DateTime.utc(2026, 6, 4),
    );
    var contactsCommits = 0;

    await service.authorizeGoogleContacts(
      'google:subject',

      persistContacts: () async {
        contactsCommits++;
      },
    );

    expect(contactsCommits, 1);
    expect(
      await service.googleContactsAuthorizationHeader('google:subject'),
      'Bearer access',
    );
    final credential = await persistence.readCurrentCredential(
      'google:subject',
    );
    expect(credential, isA<GoogleDesktopCredential>());
    final googleCredential = credential! as GoogleDesktopCredential;
    expect(googleCredential.tokenSet.refreshToken, 'refresh');
    expect(
      googleCredential.tokenSet.scopes,
      contains(googleContactsWriteScope),
    );
  });

  test(
    'Google contacts header rejects an account without a contacts grant',
    () async {
      final store = InMemorySecretStore();
      await store.saveOAuthTokenSet(
        'google:subject',
        BusyProvider.google,
        const OAuthTokenSetFixture().tokenSet,
      );
      final persistence = await seedBoundFixtures(store);
      final service = OAuthService(
        config: _config,
        tokenStore: store,
        persistence: persistence,
        loopbackFlow: OAuthLoopbackFlow(),
        httpClient: MockClient(
          (_) async => throw StateError('No network request allowed'),
        ),
        nowUtc: () => DateTime.utc(2026, 6, 4),
      );

      await expectLater(
        service.googleContactsAuthorizationHeader('google:subject'),
        throwsA(
          isA<OAuthException>().having(
            (error) => error.code,
            'code',
            'OAuthContactsConsentRequired',
          ),
        ),
      );
    },
  );

  test('token exchange without configured client secret does not send client_secret', () async {
    late http.Request captured;
    final service = OAuthService(
      config: _config,
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'access_token': 'access',
            'refresh_token': 'refresh',
            'expires_in': 3600,
            'scope': 'https://www.googleapis.com/auth/tasks',
            'token_type': 'Bearer',
          }),
          200,
        );
      }),
      tokenStore: InMemorySecretStore(),
      loopbackFlow: OAuthLoopbackFlow(),
      nowUtc: () => DateTime.utc(2026, 6, 4),
    );

    final tokenSet = await service.exchangeAuthorizationCode(
      registration: _imported,
      code: 'code',
      codeVerifier: 'verifier',
      redirectUri: 'http://127.0.0.1:1234/',
    );

    expect(
      captured.headers['Content-Type'],
      'application/x-www-form-urlencoded',
    );
    expect(Uri.splitQueryString(captured.body), {
      'client_id': 'client-id.apps.googleusercontent.com',
      'code': 'code',
      'code_verifier': 'verifier',
      'grant_type': 'authorization_code',
      'redirect_uri': 'http://127.0.0.1:1234/',
    });
    expect(captured.body, isNot(contains('client_secret')));
    expect(tokenSet.refreshToken, 'refresh');
  });

  test(
    'token exchange uses fallback scopes when response omits scope',
    () async {
      final service = OAuthService(
        config: _config,
        httpClient: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'access_token': 'access',
              'refresh_token': 'refresh',
              'expires_in': 3600,
              'token_type': 'Bearer',
            }),
            200,
          );
        }),
        tokenStore: InMemorySecretStore(),
        loopbackFlow: OAuthLoopbackFlow(),
        nowUtc: () => DateTime.utc(2026, 6, 4),
      );

      final tokenSet = await service.exchangeAuthorizationCode(
        registration: _imported,
        code: 'code',
        codeVerifier: 'verifier',
        redirectUri: 'http://127.0.0.1:1234/',
        fallbackScopeText:
            '$googleTasksReadWriteScope $googleCalendarReadWriteScope',
      );

      expect(tokenSet.scopes, {
        googleTasksReadWriteScope,
        googleCalendarReadWriteScope,
      });
    },
  );

  test(
    'Google new connection requires explicit setup even with shared values',
    () async {
      final service = OAuthService(
        config: _config,
        httpClient: MockClient(
          (_) async => throw StateError('No request allowed'),
        ),
        tokenStore: InMemorySecretStore(),
        loopbackFlow: OAuthLoopbackFlow(),
      );
      await expectLater(service.signIn(), throwsA(isA<OAuthException>()));
    },
  );

  test(
    'Google configured candidate uses callback scopes and remains staged',
    () async {
      final store = InMemorySecretStore();
      final persistence = await seedBoundFixtures(store);
      final staging = RegistrationStaging(_config);
      addTearDown(staging.dispose);
      final flow = _FakeOAuthLoopbackFlow(
        callback: const OAuthCallbackResult(
          code: 'code',
          scope: '$googleTasksReadWriteScope $googleCalendarReadWriteScope',
        ),
      );
      final service = OAuthService(
        config: _config,
        tokenStore: store,
        persistence: persistence,
        registrations: staging,
        loopbackFlow: flow,
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode(
              request.method == 'GET'
                  ? {'sub': 'subject'}
                  : {
                      'access_token': 'access',
                      'refresh_token': 'refresh',
                      'expires_in': 3600,
                    },
            ),
            200,
          ),
        ),
      );
      final result = await service.connectGoogle(
        AuthorizationRequest.newConnection(
          staging.stage(
            const GoogleDesktopRegistration(
              clientId: 'owned.apps.googleusercontent.com',
              projectId: 'owned-project',
            ),
          ),
        ),
      );
      expect(result.tokenSet.scopes, {
        googleTasksReadWriteScope,
        googleCalendarReadWriteScope,
      });
      expect(await store.readCredential(result.accountId), isNull);
    },
  );

  test(
    'Google different-client connection without offline access cannot commit',
    () async {
      final store = InMemorySecretStore();
      final persistence = await seedBoundFixtures(store);
      final staging = RegistrationStaging(_config);
      addTearDown(staging.dispose);
      final service = OAuthService(
        config: _config,
        tokenStore: store,
        persistence: persistence,
        registrations: staging,
        loopbackFlow: _FakeOAuthLoopbackFlow(
          callback: const OAuthCallbackResult(
            code: 'code',
            scope: '$googleTasksReadWriteScope $googleCalendarReadWriteScope',
          ),
        ),
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode(
              request.method == 'GET'
                  ? {'sub': 'subject'}
                  : {'access_token': 'access', 'expires_in': 3600},
            ),
            200,
          ),
        ),
      );
      final result = await service.connectGoogle(
        AuthorizationRequest.newConnection(
          staging.stage(
            const GoogleDesktopRegistration(
              clientId: 'owned.apps.googleusercontent.com',
              projectId: 'owned-project',
            ),
          ),
        ),
      );
      await expectLater(
        result.commit!(() async {}),
        throwsA(
          isA<OAuthException>().having(
            (e) => e.code,
            'code',
            'OAuthMissingRefreshToken',
          ),
        ),
      );
      expect(await store.readCredential('google:subject'), isNull);
    },
  );

  test(
    'cached Google access without a refresh token requires reconnect',
    () async {
      final tokenStore = InMemorySecretStore();
      await tokenStore.saveCredential(
        'google:subject',
        GoogleDesktopCredential(
          registration: const GoogleDesktopRegistration(
            clientId: 'client-id.apps.googleusercontent.com',
            projectId: 'fixture-project',
          ),
          subject: 'subject',
          generation: 1,
          transitionEligible: false,
          tokenSet: OAuthTokenSet(
            accessToken: 'still-valid-access',
            expiresAtUtc: DateTime.utc(2026, 6, 4, 1),
            tokenType: 'Bearer',
            scopes: const {},
          ),
        ),
      );
      final service = OAuthService(
        config: _config,
        httpClient: MockClient((_) async => throw StateError('No request due')),
        tokenStore: tokenStore,
        loopbackFlow: OAuthLoopbackFlow(),
        nowUtc: () => DateTime.utc(2026, 6, 4),
      );

      await expectLater(
        service.authorizationHeaderForAccount('google:subject'),
        throwsA(
          isA<OAuthException>().having(
            (error) => error.code,
            'code',
            'OAuthMissingRefreshToken',
          ),
        ),
      );
    },
  );

  test(
    'Google unbound record cannot borrow refresh token into a new client',
    () async {
      final store = InMemorySecretStore();
      await store.saveOAuthTokenSet(
        'google:subject',
        BusyProvider.google,
        const OAuthTokenSetFixture().tokenSet,
      );
      final staging = RegistrationStaging(_config);
      addTearDown(staging.dispose);
      final service = OAuthService(
        config: _config,
        tokenStore: store,
        registrations: staging,
        httpClient: MockClient(
          (_) async => throw StateError('No unbound refresh allowed'),
        ),
        loopbackFlow: OAuthLoopbackFlow(),
      );
      await expectLater(
        service.connectGoogle(
          const AuthorizationRequest.reconnect('google:subject'),
        ),
        throwsA(isA<OAuthException>()),
      );
      expect(
        (await store.readOAuthTokenSet(
          'google:subject',
          BusyProvider.google,
        ))!.refreshToken,
        'refresh',
      );
    },
  );

  test(
    'token exchange with configured client secret sends client_secret',
    () async {
      late http.Request captured;
      final service = OAuthService(
        config: _configWithClientSecret('desktop-secret'),
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'access_token': 'access',
              'refresh_token': 'refresh',
              'expires_in': 3600,
              'scope': 'https://www.googleapis.com/auth/tasks',
              'token_type': 'Bearer',
            }),
            200,
          );
        }),
        tokenStore: InMemorySecretStore(),
        loopbackFlow: OAuthLoopbackFlow(),
        nowUtc: () => DateTime.utc(2026, 6, 4),
      );

      await service.exchangeAuthorizationCode(
        registration: _withSecret,
        code: 'code',
        codeVerifier: 'verifier',
        redirectUri: 'http://127.0.0.1:1234/',
      );

      expect(
        Uri.splitQueryString(captured.body)['client_secret'],
        'desktop-secret',
      );
    },
  );

  test('token exchange logs secret presence without exposing value', () async {
    final records = <LogRecord>[];
    final previousLevel = Logger.root.level;
    Logger.root.level = Level.INFO;
    final subscription = Logger.root.onRecord.listen((record) {
      if (record.loggerName == 'OAuthService') {
        records.add(record);
      }
    });
    addTearDown(() async {
      Logger.root.level = previousLevel;
      await subscription.cancel();
    });

    final service = OAuthService(
      config: _configWithClientSecret('desktop-secret'),
      httpClient: MockClient((request) async {
        return http.Response(
          jsonEncode({
            'access_token': 'access',
            'refresh_token': 'refresh',
            'expires_in': 3600,
            'scope': 'https://www.googleapis.com/auth/tasks',
            'token_type': 'Bearer',
          }),
          200,
        );
      }),
      tokenStore: InMemorySecretStore(),
      loopbackFlow: OAuthLoopbackFlow(),
      nowUtc: () => DateTime.utc(2026, 6, 4),
    );

    await service.exchangeAuthorizationCode(
      registration: _withSecret,
      code: 'code',
      codeVerifier: 'verifier',
      redirectUri: 'http://127.0.0.1:1234/',
    );

    final logText = records.map((record) => record.message).join('\n');
    expect(logText, contains('has_client_secret=true'));
    expect(logText, isNot(contains('desktop-secret')));
  });

  test('token endpoint 400 JSON body is surfaced without secrets', () async {
    final service = OAuthService(
      config: _config,
      httpClient: MockClient((request) async {
        return http.Response(
          jsonEncode({
            'error': 'invalid_grant',
            'error_description': 'Bad Request',
          }),
          400,
        );
      }),
      tokenStore: InMemorySecretStore(),
      loopbackFlow: OAuthLoopbackFlow(),
      nowUtc: () => DateTime.utc(2026, 6, 4),
    );

    await expectLater(
      service.exchangeAuthorizationCode(
        registration: _imported,
        code: 'auth-code-secret',
        codeVerifier: 'verifier-secret',
        redirectUri: 'http://127.0.0.1:1234/',
      ),
      throwsA(
        isA<OAuthException>()
            .having((error) => error.code, 'code', 'OAuthTokenExchangeFailed')
            .having((error) => error.message, 'message', contains('HTTP 400'))
            .having((error) => error.message, 'message', contains('HTTP 400'))
            .having(
              (error) => error.message,
              'message',
              isNot(contains('auth-code-secret')),
            )
            .having(
              (error) => error.message,
              'message',
              isNot(contains('verifier-secret')),
            ),
      ),
    );
  });

  test('token endpoint 400 non-JSON body is controlled and redacted', () async {
    final service = OAuthService(
      config: _config,
      httpClient: MockClient((request) async {
        return http.Response(
          'Bad Request code=auth-code-secret code_verifier=verifier-secret',
          400,
        );
      }),
      tokenStore: InMemorySecretStore(),
      loopbackFlow: OAuthLoopbackFlow(),
      nowUtc: () => DateTime.utc(2026, 6, 4),
    );

    await expectLater(
      service.exchangeAuthorizationCode(
        registration: _imported,
        code: 'auth-code-secret',
        codeVerifier: 'verifier-secret',
        redirectUri: 'http://127.0.0.1:1234/',
      ),
      throwsA(
        isA<OAuthException>()
            .having((error) => error.code, 'code', 'OAuthTokenExchangeFailed')
            .having((error) => error.message, 'message', contains('HTTP 400'))
            .having(
              (error) => error.message,
              'message',
              isNot(contains('auth-code-secret')),
            )
            .having(
              (error) => error.message,
              'message',
              isNot(contains('verifier-secret')),
            )
            .having(
              (error) => error.message,
              'message',
              isNot(contains('auth-code-secret')),
            )
            .having(
              (error) => error.message,
              'message',
              isNot(contains('verifier-secret')),
            ),
      ),
    );
  });

  test('missing client secret error has desktop client guidance', () async {
    final service = OAuthService(
      config: _config,
      httpClient: MockClient((request) async {
        return http.Response(
          jsonEncode({
            'error': 'invalid_request',
            'error_description': 'client_secret is missing',
          }),
          400,
        );
      }),
      tokenStore: InMemorySecretStore(),
      loopbackFlow: OAuthLoopbackFlow(),
      nowUtc: () => DateTime.utc(2026, 6, 4),
    );

    await expectLater(
      service.exchangeAuthorizationCode(
        registration: _imported,
        code: 'code',
        codeVerifier: 'verifier',
        redirectUri: 'http://127.0.0.1:1234/',
      ),
      throwsA(
        isA<OAuthException>()
            .having((error) => error.code, 'code', 'OAuthTokenExchangeFailed')
            .having((error) => error.message, 'message', contains('HTTP 400')),
      ),
    );
  });

  test('missing code verifier fails before POST', () async {
    var posted = false;
    final service = OAuthService(
      config: _config,
      httpClient: MockClient((request) async {
        posted = true;
        return http.Response('{}', 200);
      }),
      tokenStore: InMemorySecretStore(),
      loopbackFlow: OAuthLoopbackFlow(),
      nowUtc: () => DateTime.utc(2026, 6, 4),
    );

    await expectLater(
      service.exchangeAuthorizationCode(
        registration: _imported,
        code: 'code',
        codeVerifier: '',
        redirectUri: 'http://127.0.0.1:1234/',
      ),
      throwsA(
        isA<OAuthException>().having(
          (error) => error.code,
          'code',
          'OAuthTokenExchangeInvalidRequest',
        ),
      ),
    );
    expect(posted, isFalse);
  });

  test('missing client ID fails before POST', () async {
    var posted = false;
    final service = OAuthService(
      config: _configWithClientId(''),
      httpClient: MockClient((request) async {
        posted = true;
        return http.Response('{}', 200);
      }),
      tokenStore: InMemorySecretStore(),
      loopbackFlow: OAuthLoopbackFlow(),
      nowUtc: () => DateTime.utc(2026, 6, 4),
    );

    await expectLater(
      service.exchangeAuthorizationCode(
        code: 'code',
        codeVerifier: 'verifier',
        redirectUri: 'http://127.0.0.1:1234/',
      ),
      throwsA(isA<OAuthRegistrationUnavailableException>()),
    );
    expect(posted, isFalse);
  });

  test('non-loopback redirect URI fails before POST', () async {
    var posted = false;
    final service = OAuthService(
      config: _config,
      httpClient: MockClient((request) async {
        posted = true;
        return http.Response('{}', 200);
      }),
      tokenStore: InMemorySecretStore(),
      loopbackFlow: OAuthLoopbackFlow(),
      nowUtc: () => DateTime.utc(2026, 6, 4),
    );

    await expectLater(
      service.exchangeAuthorizationCode(
        registration: _imported,
        code: 'code',
        codeVerifier: 'verifier',
        redirectUri: 'https://example.com/oauth',
      ),
      throwsA(
        isA<OAuthException>().having(
          (error) => error.code,
          'code',
          'OAuthTokenExchangeInvalidRequest',
        ),
      ),
    );
    expect(posted, isFalse);
  });

  test(
    'refresh body is form encoded and keeps existing refresh token',
    () async {
      late http.Request captured;
      final service = OAuthService(
        config: _config,
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'access_token': 'new-access',
              'expires_in': 3600,
              'scope': 'https://www.googleapis.com/auth/tasks',
              'token_type': 'Bearer',
            }),
            200,
          );
        }),
        tokenStore: InMemorySecretStore(),
        loopbackFlow: OAuthLoopbackFlow(),
        nowUtc: () => DateTime.utc(2026, 6, 4),
      );

      final tokenSet = await service.refreshToken(
        const OAuthTokenSetFixture().tokenSet,
        registration: _imported,
      );

      expect(Uri.splitQueryString(captured.body), {
        'client_id': 'client-id.apps.googleusercontent.com',
        'grant_type': 'refresh_token',
        'refresh_token': 'refresh',
      });
      expect(captured.body, isNot(contains('client_secret')));
      expect(tokenSet.refreshToken, 'refresh');
    },
  );

  test('refresh response without scope preserves existing scopes', () async {
    final current = const OAuthTokenSetFixture().tokenSet.copyWith(
      scopes: {googleTasksReadWriteScope, googleCalendarReadWriteScope},
    );
    final service = OAuthService(
      config: _config,
      httpClient: MockClient((request) async {
        return http.Response(
          jsonEncode({
            'access_token': 'new-access',
            'expires_in': 3600,
            'token_type': 'Bearer',
          }),
          200,
        );
      }),
      tokenStore: InMemorySecretStore(),
      loopbackFlow: OAuthLoopbackFlow(),
      nowUtc: () => DateTime.utc(2026, 6, 4),
    );

    final tokenSet = await service.refreshToken(
      current,
      registration: _imported,
    );

    expect(tokenSet.scopes, current.scopes);
  });

  test(
    'refresh token with configured client secret sends client_secret',
    () async {
      late http.Request captured;
      final service = OAuthService(
        config: _configWithClientSecret('desktop-secret'),
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'access_token': 'new-access',
              'expires_in': 3600,
              'scope': 'https://www.googleapis.com/auth/tasks',
              'token_type': 'Bearer',
            }),
            200,
          );
        }),
        tokenStore: InMemorySecretStore(),
        loopbackFlow: OAuthLoopbackFlow(),
        nowUtc: () => DateTime.utc(2026, 6, 4),
      );

      await service.refreshToken(
        const OAuthTokenSetFixture().tokenSet,
        registration: _withSecret,
      );

      expect(
        Uri.splitQueryString(captured.body)['client_secret'],
        'desktop-secret',
      );
    },
  );

  test('signOutAccount clears only requested Google account', () async {
    final tokenStore = InMemorySecretStore();
    await tokenStore.saveOAuthTokenSet(
      'google-a',
      BusyProvider.google,
      const OAuthTokenSetFixture().tokenSet,
    );
    await tokenStore.saveOAuthTokenSet(
      'google-b',
      BusyProvider.google,
      const OAuthTokenSetFixture().tokenSet.copyWith(accessToken: 'access-b'),
    );
    await tokenStore.setActiveAccountId('google-b');
    final service = OAuthService(
      config: _config,
      httpClient: MockClient((request) async => http.Response('', 200)),
      tokenStore: tokenStore,
      persistence: await seedBoundFixtures(tokenStore),
      loopbackFlow: OAuthLoopbackFlow(),
    );

    await service.clearLocalSession(accountId: 'google-a');

    expect(
      await tokenStore.readOAuthTokenSet('google-a', BusyProvider.google),
      isNull,
    );
    expect(
      await tokenStore.readOAuthTokenSet('google-b', BusyProvider.google),
      isNotNull,
    );
    expect(await tokenStore.readActiveAccountId(), 'google-b');
  });

  test(
    'revokeAndSignOutAccount clears only requested Google account',
    () async {
      final tokenStore = InMemorySecretStore();
      await tokenStore.saveOAuthTokenSet(
        'google-a',
        BusyProvider.google,
        const OAuthTokenSetFixture().tokenSet,
      );
      await tokenStore.saveOAuthTokenSet(
        'google-b',
        BusyProvider.google,
        const OAuthTokenSetFixture().tokenSet.copyWith(accessToken: 'access-b'),
      );
      await tokenStore.saveOAuthTokenSet(
        'microsoft:m',
        BusyProvider.microsoft,
        const OAuthTokenSetFixture().tokenSet.copyWith(
          accessToken: 'ms-access',
        ),
      );
      await tokenStore.setActiveAccountId('google-b');
      late http.Request captured;
      final service = OAuthService(
        config: _config,
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response('', 200);
        }),
        tokenStore: tokenStore,
        persistence: await seedBoundFixtures(tokenStore),
        loopbackFlow: OAuthLoopbackFlow(),
      );

      await service.revokeAndSignOutAccount('google-a');

      expect(captured.url.queryParameters, isEmpty);
      expect(Uri.splitQueryString(captured.body)['token'], 'refresh');
      expect(
        await tokenStore.readOAuthTokenSet('google-a', BusyProvider.google),
        isNull,
      );
      expect(
        await tokenStore.readOAuthTokenSet('google-b', BusyProvider.google),
        isNotNull,
      );
      expect(
        await tokenStore.readOAuthTokenSet(
          'microsoft:m',
          BusyProvider.microsoft,
        ),
        isNotNull,
      );
      expect(await tokenStore.readActiveAccountId(), 'google-b');
    },
  );

  test(
    'revokeAuthorization reports non-success without clearing credentials',
    () async {
      final tokenStore = InMemorySecretStore();
      await tokenStore.saveOAuthTokenSet(
        'google-a',
        BusyProvider.google,
        const OAuthTokenSetFixture().tokenSet,
      );
      final service = OAuthService(
        config: _config,
        httpClient: MockClient((request) async => http.Response('', 503)),
        tokenStore: tokenStore,
        persistence: await seedBoundFixtures(tokenStore),
        loopbackFlow: OAuthLoopbackFlow(),
      );

      await expectLater(
        service.revokeAuthorization('google-a'),
        throwsA(
          isA<OAuthException>().having(
            (error) => error.code,
            'code',
            'OAuthRevocationFailed',
          ),
        ),
      );

      expect(
        await tokenStore.readOAuthTokenSet('google-a', BusyProvider.google),
        isNotNull,
      );
    },
  );

  test(
    'refresh invalid_grant is structured without clearing credentials',
    () async {
      final tokenStore = InMemorySecretStore();
      await tokenStore.saveOAuthTokenSet(
        'google-a',
        BusyProvider.google,
        const OAuthTokenSetFixture().tokenSet,
      );
      await tokenStore.saveOAuthTokenSet(
        'google-b',
        BusyProvider.google,
        const OAuthTokenSetFixture().tokenSet.copyWith(accessToken: 'access-b'),
      );
      await tokenStore.saveOAuthTokenSet(
        'microsoft:m',
        BusyProvider.microsoft,
        const OAuthTokenSetFixture().tokenSet.copyWith(
          accessToken: 'ms-access',
        ),
      );
      await tokenStore.setActiveAccountId('google-b');
      final service = OAuthService(
        config: _config,
        httpClient: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'error': 'invalid_grant',
              'error_description': 'token expired',
            }),
            400,
          );
        }),
        tokenStore: tokenStore,
        persistence: await seedBoundFixtures(tokenStore),
        loopbackFlow: OAuthLoopbackFlow(),
      );

      await expectLater(
        service.refreshTokenForAccount('google-a'),
        throwsA(
          isA<OAuthRefreshException>()
              .having((error) => error.statusCode, 'statusCode', 400)
              .having(
                (error) => error.oauthError,
                'oauthError',
                'invalid_grant',
              )
              .having(
                (error) => error.oauthErrorDescription,
                'oauthErrorDescription',
                isNull,
              ),
        ),
      );

      expect(
        await tokenStore.readOAuthTokenSet('google-a', BusyProvider.google),
        isNotNull,
      );
      expect(
        await tokenStore.readOAuthTokenSet('google-b', BusyProvider.google),
        isNotNull,
      );
      expect(
        await tokenStore.readOAuthTokenSet(
          'microsoft:m',
          BusyProvider.microsoft,
        ),
        isNotNull,
      );
      expect(await tokenStore.readActiveAccountId(), 'google-b');
    },
  );

  test('refresh invalid_request does not clear the credential', () async {
    final tokenStore = InMemorySecretStore();
    await tokenStore.saveOAuthTokenSet(
      'google-a',
      BusyProvider.google,
      const OAuthTokenSetFixture().tokenSet,
    );
    final service = OAuthService(
      config: _config,
      httpClient: MockClient((request) async {
        return http.Response(
          jsonEncode({
            'error': 'invalid_request',
            'error_description': 'A required parameter is missing',
          }),
          400,
        );
      }),
      tokenStore: tokenStore,
      persistence: await seedBoundFixtures(tokenStore),
      loopbackFlow: OAuthLoopbackFlow(),
    );

    await expectLater(
      service.refreshTokenForAccount('google-a'),
      throwsA(
        isA<OAuthRefreshException>()
            .having((error) => error.statusCode, 'statusCode', 400)
            .having(
              (error) => error.oauthError,
              'oauthError',
              'invalid_request',
            ),
      ),
    );

    expect(
      await tokenStore.readOAuthTokenSet('google-a', BusyProvider.google),
      isNotNull,
    );
  });

  test('refresh HTTP 503 does not clear the credential', () async {
    final tokenStore = InMemorySecretStore();
    await tokenStore.saveOAuthTokenSet(
      'google-a',
      BusyProvider.google,
      const OAuthTokenSetFixture().tokenSet,
    );
    final service = OAuthService(
      config: _config,
      httpClient: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'error': 'temporarily_unavailable',
            'error_description': 'Try again later',
          }),
          503,
        ),
      ),
      tokenStore: tokenStore,
      persistence: await seedBoundFixtures(tokenStore),
      loopbackFlow: OAuthLoopbackFlow(),
    );

    await expectLater(
      service.refreshTokenForAccount('google-a'),
      throwsA(
        isA<OAuthRefreshException>()
            .having((error) => error.statusCode, 'statusCode', 503)
            .having((error) => error.oauthError, 'oauthError', isNull),
      ),
    );
    expect(
      await tokenStore.readOAuthTokenSet('google-a', BusyProvider.google),
      isNotNull,
    );
  });

  test('refresh completion cannot restore a removed credential', () async {
    final tokenStore = InMemorySecretStore();
    final started = Completer<void>();
    final release = Completer<void>();
    await tokenStore.saveOAuthTokenSet(
      'google-a',
      BusyProvider.google,
      const OAuthTokenSetFixture().tokenSet,
    );

    final service = OAuthService(
      config: _config,
      httpClient: MockClient((request) async {
        started.complete();
        await release.future;
        return http.Response(
          jsonEncode({
            'access_token': 'new-access',
            'refresh_token': 'new-refresh',
            'expires_in': 3600,
            'scope': googleBusyMaxOAuthScopes.join(' '),
            'token_type': 'Bearer',
          }),
          200,
        );
      }),
      tokenStore: tokenStore,
      persistence: await seedBoundFixtures(tokenStore),
      loopbackFlow: OAuthLoopbackFlow(),
      nowUtc: () => DateTime.utc(2026, 6, 4),
    );
    final refresh = service.refreshTokenForAccount('google-a');
    await started.future;
    await service.clearLocalSession(accountId: 'google-a');
    release.complete();

    await expectLater(refresh, throwsA(isA<OAuthException>()));
    expect(await tokenStore.readCredential('google-a'), isNull);
  });

  test('refresh endpoint fields and logs are redacted', () async {
    const refreshTokenSecret = 'refresh-secret-token';
    final records = <LogRecord>[];
    final previousLevel = Logger.root.level;
    Logger.root.level = Level.INFO;
    final subscription = Logger.root.onRecord.listen((record) {
      if (record.loggerName == 'OAuthService') {
        records.add(record);
      }
    });
    addTearDown(() async {
      Logger.root.level = previousLevel;
      await subscription.cancel();
    });
    final service = OAuthService(
      config: _config,
      httpClient: MockClient((request) async {
        return http.Response(
          jsonEncode({
            'error': 'invalid_grant',
            'error_description':
                'refresh_token=$refreshTokenSecret cannot be used',
          }),
          400,
        );
      }),
      tokenStore: InMemorySecretStore(),
      loopbackFlow: OAuthLoopbackFlow(),
      nowUtc: () => DateTime.utc(2026, 6, 4),
    );

    await expectLater(
      service.refreshToken(
        const OAuthTokenSetFixture().tokenSet.copyWith(
          refreshToken: refreshTokenSecret,
        ),
        registration: _imported,
      ),
      throwsA(
        isA<OAuthRefreshException>()
            .having((error) => error.code, 'code', 'OAuthRefreshFailed')
            .having((error) => error.oauthError, 'oauthError', 'invalid_grant')
            .having(
              (error) => error.oauthErrorDescription,
              'oauthErrorDescription',
              isNull,
            )
            .having(
              (error) => error.toString(),
              'toString',
              isNot(contains(refreshTokenSecret)),
            ),
      ),
    );
    final logText = records.map((record) => record.message).join('\n');
    expect(logText, contains('has_refresh_token=true'));
    expect(logText, isNot(contains(refreshTokenSecret)));
  });
}

const _imported = GoogleDesktopRegistration(
  clientId: 'client-id.apps.googleusercontent.com',
  projectId: 'fixture-project',
);
const _withSecret = GoogleDesktopRegistration(
  clientId: 'client-id.apps.googleusercontent.com',
  projectId: 'fixture-project',
  clientSecret: 'desktop-secret',
);
const _config = BuildConfig(
  googleOAuthClientId: '',
  googleOAuthClientSecret: '',
  apiBaseUrl: 'https://tasks.googleapis.com',
  oauthAuthorizationEndpoint: 'https://accounts.google.com/o/oauth2/v2/auth',
  oauthTokenEndpoint: 'https://oauth2.googleapis.com/token',
  oauthRevocationEndpoint: 'https://oauth2.googleapis.com/revoke',
);

BuildConfig _configWithClientId(String clientId) {
  return BuildConfig(
    googleOAuthClientId: clientId,
    googleOAuthClientSecret: '',
    apiBaseUrl: 'https://tasks.googleapis.com',
    oauthAuthorizationEndpoint: 'https://accounts.google.com/o/oauth2/v2/auth',
    oauthTokenEndpoint: 'https://oauth2.googleapis.com/token',
    oauthRevocationEndpoint: 'https://oauth2.googleapis.com/revoke',
  );
}

BuildConfig _configWithClientSecret(String clientSecret) {
  return BuildConfig(
    googleOAuthClientId: '',
    googleOAuthClientSecret: clientSecret,
    apiBaseUrl: 'https://tasks.googleapis.com',
    oauthAuthorizationEndpoint: 'https://accounts.google.com/o/oauth2/v2/auth',
    oauthTokenEndpoint: 'https://oauth2.googleapis.com/token',
    oauthRevocationEndpoint: 'https://oauth2.googleapis.com/revoke',
  );
}

class OAuthTokenSetFixture {
  const OAuthTokenSetFixture();

  OAuthTokenSet get tokenSet => OAuthTokenSet(
    accessToken: 'access',
    refreshToken: 'refresh',
    expiresAtUtc: DateTime.utc(2026, 6, 4, 1),
    tokenType: 'Bearer',
    scopes: const {'https://www.googleapis.com/auth/tasks'},
  );
}

class _FakeOAuthLoopbackFlow extends OAuthLoopbackFlow {
  _FakeOAuthLoopbackFlow({required this.callback});

  final OAuthCallbackResult callback;
  Map<String, String>? extraAuthorizationParameters;

  @override
  Future<OAuthLoopbackResult> start({
    required Uri authorizationEndpoint,
    required String clientId,
    required String scope,
    String redirectHost = '127.0.0.1',
    String signInCancelledMessage = 'Google sign-in was cancelled.',
    String callbackNotReceivedMessage = googleSignInCallbackNotReceivedMessage,
    String serverStartFailureMessage =
        'Could not start the local Google sign-in callback listener.',
    String browserLaunchFailureMessage =
        'Could not open the browser for Google sign-in.',
    Map<String, String> extraAuthorizationParameters = const {},
    String? loginHint,
    AuthorizationAttempt? attempt,
  }) async {
    this.extraAuthorizationParameters = extraAuthorizationParameters;
    return OAuthLoopbackResult(
      callback: callback,
      redirectUri: 'http://127.0.0.1:1234/',
      codeVerifier: 'verifier',
    );
  }
}
