import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:busymax/src/android/android_app.dart';
import 'package:busymax/src/android/android_notifications.dart';
import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/app/app_router.dart';
import 'package:busymax/src/app/busymax_app.dart';
import 'package:busymax/src/app/linux/linux_header_style.dart';
import 'package:busymax/src/app/windows/windows_busymax_app.dart';
import 'package:busymax/src/config/build_config.dart';
import 'package:busymax/src/dav/ical/ical_document.dart';
import 'package:busymax/src/dav/mutation/dav_mutation_patch.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/journal/journal_repository.dart';
import 'package:busymax/src/journal/presentation/journal_pane.dart';
import 'package:busymax/src/platform/common/desktop_services.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/schedule/schedule_item.dart';
import 'package:busymax/src/schedule/schedule_view_mode.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busymax/src/ui/windows/windows_event_editor_dialog.dart';
import 'package:busymax/src/ui/windows/windows_journal_page.dart';
import 'package:busymax/src/ui/windows/windows_schedule_page.dart';
import 'package:busymax/src/ui/windows/windows_task_details_dialog.dart';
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
  final fluentPreview =
      Platform.environment['BUSYMAX_FLUENT_EDITOR_PREVIEW'] == '1';
  final reviewTheme = Platform.environment['BUSYMAX_EDITOR_REVIEW_THEME'];
  final windows = Platform.isWindows || fluentPreview;
  final platform = windows
      ? 'windows'
      : Platform.isAndroid
      ? 'android'
      : 'linux';
  testWidgets('$platform Schedule editor comparison in light and dark', (
    tester,
  ) async {
    final database = AppDatabase.memoryForTests();
    await tester.runAsync(() async {
      await seedScheduleParityFixture(database);
      await (database.delete(
        database.calendarEvents,
      )..where((event) => event.id.isNotValue('all-day-1'))).go();
      await (database.update(
        database.calendarEvents,
      )..where((event) => event.id.equals('all-day-1'))).write(
        const CalendarEventsCompanion(
          organizerJson: Value(
            '{"email":"editor@example.invalid","self":true}',
          ),
        ),
      );
      final journal = await seedLocalJournalCollection(
        database,
        displayName: 'Field notes',
      );
      await (database.update(database.davCollections)
            ..where((row) => row.id.equals(journal.id)))
          .write(const DavCollectionsCompanion(color: Value('#7c58b0')));
      final day = DateTime.now()
          .toIso8601String()
          .substring(0, 10)
          .replaceAll('-', '');
      final dated = IcalDocument.parse(
        'BEGIN:VCALENDAR\r\nBEGIN:VJOURNAL\r\n'
        'DTSTART:${day}T103000\r\nEND:VJOURNAL\r\nEND:VCALENDAR\r\n',
      ).calendarComponents.single;
      await JournalRepository(database).create(
        journal,
        title: 'Journal editor comparison',
        start: dated.firstProperty('DTSTART'),
        frequency: JournalFrequency.weekly,
        descriptions: const [
          DavRawPropertyValue(value: 'Notes from the morning visit.'),
          DavRawPropertyValue(
            value: 'Additional details kept in Journal Details.',
          ),
        ],
      );
    });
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
            defaultCalendar: const CreationDestination(
              accountId: 'google:populated',
              id: 'calendar',
            ),
            defaultTaskList: const CreationDestination(
              accountId: 'google:populated',
              id: 'visible-list',
            ),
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
    tester.testTextInput.register();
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
      final override = Platform.environment['BUSYMAX_EDITOR_REVIEW_DIR'];
      return Directory(
        override ?? '${(await getTemporaryDirectory()).path}/editor-comparison',
      )..createSync(recursive: true);
    });
    Future<void> capture(String name) async {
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
          await File('${folder!.path}/$platform-$name.png')
              .writeAsBytes(data.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
      debugPrint('EDITOR_COMPARISON $platform $name CAPTURED');
    }

    Future<void> create(String label) async {
      if (!windows && Platform.isLinux) {
        final trigger = find.byKey(const ValueKey('schedule-create-button'));
        await waitJournalWidget(tester, trigger);
        final menu = tester.widget<BusyMaxLinuxHeaderMenuButton<dynamic>>(
          trigger,
        );
        final menuLabel = switch (label) {
          'New event' => 'Event',
          'New task' => 'Task',
          _ => label,
        };
        final entry = menu.entries.singleWhere(
          (entry) => entry.label == menuLabel,
        );
        expect(entry.enabled, isTrue);
        (menu as dynamic).onSelected(entry.value);
      } else {
        final trigger = windows
            ? find.widgetWithText(fluent.DropDownButton, 'Create').hitTestable()
            : find.byTooltip('Create').hitTestable();
        await waitJournalWidget(tester, trigger);
        await tester.tap(trigger);
        final entry = find.text(label).hitTestable();
        await waitJournalWidget(tester, entry);
        await tester.tap(entry);
      }
      await waitJournalWidget(tester, find.text(label));
      await waitJournalWidget(
        tester,
        find.byType(EditableText),
        failureContext: () =>
            'Fields missing in $label. Text: ${tester.widgetList<Text>(find.byType(Text)).map((w) => w.data).nonNulls.join(' | ')}',
      );
    }

    Future<void> close(String label) async {
      final cancel = Platform.isAndroid
          ? find.byTooltip('Close').hitTestable()
          : find.text('Cancel').hitTestable();
      await waitJournalWidget(tester, cancel);
      await tester.tap(cancel.first);
      await waitJournalWidget(
        tester,
        windows
            ? find.widgetWithText(fluent.ContentDialog, label)
            : find.text(label),
        absent: true,
      );
      await tester.pumpAndSettle();
    }

    final settings = container.read(appSettingsControllerProvider.notifier);
    for (final theme in [
      BusyMaxThemeModePreference.light,
      BusyMaxThemeModePreference.dark,
    ].where((theme) => reviewTheme == null || theme.name == reviewTheme)) {
      await tester.runAsync(() => settings.setThemeModePreference(theme));
      await tester.pumpAndSettle();
      for (final (label, id) in [
        ('New event', 'event-new'),
        ('New task', 'task-new'),
        ('New journal entry', 'journal-new'),
      ]) {
        await create(label);
        if (id == 'journal-new') {
          await waitJournalWidget(tester, find.text('No date').hitTestable());
          expect(find.text('Add description'), findsNothing);
          expect(find.text('Status'), findsNothing);
        }
        await capture('${theme.name}-$id');
        await close(label);
      }
      for (final (label, title, id) in [
        ('Edit event', 'All-day event 1', 'event-edit'),
        ('Edit Task', 'Date-only task', 'task-edit'),
      ]) {
        final editable = find.byType(EditableText).hitTestable();
        if (fluentPreview) {
          final anchor = tester.element(find.byType(WindowsSchedulePage));
          final ref = anchor as WidgetRef;
          if (id == 'event-edit') {
            unawaited(
              showWindowsEventEditorDialog(anchor, ref, eventId: 'all-day-1'),
            );
          } else {
            unawaited(
              showWindowsTaskDetailsDialog(
                anchor,
                ref,
                const TaskScheduleItem(
                  id: 'date-only-task',
                  accountId: 'google:populated',
                  sourceId: 'visible-list',
                  provider: BusyProvider.google,
                  title: 'Date-only task',
                  completed: false,
                  allDay: true,
                ),
              ),
            );
          }
        } else {
          final row =
              (windows
                      ? find.widgetWithText(fluent.ListTile, title)
                      : find.text(title))
                  .hitTestable();
          await waitJournalWidget(tester, row);
          await tester.tap(row.first);
          final edit = find.byTooltip(label).hitTestable();
          for (
            var attempt = 0;
            attempt < 20 &&
                edit.evaluate().isEmpty &&
                editable.evaluate().isEmpty;
            attempt++
          ) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          if (edit.evaluate().isNotEmpty) await tester.tap(edit.first);
        }
        await waitJournalWidget(
          tester,
          editable,
          failureContext: () => 'Could not open $label for $title',
        );
        await capture('${theme.name}-$id');
        await close(label);
      }
      const journalTitle = 'Journal editor comparison';
      if (fluentPreview) {
        final entry = (await tester.runAsync(
          () => database.select(database.davJournalEntries).getSingle(),
        ))!;
        final create = find.widgetWithText(fluent.DropDownButton, 'Create');
        unawaited(
          showWindowsJournalDialog(
            tester.element(create),
            JournalPaneAction.open,
            item: JournalScheduleItem(
              id: entry.componentId,
              accountId: entry.accountId,
              provider: BusyProvider.caldav,
              sourceId: entry.collectionId,
              title: journalTitle,
              start: DateTime.now(),
              allDay: false,
              searchText: entry.searchText,
              entry: entry,
            ),
          ),
        );
      } else {
        final item =
            (windows
                    ? find.widgetWithText(fluent.ListTile, journalTitle)
                    : find.text(journalTitle))
                .hitTestable();
        await waitJournalWidget(tester, item);
        await tester.tap(item.first);
        final edit = find.byTooltip('Edit journal entry');
        await waitJournalWidget(tester, edit);
        await tester.tap(edit);
      }
      await waitJournalWidget(tester, find.byType(EditableText).hitTestable());
      await capture('${theme.name}-journal-edit');
      Future<void> inspect(
        String label,
        String captureId, {
        Future<void> Function()? expanded,
      }) async {
        final disclosure = find.text(label).last;
        await tester.ensureVisible(disclosure);
        await tester.tap(disclosure);
        await tester.pumpAndSettle();
        await capture('${theme.name}-$captureId');
        await expanded?.call();
        await tester.ensureVisible(disclosure);
        await tester.tap(disclosure);
        await tester.pumpAndSettle();
      }

      final attachments = find.text('Web link').last;
      await tester.ensureVisible(attachments);
      await capture('${theme.name}-journal-attachments');
      await inspect(
        'Journal details',
        'journal-details',
        expanded: () async {
          await inspect('Description settings', 'journal-description-settings');
          final participants = find.text('Add participant').last;
          await tester.ensureVisible(participants);
          await capture('${theme.name}-journal-people');
        },
      );
      await inspect('Find an occurrence', 'journal-occurrences');
      await inspect('Technical details', 'journal-technical');
      await close('Edit journal entry');
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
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
