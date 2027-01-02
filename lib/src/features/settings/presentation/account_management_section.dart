import 'dart:async';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busystack_contacts/busystack_contacts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaru/yaru.dart';

import '../../../app/busymax_design.dart';
import '../../../app/providers/account_providers.dart';
import '../../../app/providers/dav_providers.dart';
import '../../../app/providers/linked_account_providers.dart';
import '../../../app/providers/repository_providers.dart';
import '../../../app/providers/schedule_providers.dart';
import '../../../app/providers/sync_providers.dart';
import '../../../contacts/busymax_contacts_controller.dart';
import '../../../dav/mutation/dav_conflict_repository.dart';
import '../../../dav/presentation/nextcloud_collection_dialog.dart';
import '../../../dav/storage/dav_settings_repository.dart';
import '../../../l10n/l10n.dart';
import '../../../l10n/registration_description.dart';
import '../../../schedule/schedule_sidebar_sources.dart';
import '../../../ui/common/nextcloud_certificate_review.dart';
import '../../../ui/linux/nextcloud_certificate_dialog.dart';
import '../../../webcal/webcal_subscription_service.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../accounts/domain/account_connection_state.dart';
import '../../calendar/data/calendar_repository.dart';
import '../../calendar/data/cloud_calendar_sharing_service.dart';
import '../../task_lists/data/task_lists_repository.dart';
import 'account_collection_creation_feedback.dart';
import 'account_settings_feedback.dart';
import 'account_settings_labels.dart';
import 'account_sync_status.dart';
import 'calendar_settings_card.dart';
import 'calendar_subscription_settings.dart';
import 'collection_settings_status.dart';
import 'contact_settings_cards.dart';
import 'dav_settings_cards.dart';
import 'settings_layout.dart';
import 'settings_navigation_row.dart';
import 'task_list_settings_page.dart';

enum AccountSettingsView {
  overview,
  providers,
  contactProviders,
  subscriptions,
}

class AccountManagementSection extends ConsumerWidget {
  const AccountManagementSection({
    super.key,
    required this.selectedAccountId,
    required this.selectedContactAccountId,
    required this.onOpenAccount,
    required this.onOpenContactAccount,
    required this.entryFocusNode,
    required this.accounts,
    required this.googleConfigured,
    required this.microsoftConfigured,
    required this.connectingProvider,
    required this.onAddGoogle,
    required this.onAddMicrosoft,
    required this.onOpenSharedCalendar,
    required this.onManageCalendarSharing,
    required this.onAddApple,
    required this.onAddCalDav,
    required this.onAddNextcloud,
    required this.onCancelConnection,
    required this.onReconnect,
    required this.onMigrate,
    required this.removingAccountIds,
    required this.registrationRecoveryIds,
    required this.refreshingAccountIds,
    required this.onRetryContacts,
    required this.onReconnectContacts,
    required this.onRemoveAccount,
    required this.contactAccounts,
    required this.contactSources,
    required this.busyContactAccountIds,
    required this.onEnableContacts,
    required this.onDisableContacts,
    required this.onSourceEnabled,
    required this.onAddCardDavContacts,
    required this.onAddNextcloudContacts,
    required this.onRemoveContactsOnly,
    required this.davCollections,
    required this.calendarSources,
    required this.onCalendarSelected,
    required this.onCalendarProviderVisibilityChanged,
    required this.davConflicts,
    required this.onRefreshCollections,
    required this.onResolveConflict,
    required this.view,
    required this.onOpenView,
    required this.selectedSubscriptionId,
    required this.onOpenSubscription,
    required this.subscriptions,
    required this.busySubscriptionIds,
    required this.onAddSubscription,
    required this.onRefreshSubscription,
    required this.onRenameSubscription,
    required this.onChangeSubscriptionColor,
    required this.onUnsubscribe,
  });

  final List<AccountEntity> accounts;
  final String? selectedAccountId, selectedContactAccountId;
  final ValueChanged<String> onOpenAccount, onOpenContactAccount;
  final FocusNode Function(String id) entryFocusNode;
  final bool googleConfigured;
  final bool microsoftConfigured;
  final BusyProvider? connectingProvider;
  final VoidCallback onAddGoogle;
  final VoidCallback onAddMicrosoft;
  final void Function(AccountEntity account) onOpenSharedCalendar;
  final void Function(AccountEntity account) onManageCalendarSharing;
  final VoidCallback onAddApple;
  final VoidCallback onAddCalDav;
  final VoidCallback onAddNextcloud;
  final VoidCallback onCancelConnection;
  final void Function(AccountEntity account) onReconnect;
  final void Function(AccountEntity account) onMigrate;
  final Set<String> removingAccountIds;
  final Set<String> registrationRecoveryIds, refreshingAccountIds;
  final void Function(ContactAccount) onRetryContacts, onReconnectContacts;
  final void Function(AccountEntity account) onRemoveAccount;
  final List<ContactAccount> contactAccounts;
  final List<BusyMaxContactSourceSetting> contactSources;
  final Set<String> busyContactAccountIds;
  final void Function(AccountEntity account) onEnableContacts;
  final void Function(ContactAccount account) onDisableContacts;
  final Future<void> Function(String sourceKey, bool enabled) onSourceEnabled;
  final VoidCallback onAddCardDavContacts;
  final VoidCallback onAddNextcloudContacts;
  final void Function(ContactAccount account) onRemoveContactsOnly;
  final List<DavCollectionSettingsEntity> davCollections;
  final List<CalendarSourceEntity> calendarSources;
  final void Function(CalendarSourceEntity source, bool selected)
  onCalendarSelected;
  final void Function(CalendarSourceEntity source, bool visible)
  onCalendarProviderVisibilityChanged;
  final List<DavConflictEntity> davConflicts;
  final void Function(AccountEntity account) onRefreshCollections;
  final void Function(
    DavConflictEntity conflict,
    DavConflictResolution resolution,
  )
  onResolveConflict;
  final AccountSettingsView view;
  final ValueChanged<AccountSettingsView> onOpenView;
  final String? selectedSubscriptionId;
  final ValueChanged<String> onOpenSubscription;
  final List<WebCalSubscriptionEntity> subscriptions;
  final Set<String> busySubscriptionIds;
  final VoidCallback onAddSubscription;
  final void Function(WebCalSubscriptionEntity subscription)
  onRefreshSubscription;
  final void Function(WebCalSubscriptionEntity subscription)
  onRenameSubscription;
  final void Function(WebCalSubscriptionEntity subscription)
  onChangeSubscriptionColor;
  final void Function(WebCalSubscriptionEntity subscription) onUnsubscribe;

  List<Widget> _contactConnectionOptions(
    BuildContext context,
    AccountEntity account,
  ) {
    final contact = contactAccounts
        .where(
          (c) =>
              c.id ==
              BusyMaxContactsController.linkedContactAccountId(account.id),
        )
        .firstOrNull;
    if (contact == null) return const [];
    final busy =
        busyContactAccountIds.contains(account.id) ||
        busyContactAccountIds.contains(contact.id);
    return [
      BusyMaxActionRow(
        title: context.l10n.contactsRetrySync,
        leading: const Icon(YaruIcons.sync),
        onTap: busy || !contact.enabled ? null : () => onRetryContacts(contact),
      ),
      BusyMaxActionRow(
        title:
            '${context.l10n.reconnectAccount} · ${context.l10n.contactsTitle}',
        leading: const Icon(YaruIcons.refresh),
        onTap: busy ? null : () => onReconnectContacts(contact),
      ),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final connecting = connectingProvider != null;
    final overview =
        selectedAccountId == null &&
        selectedContactAccountId == null &&
        selectedSubscriptionId == null &&
        view == AccountSettingsView.overview;
    final subscription = subscriptions
        .where((item) => item.id == selectedSubscriptionId)
        .firstOrNull;
    if (selectedSubscriptionId != null ||
        view == AccountSettingsView.subscriptions) {
      return SettingsPageLayout(
        children: [
          if (subscription != null)
            CalendarSubscriptionDetails(
              subscription: subscription,
              busy: busySubscriptionIds.contains(subscription.id),
              onRefresh: () => onRefreshSubscription(subscription),
              onRename: () => onRenameSubscription(subscription),
              onChangeColor: () => onChangeSubscriptionColor(subscription),
              onUnsubscribe: () => onUnsubscribe(subscription),
            )
          else
            CalendarSubscriptionsCard(
              subscriptions: subscriptions,
              onAdd: onAddSubscription,
              onOpen: onOpenSubscription,
            ),
        ],
      );
    }

    if (view == AccountSettingsView.providers ||
        view == AccountSettingsView.contactProviders) {
      final contacts = view == AccountSettingsView.contactProviders;
      final providers = contacts
          ? [
              (
                BusyProvider.caldav,
                l10n.contactsAddCardDav,
                onAddCardDavContacts,
                null,
                'add-carddav-contacts',
              ),
              (
                BusyProvider.nextcloud,
                connectingProvider == BusyProvider.nextcloud
                    ? l10n.waitingForNextcloud
                    : l10n.addNextcloudAccount,
                onAddNextcloudContacts,
                null,
                'add-nextcloud-contacts',
              ),
            ]
          : [
              (
                BusyProvider.google,
                connectingProvider == BusyProvider.google
                    ? l10n.waitingForGoogleSignIn
                    : l10n.addGoogleAccount,
                googleConfigured ? onAddGoogle : null,
                googleConfigured ? null : l10n.providerNotConfigured,
                'add-account-google',
              ),
              (
                BusyProvider.microsoft,
                connectingProvider == BusyProvider.microsoft
                    ? l10n.waitingForMicrosoftSignIn
                    : l10n.addMicrosoftAccount,
                microsoftConfigured ? onAddMicrosoft : null,
                microsoftConfigured ? null : l10n.providerNotConfigured,
                'add-account-microsoft',
              ),
              (
                BusyProvider.nextcloud,
                connectingProvider == BusyProvider.nextcloud
                    ? l10n.waitingForNextcloud
                    : l10n.addNextcloudAccount,
                onAddNextcloud,
                null,
                'add-account-nextcloud',
              ),
              (
                BusyProvider.appleICloud,
                connectingProvider == BusyProvider.appleICloud
                    ? l10n.waitingForAppleICloud
                    : l10n.addAppleICloudAccount,
                onAddApple,
                null,
                'add-account-icloud',
              ),
              (
                BusyProvider.caldav,
                l10n.addCalDavAccount,
                onAddCalDav,
                null,
                'add-account-caldav',
              ),
            ];
      return SettingsPageLayout(
        children: [
          BusyMaxGroupedList(
            filled: true,
            children: [
              for (final (provider, name, action, subtitle, key) in providers)
                SettingsNavigationRow(
                  key: ValueKey(key),
                  title: name,
                  subtitle: subtitle,
                  leading: AccountProviderIndicator(provider: provider),
                  onOpen: connecting ? null : action,
                ),
              if (connecting)
                BusyMaxActionRow(
                  title: l10n.cancelAccountConnection,
                  leading: const Icon(YaruIcons.window_close),
                  onTap: onCancelConnection,
                ),
            ],
          ),
        ],
      );
    }

    return SettingsPageLayout(
      children: [
        if (!overview && connecting)
          BusyMaxGroupedList(
            filled: true,
            children: [
              BusyMaxActionRow(
                title: l10n.cancelAccountConnection,
                leading: const Icon(YaruIcons.window_close),
                onTap: onCancelConnection,
              ),
            ],
          ),
        if (overview) ...[
          _AccountsLoadState(state: ref.watch(accountManagementStreamProvider)),
          BusyMaxGroupedList(
            title: l10n.accounts,
            filled: true,
            children: [
              for (final account in accounts)
                _AccountOverviewRow(
                  key: ValueKey('account-entry-${account.id}'),
                  account: account,
                  focusNode: entryFocusNode('account:${account.id}'),
                  onOpen: () => onOpenAccount(account.id),
                ),
              SettingsNavigationRow(
                key: const ValueKey('settings-add-account'),
                title: l10n.addAccount,
                leading: const Icon(YaruIcons.plus),
                focusNode: entryFocusNode('add-account'),
                onOpen: () => onOpenView(AccountSettingsView.providers),
              ),
            ],
          ),
        ],
        if (selectedAccountId != null &&
            !accounts.any((a) => a.id == selectedAccountId))
          _AccountsLoadState(
            state: ref.watch(accountManagementStreamProvider),
            missingAccount: true,
          ),
        for (final account in accounts.where((a) => a.id == selectedAccountId))
          _AccountSettingsGroup(
            key: ValueKey('account-detail-${account.id}'),
            account: account,
            actions: _AccountManagementCard(
              account: account,
              removing: removingAccountIds.contains(account.id),
              onReconnect: connecting || removingAccountIds.contains(account.id)
                  ? null
                  : () => onReconnect(account),
              refreshing: refreshingAccountIds.contains(account.id),
              onRefreshCollections:
                  !refreshingAccountIds.contains(account.id) &&
                      (account.isSyncEligible ||
                          account.provider == BusyProvider.nextcloud &&
                              (account.connectionState ==
                                      AccountConnectionState
                                          .permissionChanged ||
                                  account.connectionState ==
                                      AccountConnectionState
                                          .unsupportedServerProfile))
                  ? () => onRefreshCollections(account)
                  : null,
              registrationRecovery: registrationRecoveryIds.contains(
                account.id,
              ),
              onReplaceRegistration: () => onMigrate(account),
            ),
            subsections: [
              _AccountSyncStatusCard(account: account),
              if (account.calendarsEnabled &&
                  (account.provider == BusyProvider.google ||
                      account.provider == BusyProvider.microsoft))
                CalendarSettingsCard(
                  account: account,
                  sources: [
                    for (final source in calendarSources)
                      if (source.accountId == account.id) source,
                  ],
                  onSelected: onCalendarSelected,
                  onProviderVisibilityChanged:
                      onCalendarProviderVisibilityChanged,
                ),
              if (!account.provider.isDav && account.isTaskCapable)
                BusyMaxGroupedList(
                  title: l10n.taskContent,
                  filled: true,
                  children: [
                    for (final list
                        in ref.watch(scheduleTaskListsProvider).valueOrNull ??
                            const <TaskListEntity>[])
                      if (list.accountId == account.id)
                        SettingsNavigationRow(
                          title: list.title,
                          leading: const Icon(YaruIcons.task_list),
                          onOpen: () =>
                              openLinuxTaskListSettings(context, list),
                        ),
                  ],
                ),
              if (account.provider.isDav)
                DavCollectionsCard(
                  account: account,
                  collections: [
                    for (final collection in davCollections)
                      if (collection.accountId == account.id &&
                          (collection.supportsEvents ||
                              collection.supportsTasks ||
                              collection.supportsJournals))
                        collection,
                  ],
                ),
              if (davConflicts.any(
                (conflict) => conflict.accountId == account.id,
              ))
                DavConflictsCard(
                  conflicts: [
                    for (final conflict in davConflicts)
                      if (conflict.accountId == account.id) conflict,
                  ],
                  onResolve: onResolveConflict,
                ),
              if (account.provider == BusyProvider.nextcloud ||
                  account.provider == BusyProvider.caldav)
                BusyMaxGroupedList(
                  filled: true,
                  children: [
                    BusyMaxActionRow(
                      title: context.l10n.privateServerCertificates,
                      leading: const Icon(Icons.verified_user_outlined),
                      onTap: () => manageNextcloudCertificates(
                        ref,
                        account.id,
                        (data) => context.mounted
                            ? showLinuxNextcloudCertificate(context, data)
                            : Future.value(null),
                      ),
                    ),
                    if (account.provider == BusyProvider.nextcloud &&
                        ref.watch(
                          nextcloudFederationAvailableProvider(account.id),
                        ))
                      BusyMaxActionRow(
                        title:
                            '${context.l10n.nextcloudFederationInvitations} (${ref.watch(nextcloudPendingInvitationCountProvider(account.id)).valueOrNull ?? 0})',
                        leading: const Icon(Icons.mark_email_unread_outlined),
                        onTap: () => showLinuxNextcloudFederationDialog(
                          context,
                          accountId: account.id,
                        ),
                      ),
                    if (account.provider == BusyProvider.nextcloud)
                      BusyMaxActionRow(
                        title: context.l10n.nextcloudTrash,
                        leading: const Icon(YaruIcons.trash),
                        onTap: () => showLinuxNextcloudTrashDialog(
                          context,
                          accountId: account.id,
                        ),
                      ),
                  ],
                ),

              if (account.provider == BusyProvider.google ||
                  account.provider == BusyProvider.microsoft ||
                  account.provider == BusyProvider.nextcloud)
                ContactsSettingsCard(
                  onReplaceRegistration: () => onMigrate(account),
                  account: account,
                  contactAccount: contactAccounts
                      .where(
                        (candidate) =>
                            candidate.id ==
                            BusyMaxContactsController.linkedContactAccountId(
                              account.id,
                            ),
                      )
                      .firstOrNull,
                  sources: [
                    for (final setting in contactSources)
                      if (setting.source.accountId ==
                          BusyMaxContactsController.linkedContactAccountId(
                            account.id,
                          ))
                        setting,
                  ],
                  busy:
                      busyContactAccountIds.contains(account.id) ||
                      busyContactAccountIds.contains(
                        BusyMaxContactsController.linkedContactAccountId(
                          account.id,
                        ),
                      ),
                  onEnableRead: () => onEnableContacts(account),
                  onRetry: onRetryContacts,
                  onReconnect: onReconnectContacts,
                  onDisable: () {
                    final contact = contactAccounts
                        .where(
                          (candidate) =>
                              candidate.id ==
                              BusyMaxContactsController.linkedContactAccountId(
                                account.id,
                              ),
                        )
                        .firstOrNull;
                    if (contact != null) onDisableContacts(contact);
                  },
                  onSourceEnabled: onSourceEnabled,
                ),
              if (account.provider == BusyProvider.microsoft &&
                  account.isSignedIn)
                BusyMaxGroupedList(
                  filled: true,
                  children: [
                    BusyMaxActionRow(
                      title: context.l10n.openSharedCalendar,
                      leading: const Icon(YaruIcons.calendar),
                      onTap: () => onOpenSharedCalendar(account),
                    ),
                  ],
                ),
              if (account.isSignedIn &&
                  calendarSources.any(
                    (source) =>
                        source.accountId == account.id &&
                        CloudCalendarSharingService.canManageSource(source),
                  ))
                BusyMaxGroupedList(
                  filled: true,
                  children: [
                    BusyMaxActionRow(
                      title: context.l10n.manageCalendarSharing,
                      leading: const Icon(YaruIcons.user),
                      onTap: () => onManageCalendarSharing(account),
                    ),
                  ],
                ),
              if (account.provider == BusyProvider.google ||
                  account.provider == BusyProvider.microsoft)
                _RegistrationAccountCard(
                  account: account,
                  onReconnect:
                      connecting || removingAccountIds.contains(account.id)
                      ? null
                      : () => onReconnect(account),
                  onMigrate: () => onMigrate(account),
                  additionalRows: _contactConnectionOptions(context, account),
                ),
              if (account.provider.isDav)
                Padding(
                  padding: const EdgeInsets.only(top: BusyMaxSpacing.lg),
                  child: YaruExpandable(
                    key: ValueKey('account-advanced-${account.id}'),
                    header: Text(
                      l10n.advancedSection,
                      style: busyMaxSectionHeaderStyle(context),
                    ),
                    expandIconSemanticLabel: l10n.advancedSection,
                    child: BusyMaxGroupedList(
                      filled: true,
                      children: [
                        BusyMaxActionRow(
                          key: ValueKey('reconnect-account-${account.id}'),
                          title: l10n.reconnectAccount,
                          leading: const Icon(YaruIcons.refresh),
                          onTap:
                              connecting ||
                                  removingAccountIds.contains(account.id)
                              ? null
                              : () => onReconnect(account),
                        ),
                        ..._contactConnectionOptions(context, account),
                      ],
                    ),
                  ),
                ),
              BusyMaxGroupedList(
                filled: true,
                children: [
                  BusyMaxActionRow(
                    key: ValueKey('remove-account-${account.id}'),
                    title: removingAccountIds.contains(account.id)
                        ? l10n.removingAccount
                        : l10n.removeAccount,
                    subtitle: l10n.removeAccountDescription,
                    leading: Icon(
                      YaruIcons.trash,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    enabled: !removingAccountIds.contains(account.id),
                    onTap: removingAccountIds.contains(account.id)
                        ? null
                        : () => onRemoveAccount(account),
                  ),
                ],
              ),
            ],
          ),
        if (selectedAccountId == null)
          ContactsOnlySettingsCard(
            key: ValueKey(
              'contact-details-${selectedContactAccountId ?? 'overview'}',
            ),
            selectedAccountId: selectedContactAccountId,
            onOpenAccount: onOpenContactAccount,
            entryFocusNode: entryFocusNode,
            accountState: ref.watch(busyMaxContactAccountsProvider),
            independentIds: ref.watch(independentContactAccountIdsProvider),
            sources: contactSources,
            busyAccountIds: busyContactAccountIds,
            onAdd: () => onOpenView(AccountSettingsView.contactProviders),
            onRemove: onRemoveContactsOnly,
            onRetry: onRetryContacts,
            onReconnect: onReconnectContacts,
            onSourceEnabled: onSourceEnabled,
          ),
        if (overview)
          CalendarSubscriptionsCard(
            subscriptions: subscriptions,
            onAdd: onAddSubscription,
            onOpen: onOpenSubscription,
          ),
      ],
    );
  }
}

class _AccountsLoadState extends StatelessWidget {
  const _AccountsLoadState({required this.state, this.missingAccount = false});
  final AsyncValue<List<AccountEntity>> state;
  final bool missingAccount;
  @override
  Widget build(BuildContext context) => state.hasError
      ? BusyMaxActionRow(
          title: context.l10n.accountsLoadFailed,
          leading: const Icon(YaruIcons.warning),
        )
      : state.isLoading
      ? BusyMaxActionRow(
          title: context.l10n.accountsLoading,
          leading: const YaruCircularProgressIndicator(),
        )
      : missingAccount
      ? BusyMaxActionRow(title: context.l10n.scheduleAccountUnavailable)
      : const SizedBox.shrink();
}

class _AccountOverviewRow extends ConsumerWidget {
  const _AccountOverviewRow({
    super.key,
    required this.account,
    required this.focusNode,
    required this.onOpen,
  });
  final AccountEntity account;
  final FocusNode focusNode;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(accountSyncStatusProvider(account));
    return SettingsNavigationRow(
      focusNode: focusNode,
      title: account.displayLabel,
      subtitle: [
        scheduleAccountSecondaryLabel(account) ??
            accountProviderLabel(context, account.provider),
        if (sync.needsAttention) sync.label(context),
      ].join(' · '),
      leading: AccountProviderIndicator(provider: account.provider),
      onOpen: onOpen,
    );
  }
}

class _AccountSyncStatusCard extends ConsumerWidget {
  const _AccountSyncStatusCard({required this.account});
  final AccountEntity account;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final activity = ref.watch(accountSyncActivityProvider);
    final times = ref.watch(accountDomainSyncTimesProvider(account.id));
    final dav = account.provider.isDav;
    final collections = ref.watch(davCollectionsStreamProvider);
    final discoveryFailed =
        dav &&
        ref
                .watch(davAccountDiscoveryProvider(account.id))
                .valueOrNull
                ?.lastDiscoveryErrorCode !=
            null;
    Widget domain(String domain, String label) {
      final selected = collections.valueOrNull
          ?.where(
            (c) =>
                c.accountId == account.id &&
                (domain == 'calendar'
                    ? c.supportsEvents && c.eventsSelected
                    : c.supportsTasks && c.tasksSelected),
          )
          .toList();
      DateTime? last = times.valueOrNull?[domain];
      if (dav &&
          selected?.isNotEmpty == true &&
          selected!.every((c) => c.lastSyncAtUtc != null)) {
        last = selected
            .map((c) => c.lastSyncAtUtc!)
            .reduce((a, b) => a.isBefore(b) ? a : b);
      }
      final running =
          activity.isRunning(account.id, domain) ||
          dav && activity.isRunning(account.id, 'dav');
      final error = activity.failure(account.id, domain);
      final calendarUnavailable =
          domain == 'calendar' &&
          ref
                  .watch(calendarSourcesStreamProvider)
                  .valueOrNull
                  ?.any(
                    (s) =>
                        s.accountId == account.id &&
                        s.accessRole == 'unavailable',
                  ) ==
              true;
      final collectionError =
          discoveryFailed ||
          dav && selected?.any((c) => c.syncErrorCode != null) == true;
      final loadFailed =
          (dav ? collections.hasError : times.hasError) ||
          domain == 'calendar' &&
              ref.watch(calendarSourcesStreamProvider).hasError;
      final loading = dav ? collections.isLoading : times.isLoading;
      final message = running
          ? l10n.traySyncing
          : error != null
          ? AccountSettingsFeedback.fromError(l10n, error).message
          : loadFailed
          ? l10n.collectionsLoadFailed
          : collectionError || calendarUnavailable
          ? l10n.cachedSyncError
          : loading
          ? l10n.collectionsLoading
          : l10n.syncNoRecord;
      final subtitle = [
        if (running ||
            loading ||
            loadFailed ||
            error != null ||
            collectionError ||
            calendarUnavailable ||
            last == null)
          message,
        if (last != null)
          l10n.davLastSuccessfulSync(formatDavDateTime(context, last)),
      ].join('\n');
      return BusyMaxActionRow(
        key: ValueKey('account-sync-$domain-${account.id}'),
        title: label,
        subtitle: subtitle,
        subtitleWidget: Text(subtitle),
        leading: Icon(
          error != null || collectionError || calendarUnavailable || loadFailed
              ? YaruIcons.warning
              : domain == 'calendar'
              ? YaruIcons.calendar
              : YaruIcons.checkmark,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: BusyMaxSpacing.lg),
      child: YaruExpandable(
        key: ValueKey('account-sync-details-${account.id}'),
        header: Text(
          l10n.accountSyncDetails,
          style: busyMaxSectionHeaderStyle(context),
        ),
        expandIconSemanticLabel: l10n.accountSyncDetails,
        child: BusyMaxGroupedList(
          filled: true,
          children: [
            BusyMaxActionRow(
              title: l10n.davConnectionState,
              subtitle: accountConnectionStateLabel(context, account),
            ),
            BusyMaxActionRow(
              title: l10n.sync,
              subtitleWidget: Text(
                ref.watch(accountSyncStatusProvider(account)).label(context),
              ),
            ),
            if (account.calendarsEnabled) domain('calendar', l10n.calendar),
            if (account.isTaskCapable) domain('tasks', l10n.tasks),
          ],
        ),
      ),
    );
  }
}

class _AccountSettingsGroup extends StatelessWidget {
  const _AccountSettingsGroup({
    super.key,
    required this.account,
    required this.actions,
    required this.subsections,
  });

  final AccountEntity account;
  final Widget actions;
  final List<Widget> subsections;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            key: ValueKey('settings-account-heading-${account.id}'),
            accountProviderLabel(context, account.provider),
            style: busyMaxSectionHeaderStyle(context),
          ),
        ),
        const SizedBox(height: BusyMaxSpacing.xs),
        Text(accountIdentityLabel(context, account)),
        actions,
        ...subsections,
      ],
    );
  }
}

class _AccountManagementCard extends ConsumerWidget {
  const _AccountManagementCard({
    required this.account,
    required this.removing,
    required this.refreshing,
    required this.onReconnect,
    required this.onRefreshCollections,
    required this.registrationRecovery,
    required this.onReplaceRegistration,
  });
  final AccountEntity account;
  final bool removing, refreshing, registrationRecovery;
  final VoidCallback? onReconnect, onRefreshCollections;
  final VoidCallback onReplaceRegistration;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final primary = registrationRecovery
        ? AccountSettingsFeedback(
            AccountSettingsFailure.registration,
            l10n.accountRegistrationStatus,
            AccountSettingsRecovery.replaceRegistration,
          )
        : primaryAccountFeedback(context, ref, account);
    final activity = ref.watch(accountSyncActivityProvider);
    VoidCallback? recovery(AccountSettingsRecovery action, {String? domain}) =>
        switch (action) {
          AccountSettingsRecovery.reviewCertificate => () => unawaited(
            manageNextcloudCertificates(
              ref,
              account.id,
              (data) => context.mounted
                  ? showLinuxNextcloudCertificate(context, data)
                  : Future.value(null),
            ),
          ),
          AccountSettingsRecovery.reconnect => onReconnect,
          AccountSettingsRecovery.replaceRegistration => onReplaceRegistration,
          AccountSettingsRecovery.revalidate =>
            account.provider == BusyProvider.nextcloud
                ? onRefreshCollections
                : onReconnect,
          AccountSettingsRecovery.retry =>
            domain == null
                ? onRefreshCollections
                : () async {
                    try {
                      final operations = ref.read(
                        accountSyncOperationsProvider,
                      );
                      if (domain == 'calendar') {
                        await operations.syncCalendar(account.id, full: false);
                      } else {
                        await operations.syncTasks(account.id, full: false);
                      }
                    } on Object catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              AccountSettingsFeedback.fromError(
                                context.l10n,
                                error,
                              ).message,
                            ),
                          ),
                        );
                      }
                    }
                  },
        };
    String recoveryLabel(AccountSettingsRecovery action) => switch (action) {
      AccountSettingsRecovery.reviewCertificate => l10n.reviewServerCertificate,
      AccountSettingsRecovery.reconnect => l10n.reconnectAccount,
      AccountSettingsRecovery.replaceRegistration => l10n.registrationReplace,
      AccountSettingsRecovery.revalidate =>
        account.provider == BusyProvider.nextcloud
            ? l10n.revalidateAccount
            : l10n.reconnectAccount,
      AccountSettingsRecovery.retry => l10n.retry,
    };
    Widget failureRow(AccountSettingsFeedback feedback, {String? domain}) =>
        BusyMaxActionRow(
          key: ValueKey(
            domain == null
                ? 'account-primary-feedback-${account.id}'
                : 'account-domain-feedback-$domain-${account.id}',
          ),
          title: domain == null
              ? feedback.message
              : domain == 'calendar'
              ? l10n.calendar
              : l10n.tasks,
          titleWidget: domain == null ? Text(feedback.message) : null,
          subtitle: domain == null ? null : feedback.message,
          subtitleWidget: domain == null ? null : Text(feedback.message),
          leading: const Icon(YaruIcons.warning),
          trailing: BusyMaxPushButton.standard(
            key: ValueKey(
              registrationRecovery && domain == null
                  ? 'replace-registration-recovery-${account.id}'
                  : domain == null
                  ? 'account-recovery-${account.id}'
                  : 'account-domain-recovery-$domain-${account.id}',
            ),
            onPressed:
                removing ||
                    refreshing ||
                    domain != null && activity.isRunning(account.id, domain)
                ? null
                : recovery(feedback.recovery, domain: domain),
            child: Text(
              refreshing ? l10n.traySyncing : recoveryLabel(feedback.recovery),
            ),
          ),
        );
    return BusyMaxGroupedList(
      filled: true,
      children: [
        if (account.provider.isDav &&
            ref
                .watch(accountCollectionCreationFailuresProvider(account.id))
                .isNotEmpty)
          AccountCollectionCreationFeedback(
            accountId: account.id,
            dismissButtonBuilder: (_, onPressed, label) =>
                BusyMaxPushButton.standard(
                  onPressed: onPressed,
                  child: Text(label),
                ),
          ),
        if (primary != null)
          failureRow(primary)
        else ...[
          BusyMaxActionRow(
            title: l10n.refreshAccount,
            leading: const Icon(YaruIcons.sync),
            onTap: removing || refreshing ? null : onRefreshCollections,
          ),
          if (account.provider == BusyProvider.google ||
              account.provider == BusyProvider.microsoft)
            for (final domain in [
              if (account.calendarsEnabled) 'calendar',
              if (account.isTaskCapable) 'tasks',
            ])
              if (activity.failure(account.id, domain) case final error?)
                failureRow(
                  AccountSettingsFeedback.fromError(l10n, error),
                  domain: domain,
                ),
        ],
      ],
    );
  }
}

class _RegistrationAccountCard extends ConsumerWidget {
  const _RegistrationAccountCard({
    required this.account,
    required this.onMigrate,
    required this.onReconnect,
    this.additionalRows = const [],
  });
  final AccountEntity account;
  final VoidCallback onMigrate;
  final VoidCallback? onReconnect;
  final List<Widget> additionalRows;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaries = ref.watch(registrationSummariesProvider);
    final summary = summaries.valueOrNull?[account.id];
    final l10n = context.l10n;
    return YaruExpandable(
      key: ValueKey('account-advanced-${account.id}'),
      header: Text(
        l10n.advancedSection,
        style: busyMaxSectionHeaderStyle(context),
      ),
      expandIconSemanticLabel: l10n.advancedSection,
      child: BusyMaxGroupedList(
        filled: true,
        children: [
          BusyMaxActionRow(
            key: ValueKey('reconnect-account-${account.id}'),
            title: l10n.reconnectAccount,
            leading: const Icon(YaruIcons.refresh),
            onTap: onReconnect,
          ),
          BusyMaxActionRow(
            title: summaries.isLoading
                ? l10n.accountLoadingSignInSettings
                : summaries.hasError
                ? l10n.oauthSecureStorageUnavailable
                : summary == null
                ? l10n.registrationUnresolved
                : l10n.registrationDescription(summary),
            subtitle: summary?.showRetirementNotice == true
                ? l10n.registrationRetirementNotice(
                    account.provider.displayName,
                    account.provider == BusyProvider.google
                        ? l10n.registrationGoogleProject
                        : l10n.registrationMicrosoftApp,
                  )
                : null,
          ),
          BusyMaxActionRow(
            title: summary?.showRetirementNotice == true
                ? l10n.registrationMigrate
                : l10n.registrationReplace,
            onTap: onMigrate,
          ),
          ...additionalRows,
        ],
      ),
    );
  }
}
