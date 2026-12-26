import 'dart:async';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_bootstrap.dart';
import '../../dav/nextcloud/nextcloud_collection_controller.dart';
import '../../dav/nextcloud/nextcloud_federation_controller.dart';
import '../../dav/nextcloud/nextcloud_sharing_service.dart';
import '../../dav/nextcloud/nextcloud_trash_service.dart';
import '../../dav/nextcloud/nextcloud_trash_session.dart';
import '../../l10n/l10n.dart';
import '../../l10n/nextcloud_collection_error_description.dart';

class AndroidNextcloudSharingScreen extends ConsumerStatefulWidget {
  const AndroidNextcloudSharingScreen({
    super.key,
    required this.accountId,
    required this.collectionId,
    required this.title,
  });

  final String accountId;
  final String collectionId;
  final String title;

  @override
  ConsumerState<AndroidNextcloudSharingScreen> createState() =>
      _AndroidNextcloudSharingScreenState();
}

class _AndroidNextcloudSharingScreenState
    extends ConsumerState<AndroidNextcloudSharingScreen> {
  final _search = TextEditingController();
  late final _model = NextcloudCollectionController(
    ref.read(nextcloudSharingServiceProvider(widget.accountId)),
    widget.collectionId,
  );

  bool get _canChange => !_model.busy && !_model.refreshPending;

  @override
  void initState() {
    super.initState();
    _model.addListener(_changed);
    unawaited(_model.load());
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _search.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _findRecipients() async {
    final query = _search.text.trim();
    if (_canChange && query.isNotEmpty) await _model.search(query);
  }

  Future<void> _changeShare(
    NextcloudShareRecipient recipient,
    bool? writable, {
    bool fromSearch = false,
  }) async {
    if (!_canChange ||
        _model.state?.canShare != true ||
        (fromSearch && !_model.recipients.contains(recipient))) {
      return;
    }
    await _model.share(recipient, writable);
    if (mounted && !_model.failed) _search.clear();
  }

  Future<void> _setPublished(bool value) async {
    if (value) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(context.l10n.nextcloudPublish),
          content: Text(context.l10n.nextcloudPublishWarning),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.l10n.nextcloudPublish),
            ),
          ],
        ),
      );
      if (confirmed != true) {
        return;
      }
    }
    if (!mounted || !_canChange || _model.state?.canPublish != true) return;
    await _model.publish(value);
  }

  @override
  Widget build(BuildContext context) {
    final state = _model.state;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: _model.busy && state == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _model.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  if (_model.error case final error?)
                    ListTile(
                      leading: const Icon(Icons.error_outline),
                      title: Text(context.l10n.operationFailed),
                      subtitle: Text(
                        localizedNextcloudCollectionError(context.l10n, error),
                      ),
                    ),
                  if (_model.refreshPending)
                    ListTile(title: Text(context.l10n.nextcloudRefreshPending)),
                  if (state?.canPublish ?? false)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: const Icon(Icons.public),
                      title: Text(
                        state!.publishUrl == null
                            ? context.l10n.nextcloudPublish
                            : context.l10n.nextcloudUnpublish,
                      ),
                      subtitle: state.publishUrl == null
                          ? null
                          : SelectableText(state.publishUrl.toString()),
                      value: state.publishUrl != null,
                      onChanged: _canChange ? _setPublished : null,
                    ),
                  if (state?.canShare ?? false) ...[
                    TextField(
                      controller: _search,
                      enabled: _canChange,
                      onChanged: (_) => _model.clearSearch(),
                      decoration: InputDecoration(
                        labelText: context.l10n.nextcloudRecipientSearch,
                        suffixIcon: IconButton(
                          onPressed: _canChange ? _findRecipients : null,
                          icon: const Icon(Icons.search),
                        ),
                      ),
                      onSubmitted: (_) => unawaited(_findRecipients()),
                    ),
                    if (_model.searching) const LinearProgressIndicator(),
                    for (final recipient in _model.recipients)
                      ListTile(
                        leading: Icon(
                          recipient.group ? Icons.groups : Icons.person_outline,
                        ),
                        title: Text(recipient.label),
                        trailing: PopupMenuButton<bool>(
                          enabled: _canChange,
                          onSelected: (value) => unawaited(
                            _changeShare(recipient, value, fromSearch: true),
                          ),
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: false,
                              child: Text(context.l10n.nextcloudReadAccess),
                            ),
                            PopupMenuItem(
                              value: true,
                              child: Text(context.l10n.nextcloudWriteAccess),
                            ),
                          ],
                        ),
                      ),
                  ],
                  const Divider(height: 32),
                  for (final share
                      in state?.shares ?? const <NextcloudCollectionShare>[])
                    ListTile(
                      leading: Icon(
                        share.recipient.group
                            ? Icons.groups
                            : Icons.person_outline,
                      ),
                      title: Text(share.recipient.label),
                      subtitle: Text(
                        share.recipient.federated
                            ? context.l10n.nextcloudFederationGrant
                            : share.writable
                            ? context.l10n.nextcloudWriteAccess
                            : context.l10n.nextcloudReadAccess,
                      ),
                      trailing: PopupMenuButton<String>(
                        enabled: _canChange && state?.canShare == true,
                        onSelected: (value) => unawaited(
                          _changeShare(share.recipient, switch (value) {
                            'read' => false,
                            'write' => true,
                            _ => null,
                          }),
                        ),
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 'read',
                            child: Text(context.l10n.nextcloudReadAccess),
                          ),
                          PopupMenuItem(
                            value: 'write',
                            child: Text(context.l10n.nextcloudWriteAccess),
                          ),
                          PopupMenuItem(
                            value: 'remove',
                            child: Text(context.l10n.nextcloudRevokeShare),
                          ),
                        ],
                      ),
                    ),
                  if (state != null &&
                      state.shares.isEmpty &&
                      _model.recipients.isEmpty)
                    ListTile(title: Text(context.l10n.nextcloudNoRecipients)),
                  if (_model.busy)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: LinearProgressIndicator(),
                    ),
                ],
              ),
            ),
    );
  }
}

class AndroidNextcloudTrashScreen extends ConsumerStatefulWidget {
  const AndroidNextcloudTrashScreen({super.key, required this.accountId});

  final String accountId;

  @override
  ConsumerState<AndroidNextcloudTrashScreen> createState() =>
      _AndroidNextcloudTrashScreenState();
}

class _AndroidNextcloudTrashScreenState
    extends ConsumerState<AndroidNextcloudTrashScreen> {
  late final _session = NextcloudTrashSession(
    ref.read(nextcloudTrashServiceProvider(widget.accountId)),
  );

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSessionChanged);
    unawaited(_session.load());
  }

  void _onSessionChanged() => setState(() {});

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  Future<void> _act(NextcloudTrashItem item, {required bool permanent}) async {
    if (permanent) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(context.l10n.nextcloudPermanentDelete),
          content: Text(context.l10n.nextcloudPermanentDeleteWarning),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.l10n.nextcloudPermanentDelete),
            ),
          ],
        ),
      );
      if (confirmed != true) {
        return;
      }
    }
    if (!mounted) return;
    await _session.mutate(item, permanent: permanent);
  }

  @override
  Widget build(BuildContext context) {
    final items = _session.listing?.items ?? const <NextcloudTrashItem>[];
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.nextcloudTrash)),
      body: RefreshIndicator(
        onRefresh: _session.load,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          itemCount: items.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                children: [
                  if (_session.error != null)
                    ListTile(
                      leading: const Icon(Icons.error_outline),
                      title: Text(context.l10n.operationFailed),
                      subtitle: Text(
                        localizedNextcloudCollectionError(
                          context.l10n,
                          _session.error,
                        ),
                      ),
                    ),
                  if (_session.refreshPending)
                    ListTile(title: Text(context.l10n.nextcloudRefreshPending)),
                  if (_session.listing?.retentionSeconds case final seconds?)
                    ListTile(
                      title: Text(
                        seconds == 0
                            ? context.l10n.nextcloudTrashDisabled
                            : context.l10n.nextcloudTrashRetention(
                                (seconds / 86400).ceil(),
                              ),
                      ),
                    ),
                  if (!_session.busy && items.isEmpty && _session.error == null)
                    ListTile(title: Text(context.l10n.nextcloudTrashEmpty)),
                  if (_session.busy) const LinearProgressIndicator(),
                ],
              );
            }
            final item = items[index - 1];
            return ListTile(
              leading: Icon(switch (item.kind) {
                NextcloudTrashKind.unknownObject => Icons.description_outlined,
                NextcloudTrashKind.event => Icons.event_outlined,
                NextcloudTrashKind.task => Icons.task_alt_outlined,
                NextcloudTrashKind.calendar => Icons.calendar_month_outlined,
                NextcloudTrashKind.taskList => Icons.checklist_outlined,
                NextcloudTrashKind.mixedCollection =>
                  Icons.folder_copy_outlined,
              }),
              title: Text(item.title),
              subtitle: _session.loadingDetails(item.href)
                  ? const LinearProgressIndicator()
                  : item.deletedAt == null
                  ? null
                  : Text(item.deletedAt!),
              trailing: PopupMenuButton<String>(
                key: ValueKey(('nextcloud-trash-menu', item.href.toString())),
                onSelected: (value) => unawaited(
                  value == 'details'
                      ? _session.details(item)
                      : _act(item, permanent: value == 'delete'),
                ),
                enabled: !_session.busy,
                itemBuilder: (context) => [
                  if (item.isObject && !item.contentLoaded)
                    PopupMenuItem(
                      value: 'details',
                      enabled: !_session.loadingDetails(item.href),
                      child: Text(context.l10n.show),
                    ),
                  if (_session.canMutate && item.canRestore)
                    PopupMenuItem(
                      value: 'restore',
                      child: Text(context.l10n.nextcloudRestore),
                    ),
                  if (_session.canMutate && item.canPermanentlyDelete)
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(context.l10n.nextcloudPermanentDelete),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class AndroidNextcloudFederationScreen extends ConsumerStatefulWidget {
  const AndroidNextcloudFederationScreen({super.key, required this.accountId});
  final String accountId;
  @override
  ConsumerState<AndroidNextcloudFederationScreen> createState() =>
      _AndroidNextcloudFederationScreenState();
}

class _AndroidNextcloudFederationScreenState
    extends ConsumerState<AndroidNextcloudFederationScreen> {
  late final NextcloudFederationController model;
  @override
  void initState() {
    super.initState();
    model = NextcloudFederationController(
      ref.read(nextcloudFederationServiceProvider(widget.accountId)),
    )..addListener(_changed);
    unawaited(model.load());
  }

  void _changed() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    model.removeListener(_changed);
    model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final enabled = !model.busy && model.error == null && !model.refreshPending;
    return PopScope(
      canPop: !model.busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.nextcloudFederationInvitations),
          actions: [
            IconButton(
              tooltip: l10n.refresh,
              onPressed: model.busy ? null : model.load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: model.load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (model.busy) const LinearProgressIndicator(),
              if (model.error != null)
                ListTile(
                  title: Text(
                    localizedNextcloudCollectionError(l10n, model.error),
                  ),
                ),
              if (model.refreshPending)
                ListTile(title: Text(l10n.nextcloudRefreshPending)),
              if (model.invitations?.isEmpty == true)
                ListTile(title: Text(l10n.nextcloudFederationEmpty)),
              for (final invitation in model.invitations ?? [])
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        title: Text(invitation.displayName),
                        subtitle: Text(invitation.sharedBy),
                      ),
                      OverflowBar(
                        children: [
                          FilledButton(
                            key: ValueKey(
                              'nextcloud-federation-accept-${invitation.id}',
                            ),
                            onPressed: enabled
                                ? () => model.respond(invitation, accept: true)
                                : null,
                            child: Text(l10n.acceptInvitation),
                          ),
                          TextButton(
                            key: ValueKey(
                              'nextcloud-federation-decline-${invitation.id}',
                            ),
                            onPressed: enabled
                                ? () => model.respond(invitation, accept: false)
                                : null,
                            child: Text(l10n.declineInvitation),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
