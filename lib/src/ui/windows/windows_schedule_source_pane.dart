import 'windows_calendar_color.dart';
import 'windows_calendar_resource_settings.dart';
import 'windows_calendar_activation_flows.dart';
import 'windows_subscription_settings.dart';
import '../../journal/presentation/journal_collection_actions.dart';
import '../../features/sync/sync_request.dart';
import 'windows_sync_feedback.dart';
import 'windows_journal_page.dart';
import '../../db/app_database.dart' show DavCollection;
import '../../journal/presentation/journal_pane.dart';
import '../../l10n/nextcloud_collection_error_description.dart';
import '../../schedule/schedule_task_list_actions.dart';
import '../../schedule/schedule_item.dart';
import '../../schedule/schedule_projection.dart';
import '../common/schedule/schedule_item_style.dart';
import '../../l10n/dav_collection_error_description.dart';

import 'dart:async';

import 'windows_nextcloud_dialogs.dart';
import 'windows_dav_account_dialogs.dart';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../app/app_bootstrap.dart';
import '../../app/common/busymax_design_values.dart';
import '../../calendar_providers/calendar_colors.dart';
import '../../dav/dav_errors.dart';
import '../../features/accounts/data/accounts_repository.dart';
import '../../features/accounts/domain/account_collection_creation_capabilities.dart';
import '../../features/calendar/data/calendar_repository.dart';
import '../../features/connectivity/network_connectivity_service.dart';
import '../../features/task_lists/data/task_lists_repository.dart';
import '../../providers/busy_provider.dart';
import '../../schedule/schedule_sidebar_order.dart';
import '../../schedule/schedule_sidebar_sources.dart';
import '../../schedule/schedule_sidebar_visibility_icon.dart';
import '../../schedule/schedule_source_visibility.dart';
import '../common/busymax_glyph.dart';
import 'windows_busymax_glyphs.dart';

class WindowsScheduleSourcePane extends ConsumerStatefulWidget {
  const WindowsScheduleSourcePane({
    required this.firstWeekday,
    required this.selectedDate,
    required this.accounts,
    required this.calendarSources,
    required this.taskLists,
    required this.selectedCalendarSourceIds,
    required this.onDateSelected,
    required this.onCalendarVisibilityChanged,
    required this.onTaskListVisibilityChanged,
    required this.onSourcesChanged,
    this.filters,
    this.onAddAccount,
    this.onAccountSettings,
    this.accountInventoryResolved = true,
    super.key,
  });

  final Widget? filters;
  final DateTime selectedDate;
  final int firstWeekday;
  final List<AccountEntity> accounts;
  final List<CalendarSourceEntity> calendarSources;
  final List<TaskListEntity> taskLists;
  final Set<String> selectedCalendarSourceIds;
  final ValueChanged<DateTime> onDateSelected;
  final void Function(CalendarSourceEntity source, bool visible)
  onCalendarVisibilityChanged;
  final void Function(TaskListEntity list, bool visible)
  onTaskListVisibilityChanged;
  final VoidCallback onSourcesChanged;
  final VoidCallback? onAddAccount;
  final ValueChanged<String>? onAccountSettings;
  final bool accountInventoryResolved;

  @override
  ConsumerState<WindowsScheduleSourcePane> createState() =>
      _WindowsScheduleSourcePaneState();
}

class _WindowsScheduleSourcePaneState
    extends ConsumerState<WindowsScheduleSourcePane> {
  final _snapshots = StreamController<WindowsScheduleSourcePane>();
  late final StreamSubscription<WindowsScheduleSourcePane> _snapshotListener;

  @override
  void initState() {
    super.initState();
    _snapshotListener = _snapshots.stream.listen(_registerSnapshot);
    _snapshots.add(widget);
  }

  void _registerSnapshot(WindowsScheduleSourcePane snapshot) {
    final controller = ref.read(appSettingsControllerProvider.notifier);
    unawaited(
      controller.registerSidebarIds(
        SidebarOrderSection.accounts,
        snapshot.accounts.map((account) => account.id),
      ),
    );
    for (final account in snapshot.accounts) {
      unawaited(
        controller.registerSidebarIds(
          SidebarOrderSection.calendars,
          snapshot.calendarSources
              .where((source) => source.accountId == account.id)
              .map((source) => source.id),
          accountId: account.id,
        ),
      );
      unawaited(
        controller.registerSidebarIds(
          SidebarOrderSection.taskLists,
          snapshot.taskLists
              .where((list) => list.accountId == account.id)
              .map((list) => list.id),
          accountId: account.id,
        ),
      );
    }
  }

  @override
  void dispose() {
    unawaited(_snapshotListener.cancel());
    unawaited(_snapshots.close());
    super.dispose();
  }

  late DateTime _displayedMonth = DateTime(
    widget.selectedDate.year,
    widget.selectedDate.month,
  );

  @override
  void didUpdateWidget(covariant WindowsScheduleSourcePane oldWidget) {
    super.didUpdateWidget(oldWidget);
    _snapshots.add(widget);
    if (oldWidget.selectedDate.year != widget.selectedDate.year ||
        oldWidget.selectedDate.month != widget.selectedDate.month) {
      _displayedMonth = DateTime(
        widget.selectedDate.year,
        widget.selectedDate.month,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final settings = ref.watch(appSettingsControllerProvider);
    final order = settings.sidebarOrder;
    final orderedAccounts = order.apply(
      SidebarOrderSection.accounts,
      widget.accounts,
      (account) => account.id,
    );
    final authenticationAccounts = orderedAccounts
        .where((account) => !account.isSubscription)
        .toList();
    final subscriptionAccounts = orderedAccounts
        .where((account) => account.isSubscription)
        .toList();
    final accounts = [...authenticationAccounts, ...subscriptionAccounts];
    final authenticationIds = authenticationAccounts
        .map((account) => account.id)
        .toList();
    final subscriptions = order.apply(
      SidebarOrderSection.subscriptions,
      calendarSourcesShownInSidebar(widget.calendarSources).where(
        (source) =>
            source.provider == BusyProvider.webCal &&
            subscriptionAccounts.any(
              (account) => account.id == source.accountId,
            ),
      ),
      (source) => source.id,
    );
    return ColoredBox(
      color: FluentTheme.of(context).cardColor,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: _MiniMonth(
              items:
                  ref
                      .watch(
                        scheduleMiniCalendarItemsProvider((
                          month: _displayedMonth,
                          firstWeekday: widget.firstWeekday,
                        )),
                      )
                      .valueOrNull ??
                  const [],
              firstWeekday: widget.firstWeekday,
              displayedMonth: _displayedMonth,
              selectedDate: widget.selectedDate,
              locale: locale,
              onPrevious: () => setState(() {
                _displayedMonth = DateTime(
                  _displayedMonth.year,
                  _displayedMonth.month - 1,
                );
              }),
              onNext: () => setState(() {
                _displayedMonth = DateTime(
                  _displayedMonth.year,
                  _displayedMonth.month + 1,
                );
              }),
              onSelected: widget.onDateSelected,
            ),
          ),
          const Divider(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                ?widget.filters,
                _sectionHeader(
                  l10n.accounts,
                  menu: _sectionOptions(authenticationAccounts),
                ),
                if (widget.accountInventoryResolved &&
                    authenticationAccounts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Button(
                      key: const ValueKey('schedule-add-account'),
                      onPressed: widget.onAddAccount,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(windowsBusyMaxGlyph(BusyMaxGlyph.add)),
                          const SizedBox(width: 8),
                          Flexible(child: Text(l10n.addAccount)),
                        ],
                      ),
                    ),
                  ),
                for (final account in authenticationAccounts) ...[
                  _AccountHeader(
                    online:
                        (ref.watch(networkAvailabilityProvider).valueOrNull ??
                            ref
                                .read(networkConnectivityMonitorProvider)
                                .availability) !=
                        NetworkAvailability.offline,
                    key: ValueKey(('schedule-account', account.id)),
                    account: account,
                    visibility: ScheduleAccountVisibility.fromSources(
                      accountId: account.id,
                      settings: settings,
                      calendars: _calendarsFor(account.id),
                      taskLists: _taskListsFor(account.id),
                      selectedCalendarIds: widget.selectedCalendarSourceIds,
                      journals: _journalsFor(account.id),
                    ),
                    onAccountSettings: widget.onAccountSettings == null
                        ? null
                        : () => widget.onAccountSettings!(account.id),
                    movementItems: _movementItems(
                      context,
                      SidebarOrderSection.accounts,
                      account.id,
                      authenticationIds,
                    ),
                    capabilities: AccountCollectionCreationCapabilities.resolve(
                      account: account,
                      networkAvailability:
                          ref.watch(networkAvailabilityProvider).valueOrNull ??
                          ref
                              .read(networkConnectivityMonitorProvider)
                              .availability,
                    ),
                    onCreateCalendar: () => unawaited(_createCalendar(account)),
                    onCreateTaskList: () => unawaited(_createTaskList(account)),
                  ),
                  if (!settings.collapsedScheduleAccounts.contains(account.id))
                    ..._accountResources(account),
                ],
                _sectionHeader(
                  l10n.subscribedCalendars,
                  subscription: true,
                  expanded: settings.subscribedCalendarsExpanded,
                  menu: _sectionOptions(
                    subscriptionAccounts,
                    subscriptions: subscriptions,
                  ),
                ),
                if (settings.subscribedCalendarsExpanded)
                  for (final source in subscriptions)
                    _subscriptionRow(
                      source,
                      subscriptions,
                      subscriptionAccounts.firstWhere(
                        (account) => account.id == source.accountId,
                      ),
                    ),
                if (accounts.isNotEmpty &&
                    widget.calendarSources.isEmpty &&
                    widget.taskLists.isEmpty &&
                    (ref.watch(scheduleJournalSourcesProvider).valueOrNull ??
                            const [])
                        .isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(l10n.scheduleNoVisibleSources),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(
    String title, {
    required List<MenuFlyoutItem> menu,
    bool subscription = false,
    bool? expanded,
  }) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 6, 4),
    child: Row(
      children: [
        if (subscription) ...[
          Text(
            scheduleAccountProviderLetter(BusyProvider.webCal),
            style: FluentTheme.of(context).typography.bodyStrong,
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: FluentTheme.of(context).typography.bodyStrong,
            ),
          ),
        ),
        if (expanded case final open?)
          Semantics(
            expanded: open,
            child: IconButton(
              icon: Icon(
                open ? FluentIcons.chevron_down : FluentIcons.chevron_right,
              ),
              onPressed: () => ref
                  .read(appSettingsControllerProvider.notifier)
                  .setSubscribedCalendarsExpanded(!open),
            ),
          ),
        _windowsSidebarOptions(context, menu),
      ],
    ),
  );

  List<MenuFlyoutItem> _sectionOptions(
    List<AccountEntity> accounts, {
    List<CalendarSourceEntity>? subscriptions,
  }) {
    final isSubscriptionSection = subscriptions != null;
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(appSettingsControllerProvider);
    final activity = ref.watch(accountSyncActivityProvider);
    final scopes = [
      for (final account in accounts)
        if (account.isSyncEligible &&
            !activity.busy(accountSyncScope(account.id)))
          accountSyncScope(account.id),
    ];
    final visibility =
        subscriptions?.map(
          (source) =>
              source.selected &&
              settings.isAccountVisibleInSchedule(source.accountId),
        ) ??
        accounts.map(
          (account) => settings.isAccountVisibleInSchedule(account.id),
        );
    Future<void> toggle(bool visible) async {
      if (subscriptions != null) {
        await ref.read(setSubscriptionVisibilityProvider)(
          subscriptions.map(
            (source) => (sourceId: source.id, accountId: source.accountId),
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
    }

    return [
      MenuFlyoutItem(
        leading: const Icon(FluentIcons.add),
        text: Text(
          '${isSubscriptionSection ? l10n.subscribeToCalendar : l10n.addAccount}…',
        ),
        onPressed: isSubscriptionSection
            ? () => showWindowsWebCalSubscriptionFlow(context, ref)
            : widget.onAddAccount,
      ),
      MenuFlyoutItem(
        leading: const Icon(FluentIcons.refresh),
        text: Text(l10n.refreshAll),
        onPressed: scopes.isEmpty
            ? null
            : () async {
                for (final scope in scopes) {
                  if (!mounted) return;
                  await refreshWindowsScope(
                    context,
                    ref,
                    scope,
                    inspectFailure: false,
                  );
                }
              },
      ),
      MenuFlyoutItem(
        text: Text(l10n.showAllSources),
        onPressed: visibility.any((selected) => !selected)
            ? () => toggle(true)
            : null,
      ),
      MenuFlyoutItem(
        text: Text(l10n.hideAllSources),
        onPressed: visibility.any((selected) => selected)
            ? () => toggle(false)
            : null,
      ),
      MenuFlyoutItem(
        leading: const Icon(FluentIcons.settings),
        text: Text(l10n.settings),
        onPressed: () => context.push<void>(
          isSubscriptionSection
              ? '/settings?page=subscriptions'
              : '/settings?page=accounts',
        ),
      ),
    ];
  }

  Widget _subscriptionRow(
    CalendarSourceEntity source,
    List<CalendarSourceEntity> subscriptions,
    AccountEntity account,
  ) {
    final l10n = AppLocalizations.of(context);
    final scope = calendarSyncScope(source.accountId, source.id);
    return _VisibilityRow(
      key: ValueKey(('subscription-source', source.id)),
      icon: BusyMaxGlyph.calendar,
      iconColor: _calendarSourceColor(source),
      scope: scope,
      title: source.summary,
      subtitle: scheduleAccountSecondaryLabel(account),
      semanticStatus: l10n.readOnlySharedCollection,
      selected:
          source.selected &&
          ref
              .watch(appSettingsControllerProvider)
              .isAccountVisibleInSchedule(source.accountId),
      accountVisible: true,
      onChanged: (value) => ref.read(setSubscriptionVisibilityProvider)([
        (sourceId: source.id, accountId: source.accountId),
      ], visible: value),
      menuItems: [
        MenuFlyoutItem(
          leading: const Icon(FluentIcons.refresh),
          text: Text(l10n.refreshCalendar),
          onPressed: ref.watch(accountSyncActivityProvider).busy(scope)
              ? null
              : () => refreshWindowsScope(context, ref, scope),
        ),
        ..._movementItems(
          context,
          SidebarOrderSection.subscriptions,
          source.id,
          subscriptions.map((source) => source.id).toList(),
        ),
        MenuFlyoutItem(
          leading: const Icon(FluentIcons.save_as),
          text: Text(l10n.exportIcsFile),
          onPressed: () => exportWindowsSubscription(
            context,
            ref,
            source.providerCalendarId,
          ),
        ),
        MenuFlyoutItem(
          text: Text(l10n.settings),
          onPressed: () => showWindowsSubscriptionSettings(
            context,
            source.providerCalendarId,
          ),
        ),
      ],
    );
  }

  List<Widget> _accountResources(AccountEntity account) {
    final settings = ref.watch(appSettingsControllerProvider);
    final calendars = _calendarsFor(account.id);
    final tasks = _taskListsFor(account.id);
    final journals = _journalsFor(account.id);
    final mixed = mixedDavSidebarCollections(
      collections:
          (ref.watch(davCollectionsStreamProvider).valueOrNull ?? const [])
              .where((collection) => collection.accountId == account.id),
      calendars: calendars,
      taskLists: tasks,
      journals: journals,
      settings: settings,
    );
    final calendarIds = calendars.map((source) => source.id).toList();
    final taskIds = tasks.map((list) => list.id).toList();
    final journalIds = journals.map((journal) => journal.id).toList();
    return [
      for (final source in calendars)
        if (mixed[source.davCollectionId] case final group?)
          if (group.section == SidebarOrderSection.calendars)
            _mixedCollection(account, group, calendarIds)
          else
            const SizedBox.shrink()
        else
          _VisibilityRow(
            key: ValueKey(('schedule-calendar', account.id, source.id)),
            icon: BusyMaxGlyph.calendar,
            scope: calendarSyncScope(source.accountId, source.id),
            iconColor: _calendarSourceColor(source),
            title: source.summary,
            selected: widget.selectedCalendarSourceIds.contains(source.id),
            accountVisible: settings.isAccountVisibleInSchedule(account.id),
            onChanged: (value) =>
                widget.onCalendarVisibilityChanged(source, value),
            menuItems: _calendarMenuItems(context, source),
          ),
      for (final list in tasks)
        if (mixed[list.davCollectionId] case final group?)
          if (group.section == SidebarOrderSection.taskLists)
            _mixedCollection(account, group, taskIds)
          else
            const SizedBox.shrink()
        else
          _VisibilityRow(
            key: ValueKey(('schedule-task-list', account.id, list.id)),
            icon: BusyMaxGlyph.task,
            scope: taskListSyncScope(list.accountId, list.id),
            title: list.title,
            selected: settings.isTaskListVisibleInSchedule(
              list.accountId,
              list.id,
            ),
            accountVisible: settings.isAccountVisibleInSchedule(account.id),
            onChanged: (value) =>
                widget.onTaskListVisibilityChanged(list, value),
            menuItems: _taskListMenuItems(context, account, list),
          ),
      for (final journal in journals)
        if (mixed[journal.id] case final group?)
          if (group.section == SidebarOrderSection.journals)
            _mixedCollection(account, group, journalIds)
          else
            const SizedBox.shrink()
        else
          _VisibilityRow(
            key: ValueKey(('schedule-journal', account.id, journal.id)),
            icon: BusyMaxGlyph.journal,
            iconColor: ScheduleItemStyle.sourceColor(
              journal.id,
              journal.color,
              FluentTheme.of(context).brightness,
            ),
            scope: davCollectionSyncScope(journal.accountId, journal.id),
            title: journal.displayName,
            selected: journal.journalsSelected,
            accountVisible: settings.isAccountVisibleInSchedule(account.id),
            onChanged: (visible) => unawaited(
              ref
                  .read(davSettingsRepositoryProvider)
                  .setJournalsSelected(journal.id, visible),
            ),
            menuItems: _journalMenuItems(context, account, journal, journalIds),
          ),
      for (final group in mixed.values)
        if (group.section == SidebarOrderSection.journals &&
            !journalIds.contains(group.itemId))
          _mixedCollection(account, group, const []),
    ];
  }

  Widget _mixedCollection(
    AccountEntity account,
    DavSidebarCollection group,
    List<String> siblings,
  ) {
    final collection = group.collection;
    final scope = davCollectionSyncScope(account.id, collection.id);
    final settings = ref.watch(appSettingsControllerProvider);
    final l10n = AppLocalizations.of(context);
    return _VisibilityRow(
      key: ValueKey(('schedule-collection', collection.id)),
      icon: BusyMaxGlyph.calendar,
      iconColor: ScheduleItemStyle.sourceColor(
        collection.id,
        collection.color,
        FluentTheme.of(context).brightness,
      ),
      scope: scope,
      title: collection.name,
      selected: group.visible,
      accountVisible: settings.isAccountVisibleInSchedule(account.id),
      onChanged: (visible) => unawaited(
        ref.read(setDavSidebarVisibilityProvider)(collection, visible),
      ),
      menuItems: [
        MenuFlyoutItem(
          leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.refresh)),
          text: Text(l10n.refreshCollection),
          onPressed:
              account.isSyncEligible &&
                  !ref.watch(accountSyncActivityProvider).busy(scope)
              ? () => unawaited(refreshWindowsScope(context, ref, scope))
              : null,
        ),
        if (collection.capabilities.canAttemptCreateEvent ||
            collection.capabilities.canAttemptCreateTask ||
            collection.capabilities.canAttemptCreateJournal)
          MenuFlyoutItem(
            leading: const Icon(FluentIcons.open_file),
            text: Text('${l10n.importIcsFile}…'),
            onPressed: () => showWindowsIcsImportFlow(
              context,
              ref,
              destinationId: collection.id,
            ),
          ),
        ..._movementItems(
          context,
          group.section,
          group.itemId,
          siblings,
          accountId: account.id,
        ),
        MenuFlyoutItem(
          leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.settings)),
          text: Text(l10n.nextcloudCollectionSettings),
          onPressed: () => unawaited(
            account.provider == BusyProvider.nextcloud
                ? showWindowsNextcloudCollectionDialog(
                    context,
                    accountId: account.id,
                    collectionId: collection.id,
                  )
                : showWindowsCalDavCollectionDialog(context, collection.id),
          ),
        ),
      ],
    );
  }

  List<CalendarSourceEntity> _calendarsFor(String accountId) => ref
      .read(appSettingsControllerProvider)
      .sidebarOrder
      .apply(
        SidebarOrderSection.calendars,
        calendarSourcesShownInSidebar(
          widget.calendarSources,
          accountId: accountId,
        ),
        (source) => source.id,
        accountId: accountId,
      );

  List<TaskListEntity> _taskListsFor(String accountId) => ref
      .read(appSettingsControllerProvider)
      .sidebarOrder
      .apply(
        SidebarOrderSection.taskLists,
        widget.taskLists.where(
          (list) => list.accountId == accountId && !list.pendingDelete,
        ),
        (list) => list.id,
        accountId: accountId,
      );

  List<MenuFlyoutItem> _movementItems(
    BuildContext context,
    SidebarOrderSection section,
    String id,
    List<String> siblings, {
    String? accountId,
  }) {
    final order = ref.read(appSettingsControllerProvider).sidebarOrder;
    final l10n = AppLocalizations.of(context);
    return [
      for (final offset in [-1, 1])
        MenuFlyoutItem(
          leading: Icon(
            offset == -1 ? FluentIcons.up : FluentIcons.down,
            size: 16,
          ),
          text: Text(offset == -1 ? l10n.moveUp : l10n.moveDown),
          onPressed: order.canMove(id, offset, siblings)
              ? () => unawaited(
                  ref
                      .read(appSettingsControllerProvider.notifier)
                      .moveSidebarItem(
                        section,
                        id,
                        offset,
                        siblings,
                        accountId: accountId,
                      ),
                )
              : null,
        ),
    ];
  }

  List<MenuFlyoutItem> _calendarMenuItems(
    BuildContext context,
    CalendarSourceEntity source,
  ) {
    final l10n = AppLocalizations.of(context);
    final scope = calendarSyncScope(source.accountId, source.id);
    return [
      MenuFlyoutItem(
        text: Text(l10n.refreshCalendar),
        leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.refresh)),
        onPressed: ref.watch(accountSyncActivityProvider).busy(scope)
            ? null
            : () => unawaited(refreshWindowsScope(context, ref, scope)),
      ),
      if (source.capabilities.canCreateEvents)
        MenuFlyoutItem(
          leading: const Icon(FluentIcons.open_file),
          text: Text('${l10n.importIcsFile}…'),
          onPressed: () =>
              showWindowsIcsImportFlow(context, ref, destinationId: source.id),
        ),
      if ((source.provider == BusyProvider.nextcloud ||
              source.provider == BusyProvider.caldav) &&
          source.davCollectionId != null)
        MenuFlyoutItem(
          text: Text(l10n.nextcloudCollectionSettings),
          onPressed: () => unawaited(
            source.provider == BusyProvider.caldav
                ? showWindowsCalDavCollectionDialog(
                    context,
                    source.davCollectionId!,
                  )
                : showWindowsNextcloudCollectionDialog(
                    context,
                    accountId: source.accountId,
                    collectionId: source.davCollectionId!,
                  ),
          ),
        ),
      if (!source.provider.isDav)
        MenuFlyoutItem(
          leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.settings)),
          text: Text(l10n.settings),
          onPressed: () => showWindowsCalendarSettings(context, source),
        ),
      ..._movementItems(
        context,
        SidebarOrderSection.calendars,
        source.id,
        _calendarsFor(source.accountId).map((source) => source.id).toList(),
        accountId: source.accountId,
      ),
      MenuFlyoutItem(
        leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.reminder)),
        text: Text(
          '${l10n.eventReminders} — '
          '${source.remindersEnabled ? l10n.onState : l10n.off}',
        ),
        onPressed: () => unawaited(_toggleCalendarReminders(source)),
      ),
      MenuFlyoutItem(
        leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.settings)),
        text: Text(l10n.calendarColor),
        onPressed: source.capabilities.canChangeCalendarColor
            ? () => unawaited(_changeCalendarColor(source))
            : null,
      ),
      MenuFlyoutItem(
        leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.edit)),
        text: Text(l10n.rename),
        onPressed: source.capabilities.canRenameCalendar
            ? () => unawaited(_renameCalendar(source))
            : null,
      ),
      MenuFlyoutItem(
        leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.delete)),
        text: Text(
          source.capabilities.removalMode == CalendarRemovalMode.removeFromList
              ? (source.provider == BusyProvider.nextcloud
                    ? l10n.nextcloudRemoveShared
                    : l10n.removeFromMyCalendars)
              : l10n.delete,
        ),
        onPressed: source.capabilities.canRemoveCalendar
            ? () => unawaited(_deleteCalendar(source))
            : null,
      ),
    ];
  }

  List<MenuFlyoutItem> _taskListMenuItems(
    BuildContext context,
    AccountEntity account,
    TaskListEntity list,
  ) {
    final l10n = AppLocalizations.of(context);
    final davCapabilities = list.davCollectionId == null
        ? null
        : ref
              .watch(
                davTaskCollectionCapabilitiesProvider((
                  accountId: list.accountId,
                  taskListId: list.id,
                )),
              )
              .valueOrNull;
    final canRename = canRenameScheduleTaskList(
      account.provider,
      list,
      davCapabilities,
    );
    final canDelete = canDeleteScheduleTaskList(
      account.provider,
      list,
      davCapabilities,
    );
    final scope = taskListSyncScope(list.accountId, list.id);
    return [
      MenuFlyoutItem(
        text: Text(l10n.refreshList),
        leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.refresh)),
        onPressed: ref.watch(accountSyncActivityProvider).busy(scope)
            ? null
            : () => unawaited(refreshWindowsScope(context, ref, scope)),
      ),
      if ((account.provider == BusyProvider.nextcloud ||
              account.provider == BusyProvider.caldav) &&
          list.davCollectionId != null)
        MenuFlyoutItem(
          text: Text(l10n.nextcloudCollectionSettings),
          onPressed: () => unawaited(
            account.provider == BusyProvider.caldav
                ? showWindowsCalDavCollectionDialog(
                    context,
                    list.davCollectionId!,
                  )
                : showWindowsNextcloudCollectionDialog(
                    context,
                    accountId: list.accountId,
                    collectionId: list.davCollectionId!,
                  ),
          ),
        ),
      ..._movementItems(
        context,
        SidebarOrderSection.taskLists,
        list.id,
        _taskListsFor(account.id).map((list) => list.id).toList(),
        accountId: account.id,
      ),
      MenuFlyoutItem(
        leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.reminder)),
        text: Text(
          '${l10n.taskReminders} — '
          '${list.remindersEnabled ? l10n.onState : l10n.off}',
        ),
        onPressed: () => unawaited(_toggleTaskListReminders(list)),
      ),
      MenuFlyoutItem(
        leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.edit)),
        text: Text(l10n.rename),
        onPressed: canRename ? () => unawaited(_renameTaskList(list)) : null,
      ),
      MenuFlyoutItem(
        leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.delete)),
        text: Text(
          list.isShared == true
              ? (list.davCollectionId != null
                    ? l10n.nextcloudRemoveShared
                    : l10n.unshare)
              : l10n.deleteList,
        ),
        onPressed: canDelete ? () => unawaited(_deleteTaskList(list)) : null,
      ),
    ];
  }

  Future<void> _createCalendar(AccountEntity account) async {
    final title = await _textPrompt(
      title: AppLocalizations.of(context).newCalendar,
      actionLabel: AppLocalizations.of(context).create,
    );
    if (title == null || !mounted) return;
    await _runMutation(() async {
      final result = await ref
          .read(calendarCollectionCreationServiceProvider)
          .createCalendar(accountId: account.id, title: title);
      if (result.refreshPending && mounted) {
        await _showMessage(
          AppLocalizations.of(context).calendarCreatedRefreshPending,
        );
      }
    });
  }

  Future<void> _createTaskList(AccountEntity account) async {
    final title = await _textPrompt(
      title: AppLocalizations.of(context).newTaskList,
      actionLabel: AppLocalizations.of(context).create,
    );
    if (title == null || !mounted) return;
    await _runMutation(
      () => ref
          .read(taskListsRepositoryForAccountProvider(account.id))
          .createTaskList(title),
    );
  }

  Future<void> _toggleCalendarReminders(CalendarSourceEntity source) =>
      _runMutation(
        () => ref
            .read(calendarRepositoryProvider)
            .setSourceRemindersEnabled(source.id, !source.remindersEnabled),
      );

  Future<void> _toggleTaskListReminders(TaskListEntity list) => _runMutation(
    () => ref
        .read(taskListsRepositoryForAccountProvider(list.accountId))
        .setRemindersEnabled(list.id, !list.remindersEnabled),
  );

  Future<void> _changeCalendarColor(CalendarSourceEntity source) async {
    final choice = await showWindowsCalendarColor(
      context,
      source.provider,
      AppLocalizations.of(context).calendarColor,
      (choice) => _isCurrentCalendarColor(source, choice),
      currentColor: source.backgroundColor,
    );
    if (choice == null || !mounted) return;
    await _runCalendarMutation(
      source.accountId,
      () => ref
          .read(calendarRepositoryProvider)
          .setSourceColor(source.id, choice),
    );
  }

  Future<void> _renameCalendar(CalendarSourceEntity source) async {
    final title = await _textPrompt(
      title: source.capabilities.renameMode == CalendarRenameMode.personal
          ? AppLocalizations.of(context).setCustomCalendarName
          : AppLocalizations.of(context).rename,
      actionLabel: AppLocalizations.of(context).rename,
      initialValue: source.summary,
    );
    if (title == null || title == source.summary || !mounted) return;
    await _runCalendarMutation(
      source.accountId,
      () => ref
          .read(calendarRepositoryProvider)
          .renameLocalSource(source.id, title),
    );
  }

  Future<void> _deleteCalendar(CalendarSourceEntity source) async {
    final l10n = AppLocalizations.of(context);
    final removeFromList =
        source.capabilities.removalMode == CalendarRemovalMode.removeFromList;
    final confirmed = await _confirm(
      title: removeFromList
          ? (source.provider == BusyProvider.nextcloud
                ? l10n.nextcloudRemoveShared
                : l10n.removeFromMyCalendars)
          : l10n.delete,
      message: removeFromList
          ? l10n.removeCalendarConfirmation(source.summary)
          : source.isMixedDavCollection
          ? l10n.nextcloudRemoveMixed
          : l10n.deleteCalendarConfirmation(source.summary),
      actionLabel: removeFromList ? l10n.removeAction : l10n.delete,
    );
    if (!confirmed || !mounted) return;
    await _runCalendarMutation(
      source.accountId,
      () => ref.read(calendarRepositoryProvider).deleteLocalSource(source.id),
      pendingChangesMessage: l10n.calendarPendingChangesPreventRemoval,
    );
  }

  Future<void> _renameTaskList(TaskListEntity list) async {
    final l10n = AppLocalizations.of(context);
    final title = await _textPrompt(
      title: l10n.renameList,
      actionLabel: l10n.rename,
      initialValue: list.title,
    );
    if (title == null || title == list.title || !mounted) return;
    await _runMutation(
      () => ref
          .read(taskListsRepositoryForAccountProvider(list.accountId))
          .renameTaskList(list.id, title),
    );
  }

  Future<void> _deleteTaskList(TaskListEntity list) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await _confirm(
      title: list.isShared == true
          ? (list.davCollectionId != null
                ? l10n.nextcloudRemoveShared
                : l10n.unshare)
          : l10n.deleteList,
      message: list.isShared == true
          ? l10n.unshareTaskListConfirmation(list.title)
          : list.isMixedDavCollection
          ? l10n.nextcloudRemoveMixed
          : l10n.deleteTaskListConfirmation(list.title),
      actionLabel: list.isShared == true ? l10n.unshare : l10n.delete,
    );
    if (!confirmed || !mounted) return;
    await _runMutation(
      () => ref
          .read(taskListsRepositoryForAccountProvider(list.accountId))
          .deleteTaskList(list.id),
      pendingChangesMessage: l10n.taskListPendingChangesPreventRemoval,
    );
  }

  Future<void> _runCalendarMutation(
    String accountId,
    Future<void> Function() operation, {
    String? pendingChangesMessage,
  }) => _runMutation(() async {
    await operation();
    ref
        .read(pendingCalendarMutationSyncRequesterForAccountProvider(accountId))
        .request();
  }, pendingChangesMessage: pendingChangesMessage);

  Future<void> _runMutation(
    Future<void> Function() operation, {
    String? pendingChangesMessage,
  }) async {
    try {
      await operation();
      if (mounted) widget.onSourcesChanged();
    } on Object catch (error) {
      if (!mounted) return;
      if (localizedCollectionRefreshPending(AppLocalizations.of(context), error)
          case final warning?) {
        await _showMessage(warning);
        return;
      }
      if (mounted) {
        await _showMessage(
          pendingChangesMessage != null &&
                  isDavCollectionPendingChangesError(error)
              ? pendingChangesMessage
              : error is DavException
              ? localizedDavCollectionError(AppLocalizations.of(context), error)
              : AppLocalizations.of(context).operationFailed,
        );
      }
    }
  }

  Future<String?> _textPrompt({
    required String title,
    required String actionLabel,
    String initialValue = '',
  }) async {
    final controller = TextEditingController(text: initialValue);
    final value = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => ContentDialog(
        title: Text(title),
        content: InfoLabel(
          label: AppLocalizations.of(context).title,
          child: TextBox(controller: controller, autofocus: true),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: Text(actionLabel),
          ),
        ],
      ),
    );
    controller.dispose();
    return value == null || value.trim().isEmpty ? null : value.trim();
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String actionLabel,
  }) async =>
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => ContentDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            Button(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(AppLocalizations.of(context).cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(actionLabel),
            ),
          ],
        ),
      ) ??
      false;

  List<DavCollection> _journalsFor(String accountId) => ref
      .watch(appSettingsControllerProvider)
      .sidebarOrder
      .apply(
        SidebarOrderSection.journals,
        (ref.watch(scheduleJournalSourcesProvider).valueOrNull ?? const [])
            .where((source) => source.accountId == accountId),
        (source) => source.id,
        accountId: accountId,
      );

  List<MenuFlyoutItem> _journalMenuItems(
    BuildContext context,
    AccountEntity account,
    DavCollection journal,
    List<String> siblings,
  ) {
    final l10n = AppLocalizations.of(context);
    final source = ref
        .watch(davCollectionsStreamProvider)
        .valueOrNull
        ?.where((entry) => entry.id == journal.id)
        .firstOrNull;
    final scope = davCollectionSyncScope(journal.accountId, journal.id);
    final canManage =
        account.isSyncEligible &&
        source?.capabilities.canMutateCollection == true;
    final shared = source?.shared == true;
    final destructiveColor = FluentTheme.of(context)
        .resources
        .systemFillColorCritical;
    Future<void> run(Future<void> Function(JournalCollectionActions) action) =>
        runJournalCollectionAction(
          context,
          () => action(ref.read(journalCollectionActionsProvider(source!))),
          (message) => unawaited(_showMessage(message)),
        );
    return [
      MenuFlyoutItem(
        leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.settings)),
        text: Text(l10n.nextcloudCollectionSettings),
        onPressed: () => unawaited(
          account.provider == BusyProvider.nextcloud
              ? showWindowsNextcloudCollectionDialog(
                  context,
                  accountId: journal.accountId,
                  collectionId: journal.id,
                  onImportJournal: (context) => showWindowsJournalDialog(
                    context,
                    JournalPaneAction.import,
                    sourceId: journal.id,
                  ),
                )
              : showWindowsCalDavCollectionDialog(context, journal.id),
        ),
      ),
      ..._movementItems(
        context,
        SidebarOrderSection.journals,
        journal.id,
        siblings,
        accountId: journal.accountId,
      ),
      MenuFlyoutItem(
        leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.refresh)),
        text: Text(l10n.refreshJournal),
        onPressed:
            !account.isSyncEligible ||
                ref.watch(accountSyncActivityProvider).busy(scope)
            ? null
            : () => unawaited(refreshWindowsScope(context, ref, scope)),
      ),
      MenuFlyoutItem(
        leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.settings)),
        text: Text(l10n.journalColor),
        onPressed: !canManage
            ? null
            : () async {
                final color = await showWindowsCalendarColor(
                  context,
                  source!.provider,
                  l10n.journalColor,
                  (choice) =>
                      choice.backgroundColor.toLowerCase() ==
                      journal.color?.toLowerCase(),
                  currentColor: journal.color,
                );
                if (!context.mounted || color == null) return;
                await run(
                  (actions) => actions.update({
                    journalCollectionColorProperty: color.backgroundColor,
                  }),
                );
              },
      ),
      MenuFlyoutItem(
        leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.edit)),
        text: Text(l10n.rename),
        onPressed: !canManage
            ? null
            : () async {
                final name = await _textPrompt(
                  title: l10n.rename,
                  actionLabel: l10n.rename,
                  initialValue: journal.displayName,
                );
                if (!context.mounted ||
                    name == null ||
                    name == journal.displayName) {
                  return;
                }
                await run(
                  (actions) =>
                      actions.update({journalCollectionNameProperty: name}),
                );
              },
      ),
      MenuFlyoutItem(
        leading: Icon(
          windowsBusyMaxGlyph(BusyMaxGlyph.delete),
          color: destructiveColor,
        ),
        text: Text(
          shared && source?.provider == BusyProvider.nextcloud
              ? l10n.nextcloudRemoveShared
              : l10n.delete,
          style: TextStyle(color: destructiveColor),
        ),
        onPressed:
            !account.isSyncEligible ||
                source == null ||
                !canRemoveJournalCollection(source)
            ? null
            : () async {
                final confirmed = await _confirm(
                  title: shared ? l10n.nextcloudRemoveShared : l10n.delete,
                  message: shared
                      ? l10n.removeCalendarConfirmation(source.name)
                      : l10n.journalDeleteCollectionConfirmation,
                  actionLabel: shared ? l10n.removeAction : l10n.delete,
                );
                if (confirmed && context.mounted) {
                  await run((actions) => actions.remove());
                }
              },
      ),
    ];
  }

  Future<void> _showMessage(String message) => showDialog<void>(
    context: context,
    builder: (dialogContext) => ContentDialog(
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(AppLocalizations.of(context).close),
        ),
      ],
    ),
  );
}

// Keep the existing compact Fluent control heights.
const _sidebarVisibilitySize = Size(BusyMaxDimensions.sidebarActionWidth, 26);
const _sidebarOptionsSize = Size(BusyMaxDimensions.sidebarActionWidth, 25);

Widget _windowsVisibilityButton(
  BuildContext context,
  Widget icon,
  String tooltip,
  VoidCallback? onPressed,
) => Tooltip(
  message: tooltip,
  child: SizedBox.fromSize(
    size: _sidebarVisibilitySize,
    child: IconButton(
      onPressed: onPressed,
      icon: icon,
      style: const ButtonStyle(
        padding: WidgetStatePropertyAll(EdgeInsets.zero),
      ),
    ),
  ),
);

class _AccountHeader extends ConsumerWidget {
  const _AccountHeader({
    super.key,
    required this.account,
    required this.visibility,
    required this.capabilities,
    required this.onCreateCalendar,
    required this.onCreateTaskList,
    required this.onAccountSettings,
    required this.movementItems,
    required this.online,
  });

  final AccountEntity account;
  final ScheduleAccountVisibility visibility;
  final AccountCollectionCreationCapabilities capabilities;
  final VoidCallback onCreateCalendar;
  final VoidCallback onCreateTaskList;
  final VoidCallback? onAccountSettings;
  final List<MenuFlyoutItem> movementItems;
  final bool online;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final color = theme.resources.textFillColorSecondary;
    final secondaryLabel = scheduleAccountSecondaryLabel(account);
    final invitations = account.provider == BusyProvider.nextcloud
        ? ref
                  .watch(nextcloudPendingInvitationCountProvider(account.id))
                  .valueOrNull ??
              0
        : 0;
    final hasCreation =
        capabilities.supportsCalendarCreation ||
        capabilities.supportsTaskListCreation ||
        (capabilities.supportsJournalCreation);
    final visible = visibility != ScheduleAccountVisibility.hidden;
    final expanded = !ref
        .watch(appSettingsControllerProvider)
        .collapsedScheduleAccounts
        .contains(account.id);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        BusyMaxDimensions.sidebarRowInset,
        10,
        BusyMaxDimensions.sidebarRowInset,
        4,
      ),
      child: Row(
        children: [
          if (!account.isSubscription)
            ScheduleSidebarVisibilityIcon(
              key: ValueKey(('account-visibility', account.id)),
              scope: accountSyncScope(account.id),
              label: '${account.provider.displayName}, ${account.displayLabel}',
              actionLabel: scheduleAccountVisibilityAction(context, visibility),
              accountVisibility: visibility,
              visible: visible,
              color: color,
              buttonBuilder: _windowsVisibilityButton,
              warningIcon: FluentIcons.warning,
              icon: Container(
                width: 16,
                height: 16,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: theme.resources.controlStrokeColorDefault,
                  ),
                ),
                child: Text(
                  scheduleAccountProviderLetter(account.provider),
                  style: theme.typography.caption?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              onPressed: () => unawaited(
                ref
                    .read(appSettingsControllerProvider.notifier)
                    .setAccountVisibleInSchedule(
                      accountId: account.id,
                      visible: !visible,
                    ),
              ),
            )
          else
            const SizedBox(width: BusyMaxDimensions.sidebarActionWidth),
          const SizedBox(width: BusyMaxSpacing.small),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account.displayLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.typography.bodyStrong,
                ),
                if (secondaryLabel != null)
                  Text(
                    secondaryLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.typography.caption?.copyWith(color: color),
                  ),
                if (invitations > 0)
                  Text(
                    '${l10n.nextcloudFederationInvitations} ($invitations)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.typography.caption?.copyWith(color: color),
                  ),
              ],
            ),
          ),
          Semantics(
            expanded: expanded,
            child: IconButton(
              key: ValueKey(('account-collapse', account.id)),
              icon: Icon(
                expanded ? FluentIcons.chevron_down : FluentIcons.chevron_right,
                size: 16,
              ),
              onPressed: () => unawaited(
                ref
                    .read(appSettingsControllerProvider.notifier)
                    .setAccountExpandedInSchedule(account.id, !expanded),
              ),
            ),
          ),
          _windowsSidebarOptions(context, [
            if (capabilities.supportsCalendarCreation)
              MenuFlyoutItem(
                leading: const Icon(FluentIcons.add_event, size: 16),
                text: Text(l10n.newCalendar),
                onPressed: capabilities.calendarActionEnabled
                    ? onCreateCalendar
                    : null,
              ),
            if (capabilities.supportsTaskListCreation)
              MenuFlyoutItem(
                leading: const Icon(FluentIcons.task_add, size: 16),
                text: Text(l10n.newTaskList),
                onPressed: capabilities.taskListActionEnabled
                    ? onCreateTaskList
                    : null,
              ),
            if (capabilities.supportsJournalCreation)
              MenuFlyoutItem(
                leading: Icon(
                  windowsBusyMaxGlyph(BusyMaxGlyph.journal),
                  size: 16,
                ),
                text: Text(l10n.newJournalSource),
                onPressed: capabilities.journalActionEnabled
                    ? () => unawaited(
                        showWindowsJournalDialog(
                          context,
                          JournalPaneAction.createCollection,
                          accountId: account.id,
                        ),
                      )
                    : null,
              ),
            if (hasCreation) const MenuFlyoutSeparator(),
            MenuFlyoutItem(
              text: Text(l10n.refreshAccount),
              leading: Icon(
                windowsBusyMaxGlyph(BusyMaxGlyph.refresh),
                size: 16,
              ),
              onPressed: () => unawaited(
                refreshWindowsScope(context, ref, accountSyncScope(account.id)),
              ),
            ),
            if (!account.isSubscription)
              MenuFlyoutItem(
                text: Text(l10n.scheduleAccountSettings),
                leading: Icon(
                  windowsBusyMaxGlyph(BusyMaxGlyph.settings),
                  size: 16,
                ),
                onPressed: onAccountSettings,
              ),
            if (account.provider == BusyProvider.nextcloud)
              MenuFlyoutItem(
                text: Text(l10n.nextcloudTrash),
                leading: const Icon(FluentIcons.delete, size: 16),
                onPressed: online
                    ? () => unawaited(
                        showWindowsNextcloudTrashDialog(
                          context,
                          accountId: account.id,
                        ),
                      )
                    : null,
              ),
            const MenuFlyoutSeparator(),
            ...movementItems,
          ], key: ValueKey(('account-collection-options', account.id))),
        ],
      ),
    );
  }
}

Widget _windowsSidebarOptions(
  BuildContext context,
  List<MenuFlyoutItemBase> items, {
  Key? key,
}) => Tooltip(
  key: key,
  message: AppLocalizations.of(context).options,
  child: SizedBox.fromSize(
    size: _sidebarOptionsSize,
    child: DropDownButton(
      title: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.more), size: 16),
      trailing: null,
      style: const ButtonStyle(
        padding: WidgetStatePropertyAll(EdgeInsets.zero),
      ),
      items: items,
    ),
  ),
);

class _VisibilityRow extends StatelessWidget {
  const _VisibilityRow({
    super.key,
    required this.icon,
    required this.scope,
    required this.title,
    required this.selected,
    required this.accountVisible,
    required this.onChanged,
    required this.menuItems,
    this.iconColor,
    this.subtitle,
    this.semanticStatus,
  });

  final BusyMaxGlyph icon;
  final SyncScope scope;
  final Color? iconColor;
  final String title;
  final String? subtitle, semanticStatus;
  final bool selected;
  final bool accountVisible;
  final ValueChanged<bool> onChanged;
  final List<MenuFlyoutItem> menuItems;

  @override
  Widget build(BuildContext context) {
    final visible = accountVisible && selected;
    final color =
        iconColor ?? FluentTheme.of(context).resources.textFillColorSecondary;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BusyMaxDimensions.sidebarRowInset,
        vertical: 3,
      ),
      child: Row(
        children: [
          ScheduleSidebarVisibilityIcon(
            scope: scope,
            label: [title, ?subtitle, ?semanticStatus].join(', '),
            actionLabel: scheduleCollectionVisibilityAction(
              context,
              calendar: icon == BusyMaxGlyph.calendar,
              accountVisible: accountVisible,
              visible: visible,
            ),
            visible: visible,
            color: color,
            buttonBuilder: _windowsVisibilityButton,
            warningIcon: FluentIcons.warning,
            icon: Icon(windowsBusyMaxGlyph(icon), size: 16, color: color),
            onPressed: accountVisible ? () => onChanged(!visible) : null,
          ),
          const SizedBox(width: BusyMaxSpacing.small),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FluentTheme.of(context).typography.caption?.copyWith(
                      color: FluentTheme.of(context)
                          .resources
                          .textFillColorSecondary,
                    ),
                  ),
              ],
            ),
          ),
          _windowsSidebarOptions(context, menuItems),
        ],
      ),
    );
  }
}

Color? _calendarSourceColor(CalendarSourceEntity source) {
  final colorHex = calendarSourceBackgroundColorHex(
    provider: source.provider,
    backgroundColor: source.backgroundColor,
    colorId: source.colorId,
  );
  return colorHex == null ? null : _colorFromHex(colorHex);
}

Color _colorFromHex(String source) {
  final hex = source.trim().replaceFirst('#', '');
  final parsed = int.tryParse(hex, radix: 16);
  return Color(parsed == null ? 0xFF0078D4 : 0xFF000000 | parsed);
}

bool _isCurrentCalendarColor(
  CalendarSourceEntity source,
  CalendarColorChoice choice,
) => switch (source.provider) {
  BusyProvider.google =>
    source.backgroundColor?.toLowerCase() ==
        choice.backgroundColor.toLowerCase(),
  BusyProvider.microsoft => source.colorId == choice.providerValue,
  _ => false,
};

class _MiniMonth extends StatelessWidget {
  const _MiniMonth({
    required this.items,
    required this.displayedMonth,
    required this.firstWeekday,
    required this.selectedDate,
    required this.locale,
    required this.onPrevious,
    required this.onNext,
    required this.onSelected,
  });

  final List<ScheduleItem> items;
  final DateTime displayedMonth;
  final int firstWeekday;
  final DateTime selectedDate;
  final String locale;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(displayedMonth.year, displayedMonth.month);
    final gridStart = DateTime(
      first.year,
      first.month,
      first.day - ((first.weekday - firstWeekday) % DateTime.daysPerWeek),
    );
    final days = [
      for (var offset = 0; offset < 42; offset += 1)
        DateTime(gridStart.year, gridStart.month, gridStart.day + offset),
    ];
    final entries = ScheduleProjection.groupByDay(
      items,
      repeatCalendarEvents: true,
    );
    final weekdayBase = DateTime(2026, 1, 5 + firstWeekday - 1);
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                DateFormat.yMMMM(locale).format(displayedMonth),
                style: FluentTheme.of(context).typography.bodyStrong,
              ),
            ),
            IconButton(
              icon: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.previous)),
              onPressed: onPrevious,
            ),
            IconButton(
              icon: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.next)),
              onPressed: onNext,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var index = 0; index < 7; index += 1)
              Expanded(
                child: Center(
                  child: Text(
                    DateFormat.E(locale)
                        .format(weekdayBase.add(Duration(days: index))),
                    maxLines: 1,
                    style: FluentTheme.of(context).typography.caption,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 3),
        for (var week = 0; week < 6; week += 1)
          Row(
            children: [
              for (var weekday = 0; weekday < 7; weekday += 1)
                Expanded(
                  child: _MiniDayButton(
                    day: days[week * 7 + weekday],
                    items: entries[days[week * 7 + weekday]] ?? const [],
                    inMonth:
                        days[week * 7 + weekday].month == displayedMonth.month,
                    selected: _sameDay(days[week * 7 + weekday], selectedDate),
                    onSelected: onSelected,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _MiniDayButton extends StatelessWidget {
  const _MiniDayButton({
    required this.items,
    required this.day,
    required this.inMonth,
    required this.selected,
    required this.onSelected,
  });

  final List<ScheduleItem> items;
  final DateTime day;
  final bool inMonth;
  final bool selected;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final child = Semantics(
      label: items.isEmpty
          ? null
          : AppLocalizations.of(context).scheduleItemCount(items.length),
      child: SizedBox(
        height: 26,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Text('${day.day}'),
            if (items.isNotEmpty)
              Positioned(
                bottom: 0,
                child: Row(
                  children: [
                    for (final item in items.take(3))
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: ScheduleItemStyle.colorForItem(
                              item,
                              theme.brightness,
                            ),
                          ),
                          child: const SizedBox.square(dimension: 3),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.all(1),
      child: Opacity(
        opacity: inMonth || selected ? 1 : 0.55,
        child: selected
            ? FilledButton(onPressed: () => onSelected(day), child: child)
            : Button(onPressed: () => onSelected(day), child: child),
      ),
    );
  }
}

bool _sameDay(DateTime left, DateTime right) =>
    left.year == right.year &&
    left.month == right.month &&
    left.day == right.day;
