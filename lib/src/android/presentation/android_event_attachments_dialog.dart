import 'dart:typed_data';

import 'package:busymax/src/features/schedule/presentation/event_attachment_dialog_state.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busymax_android_platform/busymax_android_platform.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/schedule/application/attachment_upload_coordinator.dart';
import '../../features/schedule/application/event_attachment_operations.dart';
import '../../l10n/l10n.dart';
import '../../microsoft_calendar/microsoft_event_attachment.dart';
import '../../schedule/schedule_item.dart';

Future<void> showAndroidEventAttachmentsDialog(
  BuildContext context,
  CalendarScheduleItem item,
) => showDialog<void>(
  context: context,
  builder: (_) => _AndroidEventAttachmentsDialog(item: item),
);

class _AndroidEventAttachmentsDialog extends EventAttachmentsDialog {
  const _AndroidEventAttachmentsDialog({required super.item});

  @override
  ConsumerState<_AndroidEventAttachmentsDialog> createState() =>
      _AndroidEventAttachmentsDialogState();
}

class _AndroidEventAttachmentsDialogState
    extends EventAttachmentDialogState<_AndroidEventAttachmentsDialog> {
  @override
  Widget build(BuildContext context) {
    final (:uploads, :uploadKey, :result) = watchAttachments();
    return AlertDialog(
      title: Text(context.l10n.attachments),
      content: SizedBox(
        width: 420,
        child: !microsoft
            ? referenceLinks.isEmpty
                  ? Text(
                      item.attachmentsLoaded
                          ? context.l10n.noneValue
                          : context.l10n.attachmentsNotLoaded,
                    )
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        for (final link in referenceLinks)
                          ListTile(
                            title: Text(link.name),
                            trailing: usesLinks && item.capabilities.canEdit
                                ? IconButton(
                                    key: const Key(
                                      'event-attachment-remove-reference',
                                    ),
                                    tooltip: context.l10n.delete,
                                    onPressed: saving
                                        ? null
                                        : () => removeReference(link),
                                    icon: const Icon(Icons.delete_outline),
                                  )
                                : null,
                            onTap: () => openLink(link.url),
                          ),
                      ],
                    )
            : result == null
            ? Text(context.l10n.attachmentsNotLoaded)
            : result.when(
                loading: () => const LinearProgressIndicator(),
                error: (error, _) => SelectableText(
                  '${context.l10n.attachmentsNotLoaded}\n$error',
                ),
                data: (attachments) => attachments.isEmpty
                    ? Text(context.l10n.noneValue)
                    : ListView(
                        shrinkWrap: true,
                        children: [
                          for (final attachment in attachments)
                            ListTile(
                              title: Text(attachment.name),
                              subtitle: attachment.size == null
                                  ? null
                                  : Text('${attachment.size} B'),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (attachment.canDownload)
                                    IconButton(
                                      tooltip: context.l10n.save,
                                      onPressed: saving
                                          ? null
                                          : () => saveAttachment(attachment),
                                      icon: const Icon(Icons.download_outlined),
                                    ),
                                  if (item.capabilities.canEdit &&
                                      attachment.id.isNotEmpty)
                                    IconButton(
                                      tooltip: context.l10n.delete,
                                      onPressed: saving
                                          ? null
                                          : () => removeAttachment(attachment),
                                      icon: const Icon(Icons.delete_outline),
                                    ),
                                ],
                              ),
                              onTap:
                                  attachment.kind ==
                                          MicrosoftEventAttachmentKind
                                              .reference &&
                                      attachment.sourceUrl != null
                                  ? () => openLink(attachment.sourceUrl!)
                                  : null,
                            ),
                        ],
                      ),
              ),
      ),
      actions: [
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
          TextButton(
            onPressed: saving
                ? null
                : () => runAction((actions) => actions.reconcile()),
            child: Text(context.l10n.refresh),
          ),
          if (uploads.hasResumableSession(uploadKey))
            TextButton(
              onPressed: saving
                  ? null
                  : () => runAction((actions) => actions.cancel()),
              child: Text(context.l10n.cancel),
            ),
          if (uploads.canResolveManually(uploadKey)) ...[
            TextButton(
              onPressed: saving
                  ? null
                  : () => _resolveUpload(uploadKey, exists: true),
              child: Text(context.l10n.completed),
            ),
            TextButton(
              onPressed: saving
                  ? null
                  : () => _resolveUpload(uploadKey, exists: false),
              child: Text(context.l10n.retry),
            ),
          ],
        ],
        if (canAdd)
          TextButton.icon(
            key: const Key('event-attachment-add'),
            onPressed:
                saving ||
                    (microsoft &&
                        uploadKey != null &&
                        !uploads.canSubmit(uploadKey))
                ? null
                : addAttachment,
            icon: const Icon(Icons.add),
            label: Text(context.l10n.attachments),
          ),
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: Text(context.l10n.close),
        ),
      ],
    );
  }

  Future<void> _resolveUpload(
    AttachmentUploadKey key, {
    required bool exists,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(exists ? context.l10n.completed : context.l10n.retry),
        content: Text(context.l10n.attachmentUploadUnresolved),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(exists ? context.l10n.completed : context.l10n.retry),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    actions.resolve(key, exists: exists);
  }

  @override
  Future<bool?> confirmRemoval(String name) => showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(context.l10n.delete),
      content: Text(name),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(context.l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(context.l10n.delete),
        ),
      ],
    ),
  );

  @override
  Future<String?> promptForLink() => showAndroidAttachmentLinkPrompt(context);

  @override
  Future<void> pickAndUpload() async {
    final document = await BusyMaxAndroidPlatform.instance.openDocument(
      mimeTypes: const ['*/*'],
      maximumBytes: maximumEventAttachmentBytes,
    );
    if (document == null || !mounted) return;
    await actions.upload(
      fileName: document.name ?? '',
      contentType: document.mimeType,
      length: () async => document.bytes.length,
      readBytes: () async => document.bytes,
    );
  }

  @override
  Future<void> saveDownload(
    String name,
    List<int> bytes,
    String? contentType,
  ) async {
    await BusyMaxAndroidPlatform.instance.createDocument(
      suggestedName: name,
      mimeType: contentType ?? 'application/octet-stream',
      bytes: Uint8List.fromList(bytes),
    );
  }

  @override
  void showFeedback(String? message) {
    if (message != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }
}

Future<String?> showAndroidAttachmentLinkPrompt(BuildContext context) {
  var enteredUrl = '';
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(context.l10n.attachments),
      content: TextField(
        onChanged: (value) => enteredUrl = value,
        autofocus: true,
        keyboardType: TextInputType.url,
        decoration: InputDecoration(labelText: context.l10n.webLink),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(context.l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, enteredUrl),
          child: Text(context.l10n.save),
        ),
      ],
    ),
  );
}
