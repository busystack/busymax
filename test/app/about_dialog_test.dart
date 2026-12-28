import 'dart:io';

import 'package:busymax/src/app/busymax_about_dialog.dart';
import 'package:busymax/src/app/busymax_design.dart';
import 'package:busymax/src/app/busymax_dialog_identity.dart';
import 'package:busymax/src/app/busymax_yaru_theme.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:yaml/yaml.dart';
import 'package:yaru/yaru.dart';

import '../test_localized_app.dart';

void main() {
  setUp(() {
    _setPackageInfo(version: '1.2.3', buildNumber: '45');
  });

  testWidgets('about dialog shows app identity and app links', (tester) async {
    await tester.pumpWidget(
      localizedTestApp(child: const BusyMaxAboutDialog()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Calendar and tasks'), findsOneWidget);
    expect(find.text('App information'), findsOneWidget);
    expect(find.text('License'), findsOneWidget);
    expect(find.text('Apache License 2.0'), findsOneWidget);
    expect(find.text('Website'), findsOneWidget);
    expect(find.text('https://busystack.org'), findsOneWidget);
    expect(find.text('Source Code'), findsOneWidget);
    final groups = tester
        .widgetList<BusyMaxGroupedList>(find.byType(BusyMaxGroupedList))
        .toList();
    expect(groups.map((group) => group.title), [
      'App information',
      'Source Code',
    ]);
    expect(
      groups.first.children.cast<BusyMaxActionRow>().map((row) => row.title),
      ['License', 'Website'],
    );
    final lock = loadYaml(File('pubspec.lock').readAsStringSync()) as YamlMap;
    final packages = lock['packages'] as YamlMap;
    final lockedLibraries = packages.keys.whereType<String>().where(
      (name) => name.startsWith('busystack_'),
    );
    expect(lockedLibraries, isNotEmpty);
    final sourceRows = groups.last.children.cast<BusyMaxActionRow>();
    expect(sourceRows, hasLength(1 + lockedLibraries.length));
    expect(sourceRows.first.title, 'busymax · v1.2.3');
    expect(sourceRows.first.subtitle, 'https://github.com/busystack/busymax');
    for (final name in lockedLibraries) {
      final version = packages[name]['version'];
      final row = sourceRows
          .skip(1)
          .singleWhere((row) => row.title == '$name · v$version');
      expect(row.subtitle, 'https://github.com/busystack/$name');
    }
    expect(find.text('Send feedback'), findsNothing);
    expect(find.text('Report an issue'), findsNothing);
    expect(find.text('v1.2.3'), findsOneWidget);
    expect(find.textContaining('+45'), findsNothing);
    expect(find.byType(YaruDialogTitleBar), findsOneWidget);
    expect(find.byType(YaruWindowControl), findsOneWidget);
    expect(find.text('Close'), findsNothing);

    final identity = find.byType(BusyMaxDialogIdentity);
    final title = tester.widget<Text>(
      find.descendant(of: identity, matching: find.text('BusyMax')),
    );
    expect(identity, findsOneWidget);
    expect(
      tester.getSize(
        find.descendant(of: identity, matching: find.byType(Image)),
      ),
      const Size.square(BusyMaxDialogIdentity.visualExtent),
    );
    final logo = tester.widget<Image>(
      find.descendant(of: identity, matching: find.byType(Image)),
    );
    expect(
      (logo.image as AssetImage).assetName,
      'assets/branding/busymax-logo.png',
    );
    expect(title.style?.fontWeight, BusyMaxDialogIdentity.titleWeight);

    final titleBar = tester.widget<YaruDialogTitleBar>(
      find.byType(YaruDialogTitleBar),
    );
    final closeButton = tester.widget<YaruWindowControl>(
      find.byType(YaruWindowControl),
    );
    expect(titleBar.isActive, isTrue);
    expect(titleBar.border, BorderSide.none);
    expect(closeButton.type, YaruWindowControlType.close);
    expect(
      tester.getSize(find.byType(YaruWindowControl)),
      const Size.square(kYaruWindowControlSize),
    );
  }, skip: !Platform.isLinux);

  testWidgets(
    'informational titlebar retains its semantic high-contrast divider',
    (tester) async {
      final theme = BusyMaxYaruTheme.build(
        brightness: Brightness.light,
        accentColor: Colors.black,
        highContrast: true,
      );

      await tester.pumpWidget(
        localizedTestApp(theme: theme, child: const BusyMaxAboutDialog()),
      );
      await tester.pumpAndSettle();

      final titleBar = tester.widget<YaruDialogTitleBar>(
        find.byType(YaruDialogTitleBar),
      );
      final colors = theme.extension<BusyMaxSurfaceColors>()!;
      expect(titleBar.border, BorderSide(color: colors.divider));
    },
  );

  for (final textScale in [1.0, 2.0]) {
    testWidgets(
      'about dialog remains scrollable in a short window at ${textScale}x text',
      (tester) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = const Size(480, 320);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          localizedTestApp(
            textScaler: TextScaler.linear(textScale),
            child: const BusyMaxAboutDialog(),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final scrollView = find.byType(SingleChildScrollView);
        final closeButton = find.byType(YaruWindowControl);
        expect(scrollView, findsOneWidget);
        final scrollable = find.descendant(
          of: scrollView,
          matching: find.byType(Scrollable),
        );
        expect(scrollable, findsOneWidget);
        expect(closeButton.hitTestable(), findsOneWidget);
        final closePosition = tester.getTopLeft(closeButton);

        await tester.scrollUntilVisible(
          find.text('Source Code'),
          200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Source Code').hitTestable(), findsOneWidget);
        expect(closeButton.hitTestable(), findsOneWidget);
        expect(tester.getTopLeft(closeButton), closePosition);
      },
    );
  }

  testWidgets(
    'about modal route stays responsive and removes its local barrier',
    (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(480, 320);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      late BuildContext hostContext;
      await tester.pumpWidget(
        localizedTestApp(
          textScaler: const TextScaler.linear(2),
          child: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      var completed = false;
      final result = showBusyMaxAboutDialog(hostContext)
          .then((_) => completed = true);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(BusyMaxAboutDialog), findsOneWidget);
      expect(
        MediaQuery.textScalerOf(tester.element(find.byType(BusyMaxAboutDialog)))
            .scale(10),
        20,
      );
      expect(
        tester.widget<Dialog>(find.byType(Dialog)).clipBehavior,
        Clip.antiAlias,
      );
      expect(
        tester
            .state<ScrollableState>(
              find.descendant(
                of: find.byType(BusyMaxAboutDialog),
                matching: find.byType(Scrollable),
              ),
            )
            .position
            .maxScrollExtent,
        greaterThan(0),
      );
      expect(find.byType(AnimatedModalBarrier), findsOneWidget);

      await tester.tap(find.byType(YaruWindowControl));
      await tester.pump();
      if (find.byType(AnimatedModalBarrier).evaluate().isNotEmpty) {
        expect(completed, isFalse);
      }
      await tester.pumpAndSettle();
      expect(completed, isTrue);

      await result;
      expect(find.byType(BusyMaxAboutDialog), findsNothing);
      expect(find.byType(AnimatedModalBarrier), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets('about version badge uses the active accent pill in '
        '$brightness', (tester) async {
      const accent = Color(0xFF3584E4);
      _setPackageInfo(version: '1.2.3', buildNumber: '');
      final theme = BusyMaxYaruTheme.build(
        brightness: brightness,
        accentColor: accent,
      );

      await tester.pumpWidget(
        localizedTestApp(theme: theme, child: const BusyMaxAboutDialog()),
      );
      await tester.pumpAndSettle();

      expect(find.text('v1.2.3'), findsOneWidget);
      expect(find.text('v1.2.3+'), findsNothing);
      final badgeFinder = find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).borderRadius ==
                BorderRadius.circular(BusyMaxRadius.pill),
      );
      final badge = tester.widget<DecoratedBox>(badgeFinder);
      final decoration = badge.decoration as BoxDecoration;
      expect(decoration.color, theme.colorScheme.primary);
      expect(
        decoration.borderRadius,
        BorderRadius.circular(BusyMaxRadius.pill),
      );
      expect(
        (decoration.border! as Border).top.color,
        theme.colorScheme.primary,
      );
      expect(
        find.ancestor(
          of: find.text('v1.2.3'),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Padding &&
                widget.padding ==
                    const EdgeInsets.symmetric(
                      horizontal: BusyMaxSpacing.md,
                      vertical: BusyMaxSpacing.xs,
                    ),
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: badgeFinder,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Directionality &&
                widget.textDirection == TextDirection.ltr,
          ),
        ),
        findsOneWidget,
      );
      final versionText = tester.widget<Text>(find.text('v1.2.3'));
      final textColor = versionText.style!.color!;
      expect(textColor, theme.colorScheme.onPrimary);
      expect(versionText.style?.fontWeight, FontWeight.w600);
    });
  }

  for (final (brightness, dialogColor, popoverColor) in const [
    (Brightness.light, Color(0xFFFAFAFA), Color(0xFFFAFAFA)),
    (Brightness.dark, Color(0xFF3E3E3E), Color(0xFF3E3E3E)),
  ]) {
    testWidgets('about dialog keeps grouped content distinct in $brightness', (
      tester,
    ) async {
      final theme = BusyMaxYaruTheme.build(
        brightness: brightness,
        accentColor: const Color(0xFF3584E4),
      );
      final colors = theme.extension<BusyMaxSurfaceColors>()!;

      await tester.pumpWidget(
        localizedTestApp(theme: theme, child: const BusyMaxAboutDialog()),
      );

      final dialogMaterials = tester.widgetList<Material>(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(Material),
        ),
      );
      final expectedGroupedColor = Color.alphaBlend(
        colors.groupedSurface,
        colors.dialog,
      );
      final groupedMaterials = tester.widgetList<Material>(
        find.descendant(
          of: find.byType(BusyMaxGroupedSurface),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Material &&
                widget.color?.toARGB32() == expectedGroupedColor.toARGB32(),
          ),
        ),
      );
      expect(colors.dialog, dialogColor);
      expect(colors.popover, popoverColor);
      expect(colors.dialog, isNot(colors.sidebar));
      expect(
        dialogMaterials.any((material) => material.color == dialogColor),
        isTrue,
      );
      expect(groupedMaterials, hasLength(2));
      expect(
        find.descendant(
          of: find.byType(BusyMaxGroupedSurface),
          matching: find.byType(Card),
        ),
        findsNWidgets(2),
      );
      for (final material in groupedMaterials) {
        expect(material.elevation, theme.cardTheme.elevation);
        expect(material.color, isNot(dialogColor));
        if (brightness == Brightness.dark) {
          expect(material.color?.toARGB32(), isNot(colors.card.toARGB32()));
          expect(
            material.color!.computeLuminance(),
            greaterThan(colors.dialog.computeLuminance()),
          );
        }
      }
    });
  }
}

void _setPackageInfo({required String version, required String buildNumber}) {
  PackageInfo.setMockInitialValues(
    appName: 'BusyMax',
    packageName: 'com.busystack.busymax',
    version: version,
    buildNumber: buildNumber,
    buildSignature: '',
  );
}
