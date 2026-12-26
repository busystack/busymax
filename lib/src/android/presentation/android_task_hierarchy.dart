import 'dart:async';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/tasks/application/task_editor_providers.dart';
import '../../features/tasks/data/tasks_repository.dart';
import '../../features/tasks/domain/task_capabilities.dart';
import '../../l10n/l10n.dart';
import 'android_task_motion.dart';

class AndroidTaskHierarchy extends ConsumerStatefulWidget {
  const AndroidTaskHierarchy({
    super.key,
    required this.task,
    required this.capabilities,
    required this.canWrite,
    required this.onOpen,
    required this.runWrite,
  });

  final TaskEntity task;
  final TaskCollectionCapabilities capabilities;
  final bool canWrite;
  final ValueChanged<TaskEntity>? onOpen;
  final Future<void> Function(Future<void> Function(TasksRepository) write)
  runWrite;

  @override
  ConsumerState<AndroidTaskHierarchy> createState() => _TaskHierarchyState();
}

class _TaskHierarchyState extends ConsumerState<AndroidTaskHierarchy> {
  TaskEntity get task => widget.task;

  @override
  Widget build(BuildContext context) {
    final capabilities = widget.capabilities;
    final hierarchy =
        ref
            .watch(
              taskHierarchyProvider((
                accountId: task.accountId,
                listId: task.taskListId,
                taskId: task.id,
              )),
            )
            .valueOrNull ??
        const TaskHierarchySnapshot(parent: null, subtasks: []);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.l10n.subtasks,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (hierarchy.parent case final parent?)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.account_tree_outlined),
            title: Text(parent.title),
            subtitle: Text(context.l10n.parent),
            onTap: (widget.onOpen != null)
                ? () => widget.onOpen?.call(parent)
                : null,
          ),
        for (final subtask in hierarchy.subtasks)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: IconButton(
              onPressed: widget.canWrite && capabilities.canUpdateTasks
                  ? () => _toggleSubtask(subtask)
                  : null,
              icon: AndroidTaskCompletionIcon(completed: subtask.completed),
            ),
            title: Text(subtask.title),
            trailing: subtask.kind == TaskSubtaskKind.checklistItem
                ? PopupMenuButton<String>(
                    key: ValueKey('android-checklist-actions-${subtask.id}'),
                    enabled: widget.canWrite && capabilities.canUpdateTasks,
                    onSelected: (action) {
                      if (action == 'edit') {
                        unawaited(_editChecklistSubtask(subtask));
                      }
                      if (action == 'delete') {
                        unawaited(_deleteChecklistSubtask(subtask));
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'edit',
                        child: Text(context.l10n.rename),
                      ),
                      if (capabilities.canDeleteTasks)
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(context.l10n.delete),
                        ),
                    ],
                  )
                : subtask.hasChildren
                ? const Icon(Icons.account_tree_outlined)
                : null,
            onTap: widget.onOpen == null || subtask.task == null
                ? null
                : () => widget.onOpen?.call(subtask.task!),
          ),
        OutlinedButton.icon(
          onPressed:
              widget.canWrite &&
                  capabilities.canCreateTasks &&
                  !task.googleAssignment.isAssigned
              ? _createSubtask
              : null,
          icon: const Icon(Icons.add_task),
          label: Text(context.l10n.createSubtask),
        ),
      ],
    );
  }

  Future<void> _write(Future<void> Function(TasksRepository) write) async {
    if (!mounted || !widget.canWrite) return;
    try {
      await widget.runWrite(write);
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is TaskOccurrenceChangedException
                  ? context.l10n.taskDraftConflict
                  : '$error',
            ),
          ),
        );
      }
    }
  }

  Future<void> _toggleSubtask(TaskSubtaskEntity subtask) =>
      _write((repository) async {
        if (subtask.kind == TaskSubtaskKind.checklistItem) {
          await repository.patchChecklistSubtask(
            taskListId: task.taskListId,
            parentTaskId: task.id,
            checklistItemId: subtask.id,
            observedItem: subtask.checklistItem,
            completed: !subtask.completed,
          );
        } else {
          await repository.patchTask(
            task.taskListId,
            subtask.id,
            TaskPatchInput.completion(
              !subtask.completed,
              includeCompletedTimestamp: false,
              observedOccurrenceKey: subtask.task?.occurrenceKey,
            ),
          );
        }
      });

  Future<void> _editChecklistSubtask(TaskSubtaskEntity subtask) async {
    if (!widget.canWrite) {
      return;
    }
    final controller = TextEditingController(text: subtask.title);
    var busy = false;
    String? error;
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> save() async {
            if (busy || !mounted || !widget.canWrite) {
              return;
            }
            final title = controller.text.trim();
            if (title.isEmpty) {
              setDialogState(() => error = context.l10n.invalidCollectionValue);
              return;
            }
            setDialogState(() {
              busy = true;
              error = null;
            });
            try {
              await widget.runWrite(
                (repository) => repository.patchChecklistSubtask(
                  taskListId: task.taskListId,
                  parentTaskId: task.id,
                  checklistItemId: subtask.id,
                  observedItem: subtask.checklistItem,
                  title: title,
                ),
              );
              if (dialogContext.mounted) {
                Navigator.pop(dialogContext);
              }
            } on Object catch (failure) {
              if (dialogContext.mounted) {
                setDialogState(() {
                  busy = false;
                  error = '$failure';
                });
              }
            }
          }

          return PopScope<void>(
            canPop: !busy,
            child: AlertDialog(
              title: Text(context.l10n.rename),
              content: TextField(
                key: const ValueKey('android-checklist-title'),
                controller: controller,
                autofocus: true,
                enabled: !busy,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: context.l10n.title,
                  errorText: error,
                ),
                onSubmitted: (_) => unawaited(save()),
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(dialogContext),
                  child: Text(context.l10n.cancel),
                ),
                FilledButton(
                  onPressed: busy ? null : save,
                  child: Text(context.l10n.save),
                ),
              ],
            ),
          );
        },
      ),
    );
    await Navigator.of(context, rootNavigator: true).push(route);
    await route.completed;
    controller.dispose();
  }

  Future<void> _deleteChecklistSubtask(TaskSubtaskEntity subtask) async {
    if (!widget.canWrite) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.delete),
        content: Text(context.l10n.deleteTaskConfirmation(subtask.title)),
        actions: [
          TextButton(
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
    if (confirmed != true) return;
    await _write(
      (repository) => repository.deleteChecklistSubtask(
        taskListId: task.taskListId,
        parentTaskId: task.id,
        checklistItemId: subtask.id,
        observedItem: subtask.checklistItem,
      ),
    );
  }

  Future<void> _createSubtask() async {
    if (!widget.canWrite) {
      return;
    }
    if (task.googleAssignment.isAssigned) {
      return;
    }
    final controller = TextEditingController();
    final route = DialogRoute<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.createSubtask),
        content: TextField(
          controller: controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(labelText: context.l10n.title),
          onSubmitted: (value) {
            if (value.trim().isNotEmpty) {
              Navigator.pop(dialogContext, value);
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                Navigator.pop(dialogContext, controller.text);
              }
            },
            child: Text(context.l10n.create),
          ),
        ],
      ),
    );
    final title = await Navigator.of(context, rootNavigator: true).push(route);
    await route.completed;
    controller.dispose();
    if (title == null) return;
    await _write(
      (repository) => repository.createSubtask(
        taskListId: task.taskListId,
        parentTaskId: task.id,
        title: title,
      ),
    );
  }
}
