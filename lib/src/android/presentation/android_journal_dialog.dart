import 'dart:convert';
import 'dart:typed_data';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busymax_android_platform/busymax_android_platform.dart';

import '../../dav/ical/ical_attachments.dart';
import '../../dav/ical/dav_native_import.dart' show NativeImportResource;
import '../../features/attachments/presentation/dav_attachment_file_name.dart';
import '../../features/sync/sync_request.dart';
import '../../journal/presentation/journal_pane.dart';
import '../../l10n/l10n.dart';
import '../../schedule/schedule_commands.dart';
import '../../schedule/schedule_item.dart';
import 'android_journal_controls.dart';

Future<void> showAndroidJournalDialog(
  BuildContext context,
  JournalPaneAction action, {
  JournalScheduleItem? item,
  String? sourceId,
  String? accountId,
  DateTime? initialDate,
  bool? initialOccurrenceScope,
  Future<void> Function(BuildContext, ScheduleWorkspaceCommand)?
  openScheduleItem,
  Future<void> Function(BuildContext, JournalScheduleItem)? openLinkedJournal,
  Future<void> Function(SyncScope)? onRefresh,
}) {
  final editing =
      action == JournalPaneAction.create || action == JournalPaneAction.open;
  Widget pane(BuildContext context) => JournalPane(
    action: action,
    item: item,
    sourceId: sourceId,
    accountId: accountId,
    initialDate: initialDate,
    initialOccurrenceScope: initialOccurrenceScope,
    controls: const AndroidJournalControls(),
    openScheduleItem: openScheduleItem,
    openLinkedJournal: openLinkedJournal,
    onRefresh: onRefresh,
    files: androidJournalFiles,
    onClose: () => Navigator.of(context).pop(),
    frameNonEditor: editing
        ? (child) => Scaffold(
            appBar: AppBar(title: Text(journalPaneTitle(context.l10n, action))),
            body: SafeArea(child: child),
          )
        : null,
  );
  if (editing) {
    return Navigator.of(context)
        .push<void>(MaterialPageRoute(fullscreenDialog: true, builder: pane));
  }
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => Dialog(
      child: SizedBox(
        width: 640,
        height: MediaQuery.sizeOf(context).height * .8,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text(
                journalPaneTitle(context.l10n, action),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            Expanded(child: pane(context)),
          ],
        ),
      ),
    ),
  );
}

const androidJournalFiles = JournalFileActions(
  read: _readJournalFile,
  export: _exportJournalFile,
  exportDraft: _exportJournalDraft,
  pickAttachment: _pickJournalAttachment,
  pickAttachments: _pickAttachments,
  saveAttachment: _saveJournalAttachment,
  exportCollection: _exportJournalCollection,
);

Future<List<int>?> _readJournalFile() async =>
    (await BusyMaxAndroidPlatform.instance.openDocument(
      maximumBytes: 16 * 1024 * 1024,
    ))?.bytes;

Future<JournalAttachmentFile?> _pickJournalAttachment() async {
  final file = await BusyMaxAndroidPlatform.instance.openDocument(
    mimeTypes: const ['*/*'],
    maximumBytes: maximumIcalAttachmentBytes,
  );
  return file == null
      ? null
      : (name: file.name ?? 'attachment.bin', bytes: file.bytes);
}

Future<List<DavPickedAttachment>> _pickAttachments({
  required bool multiple,
}) async => [
  for (final file
      in await BusyMaxAndroidPlatform.instance.openAttachmentDocuments(
        multiple: multiple,
        maximumBytes: maximumIcalResourceBytes * 3 ~/ 4,
      ))
    (
      name: file.name ?? 'attachment.bin',
      bytes: file.bytes,
      mimeType: file.mimeType,
    ),
];

Future<String?> _saveJournalAttachment(IcalAttachment attachment) =>
    BusyMaxAndroidPlatform.instance.createDocument(
      suggestedName: davAttachmentFileName(attachment),
      mimeType: attachment.mimeType,
      bytes: attachment.decode(),
    );

Future<void> _exportJournalFile(String raw) async {
  await BusyMaxAndroidPlatform.instance.createDocument(
    suggestedName: 'busymax-journal.ics',
    mimeType: 'text/calendar',
    bytes: Uint8List.fromList(utf8.encode(raw)),
  );
}

Future<void> _exportJournalDraft(String json) async {
  await BusyMaxAndroidPlatform.instance.createDocument(
    suggestedName: 'busymax-journal-draft.json',
    mimeType: 'application/json',
    bytes: Uint8List.fromList(utf8.encode(json)),
  );
}

Future<String?> _exportJournalCollection(List<NativeImportResource> journals) =>
    BusyMaxAndroidPlatform.instance.exportDocumentTree(
      folderName:
          'BusyMax-journals-${DateTime.now().toUtc().millisecondsSinceEpoch}',
      resources: [
        for (final (index, journal) in journals.indexed)
          AndroidExportResource(
            name: 'resource-${index + 1}.ics',
            bytes: Uint8List.fromList(utf8.encode(journal.rawIcs)),
          ),
      ],
    );
