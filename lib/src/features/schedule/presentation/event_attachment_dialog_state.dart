import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/cloud_client_providers.dart';
import '../../../app/providers/repository_providers.dart';
import '../../../l10n/l10n.dart';
import '../../../microsoft_calendar/microsoft_event_attachment.dart';
import '../../../providers/busy_provider.dart';
import '../../../schedule/event_attachment_link.dart';
import '../../../schedule/schedule_item.dart';
import '../application/attachment_upload_coordinator.dart';
import '../application/event_attachment_actions.dart';
import '../application/event_attachment_operations.dart';
import 'schedule_event_details_format.dart';

abstract class EventAttachmentsDialog extends ConsumerStatefulWidget {
  const EventAttachmentsDialog({super.key, required this.item});

  final CalendarScheduleItem item;
}

/// The dialog owns transient UI state. Pending uploads live in the account's
/// coordinator so closing the dialog never cancels an unresolved upload.
abstract class EventAttachmentDialogState<T extends EventAttachmentsDialog>
    extends ConsumerState<T> {
  CalendarScheduleItem get item => widget.item;
  bool get microsoft => item.provider == BusyProvider.microsoft;
  bool get usesLinks =>
      item.provider == BusyProvider.google ||
      item.provider == BusyProvider.nextcloud;
  bool get canAdd =>
      (microsoft || usesLinks) &&
      item.capabilities.canEdit &&
      (item.provider == BusyProvider.nextcloud || item.providerEventId != null);

  late List<EventAttachmentLink> referenceLinks = item.attachmentLinks;
  bool _saving = false;
  bool get saving => _saving;
  EventAttachmentActions get actions =>
      ref.read(eventAttachmentActionsProvider)(item);

  Future<String?> promptForLink();
  Future<void> pickAndUpload();
  Future<bool?> confirmRemoval(String name);
  Future<void> saveDownload(String name, List<int> bytes, String? contentType);
  void showFeedback(String? message);

  ({
    AttachmentUploadCoordinator uploads,
    AttachmentUploadKey? uploadKey,
    AsyncValue<List<MicrosoftEventAttachment>>? result,
  })
  watchAttachments() {
    final eventId = item.providerEventId;
    final uploads = ref.watch(attachmentUploadCoordinatorProvider);
    if (!microsoft || eventId == null) {
      return (uploads: uploads, uploadKey: null, result: null);
    }
    return (
      uploads: uploads,
      uploadKey: AttachmentUploadCoordinator.eventKey(
        item.accountId,
        item.providerCalendarId,
        eventId,
      ),
      result: ref.watch(
        microsoftEventAttachmentsProvider((
          accountId: item.accountId,
          calendarId: item.providerCalendarId,
          eventId: eventId,
        )),
      ),
    );
  }

  Future<void> _run(Future<void> Function() action) async {
    if (!mounted || saving) return;
    setState(() => _saving = true);
    showFeedback(null);
    try {
      await action();
    } on Object catch (error) {
      if (mounted) showFeedback(context.l10n.exportFailed('$error'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> runAction(
    Future<void> Function(EventAttachmentActions) action,
  ) => _run(() => action(actions));

  Future<void> addAttachment() => _run(() async {
    if (!canAdd) return;
    if (usesLinks) {
      final url = await promptForLink();
      if (url != null && mounted) await _changeReference(addUrl: url);
    } else {
      await pickAndUpload();
    }
  });

  Future<void> removeReference(EventAttachmentLink link) async {
    if (!usesLinks || !item.capabilities.canEdit) return;
    if (await confirmRemoval(link.name) == true) {
      await _run(() => _changeReference(removeUrl: link.url));
    }
  }

  Future<void> _changeReference({String? addUrl, String? removeUrl}) async {
    final result = await changeEventAttachmentReference(
      item: item,
      googleClient: () =>
          ref.read(googleCalendarApiClientForAccountProvider(item.accountId)),
      repository: ref.read(calendarRepositoryProvider),
      addUrl: addUrl,
      removeUrl: removeUrl,
    );
    if (!mounted) return;
    setState(() => referenceLinks = result.links);
    if (!result.cacheUpdated) {
      showFeedback(context.l10n.refreshFailed(context.l10n.attachments));
    }
  }

  Future<void> removeAttachment(MicrosoftEventAttachment attachment) async {
    if (item.providerEventId == null || !item.capabilities.canEdit) return;
    if (await confirmRemoval(attachment.name) == true) {
      await runAction((actions) => actions.remove(attachment));
    }
  }

  Future<void> openLink(String url) async {
    if (await openScheduleWebLink(url) || !mounted) return;
    showFeedback(context.l10n.eventLinkOpenFailed);
  }

  Future<void> saveAttachment(MicrosoftEventAttachment attachment) =>
      _run(() async {
        if (item.providerEventId == null) return;
        final download = await downloadEventAttachment(
          item: item,
          attachment: attachment,
          client: ref.read(
            microsoftCalendarApiClientForAccountProvider(item.accountId),
          ),
        );
        if (mounted) {
          await saveDownload(
            download.name,
            download.bytes,
            attachment.contentType,
          );
        }
      });
}
