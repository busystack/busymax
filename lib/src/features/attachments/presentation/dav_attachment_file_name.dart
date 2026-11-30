import 'dart:convert';

import '../../../dav/ical/ical_attachments.dart';
import '../../schedule/presentation/attachment_download.dart';

String? boundedAttachmentFileName(String? hint) {
  if (hint == null ||
      hint.trim().isEmpty ||
      utf8.encode(hint).length > 255 ||
      hint.contains('/') ||
      hint.contains('\\') ||
      hint.runes.any(
        (value) =>
            value < 32 ||
            (value >= 0x7f && value <= 0x9f) ||
            (value >= 0x2028 && value <= 0x202e) ||
            (value >= 0x2066 && value <= 0x2069),
      )) {
    return null;
  }
  return hint;
}

String davAttachmentFileName(IcalAttachment attachment) {
  final hint = boundedAttachmentFileName(attachment.suggestedName);
  return (hint == null ? null : safeAttachmentFileName(hint)) ??
      'attachment-${attachment.index + 1}.bin';
}
