import 'dart:async';

import 'package:busymax/src/core/auth/oauth_models.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busystack_contacts/busystack_contacts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaru/yaru.dart';

import '../../../app/busymax_design.dart';
import '../../../app/providers/linked_account_providers.dart';
import '../../../contacts/busymax_contacts_controller.dart';
import '../../../contacts/dav_contacts_enrollment.dart';
import '../../../l10n/contacts_error_description.dart';
import '../../../l10n/l10n.dart';
import '../../../ui/common/nextcloud_certificate_review.dart';
import '../../../ui/linux/nextcloud_certificate_dialog.dart';
import '../../accounts/data/accounts_repository.dart';
import 'account_settings_feedback.dart';
import 'settings_layout.dart';

class _IndependentContactOverviewRow extends ConsumerWidget {
  const _IndependentContactOverviewRow({
    super.key,
    required this.account,
    required this.focusNode,
    required this.onOpen,
    required this.busy,
  });
  final ContactAccount account;
  final FocusNode focusNode;
  final VoidCallback onOpen;
  final bool busy;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final server = ref.watch(independentContactServerProvider(account.id));
    final status = busy
        ? l10n.traySyncing
        : server.isLoading
        ? l10n.accountsLoading
        : !account.enabled
        ? l10n.contactsSuggestionsDisabled
        : account.errorCode != null
        ? _contactErrorMessage(context, account.errorCode!)
        : l10n.contactsSuggestionsEnabled;
    final identity = [
      account.subject,
      if (server.valueOrNull != null) server.valueOrNull.toString(),
      if (server.hasError) l10n.oauthSecureStorageUnavailable,
      status,
    ].where((s) => s.isNotEmpty).join(' · ');
    return BusyMaxActionRow(
      focusNode: focusNode,
      title: account.displayName,
      titleWidget: Text(account.displayName),
      subtitle: identity,
      subtitleWidget: Text(identity),
      leading: const Icon(YaruIcons.user),
      trailing: Icon(
        Directionality.of(context) == TextDirection.rtl
            ? YaruIcons.pan_start
            : YaruIcons.pan_end,
      ),
      onTap: onOpen,
    );
  }
}

class _IndependentContactIdentity extends ConsumerWidget {
  const _IndependentContactIdentity({required this.account});
  final ContactAccount account;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final server = ref.watch(independentContactServerProvider(account.id));
    return server.when(
      data: (uri) =>
          uri == null ? const SizedBox.shrink() : Text(uri.toString()),
      loading: () => Text(context.l10n.accountsLoading),
      error: (_, _) => Text(context.l10n.oauthSecureStorageUnavailable),
    );
  }
}

AccountSettingsRecovery _contactRecovery(String? code) {
  if (code == 'reconnect-required' || code == 'linked-parent-removed') {
    return AccountSettingsRecovery.reconnect;
  }
  final parts = code?.split(':') ?? const <String>[];
  if (parts.length < 2) return AccountSettingsRecovery.retry;
  if (parts.first == 'contacts') {
    return const ['authentication', 'permission'].contains(parts[1])
        ? AccountSettingsRecovery.reconnect
        : AccountSettingsRecovery.retry;
  }
  if (parts.first == 'oauth') {
    final kind = OAuthFailureKind.values
        .where((k) => k.name == parts[1])
        .firstOrNull;
    return switch (kind) {
      OAuthFailureKind.registrationUnavailable ||
      OAuthFailureKind.clientRejected ||
      OAuthFailureKind.configuration =>
        AccountSettingsRecovery.replaceRegistration,
      OAuthFailureKind.expiredGrant ||
      OAuthFailureKind.permission ||
      OAuthFailureKind.wrongAccount ||
      OAuthFailureKind.identityUnverified => AccountSettingsRecovery.reconnect,
      _ => AccountSettingsRecovery.retry,
    };
  }
  return AccountSettingsRecovery.retry;
}

String _contactErrorMessage(BuildContext context, String code) {
  final parts = code.split(':');
  if (parts.length >= 2 &&
      (parts.first == 'contacts' && parts[1] == 'offline' ||
          parts.first == 'oauth' &&
              const ['network', 'timeout'].contains(parts[1]))) {
    return context.l10n.accountServiceUnreachable;
  }
  return _contactRecovery(code) == AccountSettingsRecovery.replaceRegistration
      ? context.l10n.accountRegistrationStatus
      : localizedContactsStatus(context.l10n, code);
}

class ContactsSettingsCard extends ConsumerWidget {
  const ContactsSettingsCard({
    super.key,
    required this.account,
    required this.contactAccount,
    required this.sources,
    required this.busy,
    required this.onEnableRead,
    required this.onDisable,
    required this.onSourceEnabled,
    required this.onRetry,
    required this.onReconnect,
    required this.onReplaceRegistration,
  });

  final AccountEntity account;
  final ContactAccount? contactAccount;
  final List<BusyMaxContactSourceSetting> sources;
  final bool busy;
  final VoidCallback onEnableRead;
  final VoidCallback onReplaceRegistration;
  final VoidCallback onDisable;
  final Future<void> Function(String sourceKey, bool enabled) onSourceEnabled;
  final void Function(ContactAccount) onRetry, onReconnect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contact = contactAccount;
    final l10n = context.l10n;
    final contactState = ref.watch(busyMaxContactAccountsProvider);
    final sourceState = ref.watch(busyMaxContactSourceSettingsProvider);
    if (contactState.isLoading && !contactState.hasValue) {
      return BusyMaxGroupedList(
        title: l10n.contactsTitle,
        filled: true,
        children: [BusyMaxActionRow(title: l10n.accountsLoading)],
      );
    }
    if (contactState.hasError && !contactState.hasValue) {
      return BusyMaxGroupedList(
        title: l10n.contactsTitle,
        filled: true,
        children: [
          BusyMaxActionRow(
            title: l10n.contactsSyncFailed,
            onTap: () => ref.invalidate(busyMaxContactAccountsProvider),
          ),
        ],
      );
    }
    final recovery = _contactRecovery(contact?.errorCode);
    final needsRecovery =
        contact?.enabled == true && contact?.errorCode != null;
    return BusyMaxGroupedList(
      title: l10n.contactsTitle,
      titleStyle: settingsAccountSubsectionStyle(context),
      description: l10n.accountContactSuggestions,
      filled: true,
      children: [
        if (busy)
          BusyMaxActionRow(
            title: l10n.traySyncing,
            leading: const YaruCircularProgressIndicator(),
          ),
        if (contact == null)
          BusyMaxActionRow(
            key: ValueKey('enable-contacts-read-${account.id}'),
            title: l10n.contactsEnableSuggestions,
            subtitle: account.provider == BusyProvider.nextcloud
                ? l10n.contactsReadOnlyUse
                : l10n.contactsReadPermissionDescription,
            leading: const Icon(YaruIcons.user),
            onTap: busy ? null : onEnableRead,
          )
        else ...[
          BusyMaxSwitchRow(
            key: ValueKey('enable-contacts-read-${account.id}'),
            title: l10n.contactsEnableSuggestions,
            subtitle: l10n.contactsReadOnlyUse,
            value: contact.enabled,
            enabled: !busy,
            leading: const Icon(YaruIcons.user),
            onChanged: (enabled) => enabled ? onEnableRead() : onDisable(),
          ),
          if (needsRecovery)
            BusyMaxActionRow(
              title: _contactErrorMessage(context, contact.errorCode!),
              titleWidget: Text(
                _contactErrorMessage(context, contact.errorCode!),
              ),
              leading: const Icon(YaruIcons.warning),
              trailing: BusyMaxPushButton.standard(
                key: ValueKey('reconnect-contacts-${account.id}'),
                onPressed: busy
                    ? null
                    : recovery == AccountSettingsRecovery.replaceRegistration
                    ? onReplaceRegistration
                    : recovery == AccountSettingsRecovery.reconnect
                    ? () => onReconnect(contact)
                    : () => onRetry(contact),
                child: Text(
                  recovery == AccountSettingsRecovery.replaceRegistration
                      ? l10n.registrationReplace
                      : recovery == AccountSettingsRecovery.reconnect
                      ? l10n.reconnectAccount
                      : l10n.contactsRetrySync,
                ),
              ),
            ),
          if (sourceState.hasError)
            BusyMaxActionRow(
              title: l10n.contactsSourcesUnavailable,
              trailing: BusyMaxPushButton.standard(
                onPressed: () =>
                    ref.invalidate(busyMaxContactSourceSettingsProvider),
                child: Text(l10n.retry),
              ),
            ),
          if (sources.isEmpty && !needsRecovery && !sourceState.hasError)
            BusyMaxActionRow(
              title: sourceState.isLoading
                  ? l10n.collectionsLoading
                  : l10n.contactsNoAddressBooks,
            ),
          for (final setting in sources)
            _ContactSourceSettingsRow(
              setting: setting,
              onChanged: (enabled) =>
                  onSourceEnabled(setting.source.key, enabled),
            ),
        ],
      ],
    );
  }
}

class ContactsOnlySettingsCard extends ConsumerWidget {
  const ContactsOnlySettingsCard({
    super.key,
    required this.selectedAccountId,
    required this.onOpenAccount,
    required this.entryFocusNode,
    required this.accountState,
    required this.independentIds,
    required this.sources,
    required this.busyAccountIds,
    required this.onAddCardDav,
    required this.onAddNextcloud,
    required this.onRemove,
    required this.onSourceEnabled,
    required this.onRetry,
    required this.onReconnect,
  });
  final String? selectedAccountId;
  final ValueChanged<String> onOpenAccount;
  final FocusNode Function(String) entryFocusNode;
  final AsyncValue<List<ContactAccount>> accountState;
  final AsyncValue<Set<String>> independentIds;
  final List<BusyMaxContactSourceSetting> sources;
  final Set<String> busyAccountIds;
  final VoidCallback onAddCardDav, onAddNextcloud;
  final void Function(ContactAccount) onRemove, onRetry, onReconnect;
  final Future<void> Function(String, bool) onSourceEnabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // Cached values remain useful during refresh and failure. An unavailable
    // inventory still has its own status; it is never a successful empty list.
    final accounts = [
      for (final account in accountState.valueOrNull ?? <ContactAccount>[])
        if (independentIds.valueOrNull?.contains(account.id) == true) account,
    ];
    final accountsFailed = accountState.hasError && !accountState.isLoading;
    final independentIdsFailed =
        independentIds.hasError && !independentIds.isLoading;
    final inventoryFailed = accountsFailed || independentIdsFailed;
    final inventoryLoading = accountState.isLoading || independentIds.isLoading;
    void retryInventory() {
      if (accountsFailed) {
        ref.invalidate(busyMaxContactAccountsProvider);
      }
      if (independentIdsFailed) {
        ref.invalidate(independentContactAccountIdsProvider);
      }
    }

    Widget inventoryFailure() => BusyMaxActionRow(
      key: const ValueKey('contacts-inventory-error'),
      title: l10n.contactsAccountsUnavailable,
      leading: const Icon(YaruIcons.warning),
      trailing: BusyMaxPushButton.standard(
        key: const ValueKey('contacts-inventory-retry'),
        onPressed: retryInventory,
        child: Text(l10n.retry),
      ),
    );
    if (selectedAccountId != null) {
      final sourceState = ref.watch(busyMaxContactSourceSettingsProvider);
      final account = accounts
          .where((a) => a.id == selectedAccountId)
          .firstOrNull;
      if (account == null) {
        return inventoryFailed
            ? inventoryFailure()
            : BusyMaxActionRow(title: l10n.accountsLoading);
      }
      final busy = busyAccountIds.contains(account.id);
      final recovery = _contactRecovery(account.errorCode);
      final reconnect =
          !account.enabled || recovery != AccountSettingsRecovery.retry;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              account.displayName,
              style: settingsSectionHeaderStyle(context),
            ),
          ),
          const SizedBox(height: BusyMaxSpacing.xs),
          Text(account.subject),
          _IndependentContactIdentity(account: account),
          BusyMaxGroupedList(
            title: l10n.contactsTitle,
            description: l10n.contactsOnlyDescription,
            filled: true,
            children: [
              FutureBuilder<bool>(
                future: ref.watch(
                  independentNextcloudContactProvider(account.id).future,
                ),
                builder: (context, snapshot) => snapshot.data == true
                    ? BusyMaxActionRow(
                        title: l10n.privateServerCertificates,
                        leading: const Icon(Icons.verified_user_outlined),
                        onTap: busy
                            ? null
                            : () => manageNextcloudCertificates(
                                ref,
                                account.id,
                                (data) => context.mounted
                                    ? showLinuxNextcloudCertificate(
                                        context,
                                        data,
                                      )
                                    : Future.value(null),
                                contactsOnly: true,
                              ),
                      )
                    : const SizedBox.shrink(),
              ),
              if (busy)
                BusyMaxActionRow(
                  title: l10n.traySyncing,
                  leading: const YaruCircularProgressIndicator(),
                ),
              if (!account.enabled || account.errorCode != null)
                BusyMaxActionRow(
                  title: account.errorCode == null
                      ? l10n.contactsSuggestionsDisabled
                      : _contactErrorMessage(context, account.errorCode!),
                  titleWidget: Text(
                    account.errorCode == null
                        ? l10n.contactsSuggestionsDisabled
                        : _contactErrorMessage(context, account.errorCode!),
                  ),
                  leading: Icon(
                    account.errorCode == null
                        ? YaruIcons.user
                        : YaruIcons.warning,
                  ),
                  trailing: BusyMaxPushButton.standard(
                    key: ValueKey('contact-account-recovery-${account.id}'),
                    onPressed: busy
                        ? null
                        : reconnect
                        ? () => onReconnect(account)
                        : () => onRetry(account),
                    child: Text(
                      reconnect
                          ? l10n.reconnectAccount
                          : l10n.contactsRetrySync,
                    ),
                  ),
                ),
              for (final setting in sources.where(
                (s) => s.source.accountId == account.id,
              ))
                _ContactSourceSettingsRow(
                  setting: setting,
                  onChanged: (enabled) =>
                      onSourceEnabled(setting.source.key, enabled),
                ),
              if (sourceState.hasError)
                BusyMaxActionRow(
                  title: l10n.contactsSourcesUnavailable,
                  trailing: BusyMaxPushButton.standard(
                    onPressed: () =>
                        ref.invalidate(busyMaxContactSourceSettingsProvider),
                    child: Text(l10n.retry),
                  ),
                ),
              if (account.enabled &&
                  account.errorCode == null &&
                  !sourceState.hasError &&
                  !sources.any((s) => s.source.accountId == account.id))
                BusyMaxActionRow(
                  title: sourceState.isLoading
                      ? l10n.collectionsLoading
                      : l10n.contactsNoAddressBooks,
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: BusyMaxSpacing.lg),
            child: YaruExpandable(
              header: Text(
                l10n.advancedSection,
                style: settingsSectionHeaderStyle(context),
              ),
              key: ValueKey('contact-account-advanced-${account.id}'),
              expandIconSemanticLabel: l10n.advancedSection,
              child: BusyMaxGroupedList(
                filled: true,
                children: [
                  BusyMaxActionRow(
                    title: l10n.reconnectAccount,
                    leading: const Icon(YaruIcons.refresh),
                    onTap: busy ? null : () => onReconnect(account),
                  ),
                  BusyMaxActionRow(
                    title: l10n.contactsRetrySync,
                    leading: const Icon(YaruIcons.sync),
                    onTap: busy || !account.enabled
                        ? null
                        : () => onRetry(account),
                  ),
                ],
              ),
            ),
          ),
          BusyMaxGroupedList(
            filled: true,
            children: [
              BusyMaxActionRow(
                key: ValueKey('remove-contacts-only-${account.id}'),
                title: l10n.removeAction,
                leading: Icon(
                  YaruIcons.trash,
                  color: Theme.of(context).colorScheme.error,
                ),
                onTap: busy ? null : () => onRemove(account),
              ),
            ],
          ),
        ],
      );
    }
    return BusyMaxGroupedList(
      title: l10n.contactsIndependentAccounts,
      titleStyle: settingsSectionHeaderStyle(context),
      description: l10n.contactsOnlyDescription,
      filled: true,
      children: [
        BusyMaxActionRow(
          key: const ValueKey('add-carddav-contacts'),
          title: l10n.contactsAddCardDav,
          leading: const Icon(YaruIcons.plus),
          onTap: onAddCardDav,
        ),
        BusyMaxActionRow(
          key: const ValueKey('add-nextcloud-contacts'),
          title: l10n.contactsAddNextcloud,
          leading: const Icon(YaruIcons.plus),
          onTap: onAddNextcloud,
        ),
        if (inventoryLoading)
          BusyMaxActionRow(
            key: const ValueKey('contacts-inventory-loading'),
            title: l10n.accountsLoading,
          ),
        if (inventoryFailed) inventoryFailure(),
        for (final account in accounts)
          _IndependentContactOverviewRow(
            key: ValueKey('contact-account-entry-${account.id}'),
            account: account,
            busy: busyAccountIds.contains(account.id),
            focusNode: entryFocusNode('contacts:${account.id}'),
            onOpen: () => onOpenAccount(account.id),
          ),
      ],
    );
  }
}

class _ContactSourceSettingsRow extends StatefulWidget {
  const _ContactSourceSettingsRow({
    required this.setting,
    required this.onChanged,
  });
  final BusyMaxContactSourceSetting setting;
  final Future<void> Function(bool) onChanged;
  @override
  State<_ContactSourceSettingsRow> createState() =>
      _ContactSourceSettingsRowState();
}

class _ContactSourceSettingsRowState extends State<_ContactSourceSettingsRow> {
  bool _pending = false;
  late bool _value = widget.setting.enabled;
  String? _error;
  @override
  void didUpdateWidget(covariant _ContactSourceSettingsRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.setting.enabled != widget.setting.enabled) {
      _value = widget.setting.enabled;
    }
  }

  Future<void> _toggle(bool value) async {
    if (_pending) return;
    setState(() {
      _pending = true;
      _error = null;
    });
    try {
      await widget.onChanged(value);
      if (mounted) setState(() => _value = value);
    } on Object {
      if (mounted) {
        setState(() => _error = context.l10n.contactsPreferenceFailed);
      }
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) => BusyMaxActionRow(
    title: widget.setting.source.name,
    subtitle: _error ?? context.l10n.contactsUseForAttendees,
    leading: const Icon(YaruIcons.user),
    trailing: _pending
        ? const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(),
          )
        : YaruSwitch(
            key: ValueKey('contact-source-${widget.setting.source.key}'),
            value: _value,
            onChanged: (value) => unawaited(_toggle(value)),
          ),
  );
}

class CardDavContactsDialog extends StatefulWidget {
  const CardDavContactsDialog({super.key});

  @override
  State<CardDavContactsDialog> createState() => _CardDavContactsDialogState();
}

class _CardDavContactsDialogState extends State<CardDavContactsDialog> {
  final _label = TextEditingController();
  final _server = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();

  @override
  void initState() {
    super.initState();
    for (final controller in [_label, _server, _username, _password]) {
      controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    for (final controller in [_label, _server, _username, _password]) {
      controller
        ..removeListener(_changed)
        ..dispose();
    }
    super.dispose();
  }

  void _changed() => setState(() {});

  DavContactsEnrollment? get _input => DavContactsEnrollment.parse(
    label: _label.text,
    server: _server.text,
    username: _username.text,
    password: _password.text,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final input = _input;
    return BusyMaxDialogShell(
      title: l10n.contactsAddCardDav,
      maxWidth: BusyMaxSizes.compactDetailsWidth,
      // The shared shell names the content list `children`; its action bar is
      // intentionally specified afterwards for visual reading order.
      // ignore: sort_child_properties_last
      children: [
        TextField(
          key: const ValueKey('carddav-contacts-label'),
          controller: _label,
          decoration: InputDecoration(labelText: l10n.subscriptionName),
        ),
        const SizedBox(height: BusyMaxSpacing.md),
        TextField(
          key: const ValueKey('carddav-contacts-server'),
          controller: _server,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(labelText: l10n.contactsServerUrlLabel),
        ),
        const SizedBox(height: BusyMaxSpacing.md),
        TextField(
          key: const ValueKey('carddav-contacts-username'),
          controller: _username,
          decoration: InputDecoration(labelText: l10n.contactsUsernameLabel),
        ),
        const SizedBox(height: BusyMaxSpacing.md),
        TextField(
          key: const ValueKey('carddav-contacts-password'),
          controller: _password,
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
          decoration: InputDecoration(labelText: l10n.contactsPasswordLabel),
        ),
        const SizedBox(height: BusyMaxSpacing.md),
        Text(l10n.contactsReadOnlyUse),
      ],
      actions: [
        BusyMaxPushButton.standard(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
        BusyMaxPushButton.suggested(
          key: const ValueKey('confirm-carddav-contacts'),
          onPressed: input == null
              ? null
              : () => Navigator.of(context).pop(input),
          child: Text(l10n.connectAccountAction),
        ),
      ],
    );
  }
}
