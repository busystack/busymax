import 'dart:async';

import 'package:busymax/src/l10n/time_format_scope.dart';
import 'package:busymax/src/l10n/week_preferences_scope.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busystack_contacts/busystack_contacts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';
import 'package:yaru/yaru.dart';

import '../../../app/app_bootstrap.dart';
import '../../../app/busymax_about_dialog.dart';
import '../../../app/busymax_design.dart';
import '../../../app/busymax_dialogs.dart';
import '../../../app/busymax_keyboard_shortcuts_dialog.dart';
import '../../../app/busymax_layout.dart';
import '../../../app/busymax_shortcuts.dart';
import '../../../app/busymax_yaru_theme.dart';
import '../../../app/common/busymax_motion_widgets.dart';
import '../../../app/linux/linux_header_style.dart';
import '../../../app/linux/linux_page_frame.dart';
import '../../../contacts/busymax_contacts_controller.dart';
import '../../../contacts/dav_contacts_enrollment.dart';
import '../../../core/logging/redacting_logger.dart';
import '../../../dav/mutation/dav_conflict_repository.dart';
import '../../../dav/presentation/dav_account_dialogs.dart';
import '../../../l10n/app_locale.dart';
import '../../../l10n/contacts_error_description.dart';
import '../../../l10n/l10n.dart';
import '../../../l10n/oauth_error_description.dart';
import '../../../platform/common/desktop_services.dart';
import '../../../platform/gtk_header_icon_service.dart';
import '../../../ui/common/nextcloud_certificate_review.dart';
import '../../../ui/linux/nextcloud_certificate_dialog.dart';
import '../../../webcal/webcal_subscription_service.dart';
import '../../../webcal/webcal_uri.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../accounts/domain/account_connection_state.dart';
import '../../auth/application/account_removal.dart';
import '../../calendar/data/calendar_repository.dart';
import '../../calendar/data/cloud_calendar_sharing_service.dart';
import '../../calendar/presentation/cloud_calendar_sharing_content.dart';
import '../../calendar/presentation/calendar_color_dialog.dart';
import '../../diagnostics/presentation/diagnostics_screen.dart';
import '../../feedback/presentation/feedback_dialog.dart';
import '../../schedule/presentation/schedule_toolbar.dart';
import '../../sync/linux_sync_feedback.dart';
import '../../sync/sync_auth_error.dart';
import '../../sync/sync_request.dart';
import '../../task_lists/data/task_lists_repository.dart';
import '../../tasks/domain/task_capabilities.dart';
import '../../tasks/presentation/desktop_date_time_fields.dart';
import 'account_management_section.dart';
import 'account_removal_dialog.dart';
import 'account_settings_feedback.dart';
import 'account_settings_labels.dart';
import 'calendar_subscription_settings.dart';
import 'contact_settings_cards.dart';
import 'dav_settings_cards.dart';
import 'launch_at_login_refresh.dart';
import 'settings_layout.dart';
import 'linux_account_connection.dart';

export 'calendar_subscription_settings.dart'
    show showAddCalendarSubscriptionFlow;

final _settingsLogger = RedactingLogger(Logger('SettingsScreen'));
const _systemLocaleTag = 'system';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({
    super.key,
    this.initialPage = SettingsPage.system,
    this.reconnectAccountId,
    this.notificationAccountId,
    this.accountDetailId,
    this.accountSection,
    this.subscriptionDetailId,
  });

  final String? reconnectAccountId;
  final String? notificationAccountId;
  final String? accountDetailId;
  final String? accountSection;
  final String? subscriptionDetailId;

  final SettingsPage initialPage;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late var _page = widget.accountDetailId == null
      ? widget.initialPage
      : SettingsPage.accounts;
  late ({String id, bool contactsOnly})? _accountDetails =
      _requestedAccountDetails;

  ({String id, bool contactsOnly})? get _requestedAccountDetails =>
      switch (widget.accountDetailId) {
        final id? => (id: id, contactsOnly: false),
        null => null,
      };
  late AccountSettingsView _accountView = switch (widget.accountSection) {
    'add' => AccountSettingsView.providers,
    'subscriptions' => AccountSettingsView.subscriptions,
    _ => AccountSettingsView.overview,
  };
  late String? _subscriptionDetails = widget.subscriptionDetailId;

  void _openAccountView(AccountSettingsView view) {
    if (_contentScroll.hasClients &&
        _accountView == AccountSettingsView.overview) {
      _accountsOverviewOffset = _contentScroll.offset;
    }
    setState(() => _accountView = view);
    _restoreAccountScroll(0, focus: _headerBackFocus);
  }

  void _openSubscriptionDetails(String id) {
    if (_contentScroll.hasClients &&
        _accountView == AccountSettingsView.overview) {
      _accountsOverviewOffset = _contentScroll.offset;
    }
    setState(() => _subscriptionDetails = id);
    _restoreAccountScroll(0, focus: _headerBackFocus);
  }

  final _contentScroll = ScrollController();
  final _headerBackFocus = FocusNode(debugLabel: 'settings-back');
  final _accountEntryFocus = <String, FocusNode>{};
  double _accountsOverviewOffset = 0;
  String? _originatingAccountEntry;
  int _accountNavigationGeneration = 0;
  late final LinuxAccountConnectionController _connection;
  final _removingAccountIds = <String>{};
  BusyMaxContactsController? _contactOperationsController;
  final _busySubscriptionIds = <String>{};
  final _busyContactAccountIds = <String>{};
  late final LaunchAtLoginRefreshObserver _autostartRefresh;

  String? _handledRecovery;
  Future<void> _openRequestedRecovery() async {
    final id = widget.reconnectAccountId;
    if (id == null || id == _handledRecovery) return;
    _handledRecovery = id;
    final navigationGeneration = _accountNavigationGeneration;
    final account = await ref.read(accountsRepositoryProvider).accountById(id);
    if (!mounted || navigationGeneration != _accountNavigationGeneration) {
      return;
    }
    if (account != null) {
      _openAccountDetails(account.id);
      await _connection.connect(
        context,
        account.provider,
        reconnecting: account,
      );
    }
    if (!mounted) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    final uri = GoRouterState.of(context).uri;
    if (uri.path == '/settings' && uri.queryParameters['reconnect'] == id) {
      final query = {...uri.queryParameters}..remove('reconnect');
      unawaited(router.replace(uri.replace(queryParameters: query).toString()));
    }
  }

  @override
  void initState() {
    super.initState();
    _connection = LinuxAccountConnectionController(
      ref,
      showMessage: _showMessage,
      onSyncFailure: _showConnectionSyncFailure,
    )..addListener(_connectionChanged);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _openRequestedRecovery(),
    );
    _autostartRefresh = LaunchAtLoginRefreshObserver(
      () => ref.invalidate(launchAtLoginStateProvider),
    );
  }

  void _connectionChanged() => setState(() {});
  @override
  void dispose() {
    _connection.dispose();
    _autostartRefresh.dispose();
    for (final id in _busyContactAccountIds) {
      _contactOperationsController?.cancelEnrollment(id);
    }
    _contentScroll.dispose();
    _headerBackFocus.dispose();
    for (final node in _accountEntryFocus.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reconnectAccountId != oldWidget.reconnectAccountId) {
      if (widget.reconnectAccountId == null) _handledRecovery = null;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _openRequestedRecovery(),
      );
    }
    if (oldWidget.accountDetailId != widget.accountDetailId &&
        widget.accountDetailId != null) {
      _abandonAccountAuthorization();
      _page = SettingsPage.accounts;
      _accountDetails = _requestedAccountDetails;
      _restoreAccountScroll(0, focus: _headerBackFocus);
    } else if (oldWidget.initialPage != widget.initialPage &&
        _page != widget.initialPage) {
      _abandonAccountAuthorization();
      _accountDetails = null;
      _page = widget.initialPage;
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedAccount = ref.watch(selectedAccountProvider);
    final accounts =
        ref.watch(accountManagementStreamProvider).valueOrNull ?? const [];
    final allAccounts =
        ref.watch(accountsStreamProvider).valueOrNull ??
        const <AccountEntity>[];
    final davCollections =
        ref.watch(davCollectionsStreamProvider).valueOrNull ?? const [];
    final davConflicts =
        ref.watch(davConflictsStreamProvider).valueOrNull ?? const [];
    final calendarSources =
        ref.watch(calendarSourcesStreamProvider).valueOrNull ?? const [];
    final taskLists = _page == SettingsPage.schedule
        ? ref.watch(scheduleTaskListsProvider).valueOrNull ??
              const <TaskListEntity>[]
        : const <TaskListEntity>[];
    final subscriptions =
        ref.watch(webCalSubscriptionsProvider).valueOrNull ?? const [];
    final contactAccounts =
        ref.watch(busyMaxContactAccountsProvider).valueOrNull ??
        const <ContactAccount>[];
    final contactSources =
        ref.watch(busyMaxContactSourceSettingsProvider).valueOrNull ??
        const <BusyMaxContactSourceSetting>[];
    final config = ref.watch(buildConfigProvider);
    final settings = ref.watch(appSettingsControllerProvider);
    final launchAtLogin = ref.watch(launchAtLoginStateProvider);
    final changingAutostart = ref.watch(launchAtLoginControllerProvider);
    final settingsController = ref.read(appSettingsControllerProvider.notifier);
    final themeController = ref.read(busyMaxThemeControllerProvider);
    final l10n = context.l10n;
    final detailAccount = _accountDetails?.contactsOnly == false
        ? accounts.where((a) => a.id == _accountDetails!.id).firstOrNull
        : null;
    final detailContact = _accountDetails?.contactsOnly == true
        ? contactAccounts.where((a) => a.id == _accountDetails!.id).firstOrNull
        : null;
    final title = _page != SettingsPage.accounts
        ? _settingsPageLabel(context, _page)
        : detailAccount?.displayLabel ??
              detailContact?.displayName ??
              subscriptions
                  .where((item) => item.id == _subscriptionDetails)
                  .firstOrNull
                  ?.name ??
              switch (_accountView) {
                AccountSettingsView.providers => l10n.addAccount,
                AccountSettingsView.contactProviders => l10n.addContactAccount,
                AccountSettingsView.subscriptions => l10n.subscribedCalendars,
                AccountSettingsView.overview => l10n.accountsAndSubscriptions,
              };
    ref.listen(accountManagementStreamProvider, (_, next) {
      final target = _accountDetails;
      if (target != null &&
          !target.contactsOnly &&
          target.id != widget.accountDetailId &&
          next.hasValue &&
          !next.isLoading &&
          !next.hasError &&
          !next.requireValue.any((a) => a.id == target.id)) {
        _returnAfterAccountDisappeared(target.id);
      }
    });
    ref.listen(busyMaxContactAccountsProvider, (_, next) {
      final target = _accountDetails;
      if (target != null &&
          target.contactsOnly &&
          next.hasValue &&
          !next.isLoading &&
          !next.hasError &&
          !next.requireValue.any((a) => a.id == target.id)) {
        _returnAfterAccountDisappeared(target.id);
      }
    });
    final hasSyncEligibleAccounts = allAccounts.any(
      (account) => account.isSyncEligible,
    );
    final writableCalendars = writableCalendarSources(calendarSources);
    final writableTaskLists = <TaskListEntity>[
      for (final list in taskLists)
        if (!list.pendingDelete &&
            _canCreateTasksInList(ref, allAccounts, list))
          list,
    ];
    final calendarOptions = {
      for (final source in writableCalendars)
        CreationDestination(
          accountId: source.accountId,
          id: source.id,
        ): '${source.summary} · ${_settingsAccountLabel(allAccounts, source.accountId)}',
    };
    final taskListOptions = {
      for (final list in writableTaskLists)
        CreationDestination(
          accountId: list.accountId,
          id: list.id,
        ): '${list.title} · ${_settingsAccountLabel(allAccounts, list.accountId)}',
    };

    final pageBody = switch (_page) {
      SettingsPage.accounts => AccountManagementSection(
        selectedAccountId: _accountDetails?.contactsOnly == false
            ? _accountDetails?.id
            : null,
        selectedContactAccountId: _accountDetails?.contactsOnly == true
            ? _accountDetails?.id
            : null,
        onOpenAccount: _openAccountDetails,
        onOpenContactAccount: (id) =>
            _openAccountDetails(id, contactsOnly: true),
        entryFocusNode: (id) => _accountEntryFocus.putIfAbsent(
          id,
          () => FocusNode(debugLabel: 'account-entry-$id'),
        ),
        accounts: _selectedAccountFirst(accounts, selectedAccount?.id),
        googleConfigured: config.googleSetupAvailable,
        microsoftConfigured: config.microsoftSetupAvailable,
        connectingProvider: _connection.connectingProvider,
        onAddGoogle: () => unawaited(_addAccount(BusyProvider.google)),
        onAddMicrosoft: () => unawaited(_addAccount(BusyProvider.microsoft)),
        onOpenSharedCalendar: (account) =>
            unawaited(_connection.openSharedCalendar(context, account)),
        onManageCalendarSharing: (account) =>
            unawaited(_manageCalendarSharing(account, calendarSources)),
        onAddApple: () => unawaited(_addAccount(BusyProvider.appleICloud)),
        onAddCalDav: () => unawaited(_addAccount(BusyProvider.caldav)),
        onAddNextcloud: () => unawaited(_addAccount(BusyProvider.nextcloud)),
        onCancelConnection: _connection.cancel,
        onMigrate: (account) => unawaited(
          _connection.connect(
            context,
            account.provider,
            reconnecting: account,
            replaceRegistration: true,
          ),
        ),
        onReconnect: (account) => unawaited(
          _connection.connect(context, account.provider, reconnecting: account),
        ),
        removingAccountIds: _removingAccountIds,
        registrationRecoveryIds: _connection.registrationRecoveryIds,
        refreshingAccountIds: {
          for (final account in accounts)
            if (ref
                .watch(accountSyncActivityProvider)
                .accountRunning(account.id))
              account.id,
        },
        onRetryContacts: (contact) => unawaited(_retryContacts(contact)),
        onReconnectContacts: (contact) =>
            unawaited(_reconnectContacts(contact)),
        onRemoveAccount: (account) =>
            unawaited(_removeAccount(context, ref, account)),
        contactAccounts: contactAccounts,
        contactSources: contactSources,
        busyContactAccountIds: _busyContactAccountIds,
        onEnableContacts: (account) => unawaited(_enableContacts(account)),
        onDisableContacts: (account) => unawaited(_disableContacts(account.id)),
        onSourceEnabled: (sourceKey, enabled) => ref
            .read(busyMaxContactsControllerProvider)
            .setSourceEnabled(sourceKey, enabled: enabled),
        onAddCardDavContacts: () => unawaited(_addCardDavContacts()),
        onAddNextcloudContacts: () => unawaited(_addNextcloudContacts()),
        onRemoveContactsOnly: (account) =>
            unawaited(_disableContacts(account.id)),
        davCollections: davCollections,
        calendarSources: calendarSources,
        onCalendarSelected: (source, selected) => unawaited(
          ref
              .read(calendarRepositoryProvider)
              .setSourceSelected(source.id, selected),
        ),
        onCalendarProviderVisibilityChanged: (source, visible) =>
            unawaited(_setCalendarProviderVisibility(source, visible)),
        davConflicts: davConflicts,
        onRefreshCollections: (account) =>
            unawaited(_refreshCollections(account)),
        onResolveConflict: (conflict, resolution) =>
            unawaited(_resolveConflict(conflict, resolution)),
        view: _accountView,
        onOpenView: _openAccountView,
        selectedSubscriptionId: _subscriptionDetails,
        onOpenSubscription: _openSubscriptionDetails,
        subscriptions: subscriptions,
        busySubscriptionIds: _busySubscriptionIds,
        onAddSubscription: () => unawaited(_addSubscription()),
        onRefreshSubscription: (subscription) =>
            unawaited(_refreshSubscription(subscription)),
        onRenameSubscription: (subscription) =>
            unawaited(_renameSubscription(subscription)),
        onChangeSubscriptionColor: (subscription) =>
            unawaited(_changeSubscriptionColor(subscription)),
        onUnsubscribe: (subscription) => unawaited(_unsubscribe(subscription)),
      ),
      SettingsPage.schedule => SettingsPageLayout(
        children: [
          BusyMaxGroupedList(
            title: l10n.newEventsAndTasks,
            filled: true,
            children: [
              BusyMaxComboRow<CreationDestination?>(
                title: l10n.defaultCalendar,
                leading: const Icon(YaruIcons.calendar),
                values: [null, ...calendarOptions.keys],
                selected: calendarOptions.containsKey(settings.defaultCalendar)
                    ? settings.defaultCalendar
                    : null,
                labelFor: (value) =>
                    value == null ? l10n.lastUsed : calendarOptions[value]!,
                onSelected: settingsController.setDefaultCalendar,
              ),
              BusyMaxComboRow<CreationDestination?>(
                title: l10n.defaultTaskList,
                leading: const Icon(YaruIcons.checkmark),
                values: [null, ...taskListOptions.keys],
                selected: taskListOptions.containsKey(settings.defaultTaskList)
                    ? settings.defaultTaskList
                    : null,
                labelFor: (value) =>
                    value == null ? l10n.lastUsed : taskListOptions[value]!,
                onSelected: settingsController.setDefaultTaskList,
              ),
            ],
          ),
          BusyMaxGroupedList(
            title: l10n.scheduleDisplaySettings,
            description: l10n.scheduleDisplayHoursDescription,
            filled: true,
            children: [
              BusyMaxComboRow<BusyMaxTimeFormatPreference>(
                title: l10n.timeFormat,
                leading: const Icon(YaruIcons.clock),
                values: BusyMaxTimeFormatPreference.values,
                selected: settings.timeFormatPreference,
                labelFor: (value) => switch (value) {
                  BusyMaxTimeFormatPreference.system => l10n.themeSystem,
                  BusyMaxTimeFormatPreference.twelveHour =>
                    l10n.timeFormatTwelveHour,
                  BusyMaxTimeFormatPreference.twentyFourHour =>
                    l10n.timeFormatTwentyFourHour,
                },
                onSelected: settingsController.setTimeFormatPreference,
              ),
              BusyMaxComboRow<BusyMaxFirstDayOfWeekPreference>(
                title: l10n.firstDayOfWeek,
                leading: const Icon(YaruIcons.calendar),
                values: BusyMaxFirstDayOfWeekPreference.values,
                selected: settings.firstDayOfWeekPreference,
                labelFor: (value) =>
                    busyMaxFirstDayOfWeekPreferenceLabel(context, value),
                onSelected: settingsController.setFirstDayOfWeekPreference,
              ),
              BusyMaxComboRow<int>(
                title: l10n.scheduleDayStartsAt,
                leading: const Icon(YaruIcons.calendar_day),
                values: _scheduleDayStartValues(settings),
                selected: settings.scheduleDayStartMinute,
                labelFor: (value) => _timeOfDayLabel(context, value),
                onSelected: settingsController.setScheduleDayStartMinute,
              ),
              BusyMaxComboRow<int>(
                title: l10n.scheduleDayEndsAt,
                leading: const Icon(YaruIcons.clock),
                values: _scheduleDayEndValues(settings),
                selected: settings.scheduleDayEndMinute,
                labelFor: (value) => _timeOfDayLabel(context, value),
                onSelected: settingsController.setScheduleDayEndMinute,
              ),
            ],
          ),
        ],
      ),
      SettingsPage.system => SettingsPageLayout(
        children: [
          BusyMaxGroupedList(
            filled: true,
            children: [
              BusyMaxComboRow<String>(
                title: l10n.currentLocale,
                leading: const Icon(Icons.language),
                values: [
                  _systemLocaleTag,
                  for (final option in busyMaxLocaleOptions) option.tag,
                ],
                selected: settings.localeTag ?? _systemLocaleTag,
                labelFor: (tag) => tag == _systemLocaleTag
                    ? l10n.themeSystem
                    : busyMaxLocaleEndonym(tag),
                onSelected: (tag) => settingsController.setLocaleTag(
                  tag == _systemLocaleTag ? null : tag,
                ),
              ),
              BusyMaxSwitchRow(
                title: l10n.showTrayIcon,
                value: settings.showTrayIcon,
                onChanged: settingsController.setShowTrayIcon,
                leading: const Icon(YaruIcons.pin),
              ),
              BusyMaxSwitchRow(
                title: l10n.runInBackgroundWhenClosed,
                subtitle: settings.showTrayIcon ? null : l10n.requiresTrayIcon,
                value: settings.runInBackgroundWhenClosed,
                enabled: settings.showTrayIcon,
                onChanged: settingsController.setRunInBackgroundWhenClosed,
                leading: const Icon(YaruIcons.window),
              ),
              BusyMaxSwitchRow(
                title: l10n.startMinimizedToTray,
                subtitle: settings.showTrayIcon ? null : l10n.requiresTrayIcon,
                value: settings.startMinimizedToTray,
                enabled: settings.showTrayIcon,
                onChanged: settingsController.setStartMinimizedToTray,
                leading: const Icon(YaruIcons.window_minimize),
              ),
              BusyMaxSwitchRow(
                key: const ValueKey('launch-at-login-switch'),
                title: l10n.launchAtLogin,
                subtitle: launchAtLogin.hasError
                    ? l10n.launchAtLoginReadFailed
                    : launchAtLogin.valueOrNull ==
                          DesktopAutostartState.enabledExternally
                    ? l10n.launchAtLoginManagedExternally
                    : launchAtLogin.valueOrNull ==
                          DesktopAutostartState.unavailable
                    ? l10n.launchAtLoginUnavailable
                    : l10n.launchAtLoginDescription,
                value: launchAtLogin.valueOrNull?.isEnabled ?? false,
                enabled:
                    !changingAutostart &&
                    !launchAtLogin.isLoading &&
                    !launchAtLogin.hasError &&
                    (launchAtLogin.valueOrNull?.canChange ?? false),
                onChanged: (enabled) =>
                    unawaited(_setLaunchAtLogin(context, enabled)),
                leading: changingAutostart || launchAtLogin.isLoading
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.power_settings_new_outlined),
              ),
              if (launchAtLogin.hasError)
                BusyMaxActionRow(
                  title: l10n.retry,
                  enabled: !changingAutostart && !launchAtLogin.isLoading,
                  onTap: () => ref.invalidate(launchAtLoginStateProvider),
                ),
              BusyMaxComboRow<BusyMaxThemeModePreference>(
                title: l10n.theme,
                leading: const Icon(Icons.tune),
                values: BusyMaxThemeModePreference.values,
                selected: settings.themeModePreference,
                labelFor: (value) => _themeModeLabel(context, value),
                onSelected: themeController.setThemeMode,
              ),
            ],
          ),
        ],
      ),
      SettingsPage.notifications => SettingsPageLayout(
        children: [
          Text(l10n.windowsReminderExitNotice),
          Text(l10n.notificationsUnknown),
          BusyMaxGroupedList(
            filled: true,
            children: [
              BusyMaxSwitchRow(
                title: l10n.eventReminders,
                value: settings.notifyEventReminders,
                onChanged: settingsController.setNotifyEventReminders,
                leading: const Icon(YaruIcons.calendar_day),
              ),
              BusyMaxSwitchRow(
                title: l10n.taskReminders,
                value: settings.notifyTaskReminders,
                onChanged: settingsController.setNotifyTaskReminders,
                leading: const Icon(YaruIcons.checkmark),
              ),
              BusyMaxSwitchRow(
                title: l10n.notifyDueToday,
                subtitle: l10n.dailySummaryScope,
                value: settings.notifyDueToday,
                onChanged: settingsController.setNotifyDueToday,
                leading: const Icon(YaruIcons.calendar_day),
              ),
              DesktopTimeValueRow(
                label: l10n.dailySummaryTime,
                time: settings.dueTodayNotificationTime,
                enabled: settings.notifyDueToday,
                allowEmpty: false,
                onChanged: (time) {
                  if (time != null) {
                    unawaited(
                      settingsController.setDueTodayNotificationTime(time),
                    );
                  }
                },
              ),
              BusyMaxSwitchRow(
                title: l10n.notifySyncFailures,
                value: settings.notifySyncFailures,
                onChanged: settingsController.setNotifySyncFailures,
                leading: const Icon(YaruIcons.sync_error),
              ),
              BusyMaxSwitchRow(
                title: l10n.notifyConflicts,
                value: settings.notifyConflicts,
                onChanged: settingsController.setNotifyConflicts,
                leading: const Icon(YaruIcons.warning),
              ),
              BusyMaxComboRow<NotificationDetailLevel>(
                title: l10n.notificationDetailLevel,
                leading: const Icon(YaruIcons.eye),
                values: NotificationDetailLevel.values,
                selected: settings.notificationDetailLevel,
                labelFor: (value) => _notificationDetailLabel(context, value),
                onSelected: settingsController.setNotificationDetailLevel,
              ),
              BusyMaxSwitchRow(
                title: l10n.quietHours,
                subtitle: l10n.quietHoursDescription,
                value: settings.quietHoursEnabled,
                onChanged: settingsController.setQuietHoursEnabled,
                leading: const Icon(YaruIcons.clear_night),
              ),
              DesktopTimeValueRow(
                label: l10n.quietHoursStart,
                time: settings.quietHoursStart,
                enabled: settings.quietHoursEnabled,
                allowEmpty: false,
                onChanged: (time) {
                  if (time != null) {
                    unawaited(settingsController.setQuietHoursStart(time));
                  }
                },
              ),
              DesktopTimeValueRow(
                label: l10n.quietHoursEnd,
                time: settings.quietHoursEnd,
                enabled: settings.quietHoursEnabled,
                allowEmpty: false,
                onChanged: (time) {
                  if (time != null) {
                    unawaited(settingsController.setQuietHoursEnd(time));
                  }
                },
              ),
            ],
          ),
        ],
      ),
      SettingsPage.privacy => SettingsPageLayout(
        children: [
          BusyMaxGroupedList(
            filled: true,
            children: [
              BusyMaxSwitchRow(
                title: l10n.redactTaskContentInDiagnostics,
                value: settings.redactTaskContentInDiagnostics,
                onChanged: settingsController.setRedactTaskContentInDiagnostics,
                leading: const Icon(YaruIcons.shield_warning),
              ),
            ],
          ),
        ],
      ),
      SettingsPage.diagnostics => SettingsPageLayout(
        children: [
          BusyMaxGroupedList(
            key: const ValueKey('diagnostics-full-resync-section'),
            title: l10n.sync,
            description: l10n.forceFullResyncDescription,
            filled: true,
            children: [
              BusyMaxActionRow(
                title: l10n.forceFullResync,
                leading: const Icon(YaruIcons.sync),
                enabled: hasSyncEligibleAccounts,
                onTap: !hasSyncEligibleAccounts
                    ? null
                    : () => _forceFullResync(context, ref),
              ),
            ],
          ),
          const SizedBox(height: BusyMaxSpacing.lg),
          if (davConflicts.any(
            (conflict) =>
                widget.notificationAccountId == null ||
                conflict.accountId == widget.notificationAccountId,
          ))
            DavConflictsCard(
              conflicts: davConflicts
                  .where(
                    (conflict) =>
                        widget.notificationAccountId == null ||
                        conflict.accountId == widget.notificationAccountId,
                  )
                  .toList(),
              onResolve: (conflict, resolution) =>
                  unawaited(_resolveConflict(conflict, resolution)),
            ),
          DiagnosticsPanel(
            scrollable: false,
            accountId: widget.notificationAccountId,
          ),
        ],
      ),
    };

    return CallbackShortcuts(
      bindings: {BusyMaxShortcutActivators.back: _goBack},
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: BusyMaxSurfaceColors.of(context).window,
          body: LayoutBuilder(
            builder: (context, constraints) {
              final showSidebar = BusyMaxLayoutRules.showSettingsSidebar(
                constraints.maxWidth,
              );
              final content = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (ref.watch(appSettingsPersistenceFailedProvider))
                    MaterialBanner(
                      content: Text(l10n.settingsSaveFailed),
                      actions: [
                        BusyMaxPushButton.standard(
                          onPressed: () =>
                              unawaited(settingsController.retrySave()),
                          child: Text(l10n.retry),
                        ),
                      ],
                    ),
                  if (!showSidebar)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        BusyMaxSpacing.lg,
                        BusyMaxSpacing.md,
                        BusyMaxSpacing.lg,
                        0,
                      ),
                      child: _SettingsPageSelector(
                        selected: _page,
                        onSelected: _selectPage,
                      ),
                    ),
                  Expanded(
                    child: BusyMaxClamp(
                      controller: _contentScroll,
                      maxWidth: 760,
                      margin: EdgeInsets.zero,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      child: BusyMaxKeyedCrossfade(
                        transitionKey: _page,
                        child: pageBody,
                      ),
                    ),
                  ),
                ],
              );
              return LinuxPageFrame(
                header: _SettingsHeader(
                  title: title,
                  backFocusNode: _headerBackFocus,
                  onBack: _goBack,
                  onMenuSelected: _handleMenuAction,
                ),
                body: content,
                sidebarHeader: const BusyMaxLinuxBrandHeader(),
                sidebarBody: _SettingsSidebar(
                  selected: _page,
                  onSelected: _selectPage,
                ),
                sidebarAvailable: showSidebar,
                sidebarExpanded: true,
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _enableContacts(AccountEntity account) =>
      _runContactOperation(account.id, () async {
        final controller = ref.read(busyMaxContactsControllerProvider);
        if (account.provider == BusyProvider.nextcloud) {
          await controller.enableLinkedNextcloudContacts(account.id);
        } else {
          await controller.enableLinkedContacts(account.id);
        }
      });

  Future<void> _disableContacts(String id) =>
      _runContactOperation(id, () async {
        final controller = ref.read(busyMaxContactsControllerProvider);
        if (id.startsWith('contacts:')) {
          await controller.disableContactsAccount(id);
        } else {
          final confirmed = await showBusyMaxConfirm(
            context,
            title: context.l10n.removeAccount,
            message: context.l10n.contactsOnlyDescription,
            confirmLabel: context.l10n.removeAction,
            destructive: true,
          );
          if (!confirmed || !mounted) return;
          await controller.removeContactsAccount(id);
        }
      });

  Future<void> _addCardDavContacts() async {
    final input = await showBusyMaxModalDialog<DavContactsEnrollment>(
      context,
      barrierDismissible: false,
      builder: (_) => const CardDavContactsDialog(),
    );
    if (input == null || !mounted) return;
    final id = const Uuid().v7();
    await _runContactOperation(id, () async {
      await ref
          .read(busyMaxContactsControllerProvider)
          .addCardDavContactsOnly(
            id: id,
            label: input.label,
            server: input.server,
            username: input.username,
            password: input.password,
          );
    });
  }

  Future<void> _addNextcloudContacts() async {
    final server = await showNextcloudServerDialog(context);
    if (server == null || !mounted) return;
    final id = const Uuid().v7();
    await _runContactOperation(id, () async {
      await ref
          .read(busyMaxContactsControllerProvider)
          .addNextcloudContactsOnly(
            reviewCanonicalServer: (entered, canonical) => mounted
                ? showLinuxNextcloudCanonicalServer(context, entered, canonical)
                : Future.value(false),
            reviewCertificate: (challenge, owner) => reviewNextcloudCertificate(
              challenge,
              owner,
              (data) => mounted
                  ? showLinuxNextcloudCertificate(context, data)
                  : Future.value(null),
            ),
            id: id,
            label: context.l10n.nextcloudProvider,
            server: Uri.parse(server),
          );
    });
  }

  Future<void> _retryContacts(ContactAccount contact) => _runContactOperation(
    contact.id,
    () => ref
        .read(busyMaxContactsControllerProvider)
        .synchronizeAccount(contact.id),
  );

  Future<void> _reconnectContacts(ContactAccount contact) async {
    // Preparation can outlive its account view before any enrollment exists
    // for navigation to cancel. Own the intent from the first storage read.
    final navigationGeneration = _accountNavigationGeneration;
    bool ownsIntent() =>
        mounted && navigationGeneration == _accountNavigationGeneration;
    final controller = ref.read(busyMaxContactsControllerProvider);
    final parentId = await controller.store.linkedBusyMaxAccount(contact.id);
    if (!ownsIntent()) return;
    if (parentId != null && contact.provider == ContactProviderKind.carddav) {
      final parent = await ref
          .read(accountsRepositoryProvider)
          .accountById(parentId);
      if (!mounted || !ownsIntent() || parent == null) return;
      if (await _connection.connect(
            context,
            parent.provider,
            reconnecting: parent,
          ) &&
          ownsIntent()) {
        await _enableContacts(parent);
      }
      return;
    }
    String? password;
    if (parentId == null) {
      final nextcloud = await controller.isIndependentNextcloud(contact.id);
      if (!mounted || !ownsIntent()) return;
      if (!nextcloud) {
        password = await showBusyMaxTextPrompt(
          context,
          title: context.l10n.reconnectAccount,
          label: context.l10n.contactsPasswordLabel,
          actionLabel: context.l10n.reconnectAccount,
          obscureText: true,
        );
        if (!ownsIntent() || password == null) return;
      }
    }
    if (!ownsIntent()) return;
    await _runContactOperation(
      contact.id,
      () => password != null
          ? controller.reconnectDavContactsOnly(contact.id, password: password)
          : controller.reconnectContactsAccount(contact.id),
    );
  }

  Future<void> _runContactOperation(
    String id,
    Future<void> Function() operation,
  ) async {
    if (_busyContactAccountIds.contains(id)) return;
    final navigationGeneration = _accountNavigationGeneration;
    _contactOperationsController = ref.read(busyMaxContactsControllerProvider);
    setState(() => _busyContactAccountIds.add(id));
    try {
      await operation();
    } on Object catch (error) {
      _settingsLogger.warning(
        'Contacts configuration failed: ${redactForLog(error)}',
      );
      if (mounted && navigationGeneration == _accountNavigationGeneration) {
        final target = _accountDetails;
        if (target?.contactsOnly == false &&
            requiresRegistrationRecovery(error) &&
            (id == target!.id ||
                id ==
                    BusyMaxContactsController.linkedContactAccountId(
                      target.id,
                    ))) {
          _connection.requireRegistrationRecovery(target.id);
        }
        _showMessage(context, localizedContactsError(context.l10n, error));
      }
    } finally {
      if (mounted) setState(() => _busyContactAccountIds.remove(id));
    }
  }

  Future<void> _addAccount(BusyProvider provider) async {
    final generation = _accountNavigationGeneration;
    if (await _connection.connect(context, provider) &&
        mounted &&
        generation == _accountNavigationGeneration &&
        _accountView == AccountSettingsView.providers) {
      _showAccountsOverview();
      setState(() => _accountView = AccountSettingsView.overview);
    }
  }

  Future<void> _addSubscription({String? initialUrl}) async {
    await showAddCalendarSubscriptionFlow(context, ref, initialUrl: initialUrl);
  }

  Future<void> _refreshSubscription(
    WebCalSubscriptionEntity subscription,
  ) async {
    await refreshFromLinux(
      context,
      ref,
      calendarSyncScope(subscription.accountId, subscription.calendarSourceId),
    );
  }

  Future<void> _renameSubscription(
    WebCalSubscriptionEntity subscription,
  ) async {
    final value = await showBusyMaxTextPrompt(
      context,
      title: context.l10n.rename,
      label: context.l10n.subscriptionName,
      actionLabel: context.l10n.rename,
      initialValue: subscription.name,
    );
    if (value == null || !mounted) return;
    await _runSubscriptionOperation(subscription.id, () async {
      await ref
          .read(webCalSubscriptionServiceProvider)
          .renameSubscription(subscription.id, value);
    });
  }

  Future<void> _changeSubscriptionColor(
    WebCalSubscriptionEntity subscription,
  ) async {
    final value = await showCalendarColorDialog(
      context,
      provider: BusyProvider.webCal,
      currentBackgroundColor: subscription.color,
      currentColorId: null,
    );
    if (value == null || !mounted) return;
    await _runSubscriptionOperation(subscription.id, () async {
      await ref
          .read(webCalSubscriptionServiceProvider)
          .changeSubscriptionColor(subscription.id, value.backgroundColor);
    });
  }

  Future<void> _unsubscribe(WebCalSubscriptionEntity subscription) async {
    final confirmed = await showBusyMaxConfirm(
      context,
      title: context.l10n.unsubscribeCalendarTitle(subscription.name),
      message: context.l10n.unsubscribeCalendarConfirmation,
      confirmLabel: context.l10n.unsubscribe,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await _runSubscriptionOperation(subscription.id, () async {
      await ref
          .read(webCalSubscriptionServiceProvider)
          .unsubscribe(subscription.id);
      if (mounted && _subscriptionDetails == subscription.id) {
        setState(() => _subscriptionDetails = null);
      }
    });
  }

  Future<void> _runSubscriptionOperation(
    String subscriptionId,
    Future<void> Function() operation,
  ) async {
    if (_busySubscriptionIds.contains(subscriptionId)) return;
    setState(() => _busySubscriptionIds.add(subscriptionId));
    try {
      await operation();
    } on Object catch (error) {
      if (mounted) _showSubscriptionError(error);
    } finally {
      if (mounted) setState(() => _busySubscriptionIds.remove(subscriptionId));
    }
  }

  void _showSubscriptionError(Object error) {
    final code = switch (error) {
      WebCalSubscriptionException(:final code) => code,
      WebCalUriException(:final code) => code,
      _ => 'WebCalOperationFailed',
    };
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.subscriptionOperationFailed(code))),
    );
  }

  Future<void> _setLaunchAtLogin(BuildContext context, bool enabled) async {
    try {
      await ref
          .read(launchAtLoginControllerProvider.notifier)
          .setEnabled(enabled);
    } on Object catch (error) {
      _settingsLogger.warning(
        'Could not update launch-at-login setting: ${redactForLog(error)}',
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.launchAtLoginFailed)),
        );
      }
    }
  }

  void _handleMenuAction(ScheduleToolbarMenuAction action) {
    switch (action) {
      case ScheduleToolbarMenuAction.refresh:
      case ScheduleToolbarMenuAction.importIcs:
        return;
      case ScheduleToolbarMenuAction.settings:
        _selectPage(SettingsPage.system);
      case ScheduleToolbarMenuAction.keyboardShortcuts:
        unawaited(showBusyMaxKeyboardShortcutsDialog(context));
      case ScheduleToolbarMenuAction.reportIssue:
        unawaited(
          showBusyMaxFeedbackDialog(
            context,
            submissionService: ref.read(feedbackSubmissionServiceProvider),
          ),
        );
      case ScheduleToolbarMenuAction.about:
        unawaited(showBusyMaxAboutDialog(context));
    }
  }

  void _goBack() {
    if (_page == SettingsPage.accounts && _subscriptionDetails != null) {
      setState(() => _subscriptionDetails = null);
      _restoreAccountScroll(
        _accountView == AccountSettingsView.overview
            ? _accountsOverviewOffset
            : 0,
      );
      return;
    }
    if (_page == SettingsPage.accounts &&
        _accountView != AccountSettingsView.overview) {
      _abandonAccountAuthorization();
      final directView = switch (widget.accountSection) {
        'add' => AccountSettingsView.providers,
        'subscriptions' => AccountSettingsView.subscriptions,
        _ => null,
      };
      if (_accountView == directView && context.canPop()) {
        context.pop();
        return;
      }
      setState(() => _accountView = AccountSettingsView.overview);
      _restoreAccountScroll(
        _accountsOverviewOffset,
        focus: _accountEntryFocus['add-account'],
      );
      return;
    }
    if (_page == SettingsPage.accounts && _accountDetails != null) {
      _showAccountsOverview();
      return;
    }
    _abandonAccountAuthorization();
    if (context.canPop()) {
      context.pop();
      return;
    }
    context.go('/schedule');
  }

  void _selectPage(SettingsPage page) {
    if (_page != page) {
      _abandonAccountAuthorization();
      _accountDetails = null;
      _subscriptionDetails = null;
      _accountView = AccountSettingsView.overview;
      if (page == SettingsPage.system) {
        ref.invalidate(launchAtLoginStateProvider);
      }
      setState(() => _page = page);
      _restoreAccountScroll(
        page == SettingsPage.accounts ? _accountsOverviewOffset : 0,
      );
    }
    final router = GoRouter.maybeOf(context);
    if (router == null) {
      return;
    }
    final uri = GoRouterState.of(context).uri;
    if (uri.path != '/settings') {
      return;
    }
    final routePage = uri.queryParameters['page'];
    if (routePage == settingsPageRouteValue(page)) {
      return;
    }
    unawaited(
      router.replace(
        uri
            .replace(
              queryParameters: {
                ...(Map.of(uri.queryParameters)..remove('accountDetail')),
                'page': settingsPageRouteValue(page),
              },
            )
            .toString(),
      ),
    );
  }

  void _abandonAccountAuthorization() {
    _accountNavigationGeneration++;
    _connection.cancelAll();
    for (final id in _busyContactAccountIds) {
      _contactOperationsController?.cancelEnrollment(id);
    }
  }

  void _openAccountDetails(String id, {bool contactsOnly = false}) {
    if (_page == SettingsPage.accounts &&
        _accountDetails == null &&
        _contentScroll.hasClients) {
      _accountsOverviewOffset = _contentScroll.offset;
    }
    _abandonAccountAuthorization();
    _originatingAccountEntry = '${contactsOnly ? 'contacts' : 'account'}:$id';
    setState(() {
      _page = SettingsPage.accounts;
      _accountView = AccountSettingsView.overview;
      _accountDetails = (id: id, contactsOnly: contactsOnly);
    });
    _restoreAccountScroll(0, focus: _headerBackFocus);
  }

  void _showAccountsOverview() {
    _abandonAccountAuthorization();
    setState(() => _accountDetails = null);
    _restoreAccountScroll(
      _accountsOverviewOffset,
      focus: _accountEntryFocus[_originatingAccountEntry],
    );
  }

  void _returnAfterAccountDisappeared(String id) {
    final generation = _accountNavigationGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          generation != _accountNavigationGeneration ||
          _accountDetails?.id != id) {
        return;
      }
      final remaining =
          (ref.read(accountManagementStreamProvider).valueOrNull ??
                  const <AccountEntity>[])
              .where((a) => a.id != id)
              .toList();
      final contacts =
          ref.read(busyMaxContactAccountsProvider).valueOrNull ??
          const <ContactAccount>[];
      final independent =
          ref.read(independentContactAccountIdsProvider).valueOrNull ??
          const <String>{};
      final contact = contacts
          .where((c) => c.id != id && independent.contains(c.id))
          .firstOrNull;
      _originatingAccountEntry = remaining.isNotEmpty
          ? 'account:${remaining.first.id}'
          : contact != null
          ? 'contacts:${contact.id}'
          : 'add-account';
      _showAccountsOverview();
    });
  }

  void _restoreAccountScroll(double offset, {FocusNode? focus}) {
    final generation = _accountNavigationGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _accountNavigationGeneration) return;
      if (_contentScroll.hasClients) {
        _contentScroll.jumpTo(
          offset.clamp(0, _contentScroll.position.maxScrollExtent).toDouble(),
        );
      }
      if (focus?.context != null) focus!.requestFocus();
    });
  }

  void _showConnectionSyncFailure(String accountId, Object error) {
    if (mounted &&
        _page == SettingsPage.accounts &&
        (_accountDetails == null || _accountDetails?.id == accountId)) {
      _showMessage(
        context,
        context.l10n.syncFailed(
          AccountSettingsFeedback.fromError(context.l10n, error).message,
        ),
      );
    }
  }

  Future<void> _removeAccount(
    BuildContext context,
    WidgetRef ref,
    AccountEntity account,
  ) async {
    if (_removingAccountIds.contains(account.id)) {
      return;
    }

    final options = await showBusyMaxAccountRemovalDialog(
      context,
      accountLabel: accountIdentityLabel(context, account),
      revokeNextcloudAppPassword: account.provider == BusyProvider.nextcloud,
      canRevokeGoogleAuthorization:
          account.provider == BusyProvider.google && account.isSignedIn,
    );
    if (!context.mounted || options == null) {
      return;
    }

    setState(() => _removingAccountIds.add(account.id));
    try {
      final scheduleSettings = ref.read(appSettingsControllerProvider.notifier);
      final outcome = await removeBusyMaxAccount(
        accountId: account.id,
        provider: account.provider,
        revokeGoogleAuthorization: options.revokeGoogleAuthorization,
        auth: () => ref.read(authRepositoryProvider),
        dav: () => ref.read(davAccountOnboardingServiceProvider),
        resetScheduleVisibility: () => scheduleSettings
            .setAccountVisibleInSchedule(accountId: account.id, visible: true),
      );
      if (context.mounted) {
        final presenting =
            _page == SettingsPage.accounts &&
            (_accountDetails == null || _accountDetails?.id == account.id);
        final warning = localizedAccountRemovalWarning(context.l10n, outcome);
        if (presenting && warning != null) _showMessage(context, warning);
        await _afterAccountRemoved(context, ref, account.id);
        if (mounted && _accountDetails?.id == account.id) {
          _returnAfterAccountDisappeared(account.id);
        }
      }
    } on Object catch (error) {
      _settingsLogger.warning('Account removal failed: $error');
      if (context.mounted &&
          _page == SettingsPage.accounts &&
          (_accountDetails == null || _accountDetails?.id == account.id)) {
        _showMessage(
          context,
          localizedAccountRemovalError(context.l10n, error),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _removingAccountIds.remove(account.id));
      }
    }
  }

  Future<void> _forceFullResync(BuildContext context, WidgetRef ref) async {
    await ref.read(manualSyncRunnerProvider)(
      allSyncScope,
      strategy: SyncStrategy.fullRecovery,
    );
  }

  Future<void> _refreshCollections(AccountEntity account) async {
    final navigationGeneration = _accountNavigationGeneration;
    try {
      var current = await ref
          .read(accountsRepositoryProvider)
          .accountById(account.id);
      final requiresRevalidation =
          (current?.provider == BusyProvider.nextcloud ||
              current?.provider == BusyProvider.caldav) &&
          (current?.connectionState ==
                  AccountConnectionState.permissionChanged ||
              current?.connectionState ==
                  AccountConnectionState.unsupportedServerProfile);
      if (requiresRevalidation) {
        await ref
            .read(davAccountOnboardingServiceProvider)
            .revalidateAccount(account.id);
        if (!mounted) return;
        current = await ref
            .read(accountsRepositoryProvider)
            .accountById(account.id);
      }
      if (current?.isSyncEligible != true) {
        if (current?.needsReconnect == true && mounted) {
          _showMessage(
            context,
            context.l10n.syncFailed(accountReconnectRequiredSyncMessage),
          );
        }
        return;
      }
      if (mounted && navigationGeneration == _accountNavigationGeneration) {
        if (requiresRevalidation) {
          await ref.read(manualSyncRunnerProvider)(
            accountSyncScope(account.id),
            strategy: SyncStrategy.fullRecovery,
          );
          return;
        }
        await refreshFromLinux(
          context,
          ref,
          accountSyncScope(account.id),
          inspectFailure: false,
        );
      }
    } on Object catch (error) {
      if (mounted && navigationGeneration == _accountNavigationGeneration) {
        _showMessage(
          context,
          context.l10n.syncFailed(
            AccountSettingsFeedback.fromError(context.l10n, error).message,
          ),
        );
      }
    }
  }

  Future<void> _manageCalendarSharing(
    AccountEntity account,
    List<CalendarSourceEntity> sources,
  ) async {
    final eligible = [
      for (final source in sources)
        if (source.accountId == account.id &&
            CloudCalendarSharingService.canManageSource(source))
          source,
    ];
    await showBusyMaxModalDialog<void>(
      context,
      builder: (_) => BusyMaxDialogShell(
        title: context.l10n.manageCalendarSharing,
        maxWidth: 580,
        actions: [
          BusyMaxPushButton.suggested(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.close),
          ),
        ],
        children: [CloudCalendarSharingContent(sources: eligible)],
      ),
    );
  }

  Future<void> _setCalendarProviderVisibility(
    CalendarSourceEntity source,
    bool visible,
  ) async {
    try {
      await ref
          .read(calendarRepositoryProvider)
          .setSourceProviderHidden(source.id, !visible);
      ref
          .read(
            pendingCalendarMutationSyncRequesterForAccountProvider(
              source.accountId,
            ),
          )
          .request();
    } on Object catch (error) {
      _settingsLogger.warning('Calendar provider visibility failed: $error');
      if (mounted) {
        _showMessage(
          context,
          context.l10n.calendarUpdateFailed(
            AccountSettingsFeedback.fromError(context.l10n, error).message,
          ),
        );
      }
    }
  }

  Future<void> _resolveConflict(
    DavConflictEntity conflict,
    DavConflictResolution resolution,
  ) async {
    final needsConsent =
        resolution == DavConflictResolution.duplicateLocal &&
        conflict.duplicationRequiresSchedulingConsent;
    if (needsConsent) {
      final allowed = await showBusyMaxConfirm(
        context,
        title: context.l10n.duplicateLocalItem,
        message: context.l10n.caldavConflictDuplicationSchedulingWarning,
        confirmLabel: context.l10n.duplicateLocalItem,
      );
      if (!allowed || !mounted) return;
    }
    try {
      await ref
          .read(davConflictResolutionServiceProvider)
          .resolve(conflict.id, resolution, allowScheduling: needsConsent);
      await ref.read(signedInSyncRunnerProvider)(conflict.accountId, false);
    } on Object catch (error) {
      _settingsLogger.warning('DAV conflict resolution failed: $error');
      if (mounted) {
        _showMessage(context, context.l10n.conflictResolutionFailed);
      }
    }
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _SettingsSidebar extends StatelessWidget {
  const _SettingsSidebar({required this.selected, required this.onSelected});

  final SettingsPage selected;
  final ValueChanged<SettingsPage> onSelected;

  @override
  Widget build(BuildContext context) {
    return BusyMaxSidebarSurface(
      showEndBorder: false,
      child: BusyMaxSidebarNavigation(
        children: [
          for (final page in SettingsPage.values)
            BusyMaxSidebarNavigationTile(
              key: ValueKey('settings-navigation-${page.name}'),
              selected: page == selected,
              leading: Icon(_settingsPageIcon(page)),
              title: Text(_settingsPageLabel(context, page)),
              onTap: () => onSelected(page),
            ),
        ],
      ),
    );
  }
}

class _SettingsPageSelector extends StatelessWidget {
  const _SettingsPageSelector({
    required this.selected,
    required this.onSelected,
  });

  final SettingsPage selected;
  final ValueChanged<SettingsPage> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('settings-page-selector'),
      width: double.infinity,
      child: BusyMaxMenuButton<SettingsPage>(
        tooltip: _settingsPageLabel(context, selected),
        entries: [
          for (final page in SettingsPage.values)
            BusyMaxMenuEntry(
              value: page,
              label: _settingsPageLabel(context, page),
              icon: _settingsPageIcon(page),
              role: BusyMaxMenuEntryRole.radio,
              selected: page == selected,
            ),
        ],
        onSelected: onSelected,
        triggerBuilder: (context, trigger) {
          return trigger.anchor(
            child: Semantics(
              expanded: trigger.isOpen,
              child: BusyMaxPushButton.standard(
                onPressed: trigger.onPressed,
                focusNode: trigger.focusNode,
                child: Row(
                  children: [
                    Icon(_settingsPageIcon(selected)),
                    const SizedBox(width: BusyMaxSpacing.sm),
                    Expanded(
                      child: Text(
                        _settingsPageLabel(context, selected),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(YaruIcons.pan_down),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SettingsHeader extends StatelessWidget {
  const _SettingsHeader({
    required this.title,
    required this.backFocusNode,
    required this.onBack,
    required this.onMenuSelected,
  });

  final String title;
  final FocusNode backFocusNode;
  final VoidCallback onBack;
  final ValueChanged<ScheduleToolbarMenuAction> onMenuSelected;

  @override
  Widget build(BuildContext context) {
    return BusyMaxLinuxHeaderLayout(
      leading: BusyMaxLinuxHeaderControlGroup(
        children: [
          BusyMaxLinuxHeaderIconButton(
            key: const ValueKey('settings-header-back-button'),
            focusNode: backFocusNode,
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: BusyMaxLinuxHeaderIcon.back,
            onPressed: onBack,
          ),
        ],
      ),
      title: BusyMaxLinuxHeaderTitle(
        title,
        key: const ValueKey('settings-header-title'),
      ),
      trailing: BusyMaxLinuxHeaderControlGroup(
        children: [
          BusyMaxMainMenuButton(
            settingsSelected: true,
            onSelected: onMenuSelected,
          ),
        ],
      ),
    );
  }
}

String _settingsAccountLabel(List<AccountEntity> accounts, String accountId) {
  for (final account in accounts) {
    if (account.id == accountId) return account.displayLabel;
  }
  return accountId;
}

bool _canCreateTasksInList(
  WidgetRef ref,
  List<AccountEntity> accounts,
  TaskListEntity list,
) {
  for (final account in accounts) {
    if (account.id != list.accountId || !account.isTaskCapable) continue;
    if (account.provider == BusyProvider.nextcloud ||
        account.provider == BusyProvider.caldav) {
      return ref
              .watch(
                davTaskCollectionCapabilitiesProvider((
                  accountId: list.accountId,
                  taskListId: list.id,
                )),
              )
              .valueOrNull
              ?.canCreateTasks ==
          true;
    }
    return adapterDefaultTaskCapabilities(account.provider).canCreateTasks;
  }
  return false;
}

enum SettingsPage {
  system,
  accounts,
  schedule,
  notifications,
  privacy,
  diagnostics,
}

SettingsPage settingsPageFromRouteValue(String? value) {
  return switch (value) {
    'accounts' => SettingsPage.accounts,
    'schedule' => SettingsPage.schedule,
    'system' => SettingsPage.system,
    'notifications' => SettingsPage.notifications,
    'privacy' => SettingsPage.privacy,
    'diagnostics' => SettingsPage.diagnostics,
    _ => SettingsPage.system,
  };
}

String settingsPageRouteValue(SettingsPage page) => page.name;

String _settingsPageLabel(BuildContext context, SettingsPage page) {
  final l10n = context.l10n;
  return switch (page) {
    SettingsPage.accounts => l10n.accountsAndSubscriptions,
    SettingsPage.schedule => l10n.scheduleSettings,
    SettingsPage.system => l10n.settingsSystem,
    SettingsPage.notifications => l10n.notifications,
    SettingsPage.privacy => l10n.privacy,
    SettingsPage.diagnostics => l10n.diagnostics,
  };
}

IconData _settingsPageIcon(SettingsPage page) {
  return switch (page) {
    SettingsPage.accounts => YaruIcons.user,
    SettingsPage.schedule => YaruIcons.calendar_day,
    SettingsPage.system => YaruIcons.desktop,
    SettingsPage.notifications => YaruIcons.bell,
    SettingsPage.privacy => YaruIcons.shield_warning,
    SettingsPage.diagnostics => YaruIcons.monitor,
  };
}

List<int> _scheduleDayStartValues(AppSettings settings) {
  return [
    for (var minute = 0; minute < 24 * 60; minute += 60)
      if (minute < settings.scheduleDayEndMinute) minute,
  ];
}

List<int> _scheduleDayEndValues(AppSettings settings) {
  return [
    for (var minute = 60; minute <= 24 * 60; minute += 60)
      if (minute > settings.scheduleDayStartMinute) minute,
  ];
}

String _timeOfDayLabel(BuildContext context, int minute) =>
    formatScheduleBoundary(context, minute);

Future<void> _afterAccountRemoved(
  BuildContext context,
  WidgetRef ref,
  String removedAccountId,
) async {
  final accounts = await ref
      .read(accountsRepositoryProvider)
      .listVisibleAccounts();
  final remaining = accounts
      .where((account) => account.id != removedAccountId)
      .toList();

  if (remaining.isEmpty) {
    ref.read(selectedAccountIdProvider.notifier).state = null;
    await ref.read(authSessionControllerProvider.notifier).load();
    return;
  }

  final selected = ref.read(selectedAccountIdProvider);
  if (selected == removedAccountId || !remaining.any((a) => a.id == selected)) {
    ref.read(selectedAccountIdProvider.notifier).state = remaining.first.id;
  }
  await ref.read(authSessionControllerProvider.notifier).load();
}

List<AccountEntity> _selectedAccountFirst(
  List<AccountEntity> accounts,
  String? selectedAccountId,
) {
  return [
    ...accounts.where((account) => account.id == selectedAccountId),
    ...accounts.where((account) => account.id != selectedAccountId),
  ];
}

String _themeModeLabel(
  BuildContext context,
  BusyMaxThemeModePreference preference,
) {
  final l10n = context.l10n;
  return switch (preference) {
    BusyMaxThemeModePreference.system => l10n.themeSystem,
    BusyMaxThemeModePreference.light => l10n.themeLight,
    BusyMaxThemeModePreference.dark => l10n.themeDark,
  };
}

String _notificationDetailLabel(
  BuildContext context,
  NotificationDetailLevel level,
) {
  final l10n = context.l10n;
  return switch (level) {
    NotificationDetailLevel.private => l10n.notificationDetailPrivate,
    NotificationDetailLevel.normal => l10n.notificationDetailNormal,
  };
}
