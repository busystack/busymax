import 'dart:io';

import 'package:file_selector/file_selector.dart';

export '../application/schedule_icalendar.dart';

Future<File?> exportICalendarWithSaveDialog({
  required String suggestedName,
  required String calendarData,
}) async {
  final location = await getSaveLocation(
    suggestedName: suggestedName,
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'iCalendar',
        extensions: ['ics'],
        mimeTypes: ['text/calendar'],
      ),
    ],
  );
  if (location == null) {
    return null;
  }
  final file = File(_ensureIcsExtension(location.path));
  await file.parent.create(recursive: true);
  await file.writeAsString(calendarData);
  return file;
}

String _ensureIcsExtension(String path) {
  return path.toLowerCase().endsWith('.ics') ? path : '$path.ics';
}
