import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:busymax/src/android/android_app.dart';
import 'package:busymax/src/android/android_notifications.dart';
import 'package:busymax/src/android/presentation/android_journal_dialog.dart';
import 'package:busymax/src/android/presentation/android_nextcloud_collection_screen.dart';
import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/app/app_router.dart';
import 'package:busymax/src/app/busymax_app.dart';
import 'package:busymax/src/app/busymax_design.dart';
import 'package:busymax/src/app/linux/linux_header_style.dart';
import 'package:busymax/src/app/windows/windows_busymax_app.dart';
import 'package:busymax/src/config/build_config.dart';
import 'package:busymax/src/core/secrets/secret_store.dart';
import 'package:busymax/src/dav/ical/ical_document.dart';
import 'package:busymax/src/dav/mutation/dav_mutation_patch.dart';
import 'package:busymax/src/dav/presentation/nextcloud_collection_dialog.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/journal/journal_repository.dart';
import 'package:busymax/src/journal/presentation/journal_pane.dart';
import 'package:busymax/src/journal/presentation/linux_journal_dialog.dart';
import 'package:busymax/src/platform/common/desktop_services.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/schedule/schedule_item.dart';
import 'package:busymax/src/schedule/schedule_view_mode.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busymax/src/ui/windows/windows_event_editor_dialog.dart';
import 'package:busymax/src/ui/windows/windows_journal_page.dart';
import 'package:busymax/src/ui/windows/windows_nextcloud_dialogs.dart';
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
import '../test/dav/nextcloud/nextcloud_admin_fixture.dart';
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
    final secrets = InMemorySecretStore();
    final collectionFixture = NextcloudAdminFixture();
    addTearDown(collectionFixture.close);
    await tester.runAsync(() async {
      await collectionFixture.seed();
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
      await (database.update(
        database.davCollections,
      )..where((row) => row.id.equals(journal.id))).write(
        const DavCollectionsCompanion(
          color: Value('#7c58b0'),
          ownerHref: Value('/principals/qa/'),
          safeDisplayMetadataJson: Value(
            '{"providerAllowsCollectionMutation":true,"parentPrivileges":["{DAV:}unbind"]}',
          ),
        ),
      );
      await database
          .into(database.davAccountServices)
          .insert(
            DavAccountServicesCompanion.insert(
              accountId: journal.accountId,
              canonicalServiceUri: 'https://example.invalid/',
              canonicalOrigin: 'https://example.invalid',
              principalHref: const Value('/principals/qa/'),
              calendarUserAddressesJson: const Value(
                '["mailto:organizer@example.invalid"]',
              ),
              discoveredAtUtc: 'now',
            ),
          );
      await secrets.saveCredential(
        journal.accountId,
        CalDavSecretRecord(
          serviceAuthority: Uri.parse('https://example.invalid/'),
          username: 'qa',
          password: 'synthetic',
        ),
      );
      final day = DateTime.now()
          .toIso8601String()
          .substring(0, 10)
          .replaceAll('-', '');
      final dated = IcalDocument.parse(
        'BEGIN:VCALENDAR\r\nBEGIN:VJOURNAL\r\n'
        'DTSTART:${day}T103000\r\n'
        'COMMENT;X-REVIEW=original:Field research\r\n'
        'URL:https://example.invalid/journal-project\r\n'
        'ORGANIZER;CN=Journal organizer:mailto:organizer@example.invalid\r\n'
        'ATTENDEE;CN=Field participant:mailto:participant@example.invalid\r\n'
        'BEGIN:PARTICIPANT\r\nUID:participant@example.invalid\r\n'
        'PARTICIPANT-TYPE:CONTACT\r\nSUMMARY:Field researcher\r\n'
        'BEGIN:VLOCATION\r\nUID:location@example.invalid\r\nNAME:Field station\r\n'
        'END:VLOCATION\r\nEND:PARTICIPANT\r\n'
        'END:VJOURNAL\r\nEND:VCALENDAR\r\n',
      ).calendarComponents.single;
      await JournalRepository(database).create(
        journal,
        title: 'Journal editor comparison',
        start: dated.firstProperty('DTSTART'),
        frequency: JournalFrequency.weekly,
        details: dated.properties
            .where((property) => property.name != 'DTSTART')
            .toList(),
        children: dated.components.toList(),
        attachments: const [
          DavRawPropertyValue(value: 'https://example.invalid/field-notes'),
          DavRawPropertyValue(
            value: 'AAEC/w==',
            parameters: [
              IcalParameter(
                name: 'VALUE',
                values: ['BINARY'],
                wasQuoted: false,
              ),
              IcalParameter(
                name: 'ENCODING',
                values: ['BASE64'],
                wasQuoted: false,
              ),
              IcalParameter(
                name: 'FMTTYPE',
                values: ['application/octet-stream'],
                wasQuoted: false,
              ),
              IcalParameter(
                name: 'X-FILENAME',
                values: [
                  'Résumé of measurements at the north field station across all sites.bin',
                ],
                wasQuoted: true,
              ),
            ],
          ),
        ],
        descriptions: const [
          DavRawPropertyValue(value: 'Notes from the morning visit.'),
          DavRawPropertyValue(value: 'Additional field observations.'),
        ],
      );
    });
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        secretStoreProvider.overrideWithValue(secrets),
        nextcloudSharingServiceProvider('account')
            .overrideWithValue(collectionFixture.sharing),
        signedInSyncRunnerProvider.overrideWithValue((_, _) async {}),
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
          expect(find.text('Journal details'), findsNothing);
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

      Future<void> tapLabel(String label) async {
        final finder = find.text(label).last;
        await waitJournalWidget(tester, finder);
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> closeDetails() async {
        final close =
            Platform.isAndroid &&
                find.byTooltip('Close').hitTestable().evaluate().isNotEmpty
            ? find.byTooltip('Close').hitTestable()
            : find.text('Close').hitTestable();
        await waitJournalWidget(tester, close);
        await tester.tap(close.last);
        await tester.pumpAndSettle();
      }

      final attachments = find.text('Web link').last;
      await Scrollable.ensureVisible(
        tester.element(attachments),
        alignment: .3,
      );
      await capture('${theme.name}-journal-attachments');
      await tapLabel('Web link');
      final inline = find.byType(EditableText).hitTestable().last;
      await tester.enterText(inline, 'https://example.invalid/visit-notes');
      await capture('${theme.name}-journal-attachment-url');
      await tester.tap(find.byTooltip('Cancel').hitTestable().last);
      await tester.pumpAndSettle();

      await inspect('Organization', 'journal-organization');
      final descriptionOptions = find.byKey(
        const ValueKey('journal-description-options-0'),
      );
      await tester.ensureVisible(descriptionOptions);
      if (platform == 'linux') {
        final menu = tester.widget<BusyMaxMenuButton<int>>(
          find.descendant(
            of: descriptionOptions,
            matching: find.byType(BusyMaxMenuButton<int>),
          ),
        );
        menu.onSelected(
          menu.entries
              .singleWhere((item) => item.label == 'Description settings')
              .value,
        );
        await tester.pumpAndSettle();
      } else {
        await tester.tap(descriptionOptions);
        await tester.pumpAndSettle();
        await tapLabel('Description settings');
      }
      await capture('${theme.name}-journal-description-settings');
      await tester.ensureVisible(find.text('Add participant').last);
      await capture('${theme.name}-journal-people');
      await tapLabel('Add participant');
      await capture('${theme.name}-journal-person-input');
      await tester.tap(find.byTooltip('Cancel').hitTestable().last);
      await tester.pumpAndSettle();

      await tapLabel('Add related item');
      await capture('${theme.name}-journal-related-items');
      await closeDetails();
      await inspect('Find an occurrence', 'journal-occurrences');

      await tapLabel('Technical details');
      await capture('${theme.name}-journal-technical');
      await tapLabel('COMMENT');
      await capture('${theme.name}-journal-parameters');
      await tapLabel('Add parameter');
      await capture('${theme.name}-journal-add-parameter');
      await tapLabel('Remove');
      await closeDetails();
      await tapLabel('PARTICIPANT');
      await capture('${theme.name}-journal-component');
      await tapLabel('VLOCATION');
      await capture('${theme.name}-journal-nested-component');
      await closeDetails();
      await closeDetails();
      await tapLabel('Stored properties');
      await capture('${theme.name}-journal-stored-properties');
      await closeDetails();
      await closeDetails();

      final cancel = Platform.isAndroid
          ? find.byTooltip('Close').hitTestable()
          : find.text('Cancel').hitTestable();
      await tester.tap(cancel.first);
      await tester.pumpAndSettle();
      if (find.text('Discard changes?').hitTestable().evaluate().isNotEmpty) {
        await tapLabel('Discard');
      }
      await waitJournalWidget(tester, find.byType(JournalPane), absent: true);

      if (Platform.isAndroid) {
        final sources = find
            .byTooltip('Calendars and task lists')
            .hitTestable();
        final options = find.byKey(
          const ValueKey(('journal-options', 'source')),
        );
        if (options.evaluate().isEmpty) {
          await waitJournalWidget(tester, sources);
          await tester.tap(sources);
          await tester.pumpAndSettle();
        }
        for (final (visibilityKey, refreshLabel, name) in [
          (
            const ValueKey(('calendar-visibility', 'calendar')),
            'Refresh calendar',
            'calendar',
          ),
          (
            const ValueKey((
              'task-list-visibility',
              'google:populated',
              'visible-list',
            )),
            'Refresh list',
            'task-list',
          ),
        ]) {
          final item = find
              .ancestor(
                of: find.byKey(visibilityKey),
                matching: find.byType(ListTile),
              )
              .first;
          await waitJournalWidget(tester, item);
          final action = find.byWidget(tester.widget<ListTile>(item).trailing!);
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
          await waitJournalWidget(tester, action.hitTestable());
          await tester.tap(action.hitTestable());
          final refresh = find.widgetWithText(ListTile, refreshLabel);
          await waitJournalWidget(tester, refresh);
          await capture('${theme.name}-$name-options');
          Navigator.of(tester.element(refresh)).pop();
          await tester.pumpAndSettle();
        }
        await waitJournalWidget(tester, options);
        await tester.ensureVisible(options);
        await tester.pumpAndSettle();
        await waitJournalWidget(tester, options.hitTestable());
        await tester.tap(options.hitTestable());
        await tester.pumpAndSettle();
        final refresh = find.widgetWithText(ListTile, 'Refresh journal');
        await waitJournalWidget(tester, refresh);
        final sheet = find
            .ancestor(of: refresh, matching: find.byType(BottomSheet))
            .last;
        final rows = tester
            .widgetList<ListTile>(
              find.descendant(of: sheet, matching: find.byType(ListTile)),
            )
            .map((row) => (row.title as Text).data)
            .whereType<String>()
            .toList();
        expect(rows, [
          'Field notes',
          'Collection settings',
          'Move up',
          'Move down',
          'Refresh journal',
          'Journal color',
          'Rename',
          'Delete',
        ]);
        expect(find.widgetWithText(ListTile, 'Import .ics file'), findsNothing);
        await capture('${theme.name}-journal-options');
        await tapLabel('Collection settings');
        await capture('${theme.name}-journal-collection-settings');
        await closeDetails();
        if (options.hitTestable().evaluate().isNotEmpty &&
            find
                .ancestor(of: options, matching: find.byType(BottomSheet))
                .evaluate()
                .isNotEmpty) {
          Navigator.of(tester.element(options)).pop();
          await tester.pumpAndSettle();
        }
      }

      if (!windows && Platform.isLinux) {
        for (final (key, name) in [
          (const ValueKey(('calendar-options', 'calendar')), 'calendar'),
          (
            const ValueKey((
              'task-list-options',
              'google:populated',
              'visible-list',
            )),
            'task-list',
          ),
          (const ValueKey(('journal-options', 'source')), 'journal'),
        ]) {
          final menu = find.byKey(key);
          await waitJournalWidget(tester, menu);
          final button = tester.widget<BusyMaxMenuButton<String>>(menu);
          if (name == 'journal') {
            expect(button.entries.map((entry) => entry.label), [
              'Collection settings',
              'Move up',
              'Move down',
              'Refresh journal',
              'Journal color',
              'Rename',
              'Delete',
            ]);
            expect(button.entries.last.destructive, isTrue);
            expect(button.entries.every((entry) => entry.icon != null), isTrue);
          }
          // GTK owns the shown menu window. Expose the actual BusyMax entries
          // and use their callbacks to enter the same Collection settings flow.
          await tester.tap(menu);
          await tester.pumpAndSettle();
          if (Platform.environment['BUSYMAX_EDITOR_INSPECT_GTK_POPUPS'] ==
              '1') {
            await tester.runAsync(() async {
              final windows = await Process.run('xwininfo', ['-root', '-tree']);
              final popupId = (windows.stdout as String)
                  .split('\n')
                  .where((line) => line.contains('io.busystack.busymax'))
                  .where((line) {
                    final size = RegExp(r' (\d+)x(\d+)[+-]').firstMatch(line);
                    if (size == null) {
                      return false;
                    }
                    final width = int.parse(size.group(1)!);
                    final height = int.parse(size.group(2)!);
                    return width > 100 &&
                        width < 450 &&
                        height > 100 &&
                        height < 450;
                  })
                  .map(
                    (line) => RegExp(r'0x[0-9a-f]+').firstMatch(line)?.group(0),
                  )
                  .firstOrNull;
              if (popupId == null) return;
              final stem = '${folder!.path}/linux-${theme.name}-$name-options';
              final raw = await Process.run('xwd', [
                '-silent',
                '-id',
                popupId,
                '-out',
                '$stem.xwd',
              ]);
              if (raw.exitCode == 0) {
                await Process.run('ffmpeg', [
                  '-v',
                  'error',
                  '-y',
                  '-i',
                  '$stem.xwd',
                  '$stem.png',
                ]);
              }
              final temporaryCapture = File('$stem.xwd');
              if (temporaryCapture.existsSync()) {
                await temporaryCapture.delete();
              }
            });
          }
          await tester.tap(menu);
          await tester.pumpAndSettle();
          if (name == 'journal') {
            button.onSelected(button.entries.first.value);
            await capture('${theme.name}-journal-collection-settings');
            await closeDetails();
          }
        }
      }

      for (final (name, title, components) in [
        ('calendar', 'Nextcloud calendar', 1),
        ('task-list', 'Nextcloud task list', 2),
        ('journal', 'Nextcloud journal', 8),
        ('mixed', 'Nextcloud mixed collection', 11),
      ]) {
        collectionFixture.displayName = title;
        final storage = collectionFixture.database;
        await tester.runAsync(() async {
          await (storage.update(
            storage.davCollections,
          )..where((row) => row.id.equals('collection'))).write(
            DavCollectionsCompanion(
              displayName: Value(title),
              supportedComponentMask: Value(components),
              eventProjectionEnabled: Value(components & 1 != 0),
              taskProjectionEnabled: Value(components & 2 != 0),
              journalProjectionEnabled: Value(components & 8 != 0),
            ),
          );
        });
        final anchor = tester.element(find.byType(Navigator).first);
        if (windows) {
          unawaited(
            showWindowsNextcloudCollectionDialog(
              anchor,
              accountId: 'account',
              collectionId: 'collection',
            ),
          );
        } else if (Platform.isAndroid) {
          unawaited(
            Navigator.of(anchor).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => const AndroidNextcloudCollectionScreen(
                  accountId: 'account',
                  collectionId: 'collection',
                ),
              ),
            ),
          );
        } else {
          unawaited(
            showLinuxNextcloudCollectionDialog(
              anchor,
              accountId: 'account',
              collectionId: 'collection',
            ),
          );
        }
        final loaded = find.textContaining(title).hitTestable();
        await waitJournalWidget(tester, loaded);
        final availability = find.text(
          'Include this collection in availability',
        );
        if (name == 'journal') expect(availability, findsNothing);
        await capture('${theme.name}-nextcloud-$name-settings');
        if (name == 'mixed') {
          if (Platform.isAndroid) {
            if (availability.evaluate().isEmpty) {
              await tester.scrollUntilVisible(
                availability,
                190,
                scrollable: find
                    .descendant(
                      of: find.byType(AndroidNextcloudCollectionScreen),
                      matching: find.byType(Scrollable),
                    )
                    .first,
              );
            } else {
              await tester.ensureVisible(availability);
            }
            await capture('${theme.name}-nextcloud-mixed-availability');
          }
          expect(availability, findsOneWidget);
        }
        Navigator.of(anchor).pop();
        await tester.pumpAndSettle();
      }

      final repository = JournalRepository(database);
      final entry = (await tester.runAsync(
        () => database.select(database.davJournalEntries).getSingle(),
      ))!;
      final draftId = 'entry:${entry.componentId}';
      Future<void> permissions(String value) async {
        await tester.runAsync(
          () =>
              (database.update(
                database.davCollections,
              )..where((row) => row.id.equals(entry.collectionId))).write(
                DavCollectionsCompanion(
                  currentUserPrivilegesJson: Value(value),
                ),
              ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> openReadOnly() async {
        final anchor = tester.element(find.byType(Navigator).first);
        final item = JournalScheduleItem(
          id: entry.componentId,
          accountId: entry.accountId,
          provider: BusyProvider.caldav,
          sourceId: entry.collectionId,
          title: journalTitle,
          start: null,
          allDay: false,
          searchText: entry.searchText,
          entry: entry,
        );
        unawaited(
          windows
              ? showWindowsJournalDialog(
                  anchor,
                  JournalPaneAction.open,
                  item: item,
                )
              : Platform.isAndroid
              ? showAndroidJournalDialog(
                  anchor,
                  JournalPaneAction.open,
                  item: item,
                )
              : showLinuxJournalDialog(
                  anchor,
                  JournalPaneAction.open,
                  item: item,
                ),
        );
        await waitJournalWidget(tester, find.byType(JournalPane));
        await tester.pumpAndSettle();
      }

      await permissions('["{DAV:}read"]');
      await openReadOnly();
      await waitJournalWidget(
        tester,
        find.text('Notes from the morning visit.'),
      );
      expect(
        find.descendant(
          of: find.byType(JournalPane),
          matching: find.byWidgetPredicate(
            (widget) => widget is EditableText && !widget.readOnly,
          ),
        ),
        findsNothing,
      );
      await capture('${theme.name}-journal-read-only');
      await closeDetails();
      await waitJournalWidget(tester, find.byType(JournalPane), absent: true);

      await tester.runAsync(
        () => repository.saveDraft(
          id: draftId,
          collectionId: entry.collectionId,
          baselineDigest: 'older-baseline',
          contentJson: jsonEncode({
            'version': 2,
            'title': 'Retained editor draft',
            'date': '',
            'zone': '',
            'mode': '',
            'status': '',
            'frequency': '',
            'DESCRIPTION': [],
            'ATTACH': [],
            'details': [],
            'children': [],
          }),
        ),
      );
      await openReadOnly();
      await waitJournalWidget(tester, find.text('Retained editor draft'));
      await capture('${theme.name}-journal-draft-recovery');
      await closeDetails();
      await waitJournalWidget(tester, find.text('Discard changes?'));
      await tapLabel('Discard');
      await waitJournalWidget(tester, find.byType(JournalPane), absent: true);
      await permissions('["{DAV:}all"]');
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
