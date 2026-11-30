import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';

import '../../dav/ical/ical_attachments.dart';
import '../../features/attachments/presentation/dav_attachment_desktop_save.dart';
import '../../features/schedule/presentation/schedule_item_exporter.dart';
import '../../ui/common/schedule/native_collection_export.dart';
import 'journal_pane.dart';

const journalDesktopFiles = JournalFileActions(
  read: _readJournalFile,
  export: _exportJournalFile,
  exportDraft: _exportJournalDraft,
  pickAttachment: _pickJournalAttachment,
  pickAttachments: _pickAttachments,
  saveAttachment: saveDavInlineAttachmentToDesktop,
  exportCollection: exportNativeCollectionWithDirectoryDialog,
);

Future<JournalAttachmentFile?> _pickJournalAttachment() async {
  final selected = await _pickAttachments(multiple: false);
  if (selected.isEmpty) return null;
  final file = selected.single;
  final bytes = file.bytes;
  if (bytes == null) {
    throw const FormatException('The attachment could not be read.');
  }
  return (name: file.name, bytes: bytes);
}

Future<List<DavPickedAttachment>> _pickAttachments({
  required bool multiple,
}) async {
  final files = multiple
      ? await openFiles()
      : [if (await openFile() case final file?) file];
  final result = <DavPickedAttachment>[];
  var remaining = maximumIcalResourceBytes * 3 ~/ 4;
  for (final (index, file) in files.indexed) {
    List<int>? bytes;
    try {
      if (index < maximumIcalAttachments && await file.length() <= remaining) {
        final read = BytesBuilder(copy: false);
        await for (final chunk in file.openRead()) {
          if (chunk.length > remaining - read.length) {
            throw const FormatException(
              'The attachment exceeds the file size limit.',
            );
          }
          read.add(chunk);
        }
        bytes = read.takeBytes();
        remaining -= bytes.length;
      }
    } on Object {
      // Return the failed selection alongside successfully read files.
    }
    result.add((name: file.name, bytes: bytes, mimeType: file.mimeType));
  }
  return result;
}

Future<List<int>?> _readJournalFile() async {
  const calendar = XTypeGroup(
    label: 'iCalendar',
    extensions: ['ics'],
    mimeTypes: ['text/calendar'],
  );
  final file = await openFile(acceptedTypeGroups: const [calendar]);
  if (file == null) return null;
  if (await file.length() > 16 * 1024 * 1024) {
    throw const FormatException('Calendar file exceeds the import limit.');
  }
  return file.readAsBytes();
}

Future<void> _exportJournalFile(String raw) async {
  await exportICalendarWithSaveDialog(
    suggestedName: 'busymax-journal.ics',
    calendarData: raw,
  );
}

Future<void> _exportJournalDraft(String json) async {
  final target = await getSaveLocation(
    suggestedName: 'busymax-journal-draft.json',
    acceptedTypeGroups: const [
      XTypeGroup(extensions: ['json'], mimeTypes: ['application/json']),
    ],
  );
  if (target != null) {
    await XFile.fromData(
      Uint8List.fromList(utf8.encode(json)),
      mimeType: 'application/json',
    ).saveTo(target.path);
  }
}
