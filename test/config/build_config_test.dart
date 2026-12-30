import '../support/desktop_registration_config.dart';

import 'package:busymax/src/config/desktop_oauth_configuration.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:busymax/src/config/build_config.dart';

void main() {
  test('managed desktop registrations are explicit and original values remain separate', () {
    final originalsOnly = syntheticDesktopConfig(managed: false);
    expect(originalsOnly.hasBusyMaxGoogleRegistration, isFalse);
    expect(originalsOnly.hasBusyMaxMicrosoftRegistration, isFalse);
    expect(originalsOnly.hasMicrosoftDesktopConnection, isTrue);
    expect(
      originalsOnly.microsoftDesktopClientId,
      originalsOnly.microsoftOAuthClientId,
    );
    final configured = syntheticDesktopConfig();
    expect(configured.hasBusyMaxGoogleRegistration, isFalse);
    expect(configured.hasBusyMaxMicrosoftRegistration, isTrue);
    expect(configured.googleOAuthClientId, originalsOnly.googleOAuthClientId);
    expect(
      configured.microsoftOAuthClientId,
      originalsOnly.microsoftOAuthClientId,
    );
    expect(
      validGoogleDesktopConfiguration(
        clientId: configured.busyMaxGoogleOAuthClientId,
        clientSecret: configured.busyMaxGoogleOAuthClientSecret,
        projectId: '',
      ),
      isFalse,
    );
    expect(
      validMicrosoftDesktopConfiguration(
        clientId: configured.busyMaxMicrosoftOAuthClientId,
      ),
      isTrue,
    );
    for (final invalid in ['', 'not-a-client-id']) {
      expect(validMicrosoftDesktopConfiguration(clientId: invalid), isFalse);
    }
    expect(BuildConfig.forAndroid().hasBusyMaxGoogleRegistration, isFalse);
    expect(BuildConfig.forAndroid().hasBusyMaxMicrosoftRegistration, isFalse);
    expect(BuildConfig.forAndroid().hasMicrosoftDesktopConnection, isFalse);
  });

  test(
    'Microsoft desktop connection rejects invalid established authority',
    () {
      final config = syntheticDesktopConfig(
        managed: false,
        originalMicrosoftAuthority: 'not-a-tenant',
      );
      expect(config.hasMicrosoftDesktopConnection, isFalse);
      expect(
        validMicrosoftDesktopConfiguration(
          clientId: config.microsoftOAuthClientId,
          authorityTenant: '',
        ),
        isFalse,
      );
    },
  );

  test('managed Microsoft needs only its own valid client ID', () {
    const config = BuildConfig(
      googleOAuthClientId: '',
      googleOAuthClientSecret: '',
      busyMaxMicrosoftOAuthClientId: '33333333-3333-3333-3333-333333333333',
      microsoftOAuthAuthorityTenant: 'organizations',
      oauthAuthorizationEndpoint: 'https://accounts.example/authorize',
      oauthTokenEndpoint: 'https://accounts.example/token',
      oauthRevocationEndpoint: 'https://accounts.example/revoke',
    );
    expect(config.hasBusyMaxMicrosoftRegistration, isTrue);
    expect(config.hasBusyMaxGoogleRegistration, isFalse);
    expect(config.microsoftOAuthClientId, isEmpty);
    expect(config.microsoftOAuthAuthorityTenant, 'organizations');
  });

  test('fromEnvironment uses Google endpoint defaults', () {
    final config = BuildConfig.fromEnvironment();

    expect(config.googleOAuthClientSecret, '');
    expect(config.googleApiBaseUrl, 'https://www.googleapis.com');
    expect(config.apiBaseUrl, 'https://www.googleapis.com');
    expect(config.feedbackEndpoint, 'https://busystack.org/api/feedback');
    expect(config.useFakeProviderData, isFalse);
    expect(config.demoTheme, BusyMaxDemoTheme.system);
    expect(
      config.oauthAuthorizationEndpoint,
      'https://accounts.google.com/o/oauth2/v2/auth',
    );
    expect(config.oauthTokenEndpoint, 'https://oauth2.googleapis.com/token');
    expect(
      config.oauthRevocationEndpoint,
      'https://oauth2.googleapis.com/revoke',
    );
  });

  test('missing client id has platform-neutral developer guidance', () {
    const config = BuildConfig(
      googleOAuthClientId: '',
      googleOAuthClientSecret: '',
      googleApiBaseUrl: 'https://www.googleapis.com',
      oauthAuthorizationEndpoint:
          'https://accounts.google.com/o/oauth2/v2/auth',
      oauthTokenEndpoint: 'https://oauth2.googleapis.com/token',
      oauthRevocationEndpoint: 'https://oauth2.googleapis.com/revoke',
    );

    expect(config.hasGoogleOAuthClientId, isFalse);
    expect(config.missingClientIdMessage, contains('platform entrypoint'));
    expect(config.missingClientIdMessage, isNot(contains('linux')));
  });

  test('demo mode is never enabled in release builds', () {
    expect(busyMaxDemoModeEnabled(requested: true, releaseMode: false), isTrue);
    expect(busyMaxDemoModeEnabled(requested: true, releaseMode: true), isFalse);
    expect(
      busyMaxDemoModeEnabled(requested: false, releaseMode: false),
      isFalse,
    );
  });

  test('demo mode exposes only its local Google account flow', () {
    const config = BuildConfig(
      googleOAuthClientId: '',
      googleOAuthClientSecret: '',
      microsoftOAuthClientId: 'real-microsoft-client',
      oauthAuthorizationEndpoint: 'https://example.test/authorize',
      oauthTokenEndpoint: 'https://example.test/token',
      oauthRevocationEndpoint: 'https://example.test/revoke',
      useFakeProviderData: true,
      demoTheme: BusyMaxDemoTheme.dark,
    );

    expect(config.hasGoogleOAuthClientId, isTrue);
    expect(config.hasMicrosoftOAuthClientId, isFalse);
    expect(config.hasAnyProviderConfigured, isTrue);
    expect(config.hasAppleICloudProvider, isFalse);
    expect(config.hasNextcloudProvider, isFalse);
    expect(config.demoTheme, BusyMaxDemoTheme.dark);
  });

  test('CalDAV profiles keep a build usable without OAuth defines', () {
    const config = BuildConfig(
      googleOAuthClientId: '',
      googleOAuthClientSecret: '',
      oauthAuthorizationEndpoint: 'https://accounts.example/authorize',
      oauthTokenEndpoint: 'https://accounts.example/token',
      oauthRevocationEndpoint: 'https://accounts.example/revoke',
    );

    expect(config.hasGoogleOAuthClientId, isFalse);
    expect(config.hasMicrosoftOAuthClientId, isFalse);
    expect(config.hasAppleICloudProvider, isTrue);
    expect(config.hasNextcloudProvider, isTrue);
    expect(config.hasAnyProviderConfigured, isTrue);
    expect(config.googleSetupAvailable, true);
    expect(config.microsoftSetupAvailable, true);
  });

  test('demo theme parser is tolerant and defaults to system', () {
    expect(parseBusyMaxDemoTheme('LIGHT'), BusyMaxDemoTheme.light);
    expect(parseBusyMaxDemoTheme(' dark '), BusyMaxDemoTheme.dark);
    expect(parseBusyMaxDemoTheme('invalid'), BusyMaxDemoTheme.system);
    expect(parseBusyMaxDemoTheme(''), BusyMaxDemoTheme.system);
  });
}
