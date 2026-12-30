import 'package:busystack_dav/busystack_dav.dart' as shared;

import '../providers/busy_provider.dart';

const davProviderProfileVersion = 5;

final class DavProviderProfile {
  const DavProviderProfile({
    required this.provider,
    required this.bootstrapUri,
    required this.calendarEnabled,
    required this.tasksEnabled,
    required this.allowCollectionMutations,
    required this.allowSchedulingMutations,
    required this.allowMove,
    this.allowInsecureLoopbackForTesting = false,
  });

  final BusyProvider provider;
  final Uri bootstrapUri;
  final bool calendarEnabled;
  final bool tasksEnabled;
  final bool allowCollectionMutations;
  final bool allowSchedulingMutations;
  final bool allowMove;
  final bool allowInsecureLoopbackForTesting;

  bool isTrustedCredentialDestination(
    Uri destination, {
    required Uri accountAuthority,
  }) {
    if (!_isSafeHttpsUri(destination) &&
        !(allowInsecureLoopbackForTesting &&
            _isInsecureLoopbackUri(destination))) {
      return false;
    }
    return switch (provider) {
      BusyProvider.appleICloud => _isApprovedICloudHost(destination.host),
      BusyProvider.nextcloud =>
        _sameOrigin(destination, accountAuthority) &&
            (_preservesInstallationPath(destination, accountAuthority) ||
                _isNextcloudOriginWellKnown(destination)),
      BusyProvider.caldav => _sameOrigin(destination, accountAuthority),
      BusyProvider.google ||
      BusyProvider.microsoft ||
      BusyProvider.deviceCalendars ||
      BusyProvider.webCal => false,
    };
  }
}

/// Narrows BusyMax's provider-capability profile to the credential-destination
/// policy consumed by the shared DAV mechanics.
shared.DavProviderProfile sharedDavProviderProfile(
  DavProviderProfile profile,
) => switch (profile.provider) {
  BusyProvider.appleICloud => const shared.DavProviderProfile.iCloudCalDav(),
  BusyProvider.nextcloud => shared.DavProviderProfile.nextcloud(
    allowInsecureLoopback: profile.allowInsecureLoopbackForTesting,
  ),
  BusyProvider.caldav => shared.DavProviderProfile(
    allowInsecureLoopback: profile.allowInsecureLoopbackForTesting,
  ),
  BusyProvider.google ||
  BusyProvider.microsoft ||
  BusyProvider.deviceCalendars ||
  BusyProvider.webCal => throw ArgumentError.value(
    profile.provider,
    'profile',
    'The provider does not use the DAV transport.',
  ),
};

bool _isInsecureLoopbackUri(Uri uri) =>
    uri.scheme.toLowerCase() == 'http' &&
    (uri.host == '127.0.0.1' || uri.host == '::1' || uri.host == 'localhost') &&
    uri.userInfo.isEmpty &&
    !uri.hasFragment;

DavProviderProfile davProviderProfile(
  BusyProvider provider, {
  Uri? nextcloudServer,
  Uri? caldavServer,
}) => switch (provider) {
  BusyProvider.appleICloud => DavProviderProfile(
    provider: provider,
    bootstrapUri: Uri.parse('https://caldav.icloud.com/'),
    calendarEnabled: true,
    tasksEnabled: false,
    allowCollectionMutations: false,
    allowSchedulingMutations: false,
    allowMove: false,
  ),
  BusyProvider.nextcloud => DavProviderProfile(
    provider: provider,
    bootstrapUri:
        nextcloudServer ??
        (throw ArgumentError.value(
          nextcloudServer,
          'nextcloudServer',
          'Nextcloud requires the canonical Login Flow v2 server.',
        )),
    calendarEnabled: true,
    tasksEnabled: true,
    allowCollectionMutations: true,
    allowSchedulingMutations: true,
    allowMove: true,
  ),
  BusyProvider.caldav => DavProviderProfile(
    provider: provider,
    bootstrapUri:
        caldavServer ?? (throw ArgumentError('CalDAV requires a server URL.')),
    calendarEnabled: true,
    tasksEnabled: true,
    allowCollectionMutations: true,
    allowSchedulingMutations: false,
    allowMove: true,
  ),
  BusyProvider.google ||
  BusyProvider.microsoft ||
  BusyProvider.deviceCalendars ||
  BusyProvider.webCal => throw ArgumentError.value(
    provider,
    'provider',
    'The provider does not use the DAV transport.',
  ),
};

Uri davWellKnownUri(DavProviderProfile profile) {
  final bootstrap = profile.bootstrapUri;
  if (profile.provider == BusyProvider.appleICloud ||
      profile.provider == BusyProvider.nextcloud ||
      profile.provider == BusyProvider.caldav) {
    return bootstrap.replace(
      path: '/.well-known/caldav',
      query: null,
      fragment: null,
    );
  }
  final basePath = bootstrap.path.endsWith('/')
      ? bootstrap.path
      : '${bootstrap.path}/';
  return bootstrap.replace(
    path: '$basePath.well-known/caldav',
    query: null,
    fragment: null,
  );
}

bool _isSafeHttpsUri(Uri uri) =>
    uri.scheme.toLowerCase() == 'https' &&
    uri.host.isNotEmpty &&
    uri.userInfo.isEmpty &&
    !uri.hasFragment;

bool _sameOrigin(Uri left, Uri right) =>
    left.scheme.toLowerCase() == right.scheme.toLowerCase() &&
    left.host.toLowerCase() == right.host.toLowerCase() &&
    left.port == right.port;

bool _preservesInstallationPath(Uri destination, Uri authority) {
  var basePath = authority.path;
  if (basePath.isEmpty || basePath == '/') {
    return true;
  }
  while (basePath.endsWith('/')) {
    basePath = basePath.substring(0, basePath.length - 1);
  }
  return destination.path == basePath ||
      destination.path.startsWith('$basePath/');
}

/// Nextcloud documents its CalDAV entry point at the origin root, even when
/// the application itself is installed below a path such as `/nextcloud/`.
/// This is deliberately narrower than accepting arbitrary origin-root paths:
/// credentials may only be sent to the exact discovery endpoint before its
/// redirect brings us back inside the configured installation path.
bool _isNextcloudOriginWellKnown(Uri destination) =>
    destination.path == '/.well-known/caldav' &&
    !destination.hasQuery &&
    !destination.hasFragment;

bool _isApprovedICloudHost(String value) {
  final host = value.toLowerCase();
  return host == 'caldav.icloud.com' ||
      RegExp(r'^p[0-9]+-caldav[.]icloud[.]com$').hasMatch(host);
}
