import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

void main() {
  final workflow = loadYaml(
    File('.github/workflows/flutter-linux.yml').readAsStringSync(),
  ) as YamlMap;
  final job = workflow['jobs']['build'] as YamlMap;
  final steps = (job['steps'] as YamlList).cast<YamlMap>();
  final commands = [
    for (final step in steps)
      if (step['run'] case final String run)
        ...run
            .replaceAll(RegExp(r'\\\r?\n'), ' ')
            .split('\n')
            .map((line) => line.trim().replaceAll(RegExp(r'\s+'), ' '))
            .where((line) => line.isNotEmpty && !line.startsWith('#'))
      else if (step['uses'] case final String action)
        action,
  ];

  test(
    'Linux CI checks source and installs a smoke Snap without publishing',
    () {
      final triggers = workflow['on'] as YamlMap;
      expect(triggers.keys, unorderedEquals(['pull_request', 'push']));
      expect(triggers['pull_request']['branches'], ['main']);
      expect(
        triggers['push']['branches'],
        unorderedEquals(['main', 'release/v*']),
      );
      expect(workflow['concurrency']['cancel-in-progress'], isTrue);
      expect(job['runs-on'], 'ubuntu-24.04');
      final flutter = steps.singleWhere(
        (step) => step['uses']?.startsWith('subosito/flutter-action@') == true,
      );
      expect(flutter['with']['flutter-version'], '3.50.4');
      final sdk = commands.singleWhere(
        (line) => line.contains('tool/verify_flutter_sdk.dart'),
      );
      expect(sdk, contains('--expected-flutter 3.50.4'));
      expect(sdk, contains('--expected-dart 3.14.4'));
      for (final required in [
        'cache/dart-sdk/bin/dart',
        'tool/check_release_pull_request.py',
        'pub get --enforce-lockfile',
        'gen-l10n',
        'run build_runner build',
        'git diff --exit-code',
        '--set-exit-if-changed',
        'analyze --no-pub',
        'tool/check_platform_boundaries.dart',
        'test --no-pub',
        'gtk_header_icons_integration_test.dart',
        'tool/release/check_linux_native.sh',
        'registration_native_helper_test.py',
        'busymax_registration_reader_tests',
        'snap install --dangerous',
        'snap info --verbose busymax',
      ]) {
        expect(commands, contains(contains(required)), reason: required);
      }
      for (final removed in [
        'production_release',
        'secrets.',
        'vars.',
        '--dart-define',
        'upload-artifact',
        'tool/package_source.py',
        'tool/checkout_shared_dependencies.py',
        'snapcraft upload',
        'command -v dart',
      ]) {
        expect(workflow.toString(), isNot(contains(removed)), reason: removed);
      }
      expect(File('tool/package_source.py').existsSync(), isTrue);
    },
  );

  test(
    'Linux CI verifies acquired artifacts before and after the release build',
    () {
      const verify = 'tool/verify_upstream_packages.py --require-target';
      final release = contains('$verify linux-release');
      expect(
        commands,
        containsAllInOrder([
          contains('$verify linux-debug'),
          release,
          contains('build linux --no-pub --release'),
          release,
          startsWith('snapcore/action-build@'),
          contains('snap install --dangerous'),
          contains('snap info --verbose busymax'),
        ]),
      );
    },
  );

  test('production validator rejects all Google registrations and verifies Microsoft settings', () async {
    final directory = Directory.systemTemp.createTempSync(
      'busymax-config-check-',
    );
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/defines.json');
    Future<ProcessResult> check(Map<String, Object?> values) async {
      file.writeAsStringSync(jsonEncode(values));
      return Process.run(_hostDartExecutable(), [
        '--packages=.dart_tool/package_config.json',
        'tool/check_desktop_oauth_config.dart',
        '--config',
        file.path,
      ]);
    }

    final google = <String, Object?>{
      'BUSYMAX_PRIVACY_POLICY_URL': 'https://busystack.org/privacy-busymax',
    };
    for (final prefix in ['GOOGLE_OAUTH_', 'BUSYMAX_GOOGLE_OAUTH_']) {
      for (final suffix in ['CLIENT_ID', 'CLIENT_SECRET', 'PROJECT_ID']) {
        final result = await check({
          ...google,
          '$prefix$suffix': 'fixture-secret-never-print',
        });
        expect(result.exitCode, 1);
        expect(result.stderr, isNot(contains('fixture-secret-never-print')));
      }
    }
    final complete = await check(google);
    expect(complete.exitCode, 0);
    expect(complete.stdout, contains('still require owner review'));
    expect(
      '${complete.stdout}${complete.stderr}',
      isNot(contains('fixture-secret-never-print')),
    );
    expect((await check({})).exitCode, 1);
    for (final key in google.keys) {
      expect((await check({...google, key: ''})).exitCode, 1);
    }
    for (final key in [
      'MICROSOFT_OAUTH_CLIENT_ID',
      'BUSYMAX_MICROSOFT_OAUTH_CLIENT_ID',
    ]) {
      expect(
        (await check({...google, key: '01234567-89ab-cdef-0123-456789abcdef'}))
            .exitCode,
        0,
      );
      expect((await check({...google, key: ''})).exitCode, 1);
      expect((await check({...google, key: false})).exitCode, 1);
    }
    expect(
      (await check({
        ...google,
        'BUSYMAX_GOOGLE_OAUTH_CLIENT_ID':
            'busymax-ci-managed.apps.googleusercontent.com',
      })).exitCode,
      1,
    );
    expect(
      (await check({
        ...google,
        'BUSYMAX_GOOGLE_OAUTH_CLIENT_SECRET': ' synthetic-ci-public-secret ',
      })).exitCode,
      1,
    );
    expect(
      (await check({
        ...google,
        'BUSYMAX_MICROSOFT_OAUTH_CLIENT_ID':
            '44444444-4444-4444-4444-444444444444',
      })).exitCode,
      1,
    );
    expect(
      (await check({...google, 'BUSYMAX_GOOGLE_OAUTH_CLIENT_SECRET': false}))
          .exitCode,
      1,
    );
    file.writeAsStringSync('{"secret":"must-not-print"');
    final malformed = await Process.run(_hostDartExecutable(), [
      '--packages=.dart_tool/package_config.json',
      'tool/check_desktop_oauth_config.dart',
      '--config',
      file.path,
    ]);
    expect(malformed.exitCode, 1);
    expect(malformed.stderr, isNot(contains('must-not-print')));
    final environment = await Process.run(_hostDartExecutable(), [
      '--packages=.dart_tool/package_config.json',
      'tool/check_desktop_oauth_config.dart',
    ], environment: google.cast<String, String>());
    expect(environment.exitCode, 0);
  }, timeout: const Timeout(Duration(minutes: 2)));
}

String _hostDartExecutable() {
  var directory = File(Platform.resolvedExecutable).parent;
  while (directory.parent.path != directory.path) {
    final candidate = File(
      '${directory.path}/dart-sdk/bin/${Platform.isWindows ? 'dart.exe' : 'dart'}',
    );
    if (candidate.existsSync()) return candidate.path;
    directory = directory.parent;
  }
  throw StateError('Cannot locate bundled Dart SDK.');
}
