import 'package:busymax/l10n/generated/app_localizations.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/ui/windows/windows_registration_setup_dialog.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('desktop runner renders the localized Fluent Google guide', (
    tester,
  ) async {
    const locale = Locale('fr');
    final l10n = lookupAppLocalizations(locale);
    await tester.pumpWidget(
      ProviderScope(
        child: FluentApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ScaffoldPage(
            content: Consumer(
              builder: (context, ref, _) => Center(
                child: Button(
                  onPressed: () => showWindowsRegistrationSetup(
                    context,
                    ref,
                    BusyProvider.google,
                  ),
                  child: Text(l10n.addGoogleAccount),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.addGoogleAccount));
    await tester.pumpAndSettle();
    final setup = find.byKey(const ValueKey('registration-guide'));
    await tester.ensureVisible(setup);
    await tester.tap(setup);
    await tester.pumpAndSettle();

    expect(
      find.textContaining(l10n.registrationPersonalOnboarding),
      findsOneWidget,
    );
    for (final file in [
      'google-personal-mode-onboarding',
      'google-save-scopes',
    ]) {
      final illustration = find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName.endsWith('/$file.webp'),
      );
      await tester.ensureVisible(illustration);
      await tester.pumpAndSettle();
      expect(illustration.hitTestable(), findsOneWidget);
      expect(tester.getSize(illustration).width, greaterThan(500));
      final raster = find.descendant(
        of: illustration,
        matching: find.byType(RawImage),
      );
      expect(tester.widget<RawImage>(raster).image, isNotNull);
    }
    final exemptions = find.textContaining(l10n.registrationPersonalExemptions);
    await tester.ensureVisible(exemptions);
    await tester.pumpAndSettle();
    expect(exemptions.hitTestable(), findsOneWidget);

    final alternatives = find.text(
      l10n.registrationGoogleAlternativeConfigurations,
    );
    await tester.ensureVisible(alternatives);
    await tester.pumpAndSettle();
    expect(alternatives.hitTestable(), findsOneWidget);
    expect(find.text('Internal'), findsOneWidget);
    expect(find.text('External'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('registration-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('registration-import')), findsOneWidget);
  });
}
