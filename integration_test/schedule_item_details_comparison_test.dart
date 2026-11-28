import 'dart:io';
import 'dart:ui' as ui;

import 'package:busymax/src/android/android_app.dart';
import 'package:busymax/src/android/android_notifications.dart';
import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/app/app_router.dart';
import 'package:busymax/src/app/busymax_app.dart';
import 'package:busymax/src/app/windows/windows_busymax_app.dart';
import 'package:busymax/src/config/build_config.dart';
import 'package:busymax/src/dav/ical/ical_document.dart';
import 'package:busymax/src/dav/mutation/dav_mutation_patch.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/journal/journal_repository.dart';
import 'package:busymax/src/journal/presentation/journal_pane.dart';
import 'package:busymax/src/platform/common/desktop_services.dart';
import 'package:busymax/src/schedule/schedule_view_mode.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:drift/drift.dart' show Value;
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import '../test/support/local_journal_fixture.dart';
import '../test/support/memory_settings_store.dart';
import '../test/support/schedule_parity_fixture.dart';
import 'support/journal_workflow.dart' show waitJournalWidget;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final preview = Platform.environment['BUSYMAX_FLUENT_EDITOR_PREVIEW'] == '1';
  final selectedTheme = Platform.environment['BUSYMAX_EDITOR_REVIEW_THEME'];
  final windows = Platform.isWindows || preview;
  final platform = windows
      ? 'windows'
      : Platform.isAndroid
      ? 'android'
      : 'linux';
  testWidgets('$platform Schedule details in light and dark', (tester) async {
    final database = AppDatabase.memoryForTests();
    await tester.runAsync(() => _seed(database));
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        if (windows)
          systemAppearanceSourceProvider.overrideWithValue(
            const _ComparisonAppearance(),
          ),
        initialAppSettingsProvider.overrideWithValue(
          AppSettings.defaults().copyWith(
            scheduleViewMode: ScheduleViewMode.agenda,
            androidScheduleViewMode: ScheduleViewMode.agenda,
          ),
        ),
        localSettingsStoreProvider.overrideWithValue(MemorySettingsStore()),
        if (Platform.isAndroid) ...[
          buildConfigProvider.overrideWithValue(BuildConfig.forAndroid()),
          androidNotificationServiceProvider.overrideWith((ref) {
            final service = AndroidNotificationService(
              database: database,
              settings: AppSettings.defaults,
            );
            ref.onDispose(service.dispose);
            return service;
          }),
        ],
      ],
    );
    addTearDown(() async {
      container.dispose();
      await database.close();
    });
    if (windows) {
      windowsAppRouter.go('/schedule');
    } else if (Platform.isLinux) {
      container.read(appRouterProvider).go('/schedule');
    }
    final captureKey = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: captureKey,
        child: UncontrolledProviderScope(
          container: container,
          child: windows
              ? const WindowsBusyMaxApp()
              : Platform.isAndroid
              ? const AndroidBusyMaxApp()
              : const LinuxBusyMaxApp(),
        ),
      ),
    );
    final folder = await tester.runAsync(() async {
      final override = Platform.environment['BUSYMAX_DETAILS_REVIEW_DIR'];
      return Directory(
        override ??
            '${(await getTemporaryDirectory()).path}/details-comparison',
      )..createSync(recursive: true);
    });
    final details = windows
        ? find.byType(fluent.ContentDialog)
        : find.byKey(
            ValueKey(
              Platform.isAndroid
                  ? 'android-schedule-details-scroll'
                  : 'schedule-item-details-scroll',
            ),
          );
    final settings = container.read(appSettingsControllerProvider.notifier);
    for (final theme in [
      BusyMaxThemeModePreference.light,
      BusyMaxThemeModePreference.dark,
    ].where((theme) => selectedTheme == null || theme.name == selectedTheme)) {
      await tester.runAsync(() => settings.setThemeModePreference(theme));
      await tester.pumpAndSettle();
      for (final (type, title, description) in [
        ('event', 'Calendar details', 'Discuss the next steps with the team.'),
        ('task', 'Date-only task', 'Check the schedule and confirm the room.'),
        ('journal', 'Journal details sample', 'Notes from the morning visit.'),
      ]) {
        final row = windows
            ? find.widgetWithText(fluent.ListTile, title).hitTestable()
            : find.text(title).hitTestable();
        await waitJournalWidget(tester, row);
        await tester.tap(row.first);
        await waitJournalWidget(tester, details);
        expect(find.byType(JournalPane), findsNothing);
        expect(
          find.textContaining(description, findRichText: true),
          findsWidgets,
        );
        if (type == 'journal') {
          expect(
            find.textContaining('Status: Final', findRichText: true),
            findsWidgets,
          );
          expect(
            find.textContaining('Follow up next week.', findRichText: true),
            findsWidgets,
          );
          expect(find.text('FINAL'), findsNothing);
        }
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final surface =
              captureKey.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await surface.toImage(
            pixelRatio: tester.view.devicePixelRatio,
          );
          try {
            final data = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            await File('${folder!.path}/$platform-${theme.name}-$type.png')
                .writeAsBytes(data.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
        debugPrint('DETAILS_COMPARISON $platform ${theme.name} $type CAPTURED');
        final close = find.byTooltip('Close').hitTestable();
        await waitJournalWidget(tester, close);
        await tester.tap(close.first);
        await waitJournalWidget(tester, details, absent: true);
        await tester.pumpAndSettle();
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Future<void> _seed(AppDatabase database) async {
  await seedScheduleParityFixture(
    database,
    notes: 'Check the schedule and confirm the room.',
  );
  await database.delete(database.calendarEvents).go();
  final today = DateTime.now();
  final start = DateTime(today.year, today.month, today.day, 11);
  await database
      .into(database.calendarEvents)
      .insert(
        CalendarEventsCompanion.insert(
          id: 'details-reference',
          accountId: 'google:populated',
          calendarSourceId: 'calendar',
          provider: 'google',
          providerCalendarId: 'calendar',
          providerEventId: 'details-reference',
          title: 'Calendar details',
          description: const Value('Discuss the next steps with the team.'),
          startDateTime: Value(start.toIso8601String()),
          endDateTime: Value(
            start.add(const Duration(hours: 1)).toIso8601String(),
          ),
          rawJson: const Value('{}'),
          createdAtLocal: 1,
          updatedAtLocal: 1,
        ),
      );
  final source = await seedLocalJournalCollection(
    database,
    displayName: 'Field notes',
  );
  await (database.update(database.davCollections)
        ..where((row) => row.id.equals(source.id)))
      .write(const DavCollectionsCompanion(color: Value('#7c58b0')));
  final day = today.toIso8601String().substring(0, 10).replaceAll('-', '');
  final dated = IcalDocument.parse(
    'BEGIN:VCALENDAR\r\nBEGIN:VJOURNAL\r\n'
    'DTSTART:${day}T103000\r\nEND:VJOURNAL\r\nEND:VCALENDAR\r\n',
  ).calendarComponents.single;
  await JournalRepository(database).create(
    source,
    title: 'Journal details sample',
    status: 'FINAL',
    start: dated.firstProperty('DTSTART'),
    descriptions: const [
      DavRawPropertyValue(value: 'Notes from the morning visit.'),
      DavRawPropertyValue(value: 'Follow up next week.'),
    ],
  );
}

class _ComparisonAppearance implements SystemAppearanceSource {
  const _ComparisonAppearance();

  @override
  Color? get accentColor => null;

  @override
  Brightness get brightness => Brightness.light;

  @override
  bool get highContrast => false;

  @override
  Stream<void> get changes => const Stream.empty();
}
