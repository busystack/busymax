import 'dart:io';

import 'package:busymax/src/app/busymax_design.dart';
import 'package:busymax/src/app/busymax_dialogs.dart';
import 'package:busymax/src/app/busymax_yaru_theme.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import '../test_localized_app.dart';

void main() {
  test('Linux package keeps its native runtime and portal configuration', () {
    final pubspec =
        loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
    expect(
      (pubspec['dependencies'] as YamlMap).keys,
      isNot(contains('libadwaita')),
    );
    final snap =
        loadYaml(File('snap/snapcraft.yaml').readAsStringSync()) as YamlMap;
    final app = snap['apps']['busymax'] as YamlMap;
    final plugs = app['plugs'] as YamlList;
    expect(plugs, containsAll(['desktop', 'x11', 'wayland']));
    expect(plugs, isNot(contains('password-manager-service')));
    expect(app['environment']['SECRET_BACKEND'], 'file');
    expect(app['environment']['GDK_BACKEND'], 'x11,wayland');
    expect(
      snap['parts']['busymax']['stage-packages'],
      contains('libhandy-1-0'),
    );
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'prompt accepts the edited value and restores the $brightness host',
      (tester) async {
        final host = await _pumpHost(tester, brightness);
        final result = showBusyMaxTextPrompt(
          host,
          title: 'Calendar',
          label: 'Name',
          initialValue: 'Home',
          actionLabel: 'Rename',
        );
        await tester.pumpAndSettle();
        final field = find.byType(TextField);
        expect(tester.widget<TextField>(field).controller?.text, 'Home');
        expect(
          find.ancestor(of: field, matching: find.byType(BusyMaxGroupedList)),
          findsOneWidget,
        );
        expect(find.byType(AnimatedModalBarrier), findsOneWidget);
        await tester.enterText(field, 'Travel');
        await tester.pump();
        await tester.tap(find.text('Rename'));
        await tester.pumpAndSettle();
        expect(await result, 'Travel');
        expect(find.byType(AnimatedModalBarrier), findsNothing);
        expect(find.text('Host').hitTestable(), findsOneWidget);
      },
    );

    testWidgets(
      'Escape dismisses confirmation without accepting a $brightness destructive action',
      (tester) async {
        final host = await _pumpHost(tester, brightness);
        Future<bool> confirm() => showBusyMaxConfirm(
          host,
          title: 'Delete calendar?',
          message: 'Travel',
          confirmLabel: 'Delete',
          destructive: true,
        );
        final cancelled = confirm();
        await tester.pumpAndSettle();
        final dialog = tester.widget<Dialog>(find.byType(Dialog));
        final theme = Theme.of(
          tester.element(find.byType(BusyMaxConfirmDialog)),
        );
        expect(
          dialog.shape ?? theme.dialogTheme.shape,
          isA<RoundedRectangleBorder>(),
        );
        expect(find.text('Travel'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(await cancelled, isFalse);
        expect(find.byType(AnimatedModalBarrier), findsNothing);
        final accepted = confirm();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(await accepted, isTrue);
        expect(find.byType(BusyMaxConfirmDialog), findsNothing);
      },
    );
  }
}

Future<BuildContext> _pumpHost(
  WidgetTester tester,
  Brightness brightness,
) async {
  final theme = BusyMaxYaruTheme.build(
    brightness: brightness,
    accentColor: const Color(0xff3584e4),
  );
  await tester.pumpWidget(
    localizedTestApp(
      theme: theme,
      child: const Scaffold(body: Center(child: Text('Host'))),
    ),
  );
  return tester.element(find.text('Host'));
}
