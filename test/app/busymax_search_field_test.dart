import 'package:busymax/src/app/busymax_design.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaru/yaru.dart';

void main() {
  testWidgets('BusyMax search delegates visuals and interaction to Yaru', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final changes = <String>[];
    var clearCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 420,
              child: BusyMaxSearchField(
                controller: controller,
                hintText: 'Search',
                onChanged: changes.add,
                onClear: () => clearCount += 1,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(YaruSearchField), findsOneWidget);
    final context = tester.element(find.byType(BusyMaxSearchField));
    final field = tester.widget<YaruSearchField>(find.byType(YaruSearchField));
    expect(field.style, YaruSearchFieldStyle.filled);
    expect(field.height, kYaruTitleBarItemHeight);
    expect(field.radius, const Radius.circular(kYaruTitleBarItemHeight));
    expect(tester.getSize(find.byType(BusyMaxSearchField)).width, 420);
    expect(
      tester.getSize(find.byType(BusyMaxSearchField)).height,
      kYaruTitleBarItemHeight,
    );
    expect(
      tester.getSize(find.byType(YaruSearchField)).height,
      kYaruTitleBarItemHeight,
    );
    expect(
      tester.getSize(find.byType(TextField)).height,
      kYaruTitleBarItemHeight,
    );
    expect(
      field.clearIconSemanticLabel,
      MaterialLocalizations.of(context).clearButtonTooltip,
    );

    await tester.enterText(find.byType(TextField), 'planning');
    await tester.pump();
    expect(changes, contains('planning'));
    expect(
      tester.getSize(find.byType(BusyMaxSearchField)).height,
      kYaruTitleBarItemHeight,
    );
    expect(
      tester.getSize(find.byType(YaruSearchField)).height,
      kYaruTitleBarItemHeight,
    );
    expect(
      tester.getSize(find.byType(TextField)).height,
      kYaruTitleBarItemHeight,
    );

    await tester.tap(find.byIcon(YaruIcons.edit_clear));
    await tester.pump();
    expect(controller.text, isEmpty);
    expect(clearCount, 1);
  });
}
