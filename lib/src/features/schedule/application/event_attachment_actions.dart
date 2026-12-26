import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/cloud_client_providers.dart';
import '../../../microsoft_calendar/microsoft_calendar_api_client.dart';
import '../../../microsoft_calendar/microsoft_event_attachment.dart';
import '../../../schedule/schedule_item.dart';
import 'attachment_upload_coordinator.dart';
import 'event_attachment_operations.dart';

/// A pending upload belongs to the account, even if its dialog is dismissed.
final eventAttachmentActionsProvider = Provider((ref) {
  return (CalendarScheduleItem item) {
    final key = (
      accountId: item.accountId,
      calendarId: item.providerCalendarId,
      eventId: item.providerEventId!,
    );
    return EventAttachmentActions(
      item: item,
      client: ref.read(
        microsoftCalendarApiClientForAccountProvider(key.accountId),
      ),
      uploads: ref.read(attachmentUploadCoordinatorProvider),
      invalidate: () => ref.invalidate(microsoftEventAttachmentsProvider(key)),
    );
  };
});

final class EventAttachmentActions {
  const EventAttachmentActions({
    required this.item,
    required this.client,
    required this.uploads,
    required this.invalidate,
  });

  final CalendarScheduleItem item;
  final MicrosoftCalendarApiClient client;
  final AttachmentUploadCoordinator uploads;
  final void Function() invalidate;

  Future<void> upload({
    required String fileName,
    required String? contentType,
    required Future<int> Function() length,
    required Future<List<int>> Function() readBytes,
  }) async {
    final name = safeAttachmentFileName(fileName);
    if (name == null) throw const FormatException('Invalid attachment name.');
    if (await length() > maximumEventAttachmentBytes) {
      throw StateError('Event file exceeds 150 MB.');
    }
    final bytes = await readBytes();
    if (bytes.length > maximumEventAttachmentBytes) {
      throw StateError('Event file exceeds 150 MB.');
    }
    await uploads
        .uploadEvent(
          client: client,
          accountId: item.accountId,
          calendarId: item.providerCalendarId,
          eventId: item.providerEventId!,
          name: name,
          contentType: contentType ?? 'application/octet-stream',
          bytes: bytes,
        )
        .whenComplete(invalidate);
  }

  Future<void> reconcile() async {
    await uploads
        .reconcileEvent(
          client: client,
          accountId: item.accountId,
          calendarId: item.providerCalendarId,
          eventId: item.providerEventId!,
        )
        .whenComplete(invalidate);
  }

  Future<void> cancel() => uploads
      .cancelEvent(
        client: client,
        accountId: item.accountId,
        calendarId: item.providerCalendarId,
        eventId: item.providerEventId!,
      )
      .whenComplete(invalidate);

  void resolve(AttachmentUploadKey key, {required bool exists}) {
    uploads.resolveUncertainManually(key, exists: exists);
    invalidate();
  }

  Future<void> remove(MicrosoftEventAttachment attachment) =>
      deleteEventAttachment(
        item: item,
        attachment: attachment,
        client: client,
        uploads: uploads,
      ).whenComplete(invalidate);
}
