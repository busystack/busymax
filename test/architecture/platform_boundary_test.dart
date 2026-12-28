import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/check_platform_boundaries.dart' as boundary_check;

void main() {
  test('library cycles and live storage imports are reported', () {
    final root = Directory.systemTemp.createTempSync('busymax-dependencies-');
    addTearDown(() => root.deleteSync(recursive: true));
    void write(String path, String source) {
      final file = File('${root.path}/lib/src/$path');
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(source);
    }

    write('db/app_database.dart', "part 'upgrade.dart';");
    write('db/upgrade.dart', "part of 'app_database.dart';");
    write('a.dart', "export 'b.dart';");
    write('b.dart', "import 'package:busymax/src/a.dart';");
    write('dav/storage/live.dart', '');
    final clean = boundary_check.findPlatformBoundaryViolations(root);
    expect(
      clean.where((message) => message.startsWith('Circular dependency')),
      hasLength(1),
    );
    expect(
      clean.where((message) => message.contains('app_database.dart')),
      isEmpty,
    );
    write('db/app_database.dart', "import '../dav/storage/live.dart';");
    expect(
      boundary_check.findPlatformBoundaryViolations(root),
      contains('Database upgrade graph reaches lib/src/dav/storage/live.dart'),
    );
  });

  test(
    'core and provider boundaries cover exports and conditional imports',
    () {
      final root = Directory.systemTemp.createTempSync('busymax-layers-');
      addTearDown(() => root.deleteSync(recursive: true));
      void write(String path, String source) {
        final file = File('${root.path}/lib/src/$path');
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(source);
      }

      write(
        'features/tasks/domain/rule.dart',
        "export 'base.dart' if (dart.library.ui) '../presentation/view.dart';",
      );
      write('journal/edit.dart', "import 'package:flutter/widgets.dart';");
      write('app/providers/runtime.dart', "import '../app_bootstrap.dart';");
      write(
        'features/tasks/application/tasks.dart',
        "import 'package:busymax/src/app/providers/runtime.dart';",
      );

      final failures = boundary_check.findPlatformBoundaryViolations(root);
      expect(
        failures,
        containsAll([
          'lib/src/features/tasks/domain/rule.dart depends on UI code lib/src/features/tasks/presentation/view.dart',
          'lib/src/journal/edit.dart depends on UI code package:flutter/widgets.dart',
          'lib/src/app/providers/runtime.dart must import individual providers instead of lib/src/app/app_bootstrap.dart',
        ]),
      );
      expect(
        failures.where((m) => m.contains('application/tasks.dart')),
        isEmpty,
      );
    },
  );

  test('platform import boundaries remain valid', () {
    final failures = boundary_check.findPlatformBoundaryViolations(
      Directory.current,
    );
    expect(failures, isEmpty, reason: failures.join('\n'));
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Android traversal follows package imports and exports', () {
    final root = Directory.systemTemp.createTempSync(
      'busymax-platform-boundary-',
    );
    addTearDown(() => root.deleteSync(recursive: true));
    Directory('${root.path}/lib/src').createSync(recursive: true);
    File('${root.path}/lib/main_android.dart')
        .writeAsStringSync("import 'package:busymax/src/bridge.dart';\n");
    File('${root.path}/lib/src/android_background.dart').writeAsStringSync('');
    File('${root.path}/lib/src/bridge.dart')
        .writeAsStringSync("export 'package:yaru/yaru.dart';\n");

    final failures = boundary_check.findPlatformBoundaryViolations(root);

    expect(
      failures,
      contains(
        'Android foreground graph: lib/src/bridge.dart reaches '
        'desktop-only package:yaru/yaru.dart',
      ),
    );
  });

  test('conditional dependencies and parts are traversed transitively', () {
    final root = Directory.systemTemp.createTempSync('busymax-boundaries-');
    addTearDown(() => root.deleteSync(recursive: true));
    void write(String path, String source) {
      final file = File('${root.path}/$path');
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(source);
    }

    write('lib/main_android.dart', '''
      import 'src/stub.dart' if (dart.library.io) 'src/bridge.dart';
      // import 'package:yaru/ignored.dart';
    ''');
    write(
      'lib/main_windows.dart',
      "export 'src/stub.dart'\n"
          " if (dart.library.io) 'src/bridge.dart';",
    );
    write('lib/src/android/android_background.dart', '');
    write('lib/src/stub.dart', '');
    write('lib/src/bridge.dart', "part 'linux/platform_bindings.dart';");
    write('lib/src/linux/platform_bindings.dart', "part of '../bridge.dart';");

    final failures = boundary_check.findPlatformBoundaryViolations(root);
    expect(
      failures,
      containsAll([
        'Android foreground graph: lib/src/bridge.dart reaches desktop-only '
            'linux/platform_bindings.dart',
        'Windows graph: lib/src/bridge.dart reaches linux/platform_bindings.dart',
      ]),
    );
    expect(
      failures.any((failure) => failure.contains('ignored.dart')),
      isFalse,
    );
  });
}
