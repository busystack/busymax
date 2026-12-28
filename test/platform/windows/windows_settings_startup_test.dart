import 'dart:async';
import 'dart:ui' show ViewFocusEvent, ViewFocusState, ViewFocusDirection;

import 'package:busymax/l10n/generated/app_localizations.dart';
import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/features/accounts/data/accounts_repository.dart';
import 'package:busymax/src/features/calendar/data/calendar_repository.dart';
import 'package:busymax/src/features/sync/domain_sync_schedule.dart';
import 'package:busymax/src/features/sync/sync_request.dart';
import 'package:busymax/src/google_calendar/google_calendar_api_client.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/platform/common/desktop_services.dart';
import 'package:busymax/src/ui/windows/windows_settings_page.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../support/test_database.dart';
import '../../support/fake_autostart_service.dart';
import '../../support/memory_settings_store.dart';

void main() {
  testWidgets(
    'Windows Settings shows verified history, failed local changes and partial results',
    (tester) async {
      final database = AppDatabase.memoryForTests();
      addTearDown(database.close);
      const account = AccountEntity(
        id: 'google:g',
        provider: BusyProvider.google,
        authority: 'https://accounts.google.com',
        providerAccountId: 'g',
        displayName: 'Sync review account',
        authState: 'signed_in',
      );
      await AccountsRepository(database: database).upsertSignedInAccount(
        id: account.id,
        provider: account.provider,
        grantedScopes: 'calendar tasks',
      );
      final container = _container(
        FakeAutostartService(),
        accounts: [account],
        database: database,
      );
      addTearDown(container.dispose);
      await _pumpSettings(tester, container, initialPage: 'accounts');
      await container.read(accountDomainSyncTimesProvider(account.id).future);
      await tester.pumpAndSettle();
      final row = find.ancestor(
        of: find.text(account.displayName!),
        matching: find.byType(ListTile),
      );
      expect(
        (tester.widget<ListTile>(row).subtitle as Text).data,
        contains('Not synced yet'),
      );

      await database
          .into(database.domainSyncSchedules)
          .insert(
            DomainSyncSchedulesCompanion.insert(
              accountId: account.id,
              domain: accountRefreshHistoryKey,
              lastSuccessfulPullUtc: const Value('2026-06-01T12:00:00.000Z'),
            ),
          );
      await tester.pumpAndSettle();
      final verified = find.textContaining('Last refreshed');
      expect(verified, findsOneWidget);
      final prior = tester.widget<Text>(verified).data!.split('\n').last;
      await database
          .into(database.pendingOps)
          .insert(
            PendingOpsCompanion.insert(
              id: 'failed-visibility',
              accountId: account.id,
              entityType: 'calendar',
              operation: 'patch_calendar',
              operationType: const Value('calendar.patch'),
              requestJson: '{"hidden":true}',
              lastErrorCode: const Value('GoogleCalendarApiError'),
              lastErrorMessage: const Value(
                'Synthetic private provider detail',
              ),
              createdAtUtc: '2026-06-02T12:00:00.000Z',
              updatedAtUtc: '2026-06-02T12:00:00.000Z',
            ),
          );
      await tester.pumpAndSettle();
      final failed = find.textContaining('Some local changes could not sync');
      expect(failed, findsOneWidget);
      expect(tester.widget<Text>(failed).data, contains(prior));
      expect(find.textContaining('Local changes pending'), findsNothing);
      expect(
        find.textContaining('Synthetic private provider detail'),
        findsNothing,
      );
      final request = (
        scope: accountSyncScope(account.id),
        origin: SyncTrigger.manual,
        strategy: SyncStrategy.ordinary,
      );
      await container
          .read(accountSyncActivityProvider)
          .request(
            request,
            (start) => start(
              () async => SyncOutcome(request, SyncDisposition.partial),
            ),
          );
      await tester.pumpAndSettle();
      final partial = find.textContaining('Refresh partially completed');
      expect(partial, findsOneWidget);
      expect(tester.widget<Text>(partial).data, contains(prior));
      expect(failed, findsOneWidget);
    },
  );

  testWidgets('Windows settings opens owner sharing management', (
    tester,
  ) async {
    final database = AppDatabase.memoryForTests();
    addTearDown(database.close);
    var permissionReads = 0;
    final client = GoogleCalendarApiClient(
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/acl')) {
          permissionReads++;
          return http.Response('{"items":[]}', 200);
        }
        return http.Response('unexpected request', 404);
      }),
      baseUri: Uri.parse('https://www.googleapis.com'),
    );
    final container = _container(
      FakeAutostartService(),
      database: database,
      accounts: const [
        AccountEntity(
          id: 'google:g',
          provider: BusyProvider.google,
          authority: 'https://accounts.google.com',
          providerAccountId: 'g',
          displayName: 'Owner account',
          email: 'owner@example.com',
          authState: 'signed_in',
        ),
      ],
      sources: const [
        CalendarSourceEntity(
          id: 'owned',
          accountId: 'google:g',
          provider: BusyProvider.google,
          providerCalendarId: 'owned@example.com',
          summary: 'Owned calendar',
          selected: true,
          hidden: false,
          readOnly: false,
          isDeleted: false,
          accessRole: 'owner',
        ),
      ],
      googleSharingClient: client,
    );
    addTearDown(container.dispose);
    await _pumpSettings(tester, container);
    await tester.scrollUntilVisible(
      find.text('Owner account'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    final accountRow = find.ancestor(
      of: find.text('Owner account'),
      matching: find.byType(ListTile),
    );
    await tester.ensureVisible(accountRow);
    final menu = find.descendant(
      of: accountRow,
      matching: find.byType(DropDownButton),
    );
    await tester.ensureVisible(menu);
    await tester.pumpAndSettle();
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage calendar sharing').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('windows-sharing-recipient')), findsOneWidget);
    expect(permissionReads, 1);
  });

  testWidgets('Windows Settings reports unsaved preferences and retries', (
    tester,
  ) async {
    final store = FailingMemorySettingsStore();
    final container = _container(FakeAutostartService(), settingsStore: store);
    addTearDown(container.dispose);
    await _pumpSettings(tester, container);
    final trayToggle = find
        .byWidgetPredicate((widget) => widget is ToggleSwitch && widget.checked)
        .first;
    await tester.ensureVisible(trayToggle);
    await tester.tap(trayToggle);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Could not save settings. Your changes may be lost when BusyMax restarts.',
      ),
      findsOneWidget,
    );
    expect(container.read(appSettingsPersistenceFailedProvider), isTrue);
    store.failSaves = false;
    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(container.read(appSettingsPersistenceFailedProvider), isFalse);
    expect(store.value['runInBackgroundWhenClosed'], isFalse);
  });

  for (final state in DesktopAutostartState.values) {
    testWidgets('Windows Settings presents ${state.name} accurately', (
      tester,
    ) async {
      final service = FakeAutostartService()..current = state;
      final container = _container(service);
      addTearDown(container.dispose);
      await _pumpSettings(tester, container);
      final toggle = tester.widget<ToggleSwitch>(_switch);
      expect(toggle.checked, state.isEnabled);
      expect(toggle.onChanged == null, !state.canChange);
      if (state == DesktopAutostartState.enabledByPolicy) {
        expect(
          find.text(
            'Startup is enabled by your administrator and cannot be changed here.',
          ),
          findsOneWidget,
        );
        expect(
          await container.read(launchAtLoginEnabledProvider.future),
          isTrue,
        );
      }
    });
  }

  testWidgets(
    'Windows Settings refreshes disabledByUser after external change',
    (tester) async {
      final service = FakeAutostartService()
        ..current = DesktopAutostartState.disabledByUser;
      final container = _container(service);
      addTearDown(container.dispose);
      await _pumpSettings(tester, container);
      expect(tester.widget<ToggleSwitch>(_switch).onChanged, isNull);
      service.current = DesktopAutostartState.enabled;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(tester.widget<ToggleSwitch>(_switch).checked, isTrue);
      expect(tester.widget<ToggleSwitch>(_switch).onChanged, isNotNull);
      service.current = DesktopAutostartState.disabled;
      tester.binding.handleViewFocusChanged(
        ViewFocusEvent(
          viewId: tester.view.viewId,
          state: ViewFocusState.focused,
          direction: ViewFocusDirection.undefined,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<ToggleSwitch>(_switch).checked, isFalse);
      await tester.pumpWidget(const SizedBox());
      service.current = DesktopAutostartState.enabled;
      await _pumpSettings(tester, container);
      expect(tester.widget<ToggleSwitch>(_switch).checked, isTrue);
    },
  );

  testWidgets(
    'Windows startup toggle blocks overlapping writes and refreshes both ways',
    (tester) async {
      final service = FakeAutostartService();
      final container = _container(service);
      addTearDown(container.dispose);
      await _pumpSettings(tester, container);
      service.writeBarrier = Completer<void>();
      await tester.ensureVisible(_switch);
      await tester.tap(_switch);
      await tester.tap(_switch);
      await tester.pump();
      expect(service.writes, [true]);
      expect(find.byType(ProgressRing), findsWidgets);
      service.writeBarrier!.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<ToggleSwitch>(_switch).checked, isTrue);
      await tester.tap(_switch);
      await tester.pumpAndSettle();
      expect(tester.widget<ToggleSwitch>(_switch).checked, isFalse);
      expect(service.writes, [true, false]);
    },
  );

  testWidgets('Windows startup read failure offers retry', (tester) async {
    final service = FakeAutostartService()
      ..readError = StateError('read failed');
    final container = _container(service);
    addTearDown(container.dispose);
    await _pumpSettings(tester, container);
    expect(
      find.text('Could not determine the launch-at-login state.'),
      findsOneWidget,
    );
    expect(_switch, findsNothing);
    service.readError = null;
    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(tester.widget<ToggleSwitch>(_switch).onChanged, isNotNull);
  });

  testWidgets('Windows Settings persists the first weekday selection', (
    tester,
  ) async {
    final container = _container(FakeAutostartService());
    addTearDown(container.dispose);
    await _pumpSettings(tester, container);
    final combo = tester.widget<ComboBox<BusyMaxFirstDayOfWeekPreference>>(
      find.byWidgetPredicate(
        (widget) => widget is ComboBox<BusyMaxFirstDayOfWeekPreference>,
      ),
    );
    expect(combo.value, BusyMaxFirstDayOfWeekPreference.system);
    combo.onChanged!(BusyMaxFirstDayOfWeekPreference.wednesday);
    await tester.pumpAndSettle();
    expect(
      container.read(appSettingsControllerProvider).firstDayOfWeekPreference,
      BusyMaxFirstDayOfWeekPreference.wednesday,
    );
  });
}

final _switch = find.byKey(const ValueKey('launch-at-login-switch'));

ProviderContainer _container(
  FakeAutostartService service, {
  LocalSettingsStore? settingsStore,
  List<AccountEntity> accounts = const [],
  List<CalendarSourceEntity> sources = const [],
  GoogleCalendarApiClient? googleSharingClient,
  AppDatabase? database,
}) => ProviderContainer(
  overrides: [
    testDatabaseOverride(database),
    signedInSyncRunnerProvider.overrideWithValue((_, _) async {}),
    desktopAutostartServiceProvider.overrideWithValue(service),
    localSettingsStoreProvider.overrideWithValue(
      settingsStore ?? MemorySettingsStore(),
    ),
    accountManagementStreamProvider.overrideWith(
      (ref) => Stream.value(accounts),
    ),
    calendarSourcesStreamProvider.overrideWith((ref) => Stream.value(sources)),
    if (googleSharingClient != null)
      googleCalendarApiClientForAccountProvider.overrideWith(
        (ref, accountId) => googleSharingClient,
      ),
    webCalSubscriptionsProvider.overrideWith((ref) => Stream.value(const [])),
  ],
);

Future<void> _pumpSettings(
  WidgetTester tester,
  ProviderContainer container, {
  String? initialPage,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1200, 1200);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: FluentApp(
        localizationsDelegates: [AppLocalizations.delegate],
        supportedLocales: AppLocalizations.supportedLocales,
        home: WindowsSettingsPage(initialPage: initialPage),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
