import 'dart:async';

import 'package:busymax/src/features/schedule/presentation/event_attachment_dialog_state.dart';
import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/schedule/application/attachment_upload_coordinator.dart';
import '../../features/schedule/presentation/attachment_download.dart';
import '../../l10n/l10n.dart';
import '../../microsoft_calendar/microsoft_event_attachment.dart';
import '../../schedule/schedule_item.dart';

Future<void> showWindowsEventAttachmentsDialog(
  BuildContext context,
  CalendarScheduleItem item,
) => showDialog<void>(
  context: context,
  builder: (_) => _WindowsEventAttachmentsDialog(item: item),
);

class _WindowsEventAttachmentsDialog extends EventAttachmentsDialog {
  const _WindowsEventAttachmentsDialog({required super.item});

  @override
  ConsumerState<_WindowsEventAttachmentsDialog> createState() =>
      _WindowsEventAttachmentsDialogState();
}

class _WindowsEventAttachmentsDialogState
    extends EventAttachmentDialogState<_WindowsEventAttachmentsDialog> {
  String? _error;

  @override
  Widget build(BuildContext context) {
    final (:uploads, :uploadKey, :result) = watchAttachments();
    return ContentDialog(
      title: Text(context.l10n.attachments),
      content: SizedBox(
        width: 480,
        height: 320,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_error case final error?) Text(error),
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
                Button(
                  onPressed: saving
                      ? null
                      : () => unawaited(
                          runAction((actions) => actions.reconcile()),
                        ),
                  child: Text(context.l10n.refresh),
                ),
                if (uploads.hasResumableSession(uploadKey))
                  Button(
                    onPressed: saving
                        ? null
                        : () => unawaited(
                            runAction((actions) => actions.cancel()),
                          ),
                    child: Text(context.l10n.cancel),
                  ),
                if (uploads.canResolveManually(uploadKey)) ...[
                  Button(
                    onPressed: saving
                        ? null
                        : () => unawaited(
                            _resolveUpload(uploadKey, exists: true),
                          ),
                    child: Text(context.l10n.completed),
                  ),
                  Button(
                    onPressed: saving
                        ? null
                        : () => unawaited(
                            _resolveUpload(uploadKey, exists: false),
                          ),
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
                              Button(
                                onPressed: () => unawaited(openLink(link.url)),
                                child: Text(context.l10n.openInProvider),
                              ),
                              if (usesLinks && item.capabilities.canEdit)
                                Button(
                                  key: const Key(
                                    'event-attachment-remove-reference',
                                  ),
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
                  loading: () => const ProgressRing(),
                  error: (error, _) => SelectableText(
                    '${context.l10n.attachmentsNotLoaded}\n$error',
                  ),
                  data: (attachments) => attachments.isEmpty
                      ? Text(context.l10n.noneValue)
                      : Column(
                          children: [
                            for (final attachment in attachments)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(attachment.name),
                                          if (attachment.size case final size?)
                                            Text('$size B'),
                                        ],
                                      ),
                                    ),
                                    if (attachment.canDownload)
                                      Button(
                                        onPressed: saving
                                            ? null
                                            : () => unawaited(
                                                saveAttachment(attachment),
                                              ),
                                        child: Text(context.l10n.save),
                                      )
                                    else if (attachment.kind ==
                                            MicrosoftEventAttachmentKind
                                                .reference &&
                                        attachment.sourceUrl != null)
                                      Button(
                                        onPressed: () => unawaited(
                                          openLink(attachment.sourceUrl!),
                                        ),
                                        child: Text(
                                          context.l10n.openInProvider,
                                        ),
                                      ),
                                    if (item.capabilities.canEdit &&
                                        attachment.id.isNotEmpty)
                                      Button(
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
          ),
        ),
      ),
      actions: [
        if (canAdd)
          Button(
            key: const Key('event-attachment-add'),
            onPressed:
                saving ||
                    (microsoft &&
                        uploadKey != null &&
                        !uploads.canSubmit(uploadKey))
                ? null
                : () => unawaited(addAttachment()),
            child: Tooltip(
              message: context.l10n.attachments,
              child: const Icon(FluentIcons.add),
            ),
          ),
        Button(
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
      builder: (dialogContext) => ContentDialog(
        title: Text(exists ? context.l10n.completed : context.l10n.retry),
        content: Text(context.l10n.attachmentUploadUnresolved),
        actions: [
          Button(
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
    builder: (dialogContext) => ContentDialog(
      title: Text(context.l10n.delete),
      content: Text(name),
      actions: [
        Button(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(context.l10n.delete),
        ),
      ],
    ),
  );

  @override
  Future<String?> promptForLink() => showWindowsAttachmentLinkPrompt(context);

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
    setState(() => _error = message);
  }
}

Future<String?> showWindowsAttachmentLinkPrompt(BuildContext context) {
  var enteredUrl = '';
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => ContentDialog(
      title: Text(context.l10n.attachments),
      content: InfoLabel(
        label: context.l10n.webLink,
        child: TextBox(
          onChanged: (value) => enteredUrl = value,
          autofocus: true,
        ),
      ),
      actions: [
        Button(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, enteredUrl),
          child: Text(context.l10n.save),
        ),
      ],
    ),
  );
}
