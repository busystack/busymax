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
    }) => (
      heading: heading,
      body: body,
      values: values,
      valuesLabel: valuesLabel,
      copyAll: copyAll,
      linkLabel: linkLabel,
      link: link,
    );
    if (provider == BusyProvider.google) {
      return [
        step(
          registrationGoogleProject,
          registrationGuideGoogleProject,
          linkLabel: registrationOpenGoogleConsole,
          link: 'https://console.cloud.google.com/',
        ),
        step(
          'Personal',
          registrationPersonalGuide,
          linkLabel: registrationGoogleAudienceHelp,
          link: 'https://support.google.com/cloud/answer/15544987?hl=en',
        ),
        step(
          'Internal',
          '$registrationGuideWorkspaceProject\n\n$registrationGuideWorkspaceAudience\n\n$registrationGuideWorkspacePermissions',
          linkLabel: registrationOpenBranding,
          link: 'https://console.cloud.google.com/auth/branding',
        ),
        step(
          'External',
          '$registrationGuideGoogleBranding\n\n$registrationGuideGooglePublishing',
          values: 'https://busystack.org/privacy-busymax',
          valuesLabel: privacy,
          linkLabel: registrationOpenAudience,
          link: 'https://console.cloud.google.com/auth/audience',
        ),
        step(
          registrationEnableApis,
          registrationGuideGoogleApis,
          linkLabel: registrationOpenApiLibrary,
          link: 'https://console.cloud.google.com/apis/library',
        ),
        step(
          registrationPermissions,
          registrationGuideGoogleApis,
          values: 'openid\nemail\nprofile\nhttps://www.googleapis.com/auth/tasks\nhttps://www.googleapis.com/auth/calendar',
          valuesLabel: registrationScopes,
          copyAll: true,
          linkLabel: registrationOpenDataAccess,
          link: 'https://console.cloud.google.com/auth/scopes',
        ),
        step(
          registrationDesktopClient,
          registrationGuideGoogleClient,
          linkLabel: registrationOpenClients,
          link: 'https://console.cloud.google.com/auth/clients',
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
