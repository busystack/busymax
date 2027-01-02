import '../../../l10n/nextcloud_collection_error_description.dart';
import '../../../schedule/schedule_task_list_actions.dart';
import '../../../schedule/schedule_provider_links.dart';
export '../../../schedule/schedule_provider_links.dart';
import '../../sync/sync_request.dart';
import '../../settings/presentation/calendar_subscription_settings.dart';
import '../../settings/presentation/dav_settings_cards.dart';
import '../../settings/presentation/settings_navigation_row.dart';
import '../../settings/presentation/task_list_settings_page.dart';
import '../../sync/linux_sync_feedback.dart';
import '../../../platform/gtk_animation_settings_service.dart';
import '../../../l10n/oauth_error_description.dart';

import 'dart:async';

import '../../../db/app_database.dart' show DavCollection;
import '../../../journal/presentation/journal_pane.dart';
import '../../../journal/presentation/linux_journal_dialog.dart';

import 'dart:math' as math;

import '../../../dav/presentation/nextcloud_collection_dialog.dart';
import '../../../dav/presentation/dav_collection_dialog.dart';
import '../../../journal/presentation/journal_collection_actions.dart';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yaru/yaru.dart';

import '../../../app/app_bootstrap.dart';
import '../../../app/busymax_dialogs.dart';
import '../../../app/busymax_design.dart';
import '../../../app/busymax_glyphs.dart';
import '../../../calendar_providers/calendar_colors.dart';
import '../../../calendar_providers/calendar_provider_capabilities.dart';
import '../../../dav/dav_errors.dart';
import '../../../l10n/l10n.dart';
import '../../../schedule/schedule_item.dart';
import '../../../ui/common/schedule/schedule_item_style.dart';
import '../../../schedule/schedule_sidebar_order.dart';
import '../../../schedule/schedule_sidebar_sources.dart';
import '../../../schedule/schedule_sidebar_visibility_icon.dart';
import '../../../schedule/schedule_source_visibility.dart';
import '../../../webcal/webcal_subscription_service.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../accounts/domain/account_collection_creation_capabilities.dart';
import '../../calendar/data/calendar_repository.dart';
import '../../connectivity/network_connectivity_service.dart';
import '../../calendar/presentation/calendar_color_dialog.dart';
import '../../calendar/presentation/ical_import_flow.dart';
import '../../sync/sync_auth_error.dart';
import '../../task_lists/data/task_lists_repository.dart';

import 'package:busymax/src/providers/busy_provider.dart';

import 'mini_calendar.dart';

const _sidebarRowMargin = BusyMaxSpacing.sm;

class ScheduleSidebar extends ConsumerWidget {
  const ScheduleSidebar({
    super.key,
    required this.selectedDate,
    required this.firstWeekday,
    required this.items,
    required this.onDateSelected,
    required this.onMonthSelected,
    required this.onYearSelected,
    required this.onWeekSelected,
    this.showEndBorder = true,
    this.showMiniCalendar = true,
    this.onAddAccount,
    this.filters,
    this.activeFilters = 0,
  });

  final DateTime selectedDate;
  final int firstWeekday;
  final List<ScheduleItem> items;
  final ValueChanged<DateTime> onDateSelected;
  final ValueChanged<DateTime> onMonthSelected;
  final ValueChanged<DateTime> onYearSelected;
  final ValueChanged<DateTime> onWeekSelected;
  final bool showEndBorder;
  final bool showMiniCalendar;
  final VoidCallback? onAddAccount;
  final Widget? filters;
  final int activeFilters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(sidebarOrderRegistrationProvider);
    final settings = ref.watch(appSettingsControllerProvider);
    final inventory = ref.watch(accountsStreamProvider);
    final showAddAccount =
        inventory.hasValue &&
        !inventory.isLoading &&
        !inventory.hasError &&
        !inventory.requireValue.any((account) => !account.isSubscription);
    final accounts = ref
        .watch(appSettingsControllerProvider)
        .sidebarOrder
        .apply(
          SidebarOrderSection.accounts,
          ref.watch(accountsStreamProvider).valueOrNull ??
              const <AccountEntity>[],
          (account) => account.id,
        );
    final siblingIds = [
      for (final account in accounts)
        if (!account.isSubscription) account.id,
    ];
    return BusyMaxSidebarSurface(
      showEndBorder: showEndBorder,
      child: Column(
        children: [
          if (showMiniCalendar) ...[
            MiniCalendar(
              selectedDate: selectedDate,
              firstWeekday: firstWeekday,
              items: items,
              onSelected: onDateSelected,
              onMonthSelected: onMonthSelected,
              onYearSelected: onYearSelected,
              onWeekSelected: onWeekSelected,
            ),
            const Divider(height: 1),
          ],
          Expanded(
            child: ScrollbarTheme(
              // Keep the expanded Yaru scrollbar inside the row margin.
              data: ScrollbarTheme.of(context).copyWith(crossAxisMargin: 0),
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  vertical: BusyMaxSpacing.sm,
                ),
                children: [
                  if (filters != null) ...[
                    _SidebarSectionHeader(
                      title: activeFilters == 0
                          ? context.l10n.searchFiltersAction
                          : '${context.l10n.searchFiltersAction} · ${MaterialLocalizations.of(context).formatDecimal(activeFilters)}',
                      expanded: settings.scheduleFiltersExpanded,
                      onToggle: () => unawaited(
                        ref
                            .read(appSettingsControllerProvider.notifier)
                            .setScheduleFiltersExpanded(
                              !settings.scheduleFiltersExpanded,
                            ),
                      ),
                    ),
                    if (settings.scheduleFiltersExpanded) filters!,
                    const SizedBox(height: BusyMaxSpacing.md),
                  ],
                  _SidebarSectionHeader(
                    title: context.l10n.accounts,
                    options: _SidebarSectionOptions(
                      accounts: accounts
                          .where((account) => !account.isSubscription)
                          .toList(),
                      onAdd: onAddAccount,
                    ),
                  ),
                  if (showAddAccount)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: BusyMaxSpacing.md,
                        vertical: BusyMaxSpacing.sm,
                      ),
                      child: BusyMaxPushButton.standard(
                        key: const ValueKey('schedule-add-account'),
                        onPressed: onAddAccount,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              YaruIcons.plus,
                              size: BusyMaxSizes.iconSm,
                            ),
                            const SizedBox(width: BusyMaxSpacing.sm),
                            Flexible(child: Text(context.l10n.addAccount)),
                          ],
                        ),
                      ),
                    ),
                  for (final account in accounts.where(
                    (account) => !account.isSubscription,
                  ))
                    Padding(
                      padding: const EdgeInsets.only(bottom: BusyMaxSpacing.sm),
                      child: _AccountSourcesGroup(
                        key: ValueKey(('schedule-account', account.id)),
                        account: account,
                        siblingIds: siblingIds,
                      ),
                    ),
                  const SizedBox(height: BusyMaxSpacing.md),
                  _SubscriptionSourcesGroup(
                    accounts: [
                      for (final account in accounts)
                        if (account.isSubscription) account,
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceRow extends ConsumerWidget {
  const _SourceRow({
    super.key,
    required this.account,
    required this.source,
    required this.siblingIds,
  });

  final AccountEntity account;
  final CalendarSourceEntity source;
  final List<String> siblingIds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final providerWebUri = scheduleCalendarProviderWebUri(account, source);
    final capabilities = source.capabilities;
    return _CompactSourceRow(
      title: source.summary,
      leading: _CalendarScheduleVisibilityIcon(
        source: source,
        colorHex: calendarSourceBackgroundColorHex(
          provider: source.provider,
          backgroundColor: source.backgroundColor,
          colorId: source.colorId,
        ),
      ),
      trailing: BusyMaxMenuButton<String>(
        key: ValueKey(('calendar-options', source.id)),
        tooltip: context.l10n.options,
        highlightWhenOpen: false,
        triggerBuilder: _sidebarOptionsTrigger,
        onSelected: (value) {
          switch (value) {
            case 'move-up' || 'move-down':
              _moveSidebarItem(
                ref,
                SidebarOrderSection.calendars,
                source.id,
                value,
                siblingIds,
                accountId: account.id,
              );
            case 'refresh':
              unawaited(
                refreshFromLinux(
                  context,
                  ref,
                  calendarSyncScope(source.accountId, source.id),
                ),
              );
            case 'open':
              if (providerWebUri != null) {
                unawaited(_openProviderWeb(providerWebUri));
              }
            case 'toggle-reminders':
              unawaited(_setCalendarRemindersEnabled(context, ref, source));
            case 'color':
              unawaited(_changeCalendarColor(context, ref, source));
            case 'collection-settings':
              unawaited(
                showLinuxNextcloudCollectionDialog(
                  context,
                  accountId: source.accountId,
                  collectionId: source.davCollectionId!,
                ),
              );
            case 'import':
              unawaited(
                showIcsImportFlow(context, ref, destinationId: source.id),
              );
            case 'rename':
              unawaited(_renameCalendar(context, ref, source));
            case 'delete':
              unawaited(_deleteCalendar(context, ref, source));
          }
        },
        entries: [
          if (source.provider == BusyProvider.nextcloud &&
              source.davCollectionId != null)
            BusyMaxMenuEntry(
              value: 'collection-settings',
              label: context.l10n.nextcloudCollectionSettings,
              icon: Icons.settings_outlined,
            ),
          if (capabilities.canCreateEvents)
            BusyMaxMenuEntry(
              value: 'import',
              label: '${context.l10n.importIcsFile}…',
              icon: YaruIcons.document_open,
            ),
          ..._movementEntries(context, source.id, siblingIds),
          BusyMaxMenuEntry(
            value: 'refresh',
            label: context.l10n.refreshCalendar,
            icon: YaruIcons.refresh,
            enabled:
                account.isSyncEligible &&
                !ref
                    .watch(accountSyncActivityProvider)
                    .busy(calendarSyncScope(source.accountId, source.id)),
            tooltip: account.needsReconnect
                ? accountReconnectRequiredSyncMessage
                : null,
          ),
          if (providerWebUri != null)
            BusyMaxMenuEntry(
              value: 'open',
              label: context.l10n.openInProvider,
              icon: Icons.open_in_browser_outlined,
            ),
          BusyMaxMenuEntry(
            value: 'toggle-reminders',
            label:
                '${context.l10n.eventReminders} — '
                '${source.remindersEnabled ? context.l10n.onState : context.l10n.off}',
            icon: source.remindersEnabled
                ? Icons.notifications_outlined
                : Icons.notifications_off_outlined,
          ),
          BusyMaxMenuEntry(
            value: 'color',
            label: context.l10n.calendarColor,
            icon: Icons.palette_outlined,
            enabled: capabilities.canChangeCalendarColor,
            tooltip: _calendarColorRestriction(context, source),
          ),
          BusyMaxMenuEntry(
            value: 'rename',
            label: capabilities.renameMode == CalendarRenameMode.personal
                ? context.l10n.setCustomCalendarName
                : context.l10n.rename,
            icon: Icons.edit_outlined,
            enabled: capabilities.canRenameCalendar,
            tooltip: _calendarRenameRestriction(context, source),
          ),
          BusyMaxMenuEntry(
            value: 'delete',
            label:
                capabilities.removalMode == CalendarRemovalMode.removeFromList
                ? (source.provider == BusyProvider.nextcloud
                      ? context.l10n.nextcloudRemoveShared
                      : context.l10n.removeFromMyCalendars)
                : context.l10n.delete,
            icon: YaruIcons.trash,
            enabled: capabilities.canRemoveCalendar,
            tooltip: _calendarDeleteRestriction(context, source),
            destructive: true,
          ),
        ],
      ),
    );
  }
}

class _JournalScheduleSourceRow extends ConsumerWidget {
  const _JournalScheduleSourceRow({
    super.key,
    required this.source,
    required this.account,
    required this.siblingIds,
  });

  final DavCollection source;
  final AccountEntity account;
  final List<String> siblingIds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final settings = ref.watch(appSettingsControllerProvider);
    final accountVisible = settings.isAccountVisibleInSchedule(
      source.accountId,
    );
    final visible = accountVisible && source.journalsSelected;
    final collection = ref
        .watch(davCollectionsStreamProvider)
        .valueOrNull
        ?.where((item) => item.id == source.id)
        .firstOrNull;
    final accent = ScheduleItemStyle.sourceColor(
      source.id,
      source.color,
      Theme.of(context).brightness,
    );
    final scope = davCollectionSyncScope(source.accountId, source.id);
    return _CompactSourceRow(
      title: source.displayName,
      leading: ScheduleSidebarVisibilityIcon(
        key: ValueKey(('journal-visibility', source.id)),
        scope: scope,
        label: source.displayName,
        actionLabel: visible ? l10n.hide : l10n.show,
        visible: visible,
        color: accent,
        animate: ref.watch(gtkAnimationsEnabledProvider).valueOrNull != false,
        buttonBuilder: _sidebarVisibilityButton,
        warningIcon: YaruIcons.warning,
        icon: Icon(YaruIcons.book, size: 16, color: accent),
        onPressed: accountVisible
            ? () => unawaited(
                ref
                    .read(davSettingsRepositoryProvider)
                    .setJournalsSelected(source.id, !visible),
              )
            : null,
      ),
      trailing: BusyMaxMenuButton<String>(
        key: ValueKey(('journal-options', source.id)),
        tooltip: l10n.options,
        highlightWhenOpen: false,
        triggerBuilder: _sidebarOptionsTrigger,
        entries: [
          BusyMaxMenuEntry(
            value: 'collection-settings',
            label: l10n.nextcloudCollectionSettings,
            icon: Icons.settings_outlined,
          ),
          ..._movementEntries(context, source.id, siblingIds),
          BusyMaxMenuEntry(
            value: 'refresh',
            label: l10n.refreshJournal,
            icon: YaruIcons.refresh,
            enabled:
                account.isSyncEligible &&
                !ref.watch(accountSyncActivityProvider).busy(scope),
            tooltip: account.needsReconnect
                ? accountReconnectRequiredSyncMessage
                : null,
          ),
          BusyMaxMenuEntry(
            value: 'color',
            label: l10n.journalColor,
            icon: Icons.palette_outlined,
            enabled:
                collection?.capabilities.canMutateCollection == true &&
                account.isSyncEligible,
          ),
          BusyMaxMenuEntry(
            value: 'rename',
            label: l10n.rename,
            icon: Icons.edit_outlined,
            enabled:
                collection?.capabilities.canMutateCollection == true &&
                account.isSyncEligible,
          ),
          BusyMaxMenuEntry(
            value: 'delete',
            label:
                collection?.shared == true &&
                    collection?.provider == BusyProvider.nextcloud
                ? l10n.nextcloudRemoveShared
                : l10n.delete,
            icon: YaruIcons.trash,
            enabled:
                collection != null &&
                account.isSyncEligible &&
                canRemoveJournalCollection(collection),
            destructive: true,
          ),
        ],
        onSelected: (selected) async {
          switch (selected) {
            case 'collection-settings':
              if (account.provider == BusyProvider.nextcloud) {
                await showLinuxNextcloudCollectionDialog(
                  context,
                  accountId: source.accountId,
                  collectionId: source.id,
                  onImportJournal: (settingsContext) => showLinuxJournalDialog(
                    settingsContext,
                    JournalPaneAction.import,
                    sourceId: source.id,
                  ),
                );
              } else {
                await showLinuxCalDavCollectionDialog(context, source.id);
              }
            case 'refresh':
              await refreshFromLinux(context, ref, scope);
            case 'move-up' || 'move-down':
              _moveSidebarItem(
                ref,
                SidebarOrderSection.journals,
                source.id,
                selected,
                siblingIds,
                accountId: source.accountId,
              );
            case 'color' when collection != null:
              final color = await showCalendarColorDialog(
                context,
                provider: account.provider,
                currentBackgroundColor: source.color,
                currentColorId: null,
                title: l10n.journalColor,
              );
              if (!context.mounted || color == null) return;
              await runJournalCollectionAction(
                context,
                () => ref
                    .read(journalCollectionActionsProvider(collection))
                    .update({
                      journalCollectionColorProperty: color.backgroundColor,
                    }),
                (message) => _showCalendarMutationFailure(context, message),
              );
            case 'rename' when collection != null:
              final name = await showBusyMaxTextPrompt(
                context,
                title: l10n.rename,
                label: l10n.title,
                actionLabel: l10n.rename,
                initialValue: collection.name,
              );
              if (!context.mounted ||
                  name == null ||
                  name.trim().isEmpty ||
                  name.trim() == collection.name) {
                return;
              }
              await runJournalCollectionAction(
                context,
                () => ref
                    .read(journalCollectionActionsProvider(collection))
                    .update({journalCollectionNameProperty: name.trim()}),
                (message) => _showCalendarMutationFailure(context, message),
              );
            case 'delete' when collection != null:
              final shared = collection.shared;
              if (!await showBusyMaxConfirm(
                    context,
                    title: shared ? l10n.nextcloudRemoveShared : l10n.delete,
                    message: shared
                        ? l10n.removeCalendarConfirmation(collection.name)
                        : l10n.journalDeleteCollectionConfirmation,
                    confirmLabel: shared ? l10n.removeAction : l10n.delete,
                    destructive: true,
                  ) ||
                  !context.mounted) {
                return;
              }
              await runJournalCollectionAction(
                context,
                ref.read(journalCollectionActionsProvider(collection)).remove,
                (message) => _showCalendarMutationFailure(context, message),
              );
          }
        },
      ),
    );
  }
}

class _CompactSourceRow extends StatelessWidget {
  const _CompactSourceRow({
    required this.title,
    required this.trailing,
    this.leading,
    this.subtitle,
    this.semanticStatus,
  });

  final String title;
  final String? subtitle, semanticStatus;
  final Widget? leading;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: BusyMaxSizes.sidebarRowHeight,
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: _sidebarRowMargin,
        ),
        child: Row(
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: BusyMaxSpacing.sm),
            ],
            Expanded(
              child: Semantics(
                label: [title, ?subtitle, ?semanticStatus].join(', '),
                excludeSemantics: true,
                child: _SidebarIdentity(title: title, subtitle: subtitle),
              ),
            ),
            const SizedBox(width: BusyMaxSpacing.xs),
            trailing,
          ],
        ),
      ),
    );
  }
}

Widget _sidebarVisibilityButton(
  BuildContext context,
  Widget icon,
  String tooltip,
  VoidCallback? onPressed,
) => BusyMaxHeaderIconButton(
  tooltip: tooltip,
  icon: icon,
  onPressed: onPressed,
  fixedSize: const Size.square(BusyMaxSizes.sidebarActionButton),
  iconSize: 26,
  backgroundColor: busyMaxSubtleButtonBackground(context),
  overlayColor: const WidgetStatePropertyAll(Colors.transparent),
);

Widget _sidebarOptionsTrigger(
  BuildContext context,
  BusyMaxMenuTriggerDetails trigger, {
  String? label,
}) => trigger.anchor(
  child: Semantics(
    expanded: trigger.isOpen,
    child: BusyMaxHeaderIconButton(
      tooltip: label ?? context.l10n.options,
      iconSize: BusyMaxSizes.sidebarActionIcon,
      fixedSize: const Size.square(BusyMaxSizes.sidebarActionButton),
      icon: const Icon(YaruIcons.view_more),
      focusNode: trigger.focusNode,
      onPressed: trigger.onPressed,
      foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
      backgroundColor: busyMaxSubtleButtonBackground(context),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
  ),
);

class _AccountSourcesGroup extends ConsumerStatefulWidget {
  const _AccountSourcesGroup({
    super.key,
    required this.account,
    required this.siblingIds,
  });

  final AccountEntity account;
  final List<String> siblingIds;

  @override
  ConsumerState<_AccountSourcesGroup> createState() =>
      _AccountSourcesGroupState();
}

class _AccountSourcesGroupState extends ConsumerState<_AccountSourcesGroup>
    with SingleTickerProviderStateMixin {
  late var _expanded = _initiallyExpanded;
  var _creatingCalendar = false;
  var _creatingTaskList = false;
  late final AnimationController _expansion = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
    value: _expanded ? 1 : 0,
  );
  bool _disableAnimations = false;

  bool get _initiallyExpanded => !ref
      .read(appSettingsControllerProvider)
      .collapsedScheduleAccounts
      .contains(widget.account.id);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disabled = MediaQuery.disableAnimationsOf(context);
    if (disabled != _disableAnimations) {
      _disableAnimations = disabled;
      if (disabled) _expansion.value = _expanded ? 1 : 0;
    }
  }

  @override
  void didUpdateWidget(covariant _AccountSourcesGroup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.account.id != widget.account.id) {
      _expanded = _initiallyExpanded;
      _expansion.value = _expanded ? 1 : 0;
    }
  }

  @override
  void dispose() {
    _expansion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final journals = ref
        .watch(appSettingsControllerProvider)
        .sidebarOrder
        .apply(
          SidebarOrderSection.journals,
          (ref.watch(scheduleJournalSourcesProvider).valueOrNull ?? const [])
              .where((source) => source.accountId == account.id),
          (source) => source.id,
          accountId: account.id,
        );
    final networkAvailability =
        ref.watch(networkAvailabilityProvider).valueOrNull ??
        ref.read(networkConnectivityMonitorProvider).availability;
    final capabilities = AccountCollectionCreationCapabilities.resolve(
      account: account,
      networkAvailability: networkAvailability,
      calendarCreationRunning: _creatingCalendar,
      taskListCreationRunning: _creatingTaskList,
    );
    final headerActions = <_AccountHeaderCollectionAction>[
      if (capabilities.supportsCalendarCreation)
        _AccountHeaderCollectionAction(
          action: AccountHeaderCollectionAction.newCalendar,
          enabled: capabilities.calendarActionEnabled,
        ),
      if (capabilities.supportsTaskListCreation)
        _AccountHeaderCollectionAction(
          action: AccountHeaderCollectionAction.newTaskList,
          enabled: capabilities.taskListActionEnabled,
        ),
      if (capabilities.supportsJournalCreation)
        _AccountHeaderCollectionAction(
          action: AccountHeaderCollectionAction.newJournal,
          enabled: capabilities.journalActionEnabled,
        ),
      _AccountHeaderCollectionAction(
        action: AccountHeaderCollectionAction.refresh,
        separatorBefore:
            capabilities.supportsCalendarCreation ||
            capabilities.supportsTaskListCreation,
        enabled:
            account.hasConnectionIssue ||
            account.isSyncEligible &&
                networkAvailability != NetworkAvailability.offline,
      ),
      const _AccountHeaderCollectionAction(
        action: AccountHeaderCollectionAction.settings,
        enabled: true,
      ),
      if (account.provider == BusyProvider.nextcloud)
        _AccountHeaderCollectionAction(
          action: AccountHeaderCollectionAction.trash,
          enabled: networkAvailability != NetworkAvailability.offline,
        ),
      _AccountHeaderCollectionAction(
        action: AccountHeaderCollectionAction.moveUp,
        separatorBefore: true,
        enabled: widget.siblingIds.indexOf(account.id) > 0,
      ),
      _AccountHeaderCollectionAction(
        action: AccountHeaderCollectionAction.moveDown,
        enabled:
            widget.siblingIds.indexOf(account.id) <
            widget.siblingIds.length - 1,
      ),
    ];
    final settings = ref.watch(appSettingsControllerProvider);
    final sources = !account.calendarsEnabled
        ? const <CalendarSourceEntity>[]
        : settings.sidebarOrder.apply(
            SidebarOrderSection.calendars,
            calendarSourcesShownInSidebar(
              ref
                      .watch(sidebarCalendarSourcesProvider(account.id))
                      .valueOrNull ??
                  const [],
            ),
            (source) => source.id,
            accountId: account.id,
          );
    final lists = settings.sidebarOrder.apply(
      SidebarOrderSection.taskLists,
      (ref.watch(scheduleTaskListsForAccountProvider(account.id)).valueOrNull ??
              const <TaskListEntity>[])
          .where((list) => !list.pendingDelete),
      (list) => list.id,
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
    Widget mixedRow(DavSidebarCollection group, List<String> siblings) =>
        _MixedDavCollectionRow(
          key: ValueKey(('schedule-collection', group.collection.id)),
          account: account,
          group: group,
          siblings: siblings,
        );
    final children = Column(
      children: [
        if (!account.calendarsEnabled)
          BusyMaxActionRow(
            title: context.l10n.calendars,
            leading: const Icon(YaruIcons.calendar),
            subtitle: context.l10n.off,
          )
        else if (sources.isEmpty &&
            !mixed.values.any((group) => group.collection.supportsEvents))
          BusyMaxActionRow(
            title: context.l10n.noCalendarsSynced,
            leading: const Icon(YaruIcons.calendar),
          ),
        for (final source in sources)
          if (mixed[source.davCollectionId] case final group?)
            if (group.section == SidebarOrderSection.calendars &&
                group.itemId == source.id)
              mixedRow(group, calendarIds)
            else
              const SizedBox.shrink()
          else
            _SourceRow(
              key: ValueKey(('schedule-calendar', source.accountId, source.id)),
              account: account,
              source: source,
              siblingIds: calendarIds,
            ),
        if (lists.isEmpty &&
            !mixed.values.any((group) => group.collection.supportsTasks))
          BusyMaxActionRow(title: context.l10n.noTaskListsSynced),
        for (final list in lists)
          if (mixed[list.davCollectionId] case final group?)
            if (group.section == SidebarOrderSection.taskLists &&
                group.itemId == list.id)
              mixedRow(group, taskIds)
            else
              const SizedBox.shrink()
          else
            _TaskListScheduleRow(
              key: ValueKey(('schedule-task-list', list.accountId, list.id)),
              account: account,
              list: list,
              siblingIds: taskIds,
            ),
        for (final journal in journals)
          if (mixed[journal.id] case final group?)
            if (group.section == SidebarOrderSection.journals)
              mixedRow(group, journalIds)
            else
              const SizedBox.shrink()
          else
            _JournalScheduleSourceRow(
              key: ValueKey(('schedule-journal', journal.id)),
              source: journal,
              account: account,
              siblingIds: journalIds,
            ),
        for (final group in mixed.values)
          if (group.section == SidebarOrderSection.journals &&
              !journalIds.contains(group.itemId))
            mixedRow(group, const []),
      ],
    );
    return AnimatedBuilder(
      animation: _expansion,
      child: children,
      builder: (context, child) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AccountHeaderRow(
            account: account,
            expanded: _expanded,
            expansionProgress: _expansion.value,
            onToggleExpanded: _toggleExpanded,
            actions: headerActions,
            onActionSelected: _handleCollectionAction,
          ),
          ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: _expansion.value,
              child: IgnorePointer(
                ignoring: !_expanded,
                child: ExcludeFocus(
                  excluding: !_expanded,
                  child: ExcludeSemantics(
                    excluding: !_expanded,
                    child: TickerMode(enabled: _expanded, child: child!),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _toggleExpanded() {
    setState(() => _expanded = !_expanded);
    unawaited(
      ref
          .read(appSettingsControllerProvider.notifier)
          .setAccountExpandedInSchedule(widget.account.id, _expanded),
    );
    final target = _expanded ? 1.0 : 0.0;
    if (_disableAnimations) {
      _expansion.value = target;
      return;
    }
    final distance = (target - _expansion.value).abs();
    if (distance == 0) return;
    _expansion.animateTo(
      target,
      duration: BusyMaxMotion.accountDisclosure * distance,
      curve: BusyMaxMotion.presentationCurve,
    );
  }

  Future<void> _handleCollectionAction(
    AccountHeaderCollectionAction action,
  ) async {
    switch (action) {
      case AccountHeaderCollectionAction.refresh:
        await refreshFromLinux(
          context,
          ref,
          accountSyncScope(widget.account.id),
        );
      case AccountHeaderCollectionAction.settings:
        await context.push<void>(
          Uri(
            path: '/settings',
            queryParameters: {
              'page': 'accounts',
              'accountDetail': widget.account.id,
            },
          ).toString(),
        );
      case AccountHeaderCollectionAction.trash:
        await showLinuxNextcloudTrashDialog(
          context,
          accountId: widget.account.id,
        );
      case AccountHeaderCollectionAction.moveUp:
      case AccountHeaderCollectionAction.moveDown:
        _moveSidebarItem(
          ref,
          SidebarOrderSection.accounts,
          widget.account.id,
          action == AccountHeaderCollectionAction.moveUp
              ? 'move-up'
              : 'move-down',
          widget.siblingIds,
        );
      case AccountHeaderCollectionAction.newCalendar:
        if (_creatingCalendar) return;
        setState(() => _creatingCalendar = true);
        try {
          await _createAccountCalendar(context, ref, widget.account);
        } finally {
          if (mounted) setState(() => _creatingCalendar = false);
        }
      case AccountHeaderCollectionAction.newTaskList:
        if (_creatingTaskList) return;
        setState(() => _creatingTaskList = true);
        try {
          await _createAccountTaskList(context, ref, widget.account);
        } finally {
          if (mounted) setState(() => _creatingTaskList = false);
        }
      case AccountHeaderCollectionAction.newJournal:
        await showLinuxJournalDialog(
          context,
          JournalPaneAction.createCollection,
          accountId: widget.account.id,
        );
    }
  }
}

class _SidebarIdentity extends StatelessWidget {
  const _SidebarIdentity({
    required this.title,
    this.subtitle,
    this.heading = false,
  });

  final String title;
  final String? subtitle;
  final bool heading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: BusyMaxSpacing.xxs,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: heading ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        if (subtitle != null)
          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

class _SidebarSectionHeader extends StatelessWidget {
  const _SidebarSectionHeader({
    required this.title,
    this.leading,
    this.expanded,
    this.onToggle,
    this.options,
  });

  final String title;
  final Widget? leading, options;
  final bool? expanded;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.symmetric(
      horizontal: BusyMaxSpacing.sm,
    ),
    child: Row(
      children: [
        if (leading != null) ...[
          const SizedBox(width: BusyMaxSpacing.sm),
          ExcludeSemantics(child: leading!),
        ],
        Expanded(
          child: InkWell(
            onTap: onToggle,
            excludeFromSemantics: true,
            canRequestFocus: false,
            child: Semantics(
              container: true,
              header: true,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: BusyMaxSpacing.sm,
                ),
                child: _SidebarIdentity(title: title, heading: true),
              ),
            ),
          ),
        ),
        if (expanded case final bool open)
          Semantics(
            expanded: open,
            child: BusyMaxHeaderIconButton(
              tooltip: open
                  ? MaterialLocalizations.of(context).expandedIconTapHint
                  : MaterialLocalizations.of(context).collapsedIconTapHint,
              icon: Icon(
                open
                    ? Icons.keyboard_arrow_down
                    : BusyMaxGlyphs.collapsedFor(Directionality.of(context)),
              ),
              fixedSize: const Size.square(BusyMaxSizes.sidebarActionButton),
              onPressed: onToggle,
            ),
          ),
        if (options != null) options!,
      ],
    ),
  );
}

enum _SectionAction { add, refresh, show, hide, settings }

class _SidebarSectionOptions extends ConsumerWidget {
  const _SidebarSectionOptions({
    required this.accounts,
    this.subscriptions = false,
    this.subscriptionSources = const [],
    this.onAdd,
  });

  final List<AccountEntity> accounts;
  final bool subscriptions;
  final List<CalendarSourceEntity> subscriptionSources;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final settings = ref.watch(appSettingsControllerProvider);
    final activity = ref.watch(accountSyncActivityProvider);
    final eligible = accounts.where(
      (account) =>
          account.isSyncEligible &&
          !activity.busy(accountSyncScope(account.id)),
    );
    final anyVisible = subscriptions
        ? subscriptionSources.any(
            (source) =>
                source.selected &&
                settings.isAccountVisibleInSchedule(source.accountId),
          )
        : accounts.any(
            (account) => settings.isAccountVisibleInSchedule(account.id),
          );
    final anyHidden = subscriptions
        ? subscriptionSources.any(
            (source) =>
                !source.selected ||
                !settings.isAccountVisibleInSchedule(source.accountId),
          )
        : accounts.any(
            (account) => !settings.isAccountVisibleInSchedule(account.id),
          );
    final section = subscriptions ? l10n.subscribedCalendars : l10n.accounts;
    final optionsLabel = '$section · ${l10n.options}';
    return BusyMaxMenuButton<_SectionAction>(
      key: ValueKey(
        subscriptions
            ? 'subscription-section-options'
            : 'account-section-options',
      ),
      tooltip: optionsLabel,
      triggerBuilder: (context, trigger) =>
          _sidebarOptionsTrigger(context, trigger, label: optionsLabel),
      onSelected: (action) async {
        switch (action) {
          case _SectionAction.add:
            if (subscriptions) {
              await showAddCalendarSubscriptionFlow(context, ref);
            } else {
              onAdd?.call();
            }
          case _SectionAction.refresh:
            for (final account in eligible) {
              if (!context.mounted) break;
              await refreshFromLinux(
                context,
                ref,
                accountSyncScope(account.id),
                inspectFailure: false,
              );
            }
          case _SectionAction.show:
          case _SectionAction.hide:
            final visible = action == _SectionAction.show;
            if (subscriptions) {
              await ref.read(setSubscriptionVisibilityProvider)(
                subscriptionSources.map(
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
          case _SectionAction.settings:
            if (context.mounted) {
              await context.push<void>(
                subscriptions
                    ? '/settings?page=accounts&section=subscriptions'
                    : '/settings?page=accounts',
              );
            }
        }
      },
      entries: [
        BusyMaxMenuEntry(
          value: _SectionAction.add,
          label:
              '${subscriptions ? l10n.subscribeToCalendar : l10n.addAccount}…',
          icon: YaruIcons.plus,
          enabled: subscriptions || onAdd != null,
        ),
        BusyMaxMenuEntry(
          value: _SectionAction.refresh,
          label: l10n.refreshAll,
          icon: YaruIcons.refresh,
          enabled: eligible.isNotEmpty,
        ),
        BusyMaxMenuEntry(
          value: _SectionAction.show,
          label: l10n.showAllSources,
          icon: YaruIcons.eye,
          enabled: anyHidden,
        ),
        BusyMaxMenuEntry(
          value: _SectionAction.hide,
          label: l10n.hideAllSources,
          icon: Icons.visibility_off_outlined,
          enabled: anyVisible,
        ),
        BusyMaxMenuEntry(
          value: _SectionAction.settings,
          label: l10n.settings,
          icon: YaruIcons.settings,
          separatorBefore: true,
        ),
      ],
    );
  }
}

class _SubscriptionSourcesGroup extends ConsumerWidget {
  const _SubscriptionSourcesGroup({required this.accounts});

  final List<AccountEntity> accounts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sources = ref
        .watch(appSettingsControllerProvider)
        .sidebarOrder
        .apply(
          SidebarOrderSection.subscriptions,
          ref.watch(sidebarSubscriptionSourcesProvider).valueOrNull ??
              const <CalendarSourceEntity>[],
          (source) => source.id,
        );
    final settings = ref.watch(appSettingsControllerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SidebarSectionHeader(
          title: context.l10n.subscribedCalendars,
          leading: const AccountProviderIndicator(
            provider: BusyProvider.webCal,
          ),
          expanded: settings.subscribedCalendarsExpanded,
          onToggle: () => unawaited(
            ref
                .read(appSettingsControllerProvider.notifier)
                .setSubscribedCalendarsExpanded(
                  !settings.subscribedCalendarsExpanded,
                ),
          ),
          options: _SidebarSectionOptions(
            accounts: accounts,
            subscriptions: true,
            subscriptionSources: sources,
          ),
        ),
        if (settings.subscribedCalendarsExpanded)
          for (final source in sources)
            if (accounts.any((account) => account.id == source.accountId))
              _SubscriptionSourceRow(
                key: ValueKey(('subscription-source', source.id)),
                source: source,
                address: scheduleAccountSecondaryLabel(
                  accounts.firstWhere(
                    (account) => account.id == source.accountId,
                  ),
                ),
                siblingIds: sources.map((source) => source.id).toList(),
              ),
      ],
    );
  }
}

class _SubscriptionSourceRow extends ConsumerWidget {
  const _SubscriptionSourceRow({
    super.key,
    required this.source,
    required this.siblingIds,
    required this.address,
  });

  final String? address;

  final CalendarSourceEntity source;
  final List<String> siblingIds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _CompactSourceRow(
      title: source.summary,
      subtitle: address,
      semanticStatus: context.l10n.readOnlySharedCollection,
      leading: _CalendarScheduleVisibilityIcon(
        source: source,
        colorHex: source.backgroundColor,
      ),
      trailing: BusyMaxMenuButton<String>(
        key: ValueKey(('subscription-options', source.id)),
        tooltip: context.l10n.options,
        highlightWhenOpen: false,
        triggerBuilder: _sidebarOptionsTrigger,
        onSelected: (value) {
          switch (value) {
            case 'move-up' || 'move-down':
              _moveSidebarItem(
                ref,
                SidebarOrderSection.subscriptions,
                source.id,
                value,
                siblingIds,
              );
            case 'refresh':
              unawaited(
                refreshFromLinux(
                  context,
                  ref,
                  calendarSyncScope(source.accountId, source.id),
                ),
              );
            case 'rename':
              unawaited(_renameSubscriptionSource(context, ref, source));
            case 'color':
              unawaited(_colorSubscriptionSource(context, ref, source));
            case 'export':
              unawaited(
                exportCalendarSubscription(
                  context,
                  ref,
                  source.providerCalendarId,
                ),
              );
            case 'settings':
              unawaited(
                context.push<void>(
                  Uri(
                    path: '/settings',
                    queryParameters: {
                      'page': 'accounts',
                      'subscription': source.providerCalendarId,
                    },
                  ).toString(),
                ),
              );
            case 'unsubscribe':
              unawaited(_unsubscribeSource(context, ref, source));
          }
        },
        entries: [
          ..._movementEntries(context, source.id, siblingIds),
          BusyMaxMenuEntry(
            value: 'refresh',
            label: context.l10n.refreshCalendar,
            icon: YaruIcons.refresh,
          ),
          BusyMaxMenuEntry(
            value: 'rename',
            label: context.l10n.rename,
            icon: Icons.edit_outlined,
          ),
          BusyMaxMenuEntry(
            value: 'color',
            label: context.l10n.calendarColor,
            icon: Icons.palette_outlined,
          ),
          BusyMaxMenuEntry(
            value: 'export',
            label: context.l10n.exportIcsFile,
            icon: Icons.file_download_outlined,
          ),
          BusyMaxMenuEntry(
            value: 'settings',
            label: context.l10n.settings,
            icon: YaruIcons.settings,
          ),
          BusyMaxMenuEntry(
            value: 'unsubscribe',
            label: context.l10n.unsubscribe,
            icon: YaruIcons.trash,
            destructive: true,
          ),
        ],
      ),
    );
  }
}

class _AccountHeaderRow extends ConsumerWidget {
  const _AccountHeaderRow({
    required this.account,
    required this.expanded,
    required this.expansionProgress,
    required this.onToggleExpanded,
    required this.actions,
    required this.onActionSelected,
  });

  final AccountEntity account;
  final bool expanded;
  final double expansionProgress;
  final VoidCallback onToggleExpanded;
  final List<_AccountHeaderCollectionAction> actions;
  final ValueChanged<AccountHeaderCollectionAction> onActionSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = account.provider == BusyProvider.nextcloud
        ? ref
                  .watch(nextcloudPendingInvitationCountProvider(account.id))
                  .valueOrNull ??
              0
        : 0;
    final colorScheme = Theme.of(context).colorScheme;
    final secondaryLabel = scheduleAccountSecondaryLabel(account);
    final hasSecondaryLabel =
        secondaryLabel != null && secondaryLabel.isNotEmpty;
    final providerName = _accountProviderName(context, account.provider);
    final visibility = ScheduleAccountVisibility.fromSources(
      accountId: account.id,
      settings: ref.watch(appSettingsControllerProvider),
      calendars: account.calendarsEnabled
          ? ref.watch(sidebarCalendarSourcesProvider(account.id)).valueOrNull ??
                const <CalendarSourceEntity>[]
          : const <CalendarSourceEntity>[],
      taskLists:
          ref
              .watch(scheduleTaskListsForAccountProvider(account.id))
              .valueOrNull ??
          const <TaskListEntity>[],
      journals:
          (ref.watch(scheduleJournalSourcesProvider).valueOrNull ?? const [])
              .where((source) => source.accountId == account.id),
    );
    final visible = visibility != ScheduleAccountVisibility.hidden;
    final accountSemanticsLabel = [
      providerName,
      account.displayLabel,
      if (hasSecondaryLabel) secondaryLabel,
      if (pending > 0)
        '${context.l10n.nextcloudFederationInvitations} ($pending)',
    ].join(', ');
    final row = ConstrainedBox(
      // Keep the original header height for accounts with a single-line label.
      constraints: const BoxConstraints(
        minHeight: BusyMaxSizes.headerIconButton,
      ),
      child: Row(
        children: [
          ScheduleSidebarVisibilityIcon(
            key: ValueKey(('account-visibility', account.id)),
            scope: accountSyncScope(account.id),
            label: '$providerName, ${account.displayLabel}',
            actionLabel: scheduleAccountVisibilityAction(context, visibility),
            accountVisibility: visibility,
            visible: visible,
            color: colorScheme.onSurfaceVariant,
            animate:
                ref.watch(gtkAnimationsEnabledProvider).valueOrNull != false,
            buttonBuilder: _sidebarVisibilityButton,
            warningIcon: YaruIcons.warning,
            icon: AccountProviderIndicator(
              key: ValueKey(('account-provider-indicator', account.id)),
              provider: account.provider,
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
          const SizedBox(width: BusyMaxSpacing.sm),
          Expanded(
            child: Semantics(
              key: ValueKey(('account-identity', account.id)),
              container: true,
              label: accountSemanticsLabel,
              child: ExcludeSemantics(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SidebarIdentity(
                      title: account.displayLabel,
                      subtitle: hasSecondaryLabel ? secondaryLabel : null,
                      heading: true,
                    ),
                    if (pending > 0)
                      Text(
                        '${context.l10n.nextcloudFederationInvitations} ($pending)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: BusyMaxSpacing.xs),
          BusyMaxHeaderIconButton(
            key: ValueKey(('account-collapse', account.id)),
            tooltip: expanded
                ? MaterialLocalizations.of(context).expandedIconTapHint
                : MaterialLocalizations.of(context).collapsedIconTapHint,
            iconSize: BusyMaxSizes.sidebarActionIcon,
            fixedSize: const Size.square(BusyMaxSizes.sidebarActionButton),
            icon: Transform.rotate(
              angle:
                  expansionProgress *
                  math.pi /
                  2 *
                  (Directionality.of(context) == TextDirection.rtl ? -1 : 1),
              child: Icon(
                BusyMaxGlyphs.collapsedFor(Directionality.of(context)),
                size: 16,
              ),
            ),
            onPressed: onToggleExpanded,
            foregroundColor: colorScheme.onSurfaceVariant,
            backgroundColor: busyMaxSubtleButtonBackground(context),
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          ),
          const SizedBox(width: BusyMaxSpacing.xs),
          BusyMaxMenuButton<AccountHeaderCollectionAction>(
            key: ValueKey(('account-collection-options', account.id)),
            tooltip: context.l10n.options,
            highlightWhenOpen: false,
            triggerBuilder: _sidebarOptionsTrigger,
            onSelected: onActionSelected,
            entries: [
              for (final item in actions)
                BusyMaxMenuEntry(
                  value: item.action,
                  label: switch (item.action) {
                    AccountHeaderCollectionAction.refresh =>
                      context.l10n.refreshAccount,
                    AccountHeaderCollectionAction.settings =>
                      context.l10n.scheduleAccountSettings,
                    AccountHeaderCollectionAction.trash =>
                      context.l10n.nextcloudTrash,
                    AccountHeaderCollectionAction.newCalendar =>
                      '${context.l10n.newCalendar}…',
                    AccountHeaderCollectionAction.newTaskList =>
                      '${context.l10n.newTaskList}…',
                    AccountHeaderCollectionAction.newJournal =>
                      context.l10n.newJournalSource,
                    AccountHeaderCollectionAction.moveUp => context.l10n.moveUp,
                    AccountHeaderCollectionAction.moveDown =>
                      context.l10n.moveDown,
                  },
                  icon: switch (item.action) {
                    AccountHeaderCollectionAction.refresh => YaruIcons.refresh,
                    AccountHeaderCollectionAction.settings =>
                      YaruIcons.settings,
                    AccountHeaderCollectionAction.trash => YaruIcons.trash,
                    AccountHeaderCollectionAction.moveUp => Icons.arrow_upward,
                    AccountHeaderCollectionAction.moveDown =>
                      Icons.arrow_downward,
                    AccountHeaderCollectionAction.newCalendar =>
                      YaruIcons.calendar_new,
                    AccountHeaderCollectionAction.newTaskList =>
                      YaruIcons.unordered_list_new,
                    AccountHeaderCollectionAction.newJournal => YaruIcons.book,
                  },
                  separatorBefore: item.separatorBefore,
                  enabled: item.enabled,
                ),
            ],
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: _sidebarRowMargin,
        top: BusyMaxSpacing.sm,
        end: _sidebarRowMargin,
        bottom: BusyMaxSpacing.xs,
      ),
      child: row,
    );
  }
}

String _accountProviderName(BuildContext context, BusyProvider provider) =>
    switch (provider) {
      BusyProvider.google => context.l10n.googleProvider,
      BusyProvider.microsoft => context.l10n.microsoftProvider,
      BusyProvider.nextcloud => context.l10n.nextcloudProvider,
      BusyProvider.appleICloud => context.l10n.appleICloudProvider,
      BusyProvider.deviceCalendars => 'Device calendars',
      BusyProvider.webCal => 'WebCal',
      BusyProvider.caldav => 'CalDAV',
    };

class _MixedDavCollectionRow extends ConsumerWidget {
  const _MixedDavCollectionRow({
    super.key,
    required this.account,
    required this.group,
    required this.siblings,
  });

  final AccountEntity account;
  final DavSidebarCollection group;
  final List<String> siblings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final collection = group.collection;
    final scope = davCollectionSyncScope(collection.accountId, collection.id);
    final visibleAccount = ref
        .watch(appSettingsControllerProvider)
        .isAccountVisibleInSchedule(account.id);
    final color =
        _colorFromHex(collection.color) ??
        Theme.of(context).colorScheme.onSurfaceVariant;
    final types = [
      if (collection.supportsEvents) l10n.calendarEvents,
      if (collection.supportsTasks) l10n.tasks,
      if (collection.supportsJournals) l10n.journals,
    ].join(', ');
    return _CompactSourceRow(
      title: collection.name,
      semanticStatus: [
        types,
        if (collection.readOnly) l10n.readOnlySharedCollection,
      ].join(', '),
      leading: ScheduleSidebarVisibilityIcon(
        scope: scope,
        label: '${collection.name}, $types',
        actionLabel: scheduleCollectionVisibilityAction(
          context,
          calendar: true,
          accountVisible: visibleAccount,
          visible: group.visible,
        ),
        visible: visibleAccount && group.visible,
        color: color,
        buttonBuilder: _sidebarVisibilityButton,
        warningIcon: YaruIcons.warning,
        icon: Icon(YaruIcons.calendar, color: color),
        onPressed: visibleAccount
            ? () => ref.read(setDavSidebarVisibilityProvider)(
                collection,
                !group.visible,
              )
            : null,
      ),
      trailing: BusyMaxMenuButton<String>(
        key: ValueKey(('mixed-collection-options', collection.id)),
        tooltip: l10n.options,
        triggerBuilder: _sidebarOptionsTrigger,
        onSelected: (action) {
          switch (action) {
            case 'refresh':
              unawaited(refreshFromLinux(context, ref, scope));
            case 'settings':
              unawaited(openLinuxDavResourceSettings(context, collection));
            case 'import':
              unawaited(
                showIcsImportFlow(context, ref, destinationId: collection.id),
              );
            case 'move-up' || 'move-down':
              _moveSidebarItem(
                ref,
                group.section,
                group.itemId,
                action,
                siblings,
                accountId: account.id,
              );
          }
        },
        entries: [
          BusyMaxMenuEntry(
            value: 'refresh',
            label: l10n.refreshCollection,
            icon: YaruIcons.refresh,
            enabled:
                account.isSyncEligible &&
                !ref.watch(accountSyncActivityProvider).busy(scope),
          ),
          if (collection.capabilities.canAttemptCreateEvent ||
              collection.capabilities.canAttemptCreateTask ||
              collection.capabilities.canAttemptCreateJournal)
            BusyMaxMenuEntry(
              value: 'import',
              label: '${l10n.importIcsFile}…',
              icon: YaruIcons.document_open,
            ),
          if (siblings.isNotEmpty)
            ..._movementEntries(context, group.itemId, siblings),
          BusyMaxMenuEntry(
            value: 'settings',
            label: l10n.settings,
            icon: YaruIcons.settings,
          ),
        ],
      ),
    );
  }
}

class _CalendarScheduleVisibilityIcon extends ConsumerWidget {
  const _CalendarScheduleVisibilityIcon({
    required this.source,
    required this.colorHex,
  });

  final CalendarSourceEntity source;
  final String? colorHex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSubscription = source.provider == BusyProvider.webCal;
    final accountVisible = ref
        .watch(appSettingsControllerProvider)
        .isAccountVisibleInSchedule(source.accountId);
    final visible =
        accountVisible &&
        source.selected &&
        isScheduleCalendarAvailable(source);
    final actionable =
        (accountVisible || isSubscription) &&
        isScheduleCalendarAvailable(source);
    final color =
        _colorFromHex(colorHex) ??
        ScheduleItemStyle.deterministicSourceColor(
          source.id,
          Theme.of(context).colorScheme.brightness,
        );
    return ScheduleSidebarVisibilityIcon(
      key: ValueKey(('calendar-visibility', source.id)),
      scope: calendarSyncScope(source.accountId, source.id),
      label: source.summary,
      actionLabel: scheduleCollectionVisibilityAction(
        context,
        calendar: true,
        accountVisible: accountVisible || isSubscription,
        visible: visible,
      ),
      visible: visible,
      color: color,
      animate: ref.watch(gtkAnimationsEnabledProvider).valueOrNull != false,
      buttonBuilder: _sidebarVisibilityButton,
      warningIcon: YaruIcons.warning,
      icon: Icon(YaruIcons.calendar, size: 16, color: color),
      onPressed: actionable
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
    );
  }
}

class _TaskListScheduleRow extends ConsumerWidget {
  const _TaskListScheduleRow({
    super.key,
    required this.account,
    required this.list,
    required this.siblingIds,
  });

  final AccountEntity account;
  final TaskListEntity list;
  final List<String> siblingIds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsControllerProvider);
    final providerWebUri = scheduleTaskProviderWebUri(account);
    final accountVisible = settings.isAccountVisibleInSchedule(list.accountId);
    final visible =
        accountVisible &&
        settings.isTaskListVisibleInSchedule(list.accountId, list.id);
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    final normalizedTitle = list.title.trim();
    final title = normalizedTitle.isEmpty
        ? context.l10n.sourceTaskList
        : normalizedTitle;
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
    final renameRestriction = _taskListRenameRestriction(
      context,
      account,
      list,
      canRename,
    );
    final deleteRestriction = _taskListDeleteRestriction(
      context,
      account,
      list,
      canDelete,
    );
    return _CompactSourceRow(
      title: title,
      leading: ScheduleSidebarVisibilityIcon(
        key: ValueKey(('task-list-visibility', list.accountId, list.id)),
        scope: taskListSyncScope(list.accountId, list.id),
        label: title,
        actionLabel: scheduleCollectionVisibilityAction(
          context,
          calendar: false,
          accountVisible: accountVisible,
          visible: visible,
        ),
        visible: visible,
        color: color,
        animate: ref.watch(gtkAnimationsEnabledProvider).valueOrNull != false,
        buttonBuilder: _sidebarVisibilityButton,
        warningIcon: YaruIcons.warning,
        icon: Icon(YaruIcons.task_list, size: 16, color: color),
        onPressed: accountVisible && !list.pendingDelete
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
      ),
      trailing: BusyMaxMenuButton<String>(
        key: ValueKey(('task-list-options', list.accountId, list.id)),
        tooltip: context.l10n.options,
        highlightWhenOpen: false,
        triggerBuilder: _sidebarOptionsTrigger,
        onSelected: (value) {
          switch (value) {
            case 'move-up' || 'move-down':
              _moveSidebarItem(
                ref,
                SidebarOrderSection.taskLists,
                list.id,
                value,
                siblingIds,
                accountId: account.id,
              );
            case 'resource-settings':
              unawaited(openLinuxTaskListSettings(context, list));
            case 'refresh':
              unawaited(
                refreshFromLinux(
                  context,
                  ref,
                  taskListSyncScope(list.accountId, list.id),
                ),
              );
            case 'open':
              if (providerWebUri != null) {
                unawaited(_openProviderWeb(providerWebUri));
              }
            case 'toggle-reminders':
              unawaited(_setTaskListRemindersEnabled(context, ref, list));
            case 'rename':
              if (canRename) unawaited(_renameTaskList(context, ref, list));
            case 'collection-settings':
              unawaited(
                showLinuxNextcloudCollectionDialog(
                  context,
                  accountId: list.accountId,
                  collectionId: list.davCollectionId!,
                ),
              );
            case 'delete':
              if (canDelete) unawaited(_deleteTaskList(context, ref, list));
          }
        },
        entries: [
          ..._movementEntries(context, list.id, siblingIds),
          if (account.provider == BusyProvider.nextcloud &&
              list.davCollectionId != null)
            BusyMaxMenuEntry(
              value: 'collection-settings',
              label: context.l10n.nextcloudCollectionSettings,
              icon: Icons.settings_outlined,
            ),
          if (list.davCollectionId == null)
            BusyMaxMenuEntry(
              value: 'resource-settings',
              label: context.l10n.settings,
              icon: YaruIcons.settings,
            ),
          BusyMaxMenuEntry(
            value: 'refresh',
            label: context.l10n.refreshList,
            icon: YaruIcons.refresh,
            enabled:
                account.isSyncEligible &&
                !ref
                    .watch(accountSyncActivityProvider)
                    .busy(taskListSyncScope(list.accountId, list.id)),
            tooltip: account.needsReconnect
                ? accountReconnectRequiredSyncMessage
                : null,
          ),
          if (providerWebUri != null)
            BusyMaxMenuEntry(
              value: 'open',
              label: context.l10n.openInProvider,
              icon: Icons.open_in_browser_outlined,
            ),
          BusyMaxMenuEntry(
            value: 'toggle-reminders',
            label:
                '${context.l10n.taskReminders} — '
                '${list.remindersEnabled ? context.l10n.onState : context.l10n.off}',
            icon: list.remindersEnabled
                ? Icons.notifications_outlined
                : Icons.notifications_off_outlined,
          ),
          BusyMaxMenuEntry(
            value: 'rename',
            label: context.l10n.rename,
            icon: Icons.edit_outlined,
            enabled: canRename,
            tooltip: renameRestriction,
          ),
          BusyMaxMenuEntry(
            value: 'delete',
            label:
                account.provider == BusyProvider.nextcloud &&
                    list.isShared == true
                ? context.l10n.unshare
                : context.l10n.delete,
            icon: YaruIcons.trash,
            enabled: canDelete,
            tooltip: deleteRestriction,
            destructive: true,
          ),
        ],
      ),
    );
  }
}

Color? _colorFromHex(String? value) {
  if (value == null || value.isEmpty) {
    return null;
  }
  final hex = value.replaceFirst('#', '');
  final parsed = int.tryParse(hex, radix: 16);
  return parsed == null ? null : Color(0xff000000 | parsed);
}

Future<void> _openProviderWeb(Uri uri) async {
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

String? _taskListRenameRestriction(
  BuildContext context,
  AccountEntity account,
  TaskListEntity list,
  bool enabled,
) {
  if (enabled) return null;
  if (account.provider == BusyProvider.microsoft &&
      !list.canRenameOrDeleteForMicrosoft) {
    return context.l10n.builtInMicrosoftListCannotRenameDelete;
  }
  return context.l10n.readOnlyTaskListCannotRename;
}

String? _taskListDeleteRestriction(
  BuildContext context,
  AccountEntity account,
  TaskListEntity list,
  bool enabled,
) {
  if (enabled) return null;
  if (account.provider == BusyProvider.microsoft &&
      !list.canRenameOrDeleteForMicrosoft) {
    return context.l10n.builtInMicrosoftListCannotRenameDelete;
  }
  return context.l10n.taskListCannotDelete;
}

String? _calendarRenameRestriction(
  BuildContext context,
  CalendarSourceEntity source,
) {
  if (source.capabilities.canRenameCalendar) return null;
  if (!calendarManagementCapabilities(source.provider).supportsRename) {
    return context.l10n.calendarManagementUnsupported;
  }
  return context.l10n.readOnlyCalendar;
}

String? _calendarColorRestriction(
  BuildContext context,
  CalendarSourceEntity source,
) {
  if (source.capabilities.canChangeCalendarColor) return null;
  if (!calendarManagementCapabilities(source.provider).supportsColor) {
    return context.l10n.calendarManagementUnsupported;
  }
  return context.l10n.readOnlyCalendar;
}

String? _calendarDeleteRestriction(
  BuildContext context,
  CalendarSourceEntity source,
) {
  if (source.capabilities.canRemoveCalendar) return null;
  if (!calendarManagementCapabilities(source.provider).supportsDelete) {
    return context.l10n.calendarManagementUnsupported;
  }
  if (source.primaryCalendar) {
    return context.l10n.primaryCalendarCannotDelete;
  }
  return context.l10n.calendarCannotRemove;
}

enum AccountHeaderCollectionAction {
  refresh,
  settings,
  trash,
  newCalendar,
  newTaskList,
  newJournal,
  moveUp,
  moveDown,
}

List<BusyMaxMenuEntry<String>> _movementEntries(
  BuildContext context,
  String id,
  List<String> siblings,
) => [
  BusyMaxMenuEntry(
    value: 'move-up',
    label: context.l10n.moveUp,
    icon: Icons.arrow_upward,
    enabled: siblings.indexOf(id) > 0,
  ),
  BusyMaxMenuEntry(
    value: 'move-down',
    label: context.l10n.moveDown,
    icon: Icons.arrow_downward,
    enabled:
        siblings.contains(id) && siblings.indexOf(id) < siblings.length - 1,
  ),
];

void _moveSidebarItem(
  WidgetRef ref,
  SidebarOrderSection section,
  String id,
  String action,
  List<String> siblings, {
  String? accountId,
}) {
  unawaited(
    ref
        .read(appSettingsControllerProvider.notifier)
        .moveSidebarItem(
          section,
          id,
          action == 'move-up' ? -1 : 1,
          siblings,
          accountId: accountId,
        ),
  );
}

final class _AccountHeaderCollectionAction {
  const _AccountHeaderCollectionAction({
    required this.action,
    required this.enabled,
    this.separatorBefore = false,
  });

  final bool separatorBefore;
  final AccountHeaderCollectionAction action;
  final bool enabled;
}

Future<void> _createAccountCalendar(
  BuildContext context,
  WidgetRef ref,
  AccountEntity account,
) async {
  final title = await showBusyMaxTextPrompt(
    context,
    title: context.l10n.newCalendar,
    label: context.l10n.title,
    actionLabel: context.l10n.create,
  );
  if (!context.mounted || title == null || title.trim().isEmpty) return;
  try {
    final result = await ref
        .read(calendarCollectionCreationServiceProvider)
        .createCalendar(accountId: account.id, title: title);
    if (context.mounted && result.refreshPending) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.calendarCreatedRefreshPending)),
      );
    }
  } on Object catch (error) {
    if (context.mounted) {
      _showCalendarMutationFailure(
        context,
        context.l10n.calendarCreateFailed(
          localizedSyncFailureMessage(
            context.l10n,
            error,
            networkUnavailableMessage: context.l10n.networkOfflineTryAgain,
          ),
        ),
      );
    }
  }
}

Future<void> _createAccountTaskList(
  BuildContext context,
  WidgetRef ref,
  AccountEntity account,
) async {
  final title = await showBusyMaxTextPrompt(
    context,
    title: context.l10n.newTaskList,
    label: context.l10n.title,
    actionLabel: context.l10n.create,
  );
  if (!context.mounted || title == null || title.trim().isEmpty) return;
  try {
    await ref
        .read(taskListsRepositoryForAccountProvider(account.id))
        .createTaskList(title);
  } on Object catch (error) {
    if (context.mounted) {
      if (localizedCollectionRefreshPending(context.l10n, error)
          case final warning?) {
        _showCalendarMutationFailure(context, warning);
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.taskListCreateFailed(
              localizedSyncFailureMessage(
                context.l10n,
                error,
                networkUnavailableMessage: context.l10n.networkOfflineTryAgain,
              ),
            ),
          ),
        ),
      );
    }
  }
}

Future<void> _setCalendarRemindersEnabled(
  BuildContext context,
  WidgetRef ref,
  CalendarSourceEntity source,
) async {
  try {
    await ref
        .read(calendarRepositoryProvider)
        .setSourceRemindersEnabled(source.id, !source.remindersEnabled);
  } on Object {
    if (context.mounted) {
      _showCalendarMutationFailure(context, context.l10n.operationFailed);
    }
  }
}

Future<void> _setTaskListRemindersEnabled(
  BuildContext context,
  WidgetRef ref,
  TaskListEntity list,
) async {
  try {
    await ref
        .read(taskListsRepositoryForAccountProvider(list.accountId))
        .setRemindersEnabled(list.id, !list.remindersEnabled);
  } on Object {
    if (context.mounted) {
      _showCalendarMutationFailure(context, context.l10n.operationFailed);
    }
  }
}

Future<void> _changeCalendarColor(
  BuildContext context,
  WidgetRef ref,
  CalendarSourceEntity source,
) async {
  final choice = await showCalendarColorDialog(
    context,
    provider: source.provider,
    currentBackgroundColor: source.backgroundColor,
    currentColorId: source.colorId,
  );
  if (!context.mounted || choice == null) return;
  try {
    await ref
        .read(calendarRepositoryProvider)
        .setSourceColor(source.id, choice);
    _requestCalendarMutationSync(ref, source.accountId);
  } on Object catch (error) {
    if (context.mounted) {
      if (localizedCollectionRefreshPending(context.l10n, error)
          case final warning?) {
        _showCalendarMutationFailure(context, warning);
        return;
      }
      _showCalendarMutationFailure(
        context,
        context.l10n.calendarUpdateFailed(
          localizedSyncFailureMessage(
            context.l10n,
            error,
            networkUnavailableMessage: context.l10n.networkOfflineTryAgain,
          ),
        ),
      );
    }
  }
}

Future<void> _renameCalendar(
  BuildContext context,
  WidgetRef ref,
  CalendarSourceEntity source,
) async {
  final title = await showBusyMaxTextPrompt(
    context,
    title: source.capabilities.renameMode == CalendarRenameMode.personal
        ? context.l10n.setCustomCalendarName
        : context.l10n.rename,
    label: context.l10n.title,
    actionLabel: source.capabilities.renameMode == CalendarRenameMode.personal
        ? context.l10n.setAction
        : context.l10n.rename,
    initialValue: source.summary,
  );
  if (!context.mounted ||
      title == null ||
      title.trim().isEmpty ||
      title.trim() == source.summary) {
    return;
  }
  try {
    await ref
        .read(calendarRepositoryProvider)
        .renameLocalSource(source.id, title.trim());
    _requestCalendarMutationSync(ref, source.accountId);
  } on Object catch (error) {
    if (context.mounted) {
      if (localizedCollectionRefreshPending(context.l10n, error)
          case final warning?) {
        _showCalendarMutationFailure(context, warning);
        return;
      }
      _showCalendarMutationFailure(
        context,
        context.l10n.calendarUpdateFailed(
          localizedSyncFailureMessage(
            context.l10n,
            error,
            networkUnavailableMessage: context.l10n.networkOfflineTryAgain,
          ),
        ),
      );
    }
  }
}

Future<void> _deleteCalendar(
  BuildContext context,
  WidgetRef ref,
  CalendarSourceEntity source,
) async {
  final removeFromList =
      source.capabilities.removalMode == CalendarRemovalMode.removeFromList;
  final confirmed = await showBusyMaxConfirm(
    context,
    title: removeFromList
        ? (source.provider == BusyProvider.nextcloud
              ? context.l10n.nextcloudRemoveShared
              : context.l10n.removeFromMyCalendars)
        : context.l10n.delete,
    message: removeFromList
        ? context.l10n.removeCalendarConfirmation(source.summary)
        : source.isMixedDavCollection
        ? context.l10n.nextcloudRemoveMixed
        : context.l10n.deleteCalendarConfirmation(source.summary),
    confirmLabel: removeFromList
        ? context.l10n.removeAction
        : context.l10n.delete,
    destructive: true,
  );
  if (!confirmed) {
    return;
  }
  try {
    await ref.read(calendarRepositoryProvider).deleteLocalSource(source.id);
    _requestCalendarMutationSync(ref, source.accountId);
  } on Object catch (error) {
    if (context.mounted) {
      if (localizedCollectionRefreshPending(context.l10n, error)
          case final warning?) {
        _showCalendarMutationFailure(context, warning);
        return;
      }
      final message =
          (error is CalendarMutationNotAllowed &&
                  error.reason ==
                      CalendarMutationDenialReason.pendingChanges) ||
              isDavCollectionPendingChangesError(error)
          ? context.l10n.calendarPendingChangesPreventRemoval
          : context.l10n.calendarDeleteFailed(
              localizedSyncFailureMessage(
                context.l10n,
                error,
                networkUnavailableMessage: context.l10n.networkOfflineTryAgain,
              ),
            );
      _showCalendarMutationFailure(context, message);
    }
  }
}

void _requestCalendarMutationSync(WidgetRef ref, String accountId) {
  ref
      .read(pendingCalendarMutationSyncRequesterForAccountProvider(accountId))
      .request();
}

void _showCalendarMutationFailure(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<void> _renameTaskList(
  BuildContext context,
  WidgetRef ref,
  TaskListEntity list,
) async {
  final title = await showBusyMaxTextPrompt(
    context,
    title: context.l10n.renameList,
    label: context.l10n.title,
    actionLabel: context.l10n.rename,
    initialValue: list.title,
  );
  if (!context.mounted ||
      title == null ||
      title.trim().isEmpty ||
      title.trim() == list.title) {
    return;
  }
  try {
    await ref
        .read(taskListsRepositoryForAccountProvider(list.accountId))
        .renameTaskList(list.id, title.trim());
  } on Object catch (error) {
    if (context.mounted) {
      if (localizedCollectionRefreshPending(context.l10n, error)
          case final warning?) {
        _showCalendarMutationFailure(context, warning);
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.taskListRenameFailed(
              localizedSyncFailureMessage(
                context.l10n,
                error,
                networkUnavailableMessage: context.l10n.networkOfflineTryAgain,
              ),
            ),
          ),
        ),
      );
    }
  }
}

Future<void> _deleteTaskList(
  BuildContext context,
  WidgetRef ref,
  TaskListEntity list,
) async {
  final confirmed = await showBusyMaxConfirm(
    context,
    title: list.isShared == true
        ? (list.davCollectionId != null
              ? context.l10n.nextcloudRemoveShared
              : context.l10n.unshare)
        : context.l10n.deleteList,
    message: list.isShared == true
        ? context.l10n.unshareTaskListConfirmation(list.title)
        : list.isMixedDavCollection
        ? context.l10n.nextcloudRemoveMixed
        : context.l10n.deleteTaskListConfirmation(list.title),
    confirmLabel: list.isShared == true
        ? context.l10n.unshare
        : context.l10n.delete,
    destructive: true,
  );
  if (!confirmed) {
    return;
  }
  try {
    await ref
        .read(taskListsRepositoryForAccountProvider(list.accountId))
        .deleteTaskList(list.id);
  } on Object catch (error) {
    if (context.mounted) {
      if (localizedCollectionRefreshPending(context.l10n, error)
          case final warning?) {
        _showCalendarMutationFailure(context, warning);
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isDavCollectionPendingChangesError(error)
                ? context.l10n.taskListPendingChangesPreventRemoval
                : context.l10n.taskListDeleteFailed(
                    localizedSyncFailureMessage(
                      context.l10n,
                      error,
                      networkUnavailableMessage:
                          context.l10n.networkOfflineTryAgain,
                    ),
                  ),
          ),
        ),
      );
    }
  }
}

Future<WebCalSubscriptionEntity?> _subscriptionForSource(
  WidgetRef ref,
  CalendarSourceEntity source,
) async {
  final subscriptions = await ref
      .read(webCalSubscriptionServiceProvider)
      .listSubscriptions();
  return subscriptions
      .where((subscription) => subscription.calendarSourceId == source.id)
      .firstOrNull;
}

Future<void> _renameSubscriptionSource(
  BuildContext context,
  WidgetRef ref,
  CalendarSourceEntity source,
) async {
  final name = await showBusyMaxTextPrompt(
    context,
    title: context.l10n.rename,
    label: context.l10n.subscriptionName,
    actionLabel: context.l10n.rename,
    initialValue: source.summary,
  );
  if (name == null || !context.mounted) return;
  try {
    final subscription = await _subscriptionForSource(ref, source);
    if (subscription == null) return;
    await ref
        .read(webCalSubscriptionServiceProvider)
        .renameSubscription(subscription.id, name);
  } on Object catch (error) {
    if (context.mounted) _showWebCalError(context, error);
  }
}

Future<void> _colorSubscriptionSource(
  BuildContext context,
  WidgetRef ref,
  CalendarSourceEntity source,
) async {
  final color = await showCalendarColorDialog(
    context,
    provider: BusyProvider.webCal,
    currentBackgroundColor: source.backgroundColor,
    currentColorId: null,
  );
  if (color == null || !context.mounted) return;
  try {
    final subscription = await _subscriptionForSource(ref, source);
    if (subscription == null) return;
    await ref
        .read(webCalSubscriptionServiceProvider)
        .changeSubscriptionColor(subscription.id, color.backgroundColor);
  } on Object catch (error) {
    if (context.mounted) _showWebCalError(context, error);
  }
}

Future<void> _unsubscribeSource(
  BuildContext context,
  WidgetRef ref,
  CalendarSourceEntity source,
) async {
  final confirmed = await showBusyMaxConfirm(
    context,
    title: context.l10n.unsubscribeCalendarTitle(source.summary),
    message: context.l10n.unsubscribeCalendarConfirmation,
    confirmLabel: context.l10n.unsubscribe,
    destructive: true,
  );
  if (!confirmed || !context.mounted) return;
  try {
    final subscription = await _subscriptionForSource(ref, source);
    if (subscription == null) return;
    await ref
        .read(webCalSubscriptionServiceProvider)
        .unsubscribe(subscription.id);
  } on Object catch (error) {
    if (context.mounted) _showWebCalError(context, error);
  }
}

void _showWebCalError(BuildContext context, Object error) {
  final code = switch (error) {
    WebCalSubscriptionException(:final code) => code,
    _ => 'WebCalOperationFailed',
  };
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(context.l10n.subscriptionOperationFailed(code))),
  );
}
