import 'dart:convert';
import 'dart:io';

import 'package:busymax/src/config/desktop_oauth_configuration.dart';

/// Only Microsoft public registrations belong in release settings.
void main(List<String> args) {
  Map<String, Object?> values;
  if (args.isEmpty) {
    values = Platform.environment;
  } else if (args.length == 2 && args.first == '--config') {
    try {
      values = (jsonDecode(File(args.last).readAsStringSync()) as Map)
          .cast<String, Object?>();
    } on Object {
      stderr.writeln(
        'Cannot read a JSON object from the release configuration.',
      );
      exitCode = 1;
      return;
    }
  } else {
    stderr.writeln(
      'Usage: dart run tool/check_desktop_oauth_config.dart '
      '[--config <dart-defines.json>]',
    );
    exitCode = 64;
    return;
  }
  String value(String key) =>
      values[key] is String ? values[key] as String : '';
  var missing = false;
  if (values.keys.any(
    (key) => RegExp(r'^(BUSYMAX_)?GOOGLE_OAUTH_').hasMatch(key),
  )) {
    stderr.writeln('Google registrations must be imported by the user.');
    missing = true;
  }
  const synthetic = {
    '11111111-1111-1111-1111-111111111111',
    '22222222-2222-2222-2222-222222222222',
    '33333333-3333-3333-3333-333333333333',
    '44444444-4444-4444-4444-444444444444',
    '55555555-5555-5555-5555-555555555555',
  };
  for (final key in [
    'MICROSOFT_OAUTH_CLIENT_ID',
    'BUSYMAX_MICROSOFT_OAUTH_CLIENT_ID',
  ]) {
    if (values.containsKey(key) &&
        (synthetic.contains(value(key).trim()) ||
            !validMicrosoftDesktopConfiguration(clientId: value(key)))) {
      stderr.writeln(
        'Supplied Microsoft public client configuration is invalid.',
      );
      missing = true;
    }
  }
  if (values.containsKey('MICROSOFT_OAUTH_AUTHORITY_TENANT') &&
      !{
        'common',
        'consumers',
        'organizations',
      }.contains(value('MICROSOFT_OAUTH_AUTHORITY_TENANT')) &&
      !validMicrosoftDesktopConfiguration(
        clientId: value('MICROSOFT_OAUTH_AUTHORITY_TENANT'),
      )) {
    stderr.writeln('Supplied Microsoft authority configuration is invalid.');
    missing = true;
  }
  if (value('BUSYMAX_PRIVACY_POLICY_URL') !=
      'https://busystack.org/privacy-busymax') {
    stderr.writeln(
      'BusyStack-owned production configuration must use '
      'https://busystack.org/privacy-busymax for its product privacy policy.',
    );
    missing = true;
  }
  if (missing) {
    exitCode = 1;
  } else {
    stdout.writeln(
      'Desktop registration values are syntactically complete. '
      'Provider publishing, verification and consent still require owner review.',
    );
  }
}
