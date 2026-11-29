import 'dart:async';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaru/yaru.dart';

import '../../app/app_bootstrap.dart';
import '../../app/busymax_design.dart';
import '../../app/busymax_dialogs.dart';
import '../xml/dav_xml.dart';
import '../../features/calendar/presentation/calendar_color_dialog.dart';
import '../../journal/presentation/journal_collection_actions.dart';
import '../../journal/presentation/linux_journal_dialog.dart';
import '../../journal/presentation/journal_pane.dart';
import '../../l10n/l10n.dart';

Future<void> showLinuxCalDavCollectionDialog(
  BuildContext context,
  String collectionId,
) => showBusyMaxModalEditorDialog<void>(
  context,
  builder: (context) => _LinuxCalDavCollectionDialog(collectionId),
);

class _LinuxCalDavCollectionDialog extends ConsumerStatefulWidget {
  const _LinuxCalDavCollectionDialog(this.collectionId);

  final String collectionId;

  @override
  ConsumerState<_LinuxCalDavCollectionDialog> createState() =>
      _LinuxCalDavCollectionDialogState();
}

class _LinuxCalDavCollectionDialogState
    extends ConsumerState<_LinuxCalDavCollectionDialog> {
  TextEditingController? _name;
  TextEditingController? _description;
  bool _dirty = false;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _name?.dispose();
    _description?.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    final l10n = context.l10n;
    if (_dirty &&
        !await showBusyMaxConfirm(
          context,
          title: l10n.discard,
          message: l10n.discardChanges,
          confirmLabel: l10n.discard,
          destructive: true,
        )) {
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final source = ref
        .watch(davCollectionsStreamProvider)
        .valueOrNull
        ?.where((source) => source.id == widget.collectionId)
        .firstOrNull;
    if (source != null) {
      _name ??= TextEditingController(text: source.name);
      _description ??= TextEditingController(text: source.description);
    }
    final repository = ref.read(davSettingsRepositoryProvider);
    final canWrite = !_busy && source?.capabilities.canMutateCollection == true;
    void edited(String _) {
      setState(
        () => _dirty =
            _name!.text.trim() != source?.name ||
            _description!.text != (source?.description ?? ''),
      );
    }

    Future<void> update(Map<DavPropertyName, String> changes) async {
      setState(() {
        _busy = true;
        _message = null;
      });
      await runJournalCollectionAction(
        context,
        () =>
            ref.read(journalCollectionActionsProvider(source!)).update(changes),
        (message) => setState(() => _message = message),
      );
      if (mounted) setState(() => _busy = false);
    }

    return BusyMaxModalEditorScaffold(
      title: l10n.nextcloudCollectionSettings,
      cancelLabel: l10n.close,
      saveLabel: l10n.save,
      onCancel: _close,
      cancelEnabled: !_busy,
      saving: _busy,
      onSave:
          source == null || !canWrite || !_dirty || _name!.text.trim().isEmpty
          ? null
          : () async {
              await update({
                if (_name!.text.trim() != source.name)
                  journalCollectionNameProperty: _name!.text.trim(),
                if (_description!.text != (source.description ?? ''))
                  journalCollectionDescriptionProperty: _description!.text,
              });
              if (mounted && _message == null) setState(() => _dirty = false);
            },
      children: [
        if (source == null)
          BusyMaxGroupedList(
            filled: true,
            children: [BusyMaxActionRow(title: l10n.collectionsUnavailable)],
          )
        else ...[
          BusyMaxGroupedList(
            title: l10n.metadata,
            filled: true,
            children: [
              if (!source.capabilities.permissionsKnown || source.readOnly)
                BusyMaxActionRow(
                  title: !source.capabilities.permissionsKnown
                      ? l10n.davPermissionsUnknown
                      : l10n.readOnlySharedCollection,
                ),
              for (final (label, controller, lines) in [
                (l10n.title, _name!, 1),
                (l10n.description, _description!, 3),
              ])
                YaruListTile.square(
                  title: TextField(
                    controller: controller,
                    enabled: canWrite,
                    maxLines: lines,
                    onChanged: edited,
                    decoration: busyMaxGroupedTextFieldDecoration(
                      context,
                      labelText: label,
                    ),
                  ),
                ),
              BusyMaxActionRow(
                title: source.supportsJournals
                    ? l10n.journalColor
                    : l10n.calendarColor,
                leading: const Icon(Icons.palette_outlined),
                onTap: !canWrite
                    ? null
                    : () async {
                        final choice = await showCalendarColorDialog(
                          context,
                          provider: source.provider,
                          currentBackgroundColor: source.color,
                          currentColorId: null,
                          title: source.supportsJournals
                              ? l10n.journalColor
                              : null,
                        );
                        if (context.mounted && choice != null) {
                          await update({
                            journalCollectionColorProperty:
                                choice.backgroundColor,
                          });
                        }
                      },
              ),
            ],
          ),
          BusyMaxGroupedList(
            filled: true,
            children: [
              if (source.supportsEvents)
                BusyMaxSwitchRow(
                  title: l10n.calendarContent,
                  value: source.eventsSelected,
                  onChanged: (value) =>
                      unawaited(repository.setEventsSelected(source.id, value)),
                ),
              if (source.supportsTasks)
                BusyMaxSwitchRow(
                  title: l10n.taskContent,
                  value: source.tasksSelected,
                  onChanged: (value) =>
                      unawaited(repository.setTasksSelected(source.id, value)),
                ),
              if (source.supportsJournals)
                BusyMaxSwitchRow(
                  title: l10n.journals,
                  value: source.journalsSelected,
                  onChanged: (value) => unawaited(
                    repository.setJournalsSelected(source.id, value),
                  ),
                ),
            ],
          ),
          if (source.supportsJournals)
            BusyMaxGroupedList(
              title: l10n.actionsSection,
              filled: true,
              children: [
                BusyMaxActionRow(
                  title: l10n.importIcsFile,
                  leading: const Icon(YaruIcons.document_open),
                  onTap:
                      source.capabilities.canAttemptCreateJournal ||
                          source.capabilities.canAttemptUpdateJournal
                      ? () => showLinuxJournalDialog(
                          context,
                          JournalPaneAction.import,
                          sourceId: source.id,
                        )
                      : null,
                ),
                BusyMaxActionRow(
                  title: l10n.export,
                  leading: const Icon(Icons.file_download_outlined),
                  onTap: () => showLinuxJournalDialog(
                    context,
                    JournalPaneAction.exportCollection,
                    sourceId: source.id,
                  ),
                ),
              ],
            ),
          if (_message case final message?)
            BusyMaxGroupedList(
              filled: true,
              children: [
                BusyMaxActionRow(
                  title: message,
                  leading: const Icon(YaruIcons.warning),
                ),
              ],
            ),
        ],
      ],
    );
  }
}
