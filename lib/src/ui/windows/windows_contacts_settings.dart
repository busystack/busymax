import 'dart:async';

import 'package:busystack_contacts/busystack_contacts.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../app/app_bootstrap.dart';
import '../../contacts/dav_contacts_enrollment.dart';
import '../../l10n/contacts_error_description.dart';
import '../../l10n/l10n.dart';
import '../../providers/busy_provider.dart';
import '../common/nextcloud_certificate_review.dart';
import 'windows_nextcloud_certificate_dialog.dart';

class WindowsContactsSettings extends ConsumerStatefulWidget {
  const WindowsContactsSettings({super.key});
  @override
  ConsumerState<WindowsContactsSettings> createState() =>
      _WindowsContactsSettingsState();
}

class _WindowsContactsSettingsState
    extends ConsumerState<WindowsContactsSettings> {
  bool _pending = false;
  String? _error;
  Future<void> _run(Future<void> Function() action) async {
    if (_pending) return;
    setState(() {
      _pending = true;
      _error = null;
    });
    try {
      await action();
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = localizedContactsError(context.l10n, error));
      }
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  Widget _action(String label, Future<void> Function() action) => Button(
    onPressed: _pending ? null : () => unawaited(_run(action)),
    child: Text(label),
  );

  Future<void> _add(bool nextcloud) async {
    final input = await showDialog<DavContactsEnrollment>(
      context: context,
      builder: (_) => _DavDialog(nextcloud: nextcloud),
    );
    if (!mounted || input == null) return;
    {
      final controller = ref.read(busyMaxContactsControllerProvider);
      final id = const Uuid().v7();
      if (nextcloud) {
        await controller.addNextcloudContactsOnly(
          reviewCanonicalServer: (entered, canonical) => mounted
              ? showWindowsNextcloudCanonicalServer(context, entered, canonical)
              : Future.value(false),
          reviewCertificate: (challenge, owner) => reviewNextcloudCertificate(
            challenge,
            owner,
            (data) => mounted
                ? showWindowsNextcloudCertificate(context, data)
                : Future.value(null),
          ),
          id: id,
          label: input.label,
          server: input.server,
        );
      } else {
        await controller.addCardDavContactsOnly(
          id: id,
          label: input.label,
          server: input.server,
          username: input.username,
          password: input.password,
        );
      }
    }
  }

  Future<void> _chooseProvider() async {
    final l10n = context.l10n;
    final provider = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => ContentDialog(
        title: Text(l10n.addContactAccount),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(FluentIcons.cloud),
              title: Text(l10n.nextcloudProvider),
              onPressed: () => Navigator.pop(dialogContext, true),
            ),
            ListTile(
              leading: const Icon(FluentIcons.contact),
              title: Text(l10n.contactsAddCardDav),
              onPressed: () => Navigator.pop(dialogContext, false),
            ),
          ],
        ),
        actions: [
          Button(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.cancel),
          ),
        ],
      ),
    );
    if (mounted && provider != null) {
      await _run(() => _add(provider));
    }
  }

  Future<void> _reconnect(ContactAccount account) async {
    final controller = ref.read(busyMaxContactsControllerProvider);
    final parent = await controller.store.linkedBusyMaxAccount(account.id);
    if (parent != null ||
        account.provider != ContactProviderKind.carddav ||
        await controller.isIndependentNextcloud(account.id)) {
      await controller.reconnectContactsAccount(account.id);
      return;
    }
    if (!mounted) return;
    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _DavReconnectDialog(),
    );
    if (!mounted || password == null) return;
    await controller.reconnectDavContactsOnly(account.id, password: password);
  }

  @override
  Widget build(BuildContext context) {
    final parents =
        ref.watch(accountManagementStreamProvider).valueOrNull ?? const [];
    final accounts =
        ref.watch(busyMaxContactAccountsProvider).valueOrNull ??
        const <ContactAccount>[];
    final sources =
        ref.watch(busyMaxContactSourceSettingsProvider).valueOrNull ?? const [];
    final controller = ref.read(busyMaxContactsControllerProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.contactAccountsHeading),
            if (accounts.isEmpty) Text(context.l10n.contactsLinkedDescription),
            for (final parent in parents.where(
              (p) => [
                BusyProvider.google,
                BusyProvider.microsoft,
                BusyProvider.nextcloud,
              ].contains(p.provider),
            )) ...[
              Text('${context.l10n.contactsTitle}: ${parent.displayLabel}'),
              Text(
                parent.provider == BusyProvider.nextcloud
                    ? context.l10n.contactsNextcloudReuse
                    : context.l10n.contactsReadPermissionDescription,
              ),
              _action(
                context.l10n.contactsEnableSuggestions,
                () => parent.provider == BusyProvider.nextcloud
                    ? controller.enableLinkedNextcloudContacts(parent.id)
                    : controller.enableLinkedContacts(parent.id),
              ),
            ],
            for (final account in accounts) ...[
              Text(
                '${account.displayName} · ${context.l10n.contactsReadOnlyUse} · ${account.enabled ? context.l10n.contactsSuggestionsEnabled : context.l10n.off}',
              ),
              if (account.errorCode != null)
                Text(localizedContactsStatus(context.l10n, account.errorCode!)),
              Wrap(
                spacing: 8,
                children: [
                  if (account.provider == ContactProviderKind.carddav)
                    FutureBuilder<bool>(
                      future: ref.watch(
                        independentNextcloudContactProvider(account.id).future,
                      ),
                      builder: (context, snapshot) => snapshot.data == true
                          ? _action(
                              context.l10n.privateServerCertificates,
                              () => manageNextcloudCertificates(
                                ref,
                                account.id,
                                (data) => mounted
                                    ? showWindowsNextcloudCertificate(
                                        context,
                                        data,
                                      )
                                    : Future.value(null),
                                contactsOnly: true,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  if (account.enabled)
                    _action(
                      context.l10n.contactsRetrySync,
                      () => controller.synchronizeAccount(account.id),
                    ),
                  _action(
                    context.l10n.reconnectAccount,
                    () => _reconnect(account),
                  ),
                  _action(
                    context.l10n.contactsDisableForAccount,
                    () => controller.disableContactsAccount(account.id),
                  ),
                  _action(
                    context.l10n.removeAction,
                    () => controller.removeContactsAccount(account.id),
                  ),
                ],
              ),
            ],
            for (final setting in sources)
              ToggleSwitch(
                key: ValueKey('contacts-source:${setting.source.key}'),
                checked: setting.enabled,
                content: Text(setting.source.name),
                onChanged: _pending
                    ? null
                    : (enabled) => unawaited(
                        _run(
                          () => controller.setSourceEnabled(
                            setting.source.key,
                            enabled: enabled,
                          ),
                        ),
                      ),
              ),
            ListTile(
              leading: const Icon(FluentIcons.add),
              title: Text(context.l10n.addContactAccount),
              trailing: const Icon(FluentIcons.chevron_right),
              onPressed: _pending ? null : _chooseProvider,
            ),
            if (_pending) const ProgressRing(),
            if (_error != null) Text(_error!),
          ],
        ),
      ),
    );
  }
}

class _DavDialog extends StatefulWidget {
  const _DavDialog({required this.nextcloud});
  final bool nextcloud;
  @override
  State<_DavDialog> createState() => _DavDialogState();
}

class _DavDialogState extends State<_DavDialog> {
  final _label = TextEditingController();
  final _server = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  @override
  void dispose() {
    _label.dispose();
    _server.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    final input = DavContactsEnrollment.parse(
      label: _label.text,
      server: _server.text,
      username: _username.text,
      password: _password.text,
      nextcloud: widget.nextcloud,
    );
    if (input == null) {
      setState(() => _error = context.l10n.contactsReadPermissionDescription);
      return;
    }
    Navigator.pop(context, input);
  }

  @override
  Widget build(BuildContext context) => ContentDialog(
    title: Text(
      widget.nextcloud
          ? context.l10n.contactsAddNextcloud
          : context.l10n.contactsAddCardDav,
    ),
    content: SizedBox(
      width: 400,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InfoLabel(
            label: context.l10n.subscriptionName,
            child: TextBox(controller: _label, obscureText: false),
          ),
          InfoLabel(
            label: context.l10n.contactsServerUrlLabel,
            child: TextBox(controller: _server, obscureText: false),
          ),
          if (!widget.nextcloud)
            InfoLabel(
              label: context.l10n.contactsUsernameLabel,
              child: TextBox(controller: _username, obscureText: false),
            ),
          if (!widget.nextcloud)
            InfoLabel(
              label: context.l10n.contactsPasswordLabel,
              child: TextBox(controller: _password, obscureText: true),
            ),
          Text(context.l10n.contactsReadOnlyUse),
          if (_error != null) Text(_error!),
        ],
      ),
    ),
    actions: [
      Button(
        child: Text(context.l10n.cancel),
        onPressed: () => Navigator.pop(context),
      ),
      FilledButton(
        onPressed: _submit,
        child: Text(context.l10n.connectAccountAction),
      ),
    ],
  );
}

class _DavReconnectDialog extends StatefulWidget {
  const _DavReconnectDialog();
  @override
  State<_DavReconnectDialog> createState() => _DavReconnectDialogState();
}

class _DavReconnectDialogState extends State<_DavReconnectDialog> {
  final _password = TextEditingController();
  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ContentDialog(
    title: Text(context.l10n.connectAccountAction),
    content: TextBox(
      controller: _password,
      obscureText: true,
      placeholder: context.l10n.contactsPasswordLabel,
    ),
    actions: [
      Button(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.cancel),
      ),
      Button(
        onPressed: () {
          if (_password.text.isNotEmpty) Navigator.pop(context, _password.text);
        },
        child: Text(context.l10n.connectAccountAction),
      ),
    ],
  );
}
