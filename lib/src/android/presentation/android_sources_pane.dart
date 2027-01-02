import 'dart:async';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_bootstrap.dart';
import '../../app/common/busymax_design_values.dart';
import '../../db/app_database.dart' show DavCollection;
import '../../features/accounts/data/accounts_repository.dart';
import '../../features/accounts/domain/account_collection_creation_capabilities.dart';
import '../../features/calendar/data/calendar_repository.dart';
import '../../features/connectivity/network_connectivity_service.dart';
import '../../features/sync/sync_request.dart';
import '../../features/task_lists/data/task_lists_repository.dart';
import '../../journal/presentation/journal_pane.dart';
import '../../l10n/l10n.dart';
import '../../providers/busy_provider.dart';
import '../../schedule/schedule_item.dart';
import '../../ui/common/schedule/schedule_item_style.dart';
import '../../schedule/schedule_sidebar_order.dart';
import '../../schedule/schedule_sidebar_sources.dart';
import '../../schedule/schedule_sidebar_visibility_icon.dart';
import '../../schedule/schedule_source_visibility.dart';
import '../../schedule/schedule_view_mode.dart';
import '../../ui/common/schedule/mini_calendar.dart';
import '../android_local_network_access.dart';
import 'android_schedule_format.dart';
import 'android_nextcloud_collection_screen.dart';
import 'android_settings_screen.dart';
import 'android_sync_feedback.dart';
import 'android_subscription_flow.dart';

class AndroidSourcesPane extends ConsumerStatefulWidget {
  const AndroidSourcesPane({
    super.key,
    required this.selectedDate,
    required this.onNavigate,
    required this.onJournalAction,
    this.filters,
    this.compact = false,
  });
  final bool compact;
  final Widget? filters;
  final DateTime selectedDate;
  final void Function(DateTime, ScheduleViewMode) onNavigate;
  final Future<void> Function(JournalPaneAction, String?, String)
  onJournalAction;

  @override
  ConsumerState<AndroidSourcesPane> createState() => _AndroidSourcesPaneState();
}

class _AndroidSourcesPaneState extends ConsumerState<AndroidSourcesPane> {
  DateTime? _month;
  final _accountDisclosures = <String, ExpansibleController>{};
  final _creatingCalendarAccounts = <String>{};
  final _creatingTaskListAccounts = <String>{};
  @override
  void dispose() {
    for (final controller in _accountDisclosures.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AndroidSourcesPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedDate.year != widget.selectedDate.year ||
        oldWidget.selectedDate.month != widget.selectedDate.month) {
      _month = DateTime(widget.selectedDate.year, widget.selectedDate.month);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(sidebarOrderRegistrationProvider);
    final settings = ref.watch(appSettingsControllerProvider);
    final accounts = ref.watch(accountsStreamProvider);
    final orderedAccounts = settings.sidebarOrder.apply(
      SidebarOrderSection.accounts,
      accounts.valueOrNull ?? const <AccountEntity>[],
      (a) => a.id,
    );
    final authAccounts = orderedAccounts
        .where((account) => !account.isSubscription)
        .toList();
    final subscriptionAccounts = orderedAccounts
        .where((account) => account.isSubscription)
        .toList();
    final subscriptionsState = ref.watch(sidebarSubscriptionSourcesProvider);
    final subscriptions = settings.sidebarOrder.apply(
      SidebarOrderSection.subscriptions,
      calendarSourcesShownInSidebar(subscriptionsState.valueOrNull ?? const []),
      (source) => source.id,
    );
    final month =
        _month ?? DateTime(widget.selectedDate.year, widget.selectedDate.month);
    final monthItems =
        ref
            .watch(
              scheduleMiniCalendarItemsProvider((
                month: month,
                firstWeekday: androidFirstWeekday(context),
              )),
            )
            .valueOrNull ??
        const <ScheduleItem>[];
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: widget.compact
                  ? constraints.maxHeight * .52
                  : constraints.maxHeight - 220,
            ),
            child: SingleChildScrollView(
              child: MiniCalendar(
                selectedDate: widget.selectedDate,
                firstWeekday: androidFirstWeekday(context),
                items: monthItems,
                onDisplayedMonthChanged: (date) =>
                    setState(() => _month = date),
                onSelected: (date) =>
                    widget.onNavigate(date, ScheduleViewMode.day),
                onMonthSelected: (date) =>
                    widget.onNavigate(date, ScheduleViewMode.month),
                onYearSelected: (date) =>
                    widget.onNavigate(date, ScheduleViewMode.year),
                onWeekSelected: (date) =>
                    widget.onNavigate(date, ScheduleViewMode.week),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(
                BusyMaxDimensions.sidebarRowInset,
                0,
                BusyMaxDimensions.sidebarRowInset,
                BusyMaxSpacing.xLarge,
              ),
              children: [
                ?widget.filters,
                if (accounts.isLoading) const LinearProgressIndicator(),
                if (accounts.hasError)
                  ListTile(title: Text(context.l10n.scheduleUnavailable)),
                _sectionHeader(authAccounts),
                for (final account in authAccounts)
                  _account(account, authAccounts),
                _sectionHeader(
                  subscriptionAccounts,
                  subscriptions: subscriptions,
                ),
                if (settings.subscribedCalendarsExpanded) ...[
                  if (subscriptionsState.isLoading)
                    const LinearProgressIndicator(),
                  for (final source in subscriptions)
                    _calendarSource(
                      source,
                      SidebarOrderSection.subscriptions,
                      subscriptions.map((source) => source.id).toList(),
                      address: subscriptionAccounts
                          .where((account) => account.id == source.accountId)
                          .map(scheduleAccountSecondaryLabel)
                          .firstOrNull,
                    ),
                ],
                if (accounts.hasValue &&
                    !accounts.isLoading &&
                    !accounts.hasError &&
                    authAccounts.isEmpty)
                  ListTile(
                    leading: const Icon(Icons.person_add_outlined),
                    title: Text(context.l10n.addAccount),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => const AndroidSettingsScreen(
                          category: AndroidSettingsCategory.accounts,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(
    List<AccountEntity> accounts, {
    List<CalendarSourceEntity>? subscriptions,
  }) {
    final l10n = context.l10n;
    final settings = ref.watch(appSettingsControllerProvider);
    final activity = ref.watch(accountSyncActivityProvider);
    final subscription = subscriptions != null;
    final expanded = settings.subscribedCalendarsExpanded;
    final label = subscription ? l10n.subscribedCalendars : l10n.accounts;
    final eligible = accounts.where(
      (account) =>
          account.isSyncEligible &&
          !activity.busy(accountSyncScope(account.id)),
    );
    final selections =
        subscriptions?.map(
          (source) =>
              source.selected &&
              settings.isAccountVisibleInSchedule(source.accountId),
        ) ??
        accounts.map(
          (account) => settings.isAccountVisibleInSchedule(account.id),
        );
    return ListTile(
      leading: subscription
          ? CircleAvatar(
              radius: 10,
              backgroundColor: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest,
              child: Text(scheduleAccountProviderLetter(BusyProvider.webCal)),
            )
          : null,
      title: Semantics(
        header: true,
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      contentPadding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (subscription)
            Semantics(
              expanded: expanded,
              child: IconButton(
                tooltip: expanded
                    ? MaterialLocalizations.of(context).expandedIconTapHint
                    : MaterialLocalizations.of(context).collapsedIconTapHint,
                icon: Icon(expanded ? Icons.expand_more : Icons.chevron_right),
                onPressed: () => ref
                    .read(appSettingsControllerProvider.notifier)
                    .setSubscribedCalendarsExpanded(!expanded),
              ),
            ),
          PopupMenuButton<String>(
            key: ValueKey(
              subscription
                  ? 'android-subscriptions-options'
                  : 'android-accounts-options',
            ),
            tooltip: l10n.options,
            icon: const Icon(Icons.more_vert),
            itemBuilder: (context) => [
              _androidAccountMenuItem(
                'add',
                '${subscription ? l10n.subscribeToCalendar : l10n.addAccount}…',
                const Icon(Icons.add),
              ),
              _androidAccountMenuItem(
                'refresh',
                l10n.refreshAll,
                const Icon(Icons.refresh),
                enabled: eligible.isNotEmpty,
              ),
              _androidAccountMenuItem(
                'show',
                l10n.showAllSources,
                const Icon(Icons.visibility_outlined),
                enabled: selections.any((selected) => !selected),
              ),
              _androidAccountMenuItem(
                'hide',
                l10n.hideAllSources,
                const Icon(Icons.visibility_off_outlined),
                enabled: selections.any((selected) => selected),
              ),
              _androidAccountMenuItem(
                'settings',
                l10n.settings,
                const Icon(Icons.settings_outlined),
              ),
            ],
            onSelected: (action) async {
              switch (action) {
                case 'add':
                  if (subscription) {
                    await showAndroidSubscriptionFlow(context, ref);
                  } else {
                    await Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => const AndroidSettingsScreen(
                          chooseAccountProvider: true,
                        ),
                      ),
                    );
                  }
                case 'refresh':
                  for (final account in eligible) {
                    if (!mounted) return;
                    if (account.provider.isDav &&
                        !await ensureAndroidLocalNetworkAccess(
                          context,
                          account.authority,
                        )) {
                      continue;
                    }
                    if (!mounted) return;
                    await refreshFromAndroid(
                      context,
                      ref,
                      accountSyncScope(account.id),
                    );
                  }
                case 'show' || 'hide':
                  final visible = action == 'show';
                  if (subscriptions != null) {
                    await ref.read(setSubscriptionVisibilityProvider)(
                      subscriptions.map(
                        (source) =>
                            (sourceId: source.id, accountId: source.accountId),
                      ),
                      visible: visible,
                    );
                  } else {
                    await ref
                        .read(appSettingsControllerProvider.notifier)
                        .setAccountsVisibleInSchedule(
                          accounts.map((account) => account.id),
                          visible: visible,
                        );
                  }
                case 'settings':
                  await Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => AndroidSettingsScreen(
                        category: AndroidSettingsCategory.accounts,
                        subscriptionsOnly: subscription,
                      ),
                    ),
                  );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _account(AccountEntity account, List<AccountEntity> accounts) {
    final settings = ref.watch(appSettingsControllerProvider);
    final sourcesState = ref.watch(sidebarCalendarSourcesProvider(account.id));
    final listsState = ref.watch(
      scheduleTaskListsForAccountProvider(account.id),
    );
    final sources = settings.sidebarOrder.apply(
      SidebarOrderSection.calendars,
      calendarSourcesShownInSidebar(
        sourcesState.valueOrNull ?? const <CalendarSourceEntity>[],
        accountId: account.id,
      ),
      (s) => s.id,
      accountId: account.id,
    );
    final lists = settings.sidebarOrder.apply(
      SidebarOrderSection.taskLists,
      (listsState.valueOrNull ?? const <TaskListEntity>[]).where(
        (list) => !list.pendingDelete,
      ),
      (l) => l.id,
      accountId: account.id,
    );
    final journals = settings.sidebarOrder.apply(
      SidebarOrderSection.journals,
      (ref.watch(scheduleJournalSourcesProvider).valueOrNull ?? const []).where(
        (source) => source.accountId == account.id,
      ),
      (source) => source.id,
      accountId: account.id,
    );
    final mixed = mixedDavSidebarCollections(
      collections:
          (ref.watch(davCollectionsStreamProvider).valueOrNull ?? const [])
              .where((collection) => collection.accountId == account.id),
      calendars: sources,
      taskLists: lists,
      journals: journals,
      settings: settings,
    );
    final calendarIds = sources.map((source) => source.id).toList();
    final taskIds = lists.map((list) => list.id).toList();
    final journalIds = journals.map((journal) => journal.id).toList();
    final disclosure = _accountDisclosures.putIfAbsent(
      account.id,
      ExpansibleController.new,
    );
    final networkAvailability =
        ref.watch(networkAvailabilityProvider).valueOrNull ??
        ref.read(networkConnectivityMonitorProvider).availability;
    final capabilities = AccountCollectionCreationCapabilities.resolve(
      account: account,
      networkAvailability: networkAvailability,
      calendarCreationRunning: _creatingCalendarAccounts.contains(account.id),
      taskListCreationRunning: _creatingTaskListAccounts.contains(account.id),
    );
    final invitations = account.provider == BusyProvider.nextcloud
        ? ref
                  .watch(nextcloudPendingInvitationCountProvider(account.id))
                  .valueOrNull ??
              0
        : 0;
    final secondaryLabel = scheduleAccountSecondaryLabel(account);
    final subtitle = [
      if (secondaryLabel != null) secondaryLabel,
      if (invitations > 0)
        '${context.l10n.nextcloudFederationInvitations} ($invitations)',
    ].join('\n');
    final visibility = ScheduleAccountVisibility.fromSources(
      accountId: account.id,
      settings: settings,
      calendars: account.calendarsEnabled
          ? sources
          : const <CalendarSourceEntity>[],
      taskLists: lists,
      journals: journals,
    );
    final visible = visibility != ScheduleAccountVisibility.hidden;
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    final tile = ExpansionTile(
      key: ValueKey(('schedule-account', account.id)),
      controller: disclosure,
      initiallyExpanded: !settings.collapsedScheduleAccounts.contains(
        account.id,
      ),
      onExpansionChanged: (expanded) => unawaited(
        ref
            .read(appSettingsControllerProvider.notifier)
            .setAccountExpandedInSchedule(account.id, expanded),
      ),
      maintainState: false,
      tilePadding: EdgeInsets.zero,
      leading: ScheduleSidebarVisibilityIcon(
        key: ValueKey(('account-visibility', account.id)),
        scope: accountSyncScope(account.id),
        label: '${account.provider.displayName}, ${account.displayLabel}',
        actionLabel: scheduleAccountVisibilityAction(context, visibility),
        visible: visible,
        accountVisibility: visibility,
        color: color,
        buttonBuilder: _androidSidebarVisibilityButton,
        warningIcon: Icons.warning_amber_rounded,
        ringSize: 24,
        icon: Icon(
          account.provider == BusyProvider.google
              ? Icons.g_mobiledata
              : account.provider == BusyProvider.microsoft
              ? Icons.window
              : Icons.cloud_outlined,
          color: color,
          size: 18,
        ),
        onPressed: () => unawaited(
          ref
              .read(appSettingsControllerProvider.notifier)
              .setAccountVisibleInSchedule(
                accountId: account.id,
                visible: !visible,
              ),
        ),
      ),
      title: Text(
        account.displayLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: subtitle.isEmpty
          ? null
          : Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListenableBuilder(
            listenable: disclosure,
            builder: (context, _) => IconButton(
              key: ValueKey(('account-collapse', account.id)),
              style: _androidSidebarTrailingStyle,
              tooltip: disclosure.isExpanded
                  ? MaterialLocalizations.of(context).expandedIconTapHint
                  : MaterialLocalizations.of(context).collapsedIconTapHint,
              icon: _androidSidebarActionIcon(
                Icon(
                  disclosure.isExpanded
                      ? Icons.expand_more
                      : Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left
                      : Icons.chevron_right,
                ),
              ),
              onPressed: disclosure.toggle,
            ),
          ),
          const SizedBox(width: BusyMaxSpacing.xSmall),
          PopupMenuButton<String>(
            key: ValueKey(('account-collection-options', account.id)),
            style: _androidSidebarTrailingStyle,
            icon: _androidSidebarActionIcon(Icon(Icons.adaptive.more)),
            tooltip: context.l10n.options,
            onSelected: (action) async {
              if (action == 'refresh') {
                if (account.provider.isDav &&
                    !await ensureAndroidLocalNetworkAccess(
                      context,
                      account.authority,
                    )) {
                  return;
                }
                if (mounted) {
                  await refreshFromAndroid(
                    context,
                    ref,
                    accountSyncScope(account.id),
                  );
                }
              } else if (action == 'calendar' || action == 'task-list') {
                final running = action == 'calendar'
                    ? _creatingCalendarAccounts
                    : _creatingTaskListAccounts;
                if (!running.add(account.id)) return;
                setState(() {});
                try {
                  await createAndroidAccountCollection(
                    context,
                    ref,
                    account,
                    calendar: action == 'calendar',
                  );
                } finally {
                  running.remove(account.id);
                  if (mounted) setState(() {});
                }
              } else if (action == 'journal') {
                await widget.onJournalAction(
                  JournalPaneAction.createCollection,
                  null,
                  account.id,
                );
              } else if (action == 'settings') {
                await Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) =>
                        AndroidSettingsScreen(accountDetailId: account.id),
                  ),
                );
              } else if (action == 'trash') {
                if (context.mounted) {
                  await Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) =>
                          AndroidNextcloudTrashScreen(accountId: account.id),
                    ),
                  );
                }
              } else {
                await ref
                    .read(appSettingsControllerProvider.notifier)
                    .moveSidebarItem(
                      SidebarOrderSection.accounts,
                      account.id,
                      action == 'up' ? -1 : 1,
                      accounts.map((a) => a.id),
                    );
              }
            },
            itemBuilder: (_) => [
              if (account.provider != BusyProvider.google &&
                  capabilities.supportsCalendarCreation)
                _androidAccountMenuItem(
                  'calendar',
                  context.l10n.newCalendar,
                  const SizedBox.square(
                    dimension: 24,
                    child: Stack(
                      alignment: AlignmentDirectional.topStart,
                      children: [
                        Icon(Icons.calendar_today_outlined, size: 18),
                        PositionedDirectional(
                          end: 0,
                          bottom: 0,
                          child: Icon(Icons.add, size: 13),
                        ),
                      ],
                    ),
                  ),
                  enabled: capabilities.calendarActionEnabled,
                ),
              if (account.provider != BusyProvider.google &&
                  capabilities.supportsTaskListCreation)
                _androidAccountMenuItem(
                  'task-list',
                  context.l10n.newTaskList,
                  const Icon(Icons.playlist_add),
                  enabled: capabilities.taskListActionEnabled,
                ),
              if (capabilities.supportsJournalCreation)
                _androidAccountMenuItem(
                  'journal',
                  context.l10n.newJournalSource,
                  const Icon(Icons.book_outlined),
                  enabled: capabilities.journalActionEnabled,
                ),
              if (capabilities.supportsCalendarCreation ||
                  capabilities.supportsTaskListCreation ||
                  (capabilities.supportsJournalCreation))
                const PopupMenuDivider(),
              if (account.provider != BusyProvider.google)
                _androidAccountMenuItem(
                  'refresh',
                  context.l10n.refreshAccount,
                  const Icon(Icons.refresh),
                ),
              _androidAccountMenuItem(
                'settings',
                context.l10n.scheduleAccountSettings,
                const Icon(Icons.settings_outlined),
              ),
              if (account.provider == BusyProvider.nextcloud)
                _androidAccountMenuItem(
                  'trash',
                  context.l10n.nextcloudTrash,
                  const Icon(Icons.delete_outline),
                  enabled: networkAvailability != NetworkAvailability.offline,
                ),
              const PopupMenuDivider(),
              _androidAccountMenuItem(
                'up',
                context.l10n.moveUp,
                const Icon(Icons.arrow_upward),
                enabled: accounts.indexOf(account) > 0,
              ),
              _androidAccountMenuItem(
                'down',
                context.l10n.moveDown,
                const Icon(Icons.arrow_downward),
                enabled: accounts.indexOf(account) < accounts.length - 1,
              ),
            ],
          ),
        ],
      ),
      children: [
        if (sourcesState.isLoading || listsState.isLoading)
          const LinearProgressIndicator(),
        if (sourcesState.hasError || listsState.hasError)
          ListTile(
            title: Text(context.l10n.scheduleUnavailable),
            subtitle: Text('${sourcesState.error ?? listsState.error}'),
          ),
        if (!account.calendarsEnabled)
          ListTile(
            title: Text('${context.l10n.calendars} · ${context.l10n.off}'),
          ),
        if (account.calendarsEnabled &&
            sources.isEmpty &&
            !mixed.values.any((group) => group.collection.supportsEvents) &&
            !sourcesState.isLoading &&
            !sourcesState.hasError)
          ListTile(title: Text(context.l10n.noCalendarsSynced)),
        for (final source in sources)
          if (mixed[source.davCollectionId] case final group?)
            if (group.section == SidebarOrderSection.calendars)
              _mixedCollection(account, group, calendarIds)
            else
              const SizedBox.shrink()
          else
            _calendarSource(
              source,
              SidebarOrderSection.calendars,
              calendarIds,
              accountId: account.id,
            ),
        for (final list in lists)
          if (mixed[list.davCollectionId] case final group?)
            if (group.section == SidebarOrderSection.taskLists)
              _mixedCollection(account, group, taskIds)
            else
              const SizedBox.shrink()
          else
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: _taskListVisibility(list),
              title: Text(
                list.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: account.provider == BusyProvider.google
                  ? null
                  : _orderMenu(
                      SidebarOrderSection.taskLists,
                      list.id,
                      taskIds,
                      account.id,
                      (extra) => showAndroidTaskListActions(
                        context,
                        ref,
                        list,
                        accounts,
                        extraActions: extra,
                      ),
                    ),
            ),
        for (final journal in journals)
          if (mixed[journal.id] case final group?)
            if (group.section == SidebarOrderSection.journals)
              _mixedCollection(account, group, journalIds)
            else
              const SizedBox.shrink()
          else
            _journalSource(journal, account, journalIds),
        for (final group in mixed.values)
          if (group.section == SidebarOrderSection.journals &&
              !journalIds.contains(group.itemId))
            _mixedCollection(account, group, const []),
      ],
    );
    return ListTileTheme.merge(
      horizontalTitleGap: BusyMaxSpacing.small,
      child: tile,
    );
  }

  Widget _mixedCollection(
    AccountEntity account,
    DavSidebarCollection group,
    List<String> siblings,
  ) {
    final collection = group.collection;
    final scope = davCollectionSyncScope(account.id, collection.id);
    final settings = ref.watch(appSettingsControllerProvider);
    final accountVisible = settings.isAccountVisibleInSchedule(account.id);
    final visible = accountVisible && group.visible;
    final l10n = context.l10n;
    final color = ScheduleItemStyle.sourceColor(
      collection.id,
      collection.color,
      Theme.of(context).brightness,
    );
    Future<void> openSettings() => account.provider == BusyProvider.nextcloud
        ? Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => AndroidNextcloudCollectionScreen(
                accountId: account.id,
                collectionId: collection.id,
              ),
            ),
          )
        : showAndroidDavCollectionSelection(context, ref, collection.id);
    return ListTile(
      key: ValueKey(('schedule-collection', collection.id)),
      contentPadding: EdgeInsets.zero,
      leading: ScheduleSidebarVisibilityIcon(
        scope: scope,
        label: collection.name,
        actionLabel: scheduleCollectionVisibilityAction(
          context,
          calendar: false,
          accountVisible: accountVisible,
          visible: visible,
        ),
        visible: visible,
        color: color,
        buttonBuilder: _androidSidebarVisibilityButton,
        warningIcon: Icons.warning_amber_rounded,
        ringSize: 24,
        icon: Icon(Icons.folder_outlined, size: 18, color: color),
        onPressed: accountVisible
            ? () => unawaited(
                ref.read(setDavSidebarVisibilityProvider)(collection, !visible),
              )
            : null,
      ),
      title: Text(
        collection.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: _orderMenu(
        group.section,
        group.itemId,
        siblings,
        account.id,
        (extraActions) => showModalBottomSheet<void>(
          context: context,
          builder: (sheetContext) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                ListTile(
                  leading: const Icon(Icons.refresh),
                  title: Text(l10n.refreshCollection),
                  enabled:
                      account.isSyncEligible &&
                      !ref.read(accountSyncActivityProvider).busy(scope),
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    if (await ensureAndroidLocalNetworkAccess(
                          context,
                          account.authority,
                        ) &&
                        mounted) {
                      await refreshFromAndroid(context, ref, scope);
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.settings_outlined),
                  title: Text(l10n.nextcloudCollectionSettings),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    unawaited(openSettings());
                  },
                ),
                if (collection.capabilities.canAttemptCreateEvent ||
                    collection.capabilities.canAttemptCreateTask ||
                    collection.capabilities.canAttemptCreateJournal)
                  ListTile(
                    leading: const Icon(Icons.file_open_outlined),
                    title: Text('${l10n.importIcsFile}…'),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      unawaited(
                        showAndroidIcsImport(
                          context,
                          ref,
                          destinationId: collection.id,
                        ),
                      );
                    },
                  ),
                ...extraActions(sheetContext),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _journalSource(
    DavCollection journal,
    AccountEntity account,
    List<String> siblings,
  ) {
    final l10n = context.l10n;
    final settings = ref.watch(appSettingsControllerProvider);
    final visible =
        settings.isAccountVisibleInSchedule(account.id) &&
        journal.journalsSelected;
    final accountVisible = settings.isAccountVisibleInSchedule(account.id);
    final color = ScheduleItemStyle.sourceColor(
      journal.id,
      journal.color,
      Theme.of(context).brightness,
    );
    final scope = davCollectionSyncScope(account.id, journal.id);
    final collection = ref
        .watch(davCollectionsStreamProvider)
        .valueOrNull
        ?.where((row) => row.id == journal.id)
        .firstOrNull;
    return ListTile(
      key: ValueKey(('schedule-journal', journal.id)),
      contentPadding: EdgeInsets.zero,
      title: Text(
        journal.displayName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      leading: ScheduleSidebarVisibilityIcon(
        key: ValueKey(('journal-visibility', journal.id)),
        scope: scope,
        label: journal.displayName,
        actionLabel: visible ? l10n.hide : l10n.show,
        visible: visible,
        color: color,
        buttonBuilder: _androidSidebarVisibilityButton,
        warningIcon: Icons.warning_amber_rounded,
        ringSize: 24,
        icon: Icon(Icons.book_outlined, color: color, size: 18),
        onPressed: accountVisible
            ? () => unawaited(
                ref
                    .read(davSettingsRepositoryProvider)
                    .setJournalsSelected(journal.id, !visible),
              )
            : null,
      ),
      trailing: collection == null
          ? null
          : _orderMenu(
              SidebarOrderSection.journals,
              journal.id,
              siblings,
              account.id,
              (extra) => showAndroidJournalCollectionActions(
                context,
                ref,
                account,
                collection,
                extraActions: extra,
              ),
            ),
    );
  }

  Widget _taskListVisibility(TaskListEntity list) {
    final settings = ref.watch(appSettingsControllerProvider);
    final accountVisible = settings.isAccountVisibleInSchedule(list.accountId);
    final visible =
        accountVisible &&
        settings.isTaskListVisibleInSchedule(list.accountId, list.id);
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return ScheduleSidebarVisibilityIcon(
      key: ValueKey(('task-list-visibility', list.accountId, list.id)),
      scope: taskListSyncScope(list.accountId, list.id),
      label: list.title,
      actionLabel: scheduleCollectionVisibilityAction(
        context,
        calendar: false,
        accountVisible: accountVisible,
        visible: visible,
      ),
      visible: visible,
      color: color,
      buttonBuilder: _androidSidebarVisibilityButton,
      warningIcon: Icons.warning_amber_rounded,
      ringSize: 24,
      icon: Icon(Icons.checklist_outlined, color: color, size: 18),
      onPressed: accountVisible
          ? () => unawaited(
              ref
                  .read(appSettingsControllerProvider.notifier)
                  .setTaskListVisibleInSchedule(
                    accountId: list.accountId,
                    taskListId: list.id,
                    visible: !visible,
                  ),
            )
          : null,
    );
  }

  Widget _calendarSource(
    CalendarSourceEntity source,
    SidebarOrderSection section,
    List<String> siblings, {
    String? accountId,
    String? address,
  }) {
    final color = androidSourceColor(source, Theme.of(context).brightness);
    final isSubscription = source.provider == BusyProvider.webCal;
    final accountVisible = ref
        .watch(appSettingsControllerProvider)
        .isAccountVisibleInSchedule(source.accountId);
    final visible = accountVisible && source.selected;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      horizontalTitleGap: BusyMaxSpacing.small,
      leading: ScheduleSidebarVisibilityIcon(
        key: ValueKey(('calendar-visibility', source.id)),
        scope: calendarSyncScope(source.accountId, source.id),
        label: [
          source.summary,
          ?address,
          if (source.provider == BusyProvider.webCal)
            context.l10n.readOnlySharedCollection,
        ].join(', '),
        actionLabel: scheduleCollectionVisibilityAction(
          context,
          calendar: true,
          accountVisible: accountVisible || isSubscription,
          visible: visible,
        ),
        visible: visible,
        color: color,
        buttonBuilder: _androidSidebarVisibilityButton,
        warningIcon: Icons.warning_amber_rounded,
        ringSize: 24,
        icon: Icon(Icons.calendar_today_outlined, color: color, size: 18),
        onPressed: accountVisible || isSubscription
            ? () => unawaited(
                isSubscription
                    ? ref.read(setSubscriptionVisibilityProvider)([
                        (sourceId: source.id, accountId: source.accountId),
                      ], visible: !visible)
                    : ref
                          .read(calendarRepositoryProvider)
                          .setSourceSelected(source.id, !visible),
              )
            : null,
      ),
      title: Text(source.summary, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: address == null
          ? null
          : Text(address, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing:
          source.provider == BusyProvider.google ||
              source.provider == BusyProvider.deviceCalendars
          ? null
          : _orderMenu(
              section,
              source.id,
              siblings,
              accountId,
              (extra) => showAndroidCalendarSourceActions(
                context,
                ref,
                source,
                extraActions: extra,
              ),
            ),
    );
  }

  Widget _orderMenu(
    SidebarOrderSection section,
    String id,
    List<String> siblings,
    String? accountId,
    void Function(List<Widget> Function(BuildContext)) actions,
  ) => IconButton(
    key: section == SidebarOrderSection.journals
        ? ValueKey(('journal-options', id))
        : null,
    tooltip: context.l10n.options,
    style: _androidSidebarTrailingStyle,
    icon: _androidSidebarActionIcon(const Icon(Icons.more_vert)),
    onPressed: () => actions(
      (sheetContext) => [
        for (final direction in [-1, 1])
          ListTile(
            leading: Icon(
              direction < 0 ? Icons.arrow_upward : Icons.arrow_downward,
            ),
            title: Text(
              direction < 0 ? context.l10n.moveUp : context.l10n.moveDown,
            ),
            enabled: direction < 0
                ? siblings.indexOf(id) > 0
                : siblings.indexOf(id) < siblings.length - 1,
            onTap: () {
              Navigator.pop(sheetContext);
              unawaited(
                ref
                    .read(appSettingsControllerProvider.notifier)
                    .moveSidebarItem(
                      section,
                      id,
                      direction,
                      siblings,
                      accountId: accountId,
                    ),
              );
            },
          ),
      ],
    ),
  );
}

// Align the artwork at the outer end of each 48 dp touch target.
const _androidSidebarButtonStyle = ButtonStyle(
  fixedSize: WidgetStatePropertyAll(Size.square(kMinInteractiveDimension)),
  padding: WidgetStatePropertyAll(EdgeInsets.zero),
);

final _androidSidebarLeadingStyle = _androidSidebarButtonStyle.copyWith(
  alignment: AlignmentDirectional.centerStart,
);

final _androidSidebarTrailingStyle = _androidSidebarButtonStyle.copyWith(
  alignment: AlignmentDirectional.centerEnd,
);

Widget _androidSidebarActionIcon(Widget icon) => SizedBox(
  width: BusyMaxDimensions.sidebarActionWidth,
  child: Center(heightFactor: 1, child: icon),
);

Widget _androidSidebarVisibilityButton(
  BuildContext context,
  Widget icon,
  String tooltip,
  VoidCallback? onPressed,
) => IconButton(
  tooltip: tooltip,
  icon: _androidSidebarActionIcon(icon),
  onPressed: onPressed,
  iconSize: 28,
  style: _androidSidebarLeadingStyle,
);

PopupMenuItem<String> _androidAccountMenuItem(
  String value,
  String label,
  Widget icon, {
  bool enabled = true,
}) => PopupMenuItem(
  value: value,
  enabled: enabled,
  child: Row(
    children: [
      SizedBox.square(dimension: 24, child: Center(child: icon)),
      const SizedBox(width: 12),
      Expanded(child: Text(label)),
    ],
  ),
);
