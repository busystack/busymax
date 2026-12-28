import 'dart:typed_data';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busymax_android_platform/busymax_android_platform.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers/cloud_client_providers.dart';
import '../../features/schedule/application/attachment_upload_coordinator.dart';
import '../../features/schedule/application/event_attachment_operations.dart';
import '../../features/schedule/presentation/schedule_event_details_format.dart';
import '../../features/tasks/data/tasks_repository.dart';
import '../../l10n/l10n.dart';
import '../../microsoft_todo/api/microsoft_todo_api_client.dart';
import '../../microsoft_todo/api/microsoft_todo_api_models.dart';

/// References and attachments stay unloaded until explicitly requested.
class AndroidMicrosoftTaskResources extends ConsumerStatefulWidget {
  const AndroidMicrosoftTaskResources({
    super.key,
    required this.task,
    required this.canWrite,
  });
  final TaskEntity task;
  final bool canWrite;

  @override
  ConsumerState<AndroidMicrosoftTaskResources> createState() =>
      _ResourcesState();
}

class _ResourcesState extends ConsumerState<AndroidMicrosoftTaskResources> {
  bool _showLinks = false;
  bool _showAttachments = false;
  bool _busy = false;

  TaskEntity get task => widget.task;
  bool get _editable =>
      widget.canWrite &&
      !task.pendingDelete &&
      !task.id.startsWith('local-task-');
  ({String accountId, String taskListId, String taskId}) get _target =>
      (accountId: task.accountId, taskListId: task.taskListId, taskId: task.id);
  AttachmentUploadKey get _uploadKey => AttachmentUploadCoordinator.taskKey(
    task.accountId,
    task.taskListId,
    task.id,
  );

  @override
  Widget build(BuildContext context) {
    final uploads = ref.watch(attachmentUploadCoordinatorProvider);
    final key = _uploadKey;
    final l10n = context.l10n;
    return Column(
      children: [
        TextButton(
          onPressed: () {
            ref.invalidate(microsoftTaskLinkedResourcesProvider(_target));
            setState(() => _showLinks = true);
          },
          child: Text(l10n.linkedResources),
        ),
        if (_showLinks)
          ref
              .watch(microsoftTaskLinkedResourcesProvider(_target))
              .when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => Text(l10n.operationFailed),
                data: (links) => links.isEmpty
                    ? Text(l10n.noLinkedResources)
                    : Column(
                        children: [
                          for (final link in links)
                            ListTile(
                              leading: const Icon(Icons.open_in_new),
                              title: Text(
                                link.label?.isNotEmpty == true
                                    ? link.label!
                                    : context.l10n.openInProvider,
                              ),
                              subtitle: Text(link.url),
                              onTap: () async {
                                if (!await openScheduleWebLink(link.url) &&
                                    context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        context.l10n.eventLinkOpenFailed,
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                        ],
                      ),
              ),
        TextButton(
          key: const Key('task-attachments-load'),
          onPressed: _reload,
          child: Text(l10n.attachments),
        ),
        if (_editable)
          TextButton.icon(
            onPressed: _busy || !uploads.canSubmit(key) ? null : _upload,
            icon: const Icon(Icons.add),
            label: Text(l10n.attachments),
          ),
        if (uploads.retryAfter(key) != null)
          Text(l10n.attachmentUploadRateLimited),
        if (uploads.needsReconciliation(key)) ...[
          Text(
            uploads.confirmedId(key) == null
                ? l10n.attachmentUploadUnresolved
                : l10n.completed,
          ),
          TextButton(
            onPressed: _busy ? null : _reconcile,
            child: Text(l10n.refresh),
          ),
          if (uploads.hasResumableSession(key))
            TextButton(
              onPressed: _busy ? null : _cancel,
              child: Text(l10n.cancel),
            ),
          if (uploads.canResolveManually(key)) ...[
            TextButton(
              onPressed: _busy ? null : () => _resolveTaskUpload(exists: true),
              child: Text(l10n.completed),
            ),
            TextButton(
              onPressed: _busy ? null : () => _resolveTaskUpload(exists: false),
              child: Text(l10n.retry),
            ),
          ],
        ],
        if (_showAttachments)
          ref
              .watch(microsoftTaskAttachmentsProvider(_target))
              .when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => Text(l10n.attachmentsNotLoaded),
                data: (items) => items.isEmpty
                    ? Text(l10n.noneValue)
                    : Column(
                        children: [
                          for (final attachment in items)
                            ListTile(
                              leading: const Icon(Icons.attach_file),
                              title: Text(attachment.name),
                              subtitle: attachment.size == null
                                  ? null
                                  : Text('${attachment.size} B'),
                              trailing: _editable
                                  ? IconButton(
                                      tooltip: context.l10n.delete,
                                      onPressed: _busy
                                          ? null
                                          : () => _deleteTaskAttachment(
                                              attachment,
                                            ),
                                      icon: const Icon(Icons.delete_outline),
                                    )
                                  : null,
                              onTap: attachment.isFile
                                  ? () => _downloadTaskAttachment(attachment)
                                  : null,
                            ),
                        ],
                      ),
              ),
      ],
    );
  }

  MicrosoftTodoAttachmentsApiClient get _client {
    final client = ref.read(
      microsoftTodoApiClientForAccountProvider(task.accountId),
    );
    if (client is! MicrosoftTodoAttachmentsApiClient) {
      throw StateError('Microsoft task attachments are unavailable.');
    }
    return client as MicrosoftTodoAttachmentsApiClient;
  }

  void _reload() {
    ref.invalidate(microsoftTaskAttachmentsProvider(_target));
    setState(() => _showAttachments = true);
  }

  Future<void> _mutate(
    Future<void> Function(
      MicrosoftTodoAttachmentsApiClient,
      AttachmentUploadCoordinator,
    )
    action, {
    bool refreshOnFailure = false,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action(_client, ref.read(attachmentUploadCoordinatorProvider));
      if (mounted) _reload();
    } on Object catch (error) {
      if (mounted && refreshOnFailure) _reload();
      _attachmentError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _upload() async {
    if (!_editable || _busy) return;
    try {
      final document = await BusyMaxAndroidPlatform.instance.openDocument(
        mimeTypes: const ['*/*'],
        maximumBytes: 25 * 1024 * 1024,
      );
      if (document == null || !mounted || !_editable) return;
      final name = safeAttachmentFileName(document.name ?? '');
      if (name == null) throw const FormatException('Invalid attachment name.');
      await _mutate(
        (client, uploads) => uploads.uploadTask(
          client: client,
          accountId: task.accountId,
          taskListId: task.taskListId,
          taskId: task.id,
          name: name,
          contentType: document.mimeType ?? 'application/octet-stream',
          bytes: document.bytes,
        ),
        refreshOnFailure: true,
      );
    } on Object catch (error) {
      _attachmentError(error);
    }
  }

  Future<void> _reconcile() => _mutate(
    (client, uploads) => uploads.reconcileTask(
      client: client,
      accountId: task.accountId,
      taskListId: task.taskListId,
      taskId: task.id,
    ),
  );

  Future<void> _cancel() => _mutate(
    (client, uploads) => uploads.cancelTask(
      client: client,
      accountId: task.accountId,
      taskListId: task.taskListId,
      taskId: task.id,
    ),
  );

  Future<void> _deleteTaskAttachment(
    MicrosoftTodoAttachmentDto attachment,
  ) async {
    if (!_editable) return;
    final key = _uploadKey;
    await _mutate((client, uploads) async {
      await client.deleteTaskAttachment(
        taskListId: task.taskListId,
        taskId: task.id,
        attachmentId: attachment.id,
      );
      uploads.attachmentRemoved(key, attachment.id);
    });
  }

  Future<void> _resolveTaskUpload({required bool exists}) async {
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
    if (confirmed != true || !mounted) {
      return;
    }

    ref
        .read(attachmentUploadCoordinatorProvider)
        .resolveUncertainManually(_uploadKey, exists: exists);
    _reload();
  }

  void _attachmentError(Object error) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.exportFailed('$error'))),
    );
  }

  Future<void> _downloadTaskAttachment(
    MicrosoftTodoAttachmentDto attachment,
  ) async {
    final name = safeAttachmentFileName(attachment.name);
    if (!attachment.isFile || name == null) return;
    try {
      final bytes = await _client.downloadTaskAttachment(
        taskListId: task.taskListId,
        taskId: task.id,
        attachmentId: attachment.id,
      );
      if (!mounted) return;
      await BusyMaxAndroidPlatform.instance.createDocument(
        suggestedName: name,
        mimeType: attachment.contentType ?? 'application/octet-stream',
        bytes: Uint8List.fromList(bytes),
      );
    } on Object catch (error) {
      _attachmentError(error);
    }
  }
}
