import '../../l10n/generated/app_localizations.dart';
import '../core/auth/oauth_registration.dart';
import '../core/auth/registration_setup_controller.dart';
import '../providers/busy_provider.dart';

/// Desktop guide copy and selectable values shared by the native dialogs.
/// The widgets and scroll area remain owned by each platform.
typedef RegistrationGuideStep = ({
  String heading,
  String body,
  String? values,
  String? valuesLabel,
  bool copyAll,
  String? linkLabel,
  String? link,
  List<({String asset, String caption})> images,
  bool alternative,
});

extension RegistrationSetupContent on AppLocalizations {
  String registrationAudienceLabel(MicrosoftAudience value) => switch (value) {
    MicrosoftAudience.personalAndOrganizations => registrationBothAudience,
    MicrosoftAudience.organizations => registrationOrganizationAudience,
    MicrosoftAudience.personal => registrationPersonalAudience,
    MicrosoftAudience.tenant => registrationTenantAudience,
  };

  String? registrationSetupError(RegistrationSetupController setup) {
    if (setup.expired) return registrationExpired;
    return switch (setup.errorCode) {
      null => null,
      'OAuthRetiringRegistration' => registrationOwnProjectRequired,
      'OAuthSetupFailed' => registrationSetupFailed,
      'OAuthSharedUnavailable' => registrationSharedUnavailable,
      _ =>
        setup.provider == BusyProvider.google
            ? registrationGoogleImportFailed
            : oauthRegistrationRejected,
    };
  }

  String registrationConfigurationTitle(
    BusyProvider provider,
    DesktopConnectionMethod method,
  ) => provider == BusyProvider.microsoft
      ? registrationMicrosoftCustom
      : registrationImportGoogle;

  String registrationInstructionsTitle(
    BusyProvider provider,
    DesktopConnectionMethod method,
  ) => provider == BusyProvider.microsoft
      ? registrationMicrosoftSetupInstructions
      : registrationGoogleSetupInstructions;

  List<RegistrationGuideStep> registrationDesktopSteps(
    BusyProvider provider, {
    DesktopConnectionMethod method = DesktopConnectionMethod.custom,
  }) {
    RegistrationGuideStep step(
      String heading,
      String body, {
      String? values,
      String? valuesLabel,
      bool copyAll = false,
      String? linkLabel,
      String? link,
      List<({String asset, String caption})> images = const [],
      bool alternative = false,
    }) => (
      heading: heading,
      body: body,
      values: values,
      valuesLabel: valuesLabel,
      copyAll: copyAll,
      linkLabel: linkLabel,
      link: link,
      images: images,
      alternative: alternative,
    );
    if (provider == BusyProvider.google) {
      const scopes =
          'openid\nemail\nprofile\nhttps://www.googleapis.com/auth/calendar\n'
          'https://www.googleapis.com/auth/tasks\n'
          'https://www.googleapis.com/auth/contacts.readonly';
      ({String asset, String caption}) image(String name, String caption) =>
          (asset: 'docs/images/google-personal/$name.webp', caption: caption);
      return [
        step(
          registrationPersonalAudience,
          '$registrationPersonalOnboarding\n\n$registrationPersonalGuide',
          linkLabel: registrationOpenGoogleConsole,
          link: 'https://console.cloud.google.com/auth/overview/personal',
          images: [
            image(
              'google-personal-mode-onboarding',
              registrationPersonalAudience,
            ),
          ],
        ),
        step(
          registrationDesktopClient,
          registrationPersonalClientForm,
          images: [
            image('google-desktop-client-form', registrationDesktopClient),
          ],
        ),
        step(
          'Download JSON',
          registrationGoogleDownloadJson,
          images: [image('google-download-oauth-json', 'Download JSON')],
        ),
        step(
          registrationEnableApis,
          registrationGoogleApiChoices,
          linkLabel: registrationOpenApiLibrary,
          link: 'https://console.cloud.google.com/apis/library',
          images: [
            image('google-enable-calendar-api', 'Google Calendar API'),
            image('google-enable-tasks-api', 'Tasks API'),
            image('google-enable-people-api', 'People API'),
          ],
        ),
        step(
          registrationPermissions,
          registrationGoogleScopeSelection,
          values: scopes,
          valuesLabel: registrationScopes,
          linkLabel: registrationOpenDataAccess,
          link: 'https://console.cloud.google.com/auth/scopes',
          images: [
            image('google-data-access', 'Data Access'),
            image('google-scope-picker', 'Add or remove scopes'),
            image('google-scope-filter-results', 'Filter'),
            image('google-update-scopes', 'Update'),
            image('google-save-scopes', 'Save'),
          ],
        ),
        step(
          registrationConnect,
          '$registrationGoogleConnectServices\n\n$registrationPersonalAccounts\n\n$registrationPersonalExemptions',
          linkLabel: registrationOpenAudience,
          link: 'https://console.cloud.google.com/auth/audience',
        ),
        step(
          'Internal',
          '$registrationGuideWorkspaceProject\n\n$registrationGuideWorkspaceAudience\n\n$registrationGuideWorkspacePermissions',
          values: scopes,
          valuesLabel: registrationScopes,
          linkLabel: registrationOpenBranding,
          link: 'https://console.cloud.google.com/auth/branding',
          alternative: true,
        ),
        step(
          'External',
          '$registrationGuideGoogleProject\n\n$registrationGuideGoogleBranding\n\n$registrationGuideGooglePublishing',
          values: 'https://busystack.org/privacy-busymax',
          valuesLabel: privacy,
          linkLabel: registrationOpenAudience,
          link: 'https://console.cloud.google.com/auth/audience',
          alternative: true,
        ),
        step(
          registrationDesktopClient,
          registrationGuideGoogleClient,
          linkLabel: registrationOpenClients,
          link: 'https://console.cloud.google.com/auth/clients',
          alternative: true,
        ),
      ];
    }
    return [
      step(
        registrationMicrosoftApp,
        registrationGuideMicrosoftApp,
        values: 'BusyMax',
        valuesLabel: registrationAppName,
        linkLabel: registrationOpenEntra,
        link: 'https://entra.microsoft.com/',
      ),
      step(registrationAudience, registrationGuideMicrosoftAudience),
      step(
        registrationDesktopClient,
        registrationGuideMicrosoftRedirect,
        values: 'http://localhost',
        valuesLabel: registrationRedirectUri,
        linkLabel: registrationOpenEntraAuthentication,
        link: 'https://entra.microsoft.com/#view/Microsoft_AAD_RegisteredApps/ApplicationsListBlade',
      ),
      step(
        registrationPermissions,
        '$registrationGuideMicrosoftPermissions\n\n$registrationGuideMicrosoftOptionalPermissions',
        values:
            'User.Read\nTasks.ReadWrite\nCalendars.ReadWrite\n'
            'openid\nprofile\nemail\noffline_access',
        valuesLabel: registrationScopes,
        copyAll: true,
        linkLabel: registrationOpenEntraPermissions,
        link: 'https://entra.microsoft.com/#view/Microsoft_AAD_RegisteredApps/ApplicationsListBlade',
      ),
      step(registrationConnect, registrationGuideMicrosoftConnect),
    ];
  }
}
