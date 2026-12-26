import 'dart:async';

import 'package:busymax/src/features/schedule/presentation/event_attachment_dialog_state.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaru/yaru.dart';

import '../../../app/busymax_design.dart';
import '../../../app/busymax_dialogs.dart';
import '../../../l10n/l10n.dart';
import '../../../microsoft_calendar/microsoft_event_attachment.dart';
import '../../../schedule/schedule_item.dart';
import '../application/attachment_upload_coordinator.dart';
import 'attachment_download.dart';

Future<void> showLinuxEventAttachmentsDialog(
  BuildContext context,
  CalendarScheduleItem item,
) => showBusyMaxModalDialog<void>(
  context,
  builder: (_) => _LinuxEventAttachmentsDialog(item: item),
);

class _LinuxEventAttachmentsDialog extends EventAttachmentsDialog {
  const _LinuxEventAttachmentsDialog({required super.item});
  @override
  ConsumerState<_LinuxEventAttachmentsDialog> createState() =>
      _LinuxEventAttachmentsDialogState();
}

class _LinuxEventAttachmentsDialogState
    extends EventAttachmentDialogState<_LinuxEventAttachmentsDialog> {
  @override
  Widget build(BuildContext context) {
    final (:uploads, :uploadKey, :result) = watchAttachments();
    return BusyMaxDialogShell(
      title: context.l10n.attachments,
      maxWidth: 520,
      actions: [
        if (canAdd)
          BusyMaxPushButton.standard(
            key: const Key('event-attachment-add'),
            onPressed:
                saving ||
                    (microsoft &&
                        uploadKey != null &&
                        !uploads.canSubmit(uploadKey))
                ? null
                : () => unawaited(addAttachment()),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [const Icon(Icons.add), Text(context.l10n.attachments)],
            ),
          ),
        BusyMaxPushButton.suggested(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: Text(context.l10n.close),
        ),
      ],
      children: [
        if (microsoft &&
            uploadKey != null &&
            uploads.retryAfter(uploadKey) != null)
          Text(context.l10n.attachmentUploadRateLimited),
        if (microsoft &&
            uploadKey != null &&
            uploads.needsReconciliation(uploadKey)) ...[
          Text(
            uploads.confirmedId(uploadKey) == null
                ? context.l10n.attachmentUploadUnresolved
                : context.l10n.completed,
          ),
          BusyMaxPushButton.standard(
            onPressed: saving
                ? null
                : () => unawaited(runAction((actions) => actions.reconcile())),
            child: Text(context.l10n.refresh),
          ),
          if (uploads.hasResumableSession(uploadKey))
            BusyMaxPushButton.standard(
              onPressed: saving
                  ? null
                  : () => unawaited(runAction((actions) => actions.cancel())),
              child: Text(context.l10n.cancel),
            ),
          if (uploads.canResolveManually(uploadKey)) ...[
            BusyMaxPushButton.standard(
              onPressed: saving
                  ? null
                  : () => unawaited(_resolveUpload(uploadKey, exists: true)),
              child: Text(context.l10n.completed),
            ),
            BusyMaxPushButton.standard(
              onPressed: saving
                  ? null
                  : () => unawaited(_resolveUpload(uploadKey, exists: false)),
              child: Text(context.l10n.retry),
            ),
          ],
        ],
        if (!microsoft)
          if (referenceLinks.isEmpty)
            Text(
              item.attachmentsLoaded
                  ? context.l10n.noneValue
                  : context.l10n.attachmentsNotLoaded,
            )
          else
            for (final link in referenceLinks)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(link.name),
                    Wrap(
                      spacing: 8,
                      children: [
                        BusyMaxPushButton.standard(
                          onPressed: () => unawaited(openLink(link.url)),
                          child: Text(context.l10n.openInProvider),
                        ),
                        if (usesLinks && item.capabilities.canEdit)
                          BusyMaxPushButton.standard(
                            key: const Key('event-attachment-remove-reference'),
                            onPressed: saving
                                ? null
                                : () => unawaited(removeReference(link)),
                            child: Text(context.l10n.delete),
                          ),
                      ],
                    ),
                  ],
                ),
              )
        else if (result == null)
          Text(context.l10n.attachmentsNotLoaded)
        else
          result.when(
            loading: () => const Center(child: YaruCircularProgressIndicator()),
            error: (error, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText('${context.l10n.attachmentsNotLoaded}\n$error'),
                BusyMaxPushButton.standard(
                  onPressed: () => actions.invalidate(),
                  child: Text(context.l10n.retry),
                ),
              ],
            ),
            data: (attachments) => attachments.isEmpty
                ? Text(context.l10n.noneValue)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final attachment in attachments)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Expanded(child: Text(attachment.name)),
                              if (attachment.size case final size?)
                                Text('$size B'),
                              if (attachment.canDownload)
                                BusyMaxPushButton.standard(
                                  onPressed: saving
                                      ? null
                                      : () => unawaited(
                                          saveAttachment(attachment),
                                        ),
                                  child: Text(context.l10n.save),
                                )
                              else if (attachment.kind ==
                                      MicrosoftEventAttachmentKind.reference &&
                                  attachment.sourceUrl != null)
                                BusyMaxPushButton.standard(
                                  onPressed: () => unawaited(
                                    openLink(attachment.sourceUrl!),
                                  ),
                                  child: Text(context.l10n.openInProvider),
                                ),
                              if (item.capabilities.canEdit &&
                                  attachment.id.isNotEmpty)
                                BusyMaxPushButton.standard(
                                  onPressed: saving
                                      ? null
                                      : () => unawaited(
                                          removeAttachment(attachment),
                                        ),
                                  child: Text(context.l10n.delete),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
      ],
    );
  }

  Future<void> _resolveUpload(
    AttachmentUploadKey key, {
    required bool exists,
  }) async {
    final confirmed = await showBusyMaxConfirm(
      context,
      title: exists ? context.l10n.completed : context.l10n.retry,
      message: context.l10n.attachmentUploadUnresolved,
      confirmLabel: exists ? context.l10n.completed : context.l10n.retry,
    );
    if (confirmed != true || !mounted) return;
    actions.resolve(key, exists: exists);
  }

  @override
  Future<bool?> confirmRemoval(String name) => showBusyMaxConfirm(
    context,
    title: context.l10n.delete,
    message: name,
    confirmLabel: context.l10n.delete,
    destructive: true,
  );

  @override
  Future<String?> promptForLink() => showBusyMaxTextPrompt(
    context,
    title: context.l10n.attachments,
    label: context.l10n.webLink,
    actionLabel: context.l10n.save,
  );

  @override
  Future<void> pickAndUpload() async {
    final file = await openFile();
    if (file == null || !mounted) return;
    await actions.upload(
      fileName: file.name,
      contentType: file.mimeType,
      length: file.length,
      readBytes: file.readAsBytes,
    );
  }

  @override
  Future<void> saveDownload(
    String name,
    List<int> bytes,
    String? contentType,
  ) async {
    await saveAttachmentOnDesktop(name: name, bytes: bytes);
  }

  @override
  void showFeedback(String? message) {
    if (message != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }
}
