import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

void main() {
  final workflow = loadYaml(
    File('.github/workflows/flutter-windows.yml').readAsStringSync(),
  ) as YamlMap;
  final job = workflow['jobs']['build'] as YamlMap;
  final steps = (job['steps'] as YamlList).cast<YamlMap>();

  test('Windows CI has main-only triggers and per-ref cancellation', () {
    final triggers = workflow['on'] as YamlMap;
    expect(
      triggers.keys,
      unorderedEquals(['workflow_dispatch', 'pull_request', 'push']),
    );
    for (final event in ['pull_request', 'push']) {
      expect(triggers[event]['branches'], ['main']);
    }
    expect(
      workflow['concurrency']['group'],
      r'${{ github.workflow }}-${{ github.ref }}',
    );
    expect(workflow['concurrency']['cancel-in-progress'], isTrue);
  });

  test('Windows builds both configurations and runs the complete CI pipeline', () {
    expect(job['runs-on'], startsWith('windows-'));
    final setup = steps.singleWhere(
      (step) => step['uses']?.startsWith('subosito/flutter-action@') == true,
    );
    expect(setup['with']['flutter-version'], '3.50.1');
    final commands = steps.where((step) => step['run'] != null).toList();
    final identity = commands.indexWhere(
      (step) => step['run'].contains('BusyStack.BusyMax.CI'),
    );
    final prerequisites = commands.indexWhere(
      (step) => step['run'].contains('tool/windows/check_prerequisites.ps1'),
    );
    expect(identity, isNonNegative);
    expect(prerequisites, greaterThan(identity));
    expect(
      commands[prerequisites]['run'],
      contains('build/windows/test-results/windows-environment.json'),
    );

    // The script stages themselves run under Pester and the native test runner.
    // Verify invocation and ordering independently of step labels and wrapping.
    final stages = <String>[];
    for (final step in commands.skip(prerequisites + 1)) {
      final args = (step['run'] as String).trim().split(RegExp(r'\s+'));
      if (!args.first.endsWith('tool/windows/build_release.ps1')) continue;
      expect(step['if'], isNull);
      expect(step['shell'], 'pwsh');
      expect(
        args,
        containsAll([
          '-Ci',
          '-ConfigPath',
          'build/windows/store-ci.json',
          '-Stage',
        ]),
      );
      final stage = args[args.indexOf('-Stage') + 1];
      stages.add(
        args.contains('-Unconfigured') ? 'unconfigured $stage' : stage,
      );
    }
    expect(stages, [
      'PesterTests',
      'SourceGeneration',
      'StaticAnalysis',
      'FlutterTests',
      'unconfigured WindowsCompile',
      'WindowsCompile',
      'NativeTests',
      'Package',
    ]);
  });

  test('Windows CI always retains diagnostics and limits package uploads', () {
    final uploads = steps.where(
      (step) => step['uses']?.startsWith('actions/upload-artifact@') == true,
    );
    expect(uploads, hasLength(2));
    final diagnostics = uploads.singleWhere(
      (step) => step['with']['name'] == 'busymax-windows-x64-test-reports',
    );
    expect(diagnostics['if'], 'always()');
    expect(diagnostics['with']['path'], 'build/windows/test-results/**');
    expect(diagnostics['with']['if-no-files-found'], 'warn');
    final package = uploads.singleWhere(
      (step) => step['with']['name'] == 'busymax-windows-x64-ci',
    );
    final condition = (package['if'] as String).replaceAll(RegExp(r'\s+'), '');
    expect(
      condition,
      "success()&&(github.event_name=='push'||github.event_name=='workflow_dispatch')",
    );
    expect(
      (package['with']['path'] as String).split(RegExp(r'\s+')),
      contains('build/windows/store/*.msix'),
    );
    expect(package['with']['if-no-files-found'], 'error');
    for (final upload in uploads) {
      expect(upload['with']['retention-days'], 7);
    }
  });
}
