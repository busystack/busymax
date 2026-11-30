import 'dart:io';
import 'dart:ui' as ui;

import 'package:busymax/l10n/generated/app_localizations.dart';
import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/app/app_router.dart';
import 'package:busymax/src/app/busymax_app.dart';
import 'package:busymax/src/app/busymax_design.dart';
import 'package:busymax/src/dav/ical/ical_attachments.dart';
import 'package:busymax/src/dav/ical/ical_document.dart';
import 'package:busymax/src/app/busymax_yaru_theme.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/dav/http/dav_account_http_client.dart';
import 'package:busymax/src/dav/sync/dav_account_sync_engine.dart';
import 'package:busymax/src/features/calendar/application/save_event_draft.dart';
import 'package:busymax/src/features/calendar/data/calendar_repository.dart';
import 'package:busymax/src/features/calendar/presentation/event_editor.dart';
import 'package:busymax/src/features/calendar/domain/event_editor_draft.dart';
import 'package:busymax/src/features/connectivity/network_connectivity_service.dart';
import 'package:busymax/src/features/schedule/presentation/schedule_agenda_view.dart';
import 'package:busymax/src/features/settings/presentation/settings_screen.dart';
import 'package:busymax/src/features/tasks/presentation/new_task_dialog.dart';
import 'package:busymax/src/platform/common/desktop_services.dart';
import 'package:busymax/src/schedule/schedule_view_mode.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/dav/support/caldav_fixture.dart';
import '../test/dav/support/caldav_qa_targets.dart';
import '../test/dav/support/nextcloud_extended_fixture.dart';
import '../test/support/memory_settings_store.dart';
import 'support/journal_linux_files.dart'
    show
        selectLinuxJournalFile,
        tapLinuxJournalControl,
        waitForLinuxJournalFile;
import 'support/journal_workflow.dart'
    show
        desktopJournalFixture,
        journalScheduleSearchInput,
        openJournalSearch,
        selectLinuxJournalMenu,
        waitJournalWidget;

enum _LinkState { created, edited, cleared }

final _scheduleSettings = AppSettings.defaults().copyWith(
  scheduleViewMode: ScheduleViewMode.agenda,
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final enabled = Platform.environment['BUSYMAX_CALDAV_NATIVE'] == '1';
  for (final server in calDavQaTargets.entries) {
    testWidgets(
      '${server.key}: native CalDAV connect and existing event/task editors',
      (tester) async {
        tester.testTextInput.register();
        addTearDown(tester.testTextInput.unregister);
        final f = CalDavFixture(Uri.parse(server.value), onStage: debugPrint);
        debugPrint('CalDAV native: preparing ${server.key}');
        await tester.runAsync(() => f.open(username: 'bob'));
        debugPrint('CalDAV native: opening account settings');
        final container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(f.database),
            secretStoreProvider.overrideWithValue(f.secrets),
            authorizationPersistenceProvider.overrideWithValue(f.persistence),
            davAccountOnboardingServiceProvider.overrideWithValue(f.onboarding),
            localSettingsStoreProvider.overrideWithValue(MemorySettingsStore()),
            initialAppSettingsProvider.overrideWithValue(_scheduleSettings),
            localTimeZoneProvider.overrideWithValue('America/Vancouver'),
            networkAvailabilityProvider.overrideWith(
              (ref) => Stream.value(NetworkAvailability.online),
            ),
            desktopWindowServiceProvider.overrideWithValue(
              const NoOpDesktopWindowService(),
            ),
            davAccountHttpClientProvider.overrideWith((ref, id) {
              final client = DavAccountHttpClient(
                accountId: id,
                persistence: f.persistence,
                createClient: (_) => f.newClient(),
              );
              ref.onDispose(client.close);
              return client;
            }),
            davAccountSyncEngineFactoryProvider.overrideWithValue(
              (id) => DavAccountSyncEngine(
                database: f.database,
                secretStore: f.secrets,
                httpClient: DavAccountHttpClient(
                  accountId: id,
                  persistence: f.persistence,
                  createClient: (_) => f.newClient(),
                ),
                accountId: id,
              ),
            ),
          ],
        );
        try {
          Widget app(Widget home) => UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: BusyMaxYaruTheme.build(
                brightness: Brightness.light,
                accentColor: Colors.orange,
              ),
              home: Scaffold(body: home),
            ),
          );
          await tester.pumpWidget(
            app(const SettingsScreen(initialPage: SettingsPage.accounts)),
          );
          await _until(
            tester,
            () async => find
                .byKey(const ValueKey('add-account-caldav'))
                .evaluate()
                .isNotEmpty,
          );
          await tester.ensureVisible(
            find.byKey(const ValueKey('add-account-caldav')),
          );
          await tester.tap(find.byKey(const ValueKey('add-account-caldav')));
          debugPrint('CalDAV native: opening connect dialog');
          await _until(
            tester,
            () async => find
                .byKey(const Key('caldav-password-field'))
                .evaluate()
                .isNotEmpty,
          );
          final credentials = (await tester.runAsync(
            () => calDavQaCredentials(f.uri, directory: f.fixtureDirectory),
          ))!;
          await tester.enterText(
            find.byKey(const Key('caldav-server-field')),
            server.value,
          );
          await tester.enterText(
            find.byKey(const Key('caldav-username-field')),
            'alice',
          );
          await tester.enterText(
            find.byKey(const Key('caldav-password-field')),
            credentials['alice'] as String,
          );
          await tester.tap(find.text('Connect').last);
          debugPrint('CalDAV native: waiting for connected account');
          await _until(
            tester,
            () async =>
                (await f.database.select(f.database.accounts).get()).length ==
                2,
          );
          final accounts = (await tester.runAsync(
            () => f.database.select(f.database.accounts).get(),
          ))!;
          expect(accounts.every((a) => a.provider == 'caldav'), isTrue);
          debugPrint('CalDAV native: account connected; opening event editor');
          await tester.pumpWidget(
            app(
              _EditorActions(
                database: f.database,
                accountId: f.id,
                eventCollectionId: f.eventCollectionId!,
                taskCollectionId: f.collectionId!,
              ),
            ),
          );
          await _until(
            tester,
            () async =>
                find.byKey(const Key('qa-create-event')).evaluate().isNotEmpty,
          );
          await tester.tap(find.byKey(const Key('qa-create-event')));
          await _until(
            tester,
            () async => find
                .byKey(const Key('event-title-field'))
                .evaluate()
                .isNotEmpty,
          );
          debugPrint('CalDAV native: event editor ready');
          final title = find.byKey(const Key('event-title-field'));
          await tester.enterText(title, 'Native CalDAV café');
          await tester.pump();
          expect(
            find.byWidgetPredicate(
              (w) =>
                  w is EditableText &&
                  w.controller.text == 'Native CalDAV café',
            ),
            findsOneWidget,
          );
          await _stageItemLinks(
            tester,
            find.byKey(const ValueKey('event-url-field')),
            'event',
          );
          if (Platform.isLinux) await _stageParticipant(tester);
          await tester.tap(find.text('Save').last);
          await _until(
            tester,
            () async =>
                (await f.database.select(f.database.calendarEvents).get()).any(
                  (e) => e.title == 'Native CalDAV café',
                ),
          );
          await _until(
            tester,
            () async =>
                find.byKey(const Key('event-title-field')).evaluate().isEmpty,
          );
          await tester.tap(find.byKey(const Key('qa-create-task')));
          await _until(
            tester,
            () async =>
                find.byKey(const Key('task-title-field')).evaluate().isNotEmpty,
          );
          debugPrint('CalDAV native: task editor ready');
          final taskTitle = find.byKey(const Key('task-title-field'));
          await tester.enterText(taskTitle, 'Native CalDAV task');
          await tester.pump(const Duration(milliseconds: 300));
          expect(
            find.byWidgetPredicate(
              (w) =>
                  w is EditableText &&
                  w.controller.text == 'Native CalDAV task',
            ),
            findsOneWidget,
          );
          await _stageItemLinks(
            tester,
            find.byKey(const ValueKey('ical-task-url')),
            'task',
          );
          if (Platform.isLinux) await _stageParticipant(tester);
          await tester.tap(find.text('Create').last);
          await _until(
            tester,
            () async => (await f.database.select(f.database.tasks).get()).any(
              (t) => t.title == 'Native CalDAV task',
            ),
          );
          await tester.runAsync(() => f.synchronize());
          final objects = (await tester.runAsync(
            () => f.database.select(f.database.davObjects).get(),
          ))!;
          final created = objects.where(
            (o) =>
                {f.collectionId, f.eventCollectionId}.contains(o.collectionId),
          );
          expect(created, hasLength(2));
          Future<String> read(Uri uri) async {
            final response = await f.independentRequest('GET', uri);
            expect(response.statusCode, 200);
            expect(response.body, contains('Native CalDAV'));
            return response.body;
          }

          for (final object in created) {
            _expectItemLinks(
              (await tester.runAsync(
                () => read(Uri.parse(object.requestUri)),
              ))!,
            );
          }
          if (Platform.isLinux) {
            await _editScheduleItems(
              tester,
              container,
              created,
              titles: ('Native CalDAV café', 'Native CalDAV task'),
              evidenceLabel: server.key.replaceAll(RegExp(r'[^\w]+'), '-'),
              synchronize: f.synchronize,
              read: read,
            );
          }
          expect(
            await tester.runAsync(
              () => f.database.select(f.database.pendingOps).get(),
            ),
            isEmpty,
          );
          debugPrint(
            'BUSYMAX_CALDAV_NATIVE_PASS ${server.key} ${Platform.operatingSystem}',
          );
        } finally {
          await tester.pumpWidget(const SizedBox());
          container.dispose();
          await tester.runAsync(() => f.close());
        }
      },
      skip: !enabled,
    );
  }

  testWidgets(
    'Stock Nextcloud native event and task editors preserve URL and attachments',
    (tester) async {
      tester.testTextInput.register();
      addTearDown(tester.testTextInput.unregister);
      final fixture = (await tester.runAsync(() async {
        final profile = await desktopJournalFixture('nextcloud');
        return NextcloudExtendedFixture.open(
          components: const ['VEVENT', 'VTODO'],
          environment: {
            'BUSYMAX_NEXTCLOUD_LIVE_URL': profile['authority'] as String,
            'BUSYMAX_NEXTCLOUD_LIVE_USERNAME': profile['username'] as String,
            'BUSYMAX_NEXTCLOUD_LIVE_PASSWORD': profile['password'] as String,
            'BUSYMAX_NEXTCLOUD_LIVE_TRUST_MODE': 'private_ca',
            'BUSYMAX_NEXTCLOUD_LIVE_TLS_CERT_PEM': profile['ca'] as String,
          },
        );
      }))!;
      final engine = DavAccountSyncEngine(
        database: fixture.database,
        secretStore: fixture.secrets,
        httpClient: fixture.client,
        accountId: fixture.id,
      );
      Future<void> synchronize() async {
        await engine.synchronize(full: true);
      }

      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(fixture.database),
          secretStoreProvider.overrideWithValue(fixture.secrets),
          localSettingsStoreProvider.overrideWithValue(MemorySettingsStore()),
          initialAppSettingsProvider.overrideWithValue(_scheduleSettings),
          localTimeZoneProvider.overrideWithValue('UTC'),
          networkAvailabilityProvider.overrideWith(
            (ref) => Stream.value(NetworkAvailability.online),
          ),
          desktopWindowServiceProvider.overrideWithValue(
            const NoOpDesktopWindowService(),
          ),
          davAccountSyncEngineFactoryProvider.overrideWithValue((_) => engine),
        ],
      );
      try {
        await tester.runAsync(synchronize);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: BusyMaxYaruTheme.build(
                brightness: Brightness.light,
                accentColor: Colors.orange,
              ),
              home: Scaffold(
                body: _EditorActions(
                  database: fixture.database,
                  accountId: fixture.id,
                  eventCollectionId: fixture.collection.id,
                  taskCollectionId: fixture.collection.id,
                ),
              ),
            ),
          ),
        );
        for (final (kind, titleKey, urlKey, saveLabel) in [
          ('event', 'event-title-field', 'event-url-field', 'Save'),
          ('task', 'task-title-field', 'ical-task-url', 'Create'),
        ]) {
          await tester.tap(find.byKey(Key('qa-create-$kind')));
          final title = find.byKey(Key(titleKey));
          await _until(tester, () async => title.evaluate().isNotEmpty);
          await tester.enterText(title, 'Native Nextcloud $kind');
          await _stageItemLinks(tester, find.byKey(Key(urlKey)), kind);
          await _stageParticipant(tester);
          await tester.tap(find.text(saveLabel).last);
          await _until(tester, () async => title.evaluate().isEmpty);
          await _until(tester, () async {
            final db = fixture.database;
            return kind == 'event'
                ? (await db.select(db.calendarEvents).get()).any(
                    (row) => row.title == 'Native Nextcloud $kind',
                  )
                : (await db.select(db.tasks).get()).any(
                    (row) => row.title == 'Native Nextcloud $kind',
                  );
          });
          debugPrint('CalDAV native Nextcloud: $kind created locally');
        }
        var objects = <DavObject>[];
        final deadline = DateTime.now().add(const Duration(seconds: 45));
        await tester.runAsync(() async {
          final db = fixture.database;
          while (DateTime.now().isBefore(deadline)) {
            await synchronize();
            objects = (await db.select(db.davObjects).get())
                .where((object) => object.collectionId == fixture.collection.id)
                .toList();
            if (objects.length >= 2) return;
            final retries =
                (await db.select(db.pendingOps).get())
                    .where(
                      (op) =>
                          op.state == 'retry' &&
                          op.retryClassification == 'transient',
                    )
                    .map((op) => DateTime.tryParse(op.nextAttemptAtUtc ?? ''))
                    .nonNulls
                    .toList()
                  ..sort();
            final due = retries.firstOrNull;
            if (due == null || due.isAfter(deadline)) return;
            final delay = due.difference(DateTime.now());
            if (delay > Duration.zero) await Future<void>.delayed(delay);
          }
        });
        final outstanding = (await tester.runAsync(
          () => fixture.database.select(fixture.database.pendingOps).get(),
        ))!;
        expect(
          objects.map((object) => object.dominantComponentType),
          unorderedEquals(['VEVENT', 'VTODO']),
          reason:
              'Pending operation outcomes: ${outstanding.map((op) => (op.entityType, op.state, op.lastErrorCode)).join(', ')}',
        );
        final remote = (await tester.runAsync(
          fixture.collections.openContext,
        ))!;
        Future<String> read(Uri uri) async {
          final response = await remote.send('GET', uri);
          expect(response.statusCode, 200);
          return response.bodyText;
        }

        await tester.runAsync(() async {
          for (final object in objects) {
            _expectItemLinks(await read(Uri.parse(object.requestUri)));
          }
        });
        await _editScheduleItems(
          tester,
          container,
          objects,
          titles: ('Native Nextcloud event', 'Native Nextcloud task'),
          evidenceLabel: 'nextcloud',
          synchronize: synchronize,
          read: read,
        );
        debugPrint('BUSYMAX_CALDAV_NATIVE_PASS Stock Nextcloud linux');
      } finally {
        await tester.pumpWidget(const SizedBox());
        container.dispose();
        await tester.runAsync(fixture.close);
      }
    },
    skip:
        !Platform.isLinux ||
        !Platform.environment.containsKey('BUSYMAX_JOURNAL_LIVE_FIXTURE'),
  );
}

void _expectItemLinks(String raw, [_LinkState state = _LinkState.created]) {
  final component = IcalDocument.parse(raw).calendarComponents
      .singleWhere((component) => component.name != 'VTIMEZONE');
  final kind = component.name == 'VEVENT' ? 'event' : 'task';
  if (Platform.isLinux) {
    final participants = component.componentsNamed('PARTICIPANT').toList();
    if (state == _LinkState.cleared) {
      expect(participants, isEmpty);
    } else {
      final person = participants.single;
      expect(person.firstProperty('UID')?.rawValue, isNotEmpty);
      expect(person.firstProperty('CALENDAR-ADDRESS'), isNull);
      expect(person.firstProperty('PARTICIPANT-TYPE')?.rawValue, 'SPEAKER');
      expect(
        person.firstProperty('SUMMARY')?.decodedTextValue,
        state == _LinkState.created ? 'Field speaker' : 'Visiting speaker',
      );
      expect(
        person.firstProperty('URL')?.rawValue,
        'https://example.invalid/speaker',
      );
    }
  }
  final links = readIcalItemLinks(
    raw,
    IcalComponentKey(
      componentType: component.name,
      uid: component.firstProperty('UID')!.rawValue,
    ),
  );
  expect(links.url?.rawValue, switch (state) {
    _LinkState.created => 'https://example.invalid/$kind/project',
    _LinkState.edited => 'https://example.invalid/$kind/project-edited',
    _LinkState.cleared => null,
  });
  expect(
    links.attachments.map((attachment) => attachment.uri).nonNulls,
    switch (state) {
      _LinkState.created => [
        'https://example.invalid/$kind/one',
        'https://example.invalid/$kind/two',
      ],
      _LinkState.edited => ['https://example.invalid/$kind/edited'],
      _LinkState.cleared => isEmpty,
    },
  );
  if (Platform.isLinux) {
    expect(
      links.attachments
          .where((attachment) => attachment.canSave)
          .map((attachment) => attachment.decode()),
      switch (state) {
        _LinkState.created => [
          [0, 1, 128, 255],
          [4, 0, 128, 254],
        ],
        _LinkState.edited => [
          [0, 33, 129, 0, 255],
        ],
        _LinkState.cleared => isEmpty,
      },
    );
  }
}

Future<void> _editScheduleItems(
  WidgetTester tester,
  ProviderContainer container,
  Iterable<DavObject> objects, {
  required (String, String) titles,
  required String evidenceLabel,
  required Future<void> Function() synchronize,
  required Future<String> Function(Uri) read,
}) async {
  container.read(appRouterProvider).go('/schedule');
  final captureKey = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: captureKey,
      child: UncontrolledProviderScope(
        container: container,
        child: const LinuxBusyMaxApp(),
      ),
    ),
  );
  final directory = await tester.runAsync(
    () => Directory.systemTemp.createTemp('busymax-native-replacement-'),
  );
  addTearDown(() => directory!.delete(recursive: true));
  final details = find.byKey(const ValueKey('schedule-item-details-scroll'));

  Future<void> openDetails(String title) async {
    await openJournalSearch(tester);
    final search = journalScheduleSearchInput();
    if (tester.widget<TextField>(search).controller!.text != title) {
      await tester.enterText(search, title);
      await tester.pump(const Duration(milliseconds: 350));
    }
    final result = find.descendant(
      of: find.byType(ScheduleAgendaView),
      matching: find.text(title),
    );
    await _until(
      tester,
      () async => result.hitTestable().evaluate().isNotEmpty,
    );
    await tapLinuxJournalControl(tester, result.hitTestable().first);
    await _until(tester, () async => details.evaluate().isNotEmpty);
  }

  Future<void> capture(String stage) async {
    final path = Platform.environment['BUSYMAX_DETAILS_REVIEW_DIR'];
    if (path == null) return;
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final target = Directory(path)..createSync(recursive: true);
      final surface =
          captureKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await surface.toImage(
        pixelRatio: tester.view.devicePixelRatio,
      );
      try {
        final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        await File('${target.path}/linux-$evidenceLabel-$stage.png')
            .writeAsBytes(png.buffer.asUint8List());
      } finally {
        image.dispose();
      }
    });
  }

  Finder row(String title) => find.widgetWithText(BusyMaxActionRow, title);
  Finder action(String title, String tooltip) =>
      find.descendant(of: row(title), matching: find.byTooltip(tooltip));

  for (final (kind, component, title, editLabel, urlKey) in [
    ('event', 'VEVENT', titles.$1, 'Edit event', 'event-url-field'),
    ('task', 'VTODO', titles.$2, 'Edit Task', 'ical-task-url'),
  ]) {
    final item = objects.singleWhere(
      (value) => value.dominantComponentType == component,
    );
    final uri = Uri.parse(item.requestUri);
    final base = 'https://example.invalid/$kind';
    final urlField = find.byKey(ValueKey(urlKey));
    final initial = (await tester.runAsync(() => read(uri)))!;
    debugPrint('CalDAV native $evidenceLabel: inspect and edit $component');
    await openDetails(title);
    await _until(
      tester,
      () async => row('Field speaker').evaluate().isNotEmpty,
    );
    await tester.ensureVisible(row('Field speaker'));
    await capture('$kind-participant-details');
    expect(find.text('$base/project', findRichText: true), findsOneWidget);
    await tapLinuxJournalControl(tester, row('$kind-1.bin'));
    final saved = File('${directory!.path}/$kind-saved.bin');
    await tester.runAsync(() => selectLinuxJournalFile(saved, saving: true));
    await waitForLinuxJournalFile(tester, saved);
    expect(saved.readAsBytesSync(), [0, 1, 128, 255]);
    debugPrint('CalDAV native $evidenceLabel: verified $component file save');
    await capture('$kind-details');

    Future<void> startEdit() async {
      await tapLinuxJournalControl(tester, find.byTooltip(editLabel));
      await _until(tester, () async => urlField.evaluate().isNotEmpty);
      await tester.ensureVisible(urlField);
    }

    Future<void> save(_LinkState state) async {
      final before = (await tester.runAsync(() => read(uri)))!;
      await tapLinuxJournalControl(
        tester,
        find.text('Save').hitTestable().last,
      );
      await _until(tester, () async => urlField.evaluate().isEmpty);
      await tester.runAsync(synchronize);
      var stored = before;
      await _until(tester, () async {
        if (stored == before) stored = await read(uri);
        return stored != before;
      });
      _expectItemLinks(stored, state);
    }

    await startEdit();
    await tapLinuxJournalControl(tester, row('Field speaker'));
    await tester.enterText(
      _participantField('Participant name'),
      'Visiting speaker',
    );
    await capture('$kind-participant-edit');
    await tapLinuxJournalControl(tester, row('Done').last);
    await tester.enterText(urlField, '$base/project-edited');
    await tapLinuxJournalControl(tester, action('$base/one', 'Replace…'));
    final inline = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.labelText == 'Web link',
    );
    await tester.enterText(inline, '$base/edited');
    await capture('$kind-inline-link');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _until(tester, () async => row('$base/edited').evaluate().isNotEmpty);
    await tapLinuxJournalControl(tester, action('$base/two', 'Remove'));
    await tapLinuxJournalControl(tester, action('$kind-2.bin', 'Remove'));
    final replacement = File('${directory.path}/$kind-replacement.bin');
    await tester.runAsync(() => replacement.writeAsBytes([0, 33, 129, 0, 255]));
    await tapLinuxJournalControl(tester, action('$kind-1.bin', 'Replace…'));
    await tester.runAsync(
      () => selectLinuxJournalFile(replacement, saving: false),
    );
    await _until(
      tester,
      () async => row('$kind-replacement.bin').evaluate().isNotEmpty,
    );
    await tester.runAsync(replacement.delete);
    expect(await tester.runAsync(() => read(uri)), initial);
    await capture('$kind-edited');
    await save(_LinkState.edited);
    debugPrint(
      'CalDAV native $evidenceLabel: verified $component edit readback',
    );

    await openDetails(title);
    expect(
      find.text('$base/project-edited', findRichText: true),
      findsOneWidget,
    );
    await tapLinuxJournalControl(tester, find.byTooltip('Export'));
    await tester.pumpAndSettle();
    final exported = File('${directory.path}/$kind.ics');
    await tester.runAsync(() => selectLinuxJournalFile(exported, saving: true));
    await waitForLinuxJournalFile(tester, exported);
    _expectItemLinks(exported.readAsStringSync(), _LinkState.edited);
    debugPrint(
      'CalDAV native $evidenceLabel: verified $component export bytes',
    );

    final importedUid = 'qa-links-${item.id}@example.invalid';
    final document = IcalDocument.parse(exported.readAsStringSync());
    final patcher = IcalDocumentPatcher(document);
    final target = IcalComponentKey(
      componentType: component,
      uid: item.primaryUid!,
    );
    patcher.replaceSingletonText(target, 'SUMMARY', '$title imported');
    patcher.replaceSingletonText(target, 'UID', importedUid);
    final importFile = File('${directory.path}/$kind-import.ics');
    await tester.runAsync(() => importFile.writeAsString(document.serialize()));
    final router = container.read(appRouterProvider);
    router.go('/settings?page=accounts');
    await _until(
      tester,
      () async => find.byType(SettingsScreen).evaluate().isNotEmpty,
    );
    final importAction = find.byKey(const ValueKey('import-ics-file'));
    await tapLinuxJournalControl(tester, importAction);
    await tester.runAsync(
      () => selectLinuxJournalFile(importFile, saving: false),
    );
    final destination = find.byKey(const ValueKey('ics-import-destination'));
    await _until(tester, () async => destination.evaluate().isNotEmpty);
    final selector = tester.widget<BusyMaxComboRow<CalendarSourceEntity>>(
      destination,
    );
    selector.onSelected(
      selector.values.singleWhere(
        (source) => source.davCollectionId == item.collectionId,
      ),
    );
    await tester.pump();
    await tapLinuxJournalControl(
      tester,
      find.byKey(const ValueKey('confirm-ics-import')),
    );
    await _until(
      tester,
      () async => find.text('Import complete').evaluate().isNotEmpty,
    );
    await tapLinuxJournalControl(tester, find.text('Close').hitTestable());
    await tester.runAsync(synchronize);
    DavObject? imported;
    await _until(tester, () async {
      final db = container.read(databaseProvider);
      imported = (await db.select(db.davObjects).get())
          .where(
            (object) =>
                object.collectionId == item.collectionId &&
                object.primaryUid == importedUid &&
                object.etag != null,
          )
          .singleOrNull;
      return imported != null;
    });
    _expectItemLinks(
      (await tester.runAsync(() => read(Uri.parse(imported!.requestUri))))!,
      _LinkState.edited,
    );
    debugPrint('BUSYMAX_CALDAV_NATIVE_IMPORT_PASS $evidenceLabel $component');
    router.go('/schedule');

    await openDetails(title);
    await startEdit();
    await tapLinuxJournalControl(tester, action('Visiting speaker', 'Remove'));
    await tester.enterText(urlField, '');
    await tapLinuxJournalControl(tester, action('$base/edited', 'Remove'));
    await tapLinuxJournalControl(
      tester,
      action('$kind-replacement.bin', 'Remove'),
    );
    await save(_LinkState.cleared);
    debugPrint('BUSYMAX_CALDAV_NATIVE_EDIT_PASS $evidenceLabel $component');
  }
}

Finder _participantField(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

Future<void> _stageParticipant(WidgetTester tester) async {
  final add = find.widgetWithText(BusyMaxActionRow, 'Add participant');
  await waitJournalWidget(tester, add);
  await tapLinuxJournalControl(tester, add.last);
  await tester.enterText(
    _participantField('Participant name'),
    'Field speaker',
  );
  await tester.enterText(
    _participantField('Participant URL'),
    'https://example.invalid/speaker',
  );
  FocusManager.instance.primaryFocus?.unfocus();
  final types = find.byWidgetPredicate(
    (widget) =>
        widget is BusyMaxComboRow<String> && widget.title == 'Participant type',
  );
  await selectLinuxJournalMenu(
    tester,
    types,
    (item) => item.value == 'SPEAKER',
  );
  await waitJournalWidget(tester, find.text('Speaker'));
  await tapLinuxJournalControl(
    tester,
    find.widgetWithText(BusyMaxActionRow, 'Done').last,
  );
}

Future<void> _stageItemLinks(
  WidgetTester tester,
  Finder url,
  String kind,
) async {
  await _until(tester, () async => url.evaluate().isNotEmpty);
  await tester.ensureVisible(url);
  await tester.enterText(url, 'https://example.invalid/$kind/project');
  final webLink = find.widgetWithText(BusyMaxActionRow, 'Web link');
  for (final suffix in ['one', 'two']) {
    await tester.ensureVisible(webLink);
    await tester.tap(webLink);
    await tester.pump();
    final entry = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.labelText == 'Web link',
    );
    final uri = 'https://example.invalid/$kind/$suffix';
    await tester.enterText(entry, uri);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _until(tester, () async => find.text(uri).evaluate().isNotEmpty);
  }

  if (!Platform.isLinux) return;
  final directory = (await tester.runAsync(
    () => Directory.systemTemp.createTemp('busymax-native-attachment-'),
  ))!;
  addTearDown(() => directory.delete(recursive: true));
  for (final (index, bytes) in [
    [0, 1, 128, 255],
    [4, 0, 128, 254],
  ].indexed) {
    final file = File('${directory.path}/$kind-${index + 1}.bin');
    await tester.runAsync(() => file.writeAsBytes(bytes));
    final pick = find.widgetWithText(BusyMaxActionRow, 'Choose file…');
    await tester.ensureVisible(pick);
    await tester.tap(pick);
    await tester.runAsync(() => selectLinuxJournalFile(file, saving: false));
    await _until(
      tester,
      () async => find.text('$kind-${index + 1}.bin').evaluate().isNotEmpty,
    );
    await tester.runAsync(file.delete);
  }
}

Future<void> _until(
  WidgetTester tester,
  Future<bool> Function() predicate,
) async {
  for (var i = 0; i < 300; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (await tester.runAsync(predicate) == true && i >= 5) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  }
  throw TestFailure('Native CalDAV operation did not converge.');
}

class _EditorActions extends ConsumerWidget {
  const _EditorActions({
    required this.database,
    required this.accountId,
    required this.eventCollectionId,
    required this.taskCollectionId,
  });

  final AppDatabase database;
  final String accountId;
  final String eventCollectionId;
  final String taskCollectionId;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    children: [
      TextButton(
        key: const Key('qa-create-event'),
        child: const Text('QA event editor'),
        onPressed: () async {
          final rows = await database.select(database.calendarSources).get();
          final source = rows.singleWhere(
            (s) => s.davCollectionId == eventCollectionId,
          );
          final collection =
              (await database.select(database.davCollections).get())
                  .singleWhere((c) => c.id == eventCollectionId);
          final accounts = await ref
              .read(accountsRepositoryProvider)
              .watchAccounts()
              .first;
          if (!context.mounted) return;
          final repository = ref.read(calendarRepositoryProvider);
          await showBusyMaxEventEditorDialog(
            context,
            initialDraft: EventEditorDraft.newEvent(
              accountId: accountId,
              sourceId: source.id,
              providerCalendarId: source.providerCalendarId,
              start: DateTime(2027, 3, 14, 9),
              end: DateTime(2027, 3, 14, 10),
            ),
            sources: [
              CalendarSourceEntity.fromRow(source, davCollection: collection),
            ],
            accounts: accounts,
            submit: (draft, guestPolicy) async {
              await saveEventDraft(
                repository: repository,
                draft: draft,
                guestPolicy: guestPolicy,
                rememberDestination: () async {},
                requestSync: () {},
              );
            },
          );
        },
      ),
      TextButton(
        key: const Key('qa-create-task'),
        child: const Text('QA task editor'),
        onPressed: () async {
          final lists = await database.select(database.taskLists).get();
          final list = lists.singleWhere(
            (l) => l.davCollectionId == taskCollectionId,
          );
          final accounts = await ref
              .read(accountsRepositoryProvider)
              .watchAccounts()
              .first;
          if (!context.mounted) return;
          await showBusyMaxNewTaskDialog(
            context,
            ref: ref,
            accounts: accounts,
            initialAccountId: accountId,
            initialListId: list.id,
          );
        },
      ),
    ],
  );
}
