import 'dart:io';

import 'package:busymax/l10n/generated/app_localizations.dart';
import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/app/busymax_design.dart';
import 'package:busymax/src/dav/ical/ical_attachments.dart';
import 'package:busymax/src/dav/ical/ical_document.dart';
import 'package:busymax/src/app/busymax_yaru_theme.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/dav/http/dav_account_http_client.dart';
import 'package:busymax/src/dav/sync/dav_account_sync_engine.dart';
import 'package:busymax/src/features/calendar/data/calendar_repository.dart';
import 'package:busymax/src/features/calendar/presentation/event_editor.dart';
import 'package:busymax/src/features/calendar/domain/event_editor_draft.dart';
import 'package:busymax/src/features/connectivity/network_connectivity_service.dart';
import 'package:busymax/src/features/settings/presentation/settings_screen.dart';
import 'package:busymax/src/features/tasks/presentation/new_task_dialog.dart';
import 'package:busymax/src/platform/common/desktop_services.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/dav/support/caldav_fixture.dart';
import '../test/dav/support/caldav_qa_targets.dart';
import '../test/dav/support/nextcloud_extended_fixture.dart';
import '../test/support/memory_settings_store.dart';
import 'support/journal_linux_files.dart' show selectLinuxJournalFile;
import 'support/journal_workflow.dart' show desktopJournalFixture;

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
          for (final object in objects.where(
            (o) =>
                {f.collectionId, f.eventCollectionId}.contains(o.collectionId),
          )) {
            final response = await tester.runAsync(
              () => f.independentRequest('GET', Uri.parse(object.requestUri)),
            );
            expect(response!.statusCode, 200);
            expect(response.body, contains('Native CalDAV'));
            _expectItemLinks(response.body);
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
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(fixture.database),
          secretStoreProvider.overrideWithValue(fixture.secrets),
          localSettingsStoreProvider.overrideWithValue(MemorySettingsStore()),
          localTimeZoneProvider.overrideWithValue('UTC'),
          networkAvailabilityProvider.overrideWith(
            (ref) => Stream.value(NetworkAvailability.online),
          ),
          desktopWindowServiceProvider.overrideWithValue(
            const NoOpDesktopWindowService(),
          ),
          davAccountSyncEngineFactoryProvider.overrideWithValue(
            (id) => DavAccountSyncEngine(
              database: fixture.database,
              secretStore: fixture.secrets,
              httpClient: fixture.client,
              accountId: id,
            ),
          ),
        ],
      );
      try {
        await tester.runAsync(fixture.synchronize);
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
          await tester.tap(find.text(saveLabel).last);
          await _until(tester, () async => title.evaluate().isEmpty);
        }
        await tester.runAsync(fixture.synchronize);
        final objects = (await tester.runAsync(
          () => fixture.database.select(fixture.database.davObjects).get(),
        ))!.where((object) => object.collectionId == fixture.collection.id);
        expect(objects, hasLength(2));
        await tester.runAsync(() async {
          final remote = await fixture.collections.openContext();
          for (final object in objects) {
            final response = await remote.send(
              'GET',
              Uri.parse(object.requestUri),
            );
            expect(response.statusCode, 200);
            _expectItemLinks(response.bodyText);
          }
        });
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

void _expectItemLinks(String raw) {
  final component = IcalDocument.parse(raw).calendarComponents
      .singleWhere((component) => component.name != 'VTIMEZONE');
  final kind = component.name == 'VEVENT' ? 'event' : 'task';
  final links = readIcalItemLinks(
    raw,
    IcalComponentKey(
      componentType: component.name,
      uid: component.firstProperty('UID')!.rawValue,
    ),
  );
  expect(links.url?.rawValue, 'https://example.invalid/$kind/project');
  expect(links.attachments.map((attachment) => attachment.uri).nonNulls, [
    'https://example.invalid/$kind/one',
    'https://example.invalid/$kind/two',
  ]);
  if (Platform.isLinux) {
    expect(
      links.attachments
          .where((attachment) => attachment.canSave)
          .map((attachment) => attachment.decode()),
      [
        [0, 1, 128, 255],
        [4, 0, 128, 254],
      ],
    );
  }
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
          final result = await showBusyMaxEventEditorDialog(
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
          );
          if (result?.draft != null) {
            await ref
                .read(calendarRepositoryProvider)
                .createLocalEvent(result!.draft!);
          }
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
