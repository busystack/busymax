import '../../dav/storage/dav_collection_capabilities.dart';
import '../../calendar_providers/calendar_colors.dart';
import '../../providers/busy_provider.dart';
import '../../journal/presentation/journal_pane.dart';
import 'windows_journal_page.dart';
import 'windows_calendar_color.dart';

import 'dart:async';

import '../../l10n/nextcloud_collection_error_description.dart';

import '../common/schedule/native_collection_export.dart';
import 'windows_nextcloud_scheduling_dialog.dart';
import '../../dav/nextcloud/nextcloud_federation_controller.dart';

import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:busymax/l10n/generated/app_localizations.dart';
import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/dav/nextcloud/nextcloud_collection_controller.dart';
import 'package:busymax/src/dav/nextcloud/nextcloud_collection_service.dart';
import 'package:busymax/src/dav/nextcloud/nextcloud_trash_service.dart';

import '../../dav/nextcloud/nextcloud_trash_session.dart';

import 'package:busymax/src/dav/xml/dav_xml.dart';

Future<void> showWindowsNextcloudCollectionDialog(
  BuildContext context, {
  required String accountId,
  required String collectionId,
  Future<void> Function(BuildContext)? onImportJournal,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => WindowsNextcloudCollectionDialog(
    accountId: accountId,
    collectionId: collectionId,
    onImportJournal: onImportJournal,
  ),
);

class WindowsNextcloudCollectionDialog extends ConsumerStatefulWidget {
  const WindowsNextcloudCollectionDialog({
    super.key,
    required this.accountId,
    required this.collectionId,
    this.onImportJournal,
  });
  final String accountId;
  final String collectionId;
  final Future<void> Function(BuildContext)? onImportJournal;
  @override
  ConsumerState<WindowsNextcloudCollectionDialog> createState() =>
      _WindowsNextcloudCollectionDialogState();
}

class _WindowsNextcloudCollectionDialogState
    extends ConsumerState<WindowsNextcloudCollectionDialog> {
  late final NextcloudCollectionController model;
  final fields = <DavPropertyName, TextEditingController>{};
  final query = TextEditingController();
  @override
  void initState() {
    super.initState();
    model = NextcloudCollectionController(
      ref.read(nextcloudSharingServiceProvider(widget.accountId)),
      widget.collectionId,
    )..addListener(_changed);
    unawaited(model.load());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    model.removeListener(_changed);
    model.dispose();
    query.dispose();
    for (final controller in fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<bool> _confirm(String message, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => ContentDialog(
          title: Text(message),
          actions: [
            Button(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(AppLocalizations.of(context).cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _close() async {
    if (model.busy) return;
    final l10n = AppLocalizations.of(context);
    if (model.dirty && !await _confirm(l10n.discardChanges, l10n.discard)) {
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  Widget _field(DavPropertyName property, String label) {
    final controller = fields.putIfAbsent(
      property,
      () => TextEditingController(text: model.values[property]),
    );
    final input = TextBox(
      key: ValueKey('nextcloud-${property.localName}'),
      controller: controller,
      enabled: model.state!.collection.canWriteMetadata && !model.busy,
      maxLines:
          property.localName == 'calendar-description' ||
              property.localName == 'calendar-timezone'
          ? 3
          : 1,
      onChanged: (value) => model.change(property, value),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InfoLabel(
        label: label,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            input,
            if (localizedNextcloudFieldError(
                  AppLocalizations.of(context),
                  model.fieldErrors[property],
                )
                case final message?)
              Text(message),
          ],
        ),
      ),
    );
  }

  Widget _color(String label) {
    const property = DavPropertyName(appleIcalNamespace, 'calendar-color');
    final currentColor = model.values[property];
    return ListTile(
      leading: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: windowsCalendarSwatch(currentColor),
          shape: BoxShape.circle,
          border: Border.all(
            color: FluentTheme.of(context).resources.controlStrokeColorDefault,
          ),
        ),
      ),
      title: Text(label),
      onPressed: !model.busy && model.state!.collection.canWriteMetadata
          ? () async {
              final choice = await showWindowsCalendarColor(
                context,
                BusyProvider.nextcloud,
                label,
                (choice) =>
                    calendarColorRgb(choice.backgroundColor) ==
                    calendarColorRgb(currentColor),
                currentColor: currentColor,
              );
              if (mounted && choice != null) {
                model.change(property, choice.backgroundColor);
              }
            }
          : null,
    );
  }

  Widget _check(
    DavPropertyName property,
    String label,
    String yes,
    String no,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: LayoutBuilder(
      builder: (context, constraints) => Checkbox(
        content: SizedBox(
          width: math.max(0, constraints.maxWidth - 36),
          child: Text(label),
        ),
        checked: model.values[property] == yes,
        onChanged: model.state!.collection.canWriteMetadata && !model.busy
            ? (value) => model.change(property, value == true ? yes : no)
            : null,
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = model.state;
    final stored = state?.collection.collection;
    final journal = stored?.journalProjectionEnabled == true;
    final selected = journal
        ? ref
              .watch(davCollectionsStreamProvider)
              .valueOrNull
              ?.where((item) => item.id == widget.collectionId)
              .firstOrNull
              ?.journalsSelected
        : null;
    final journalOnly = journal && stored?.eventProjectionEnabled != true;
    final caps = journal ? collectionCapabilitiesFromStored(stored!) : null;
    final canImport =
        caps != null &&
        (caps.canAttemptCreateJournal || caps.canAttemptUpdateJournal);

    final role = state == null
        ? ''
        : switch (state.collection.role) {
            NextcloudCollectionRole.owned => l10n.nextcloudOwned,
            NextcloudCollectionRole.shared => l10n.nextcloudShared,
            NextcloudCollectionRole.delegated => l10n.nextcloudDelegated,
            NextcloudCollectionRole.subscription => l10n.nextcloudSubscription,
            NextcloudCollectionRole.deleted => l10n.nextcloudDeleted,
          };
    return PopScope(
      canPop: !model.dirty && !model.busy,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_close());
      },
      child: ContentDialog(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 760),
        title: Text(l10n.nextcloudCollectionSettings),
        content: SizedBox(
          width: 620,
          height: math.min(500.0, MediaQuery.sizeOf(context).height * .6),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (model.busy) Center(child: const ProgressRing()),
                if (model.failed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      localizedNextcloudCollectionError(l10n, model.error),
                    ),
                  ),
                if (model.refreshPending) Text(l10n.nextcloudRefreshPending),
                if (state == null && !model.busy)
                  Button(onPressed: model.load, child: Text(l10n.retry)),
                if (state != null) ...[
                  if (state.collection.collection.eventProjectionEnabled)
                    Button(
                      onPressed: model.busy
                          ? null
                          : () => showWindowsNextcloudSchedulingDialog(
                              context,
                              accountId: widget.accountId,
                              collectionId: widget.collectionId,
                            ),
                      child: Text(l10n.nextcloudSchedulingInbox),
                    ),
                  Text('${state.collection.collection.displayName} · $role'),
                  if (state.collection.collection.ownerHref case final owner?)
                    SelectableText(owner),
                  if (state.collection.collection.readOnly &&
                      state.collection.canWriteMetadata)
                    Text(l10n.nextcloudMetadataEditable),
                  const SizedBox(height: 12),
                  _field(
                    const DavPropertyName(davNamespace, 'displayname'),
                    l10n.title,
                  ),
                  _color(journalOnly ? l10n.journalColor : l10n.calendarColor),
                  _field(
                    const DavPropertyName(appleIcalNamespace, 'calendar-order'),
                    l10n.nextcloudServerOrder,
                  ),
                  _field(
                    const DavPropertyName(
                      caldavNamespace,
                      'calendar-description',
                    ),
                    l10n.description,
                  ),
                  if (!journalOnly)
                    _field(
                      const DavPropertyName(
                        caldavNamespace,
                        'calendar-timezone',
                      ),
                      l10n.nextcloudCalendarTimezone,
                    ),
                  _check(
                    const DavPropertyName(
                      owncloudNamespace,
                      'calendar-enabled',
                    ),
                    l10n.nextcloudCalendarEnabled,
                    '1',
                    '0',
                  ),
                  if (!journalOnly)
                    _check(
                      const DavPropertyName(
                        caldavNamespace,
                        'schedule-calendar-transp',
                      ),
                      l10n.nextcloudAvailability,
                      'opaque',
                      'transparent',
                    ),
                  const SizedBox(height: 12),
                  if (journal)
                    ToggleSwitch(
                      checked: selected ?? stored!.journalsSelected,
                      content: Text(l10n.journals),
                      onChanged: (value) => ref
                          .read(davSettingsRepositoryProvider)
                          .setJournalsSelected(widget.collectionId, value),
                    ),
                  if (journal)
                    ListTile(
                      leading: const Icon(FluentIcons.open_file),
                      title: Text(l10n.importIcsFile),
                      onPressed: !model.busy && canImport
                          ? () =>
                                widget.onImportJournal?.call(context) ??
                                showWindowsJournalDialog(
                                  context,
                                  JournalPaneAction.import,
                                  sourceId: widget.collectionId,
                                )
                          : null,
                    ),
                  Text(l10n.nextcloudSharing),
                  for (final share in state.shares)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(share.recipient.label),
                          if (share.recipient.federated)
                            Text(l10n.nextcloudFederationGrant),
                          Button(
                            onPressed: !model.busy && state.canShare
                                ? () => model.share(
                                    share.recipient,
                                    !share.writable,
                                  )
                                : null,
                            child: Text(
                              share.writable
                                  ? l10n.nextcloudWriteAccess
                                  : l10n.nextcloudReadAccess,
                            ),
                          ),
                          if (state.canShare)
                            Button(
                              onPressed: model.busy
                                  ? null
                                  : () async {
                                      if (await _confirm(
                                        l10n.nextcloudRevokeShare,
                                        l10n.nextcloudRevokeShare,
                                      )) {
                                        await model.share(
                                          share.recipient,
                                          null,
                                        );
                                      }
                                    },
                              child: Text(l10n.nextcloudRevokeShare),
                            ),
                        ],
                      ),
                    ),
                  if (state.canShare) ...[
                    const SizedBox(height: 8),
                    InfoLabel(
                      label: l10n.nextcloudRecipientSearch,
                      child: TextBox(
                        controller: query,
                        enabled: !model.busy,
                        onChanged: (_) => model.clearSearch(),
                        onSubmitted: (value) => model.search(value),
                      ),
                    ),
                    Button(
                      onPressed: model.busy
                          ? null
                          : () => model.search(query.text),
                      child: Text(l10n.windowsSearch),
                    ),
                    for (final recipient in model.recipients)
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(recipient.label),
                          Button(
                            onPressed: model.busy
                                ? null
                                : () => model.share(recipient, false),
                            child: Text(l10n.nextcloudReadAccess),
                          ),
                          Button(
                            onPressed: model.busy
                                ? null
                                : () => model.share(recipient, true),
                            child: Text(l10n.nextcloudWriteAccess),
                          ),
                        ],
                      ),
                  ],
                  if (state.publishUrl != null)
                    SelectableText(state.publishUrl.toString()),
                  if (state.canPublish)
                    Button(
                      onPressed: model.busy
                          ? null
                          : () async {
                              final publish = state.publishUrl == null;
                              if (!publish ||
                                  await _confirm(
                                    l10n.nextcloudPublishWarning,
                                    l10n.nextcloudPublish,
                                  )) {
                                await model.publish(publish);
                              }
                            },
                      child: Text(
                        state.publishUrl == null
                            ? l10n.nextcloudPublish
                            : l10n.nextcloudUnpublish,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          Button(
            onPressed: model.busy
                ? null
                : () => model.exportTo((snapshot) async {
                    final path = await exportDavCollectionWithDirectoryDialog(
                      snapshot,
                    );
                    if (mounted &&
                        (path != null || snapshot.excludedJournalCount > 0)) {
                      await _confirm(
                        [
                          if (path != null) l10n.exportedFile(path),
                          if (snapshot.excludedJournalCount > 0)
                            l10n.journalCollectionExportRecovery,
                        ].join('\n'),
                        l10n.close,
                      );
                    }
                  }),
            child: Text(l10n.nextcloudExportCollection),
          ),
          Button(
            onPressed: model.busy ? null : _close,
            child: Text(l10n.close),
          ),
          FilledButton(
            onPressed:
                model.busy ||
                    !model.dirty ||
                    state?.collection.canWriteMetadata != true
                ? null
                : model.save,
            child: Text(l10n.save),
          ),
        ],
      ),
    );
  }
}

Future<void> showWindowsNextcloudTrashDialog(
  BuildContext context, {
  required String accountId,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _WindowsNextcloudTrashDialog(accountId: accountId),
);

class _WindowsNextcloudTrashDialog extends ConsumerStatefulWidget {
  const _WindowsNextcloudTrashDialog({required this.accountId});
  final String accountId;
  @override
  ConsumerState<_WindowsNextcloudTrashDialog> createState() =>
      _WindowsNextcloudTrashState();
}

class _WindowsNextcloudTrashState
    extends ConsumerState<_WindowsNextcloudTrashDialog> {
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

  Future<void> _mutate(NextcloudTrashItem item, bool permanent) async {
    final l10n = AppLocalizations.of(context);
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (dialogContext) => ContentDialog(
            title: Text(
              permanent
                  ? l10n.nextcloudPermanentDeleteWarning
                  : l10n.nextcloudRestore,
            ),
            content: Text(item.title),
            actions: [
              Button(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(
                  permanent
                      ? l10n.nextcloudPermanentDelete
                      : l10n.nextcloudRestore,
                ),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    if (!mounted) return;
    await _session.mutate(item, permanent: permanent);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ContentDialog(
      title: Text(l10n.nextcloudTrash),
      content: SizedBox(
        width: 620,
        height: math.min(460.0, MediaQuery.sizeOf(context).height * .6),
        child: ListView.builder(
          itemCount: (_session.listing?.items.length ?? 0) + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_session.busy) Center(child: const ProgressRing()),
                  if (_session.error != null)
                    Text(
                      localizedNextcloudCollectionError(l10n, _session.error),
                    ),
                  if (_session.refreshPending)
                    Text(l10n.nextcloudRefreshPending),
                  if (_session.listing?.retentionSeconds != null)
                    Text(
                      _session.listing!.retentionSeconds == 0
                          ? l10n.nextcloudTrashDisabled
                          : l10n.nextcloudTrashRetention(
                              (_session.listing!.retentionSeconds! / 86400)
                                  .ceil(),
                            ),
                    ),
                  if (_session.listing?.items.isEmpty == true)
                    Text(l10n.nextcloudTrashEmpty),
                ],
              );
            }
            final item = _session.listing!.items[index - 1];
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(item.title),
                  if (item.deletedAt != null) Text(item.deletedAt!),
                  Text(switch (item.kind) {
                    NextcloudTrashKind.unknownObject => 'iCalendar',
                    NextcloudTrashKind.event => l10n.calendarEvents,
                    NextcloudTrashKind.task => l10n.calendarTasks,
                    NextcloudTrashKind.calendar => l10n.calendar,
                    NextcloudTrashKind.taskList => l10n.taskLists,
                    NextcloudTrashKind.mixedCollection =>
                      l10n.collectionSupportsEventsAndTasks,
                  }),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (item.isObject && !item.contentLoaded)
                        Button(
                          key: ValueKey((
                            'nextcloud-trash-details',
                            item.href.toString(),
                          )),
                          onPressed:
                              _session.busy ||
                                  _session.loadingDetails(item.href)
                              ? null
                              : () => _session.details(item),
                          child: _session.loadingDetails(item.href)
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: ProgressRing(),
                                )
                              : Text(l10n.show),
                        ),
                      Button(
                        key: ValueKey((
                          'nextcloud-trash-restore',
                          item.href.toString(),
                        )),
                        onPressed: !_session.canMutate || !item.canRestore
                            ? null
                            : () => _mutate(item, false),
                        child: Text(l10n.nextcloudRestore),
                      ),
                      Button(
                        key: ValueKey((
                          'nextcloud-trash-delete',
                          item.href.toString(),
                        )),
                        onPressed:
                            !_session.canMutate || !item.canPermanentlyDelete
                            ? null
                            : () => _mutate(item, true),
                        child: Text(l10n.nextcloudPermanentDelete),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
      actions: [
        Button(
          onPressed: _session.busy ? null : _session.load,
          child: Text(l10n.refresh),
        ),
        FilledButton(
          onPressed: _session.busy ? null : () => Navigator.pop(context),
          child: Text(l10n.close),
        ),
      ],
    );
  }
}

Future<void> showWindowsNextcloudFederationDialog(
  BuildContext context, {
  required String accountId,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => WindowsNextcloudFederationDialog(accountId: accountId),
);

class WindowsNextcloudFederationDialog extends ConsumerStatefulWidget {
  const WindowsNextcloudFederationDialog({super.key, required this.accountId});
  final String accountId;
  @override
  ConsumerState<WindowsNextcloudFederationDialog> createState() =>
      _WindowsNextcloudFederationDialogState();
}

class _WindowsNextcloudFederationDialogState
    extends ConsumerState<WindowsNextcloudFederationDialog> {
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
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    model.removeListener(_changed);
    model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final enabled = !model.busy && model.error == null && !model.refreshPending;
    return PopScope(
      canPop: !model.busy,
      child: ContentDialog(
        key: const ValueKey('nextcloud-federation-dialog'),
        title: Text(l10n.nextcloudFederationInvitations),
        content: SizedBox(
          width: 560,
          height: math.min(460.0, MediaQuery.sizeOf(context).height * .6),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (model.busy) const Center(child: ProgressRing()),
                if (model.error != null)
                  Text(localizedNextcloudCollectionError(l10n, model.error)),
                if (model.refreshPending) Text(l10n.nextcloudRefreshPending),
                if (model.invitations?.isEmpty == true)
                  Text(l10n.nextcloudFederationEmpty),
                for (final invitation in model.invitations ?? [])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(invitation.displayName),
                        Text(invitation.sharedBy),
                        Wrap(
                          spacing: 8,
                          children: [
                            Button(
                              key: ValueKey(
                                'nextcloud-federation-accept-${invitation.id}',
                              ),
                              onPressed: enabled
                                  ? () =>
                                        model.respond(invitation, accept: true)
                                  : null,
                              child: Text(l10n.acceptInvitation),
                            ),
                            Button(
                              key: ValueKey(
                                'nextcloud-federation-decline-${invitation.id}',
                              ),
                              onPressed: enabled
                                  ? () =>
                                        model.respond(invitation, accept: false)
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
        actions: [
          Button(
            onPressed: model.busy ? null : model.load,
            child: Text(l10n.refresh),
          ),
          Button(
            onPressed: model.busy ? null : () => Navigator.pop(context),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
  }
}
