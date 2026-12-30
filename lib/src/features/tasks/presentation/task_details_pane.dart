import 'dart:async';
import 'dart:convert';

import 'package:busymax/src/features/tasks/domain/task_capabilities.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_bootstrap.dart';
import '../../../app/busymax_design.dart';
import '../../../app/busymax_dialogs.dart';
import '../../../l10n/l10n.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../maps/application/external_location_launcher.dart';
import '../../schedule/presentation/schedule_item_exporter.dart';
import '../../sync/sync_auth_error.dart';
import '../../sync/sync_failure_notification_policy.dart';
import '../../task_lists/data/task_lists_repository.dart';
import '../application/save_task_draft.dart';
import '../application/task_editor_providers.dart';
import '../data/tasks_repository.dart';
import '../domain/task_mutation_result.dart';
import 'task_details_draft.dart';
import 'task_details_editor.dart';

export '../domain/task_mutation_result.dart';

class TaskDetailsPane extends ConsumerStatefulWidget {
  const TaskDetailsPane({
    super.key,
    required this.accountId,
    required this.taskListId,
    required this.taskId,
    this.onTaskMutationCommitted,
    this.onClose,
    this.closeWhenUnavailable = true,
    this.onTaskSwitchCancelled,
    this.onDirtyChanged,
    this.dialogBarrierColor,
    this.externalLocationLauncher = const ExternalLocationLauncher(),
  });

  final String accountId;
  final String taskListId;
  final String taskId;
  final TaskMutationCommittedCallback? onTaskMutationCommitted;
  final VoidCallback? onClose;

  /// A deep link already watches availability and can reverse an automatic
  /// dismissal. Reporting a second close here would look like a user action.
  final bool closeWhenUnavailable;
  final ValueChanged<TaskEntity>? onTaskSwitchCancelled;
  final ValueChanged<bool>? onDirtyChanged;
  final Color? dialogBarrierColor;
  final ExternalLocationLauncher externalLocationLauncher;

  @override
  ConsumerState<TaskDetailsPane> createState() => _TaskDetailsPaneState();
}

class _TaskDetailsPaneState extends ConsumerState<TaskDetailsPane> {
  late String _effectiveAccountId;
  late String _effectiveTaskListId;
  late String _effectiveTaskId;
  TaskEntity? _lastTask;
  AccountEntity? _lastAccount;
  var _editorDirty = false;
  var _confirmingTaskSwitch = false;
  String? _taskLoadWarning;
  bool _taskUnavailable = false;

  @override
  void initState() {
    super.initState();
    _effectiveAccountId = widget.accountId;
    _effectiveTaskListId = widget.taskListId;
    _effectiveTaskId = widget.taskId;
  }

  @override
  void didUpdateWidget(covariant TaskDetailsPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountId == widget.accountId &&
        oldWidget.taskListId == widget.taskListId &&
        oldWidget.taskId == widget.taskId) {
      return;
    }
    if (_matchesEffectiveSelection(
      widget.accountId,
      widget.taskListId,
      widget.taskId,
    )) {
      return;
    }
    if (_lastTask?.accountId == widget.accountId &&
        _lastTask?.taskListId == widget.taskListId &&
        _lastTask!.matchesIdentity(widget.taskId)) {
      _effectiveTaskId = widget.taskId;
      return;
    }

    if (_editorDirty && _lastTask != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        unawaited(
          _confirmSelectionChange(
            accountId: widget.accountId,
            taskListId: widget.taskListId,
            taskId: widget.taskId,
          ),
        );
      });
      return;
    }

    _applyEffectiveSelection(
      accountId: widget.accountId,
      taskListId: widget.taskListId,
      taskId: widget.taskId,
    );
  }

  Widget _buildContent(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(
      tasksRepositoryForAccountProvider(_effectiveAccountId),
    );
    final localTimeZone = ref.watch(localTimeZoneProvider);
    final accounts = ref.watch(accountsStreamProvider);
    final storedAccount = _accountForId(
      accounts.valueOrNull ?? const [],
      _effectiveAccountId,
    );
    final cachedAccount = _lastAccount?.id == _effectiveAccountId
        ? _lastAccount
        : null;
    final account =
        storedAccount ??
        ((accounts.isLoading || accounts.hasError || _editorDirty)
            ? cachedAccount
            : null);
    final davCollections =
        ref.watch(davCollectionsStreamProvider).valueOrNull ?? const [];

    if (account == null) {
      if (accounts.hasValue && !accounts.isLoading) _closeIfUnavailable();
      return const SizedBox.shrink();
    }
    final davCapabilities = switch (account.provider) {
      BusyProvider.appleICloud ||
      BusyProvider.nextcloud ||
      BusyProvider.caldav =>
        ref
            .watch(
              davTaskCollectionCapabilitiesProvider((
                accountId: _effectiveAccountId,
                taskListId: _effectiveTaskListId,
              )),
            )
            .valueOrNull,
      BusyProvider.google ||
      BusyProvider.microsoft ||
      BusyProvider.deviceCalendars ||
      BusyProvider.webCal => null,
    };
    final capabilities = switch (account.provider) {
      BusyProvider.appleICloud ||
      BusyProvider.nextcloud ||
      BusyProvider.caldav => davCapabilities ?? noTaskCollectionCapabilities,
      BusyProvider.google || BusyProvider.microsoft =>
        adapterDefaultTaskCapabilities(account.provider),
      BusyProvider.deviceCalendars ||
      BusyProvider.webCal => noTaskCollectionCapabilities,
    };

    final taskSnapshot = ref.watch(editorTaskProvider(_taskKey));
    final waiting = taskSnapshot.isLoading;
    final missingDirty =
        !waiting &&
        !taskSnapshot.hasError &&
        taskSnapshot.valueOrNull == null &&
        _editorDirty &&
        _lastTask != null;
    final task =
        taskSnapshot.valueOrNull ??
        ((waiting || taskSnapshot.hasError || missingDirty) ? _lastTask : null);
    if (task == null) {
      if (taskSnapshot.hasError) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(context.l10n.operationFailed),
              BusyMaxPushButton.standard(
                onPressed: _retryTaskStream,
                child: Text(context.l10n.retry),
              ),
            ],
          ),
        );
      }
      if (waiting) return const Center(child: CircularProgressIndicator());
      _closeIfUnavailable();
      return const SizedBox.shrink();
    }
    if (task.accountId != _effectiveAccountId ||
        task.taskListId != _effectiveTaskListId ||
        !task.matchesIdentity(_effectiveTaskId)) {
      return const SizedBox.shrink();
    }
    _taskUnavailable = missingDirty;
    _taskLoadWarning = missingDirty
        ? context.l10n.taskUnavailableDraftRetained
        : taskSnapshot.hasError
        ? context.l10n.operationFailed
        : null;
    // Keep the editor mounted when a refresh fails with a dirty draft.
    var effectiveCapabilities =
        task.recurrenceIdKey != null &&
            !capabilities.supportsRecurringTaskOccurrenceEditing
        ? capabilities.asReadOnly()
        : capabilities;
    if (task.davCollectionId != null) {
      final collection = davCollections
          .where((item) => item.id == task.davCollectionId)
          .firstOrNull;
      if (collection?.shared ?? false) {
        final classification =
            task.taskClassification?.trim().toUpperCase() ?? 'PUBLIC';
        effectiveCapabilities = classification == 'PUBLIC'
            ? effectiveCapabilities.withoutClassificationEditing()
            : effectiveCapabilities.asReadOnly();
      }
    }

    final hierarchy =
        ref.watch(taskHierarchyProvider(_taskKey)).valueOrNull ??
        const TaskHierarchySnapshot(parent: null, subtasks: []);
    final taskLists =
        ref
            .watch(scheduleTaskListsForAccountProvider(_effectiveAccountId))
            .valueOrNull ??
        const <TaskListEntity>[];
    final categorySuggestions =
        ref
            .watch(taskCategorySuggestionsProvider(_effectiveAccountId))
            .valueOrNull ??
        const <String>[];
    _lastTask = task;
    _lastAccount = account;
    return _buildEditor(
      repository: repository,
      task: task,
      taskLists: taskLists,
      capabilities: effectiveCapabilities,
      localTimeZone: localTimeZone,
      account: account,
      categorySuggestions: categorySuggestions,
      hierarchy: hierarchy,
    );
  }

  Future<void> _refreshTask(TasksRepository repository, TaskEntity task) async {
    final generation = await ref.read(authorizationGenerationReaderProvider)(
      task.accountId,
    );
    try {
      final account = await ref
          .read(accountsRepositoryProvider)
          .accountById(task.accountId);
      if (account?.isSyncEligible != true) {
        if (account?.needsReconnect == true && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.l10n.refreshFailed(accountReconnectRequiredSyncMessage),
              ),
            ),
          );
        }
        return;
      }
      await repository.refreshTask(task.taskListId, task.id);
    } on Object catch (error) {
      if (syncFailureNotificationDisposition(error) ==
          SyncFailureNotificationDisposition.reconnectRequired) {
        try {
          await ref
              .read(authRepositoryProvider)
              .markReconnectRequired(
                task.accountId,
                authorizationGeneration: generation,
              );
        } on Object {
          // Keep the original refresh failure visible below.
        }
      }
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.refreshFailed(
              syncFailureMessage(
                error,
                networkUnavailableMessage: context.l10n.networkOfflineTryAgain,
              ),
            ),
          ),
        ),
      );
    }
  }

  Future<void> _saveDraft(
    TasksRepository repository,
    TaskEntity task,
    TaskDetailsDraft draft,
    Map<String, Object?> patch,
  ) async {
    await saveTaskDraftChanges(
      repository: repository,
      sourceListId: task.taskListId,
      taskId: task.id,
      destinationListId: draft.taskListId,
      patch: taskDraftPatch(
        patch,
        locationChange: draft.locationChange,
        observedTask: draft.observedTask,
      ),
    );
    if (patch.isNotEmpty ||
        draft.locationChange.changed ||
        draft.taskListId != task.taskListId) {
      final moving = draft.taskListId != task.taskListId;
      final patchedStatus = patch['status']?.toString().toLowerCase();
      final originalCompleted = task.status?.toLowerCase() == 'completed';
      final bool? completed = patchedStatus == null
          ? null
          : (patchedStatus == 'completed') == originalCompleted
          ? null
          : patchedStatus == 'completed';
      await widget.onTaskMutationCommitted?.call(
        TaskMutationResult(
          kind: moving
              ? TaskMutationKind.moved
              : completed != null
              ? TaskMutationKind.completion
              : TaskMutationKind.updated,
          accountId: task.accountId,
          taskListId: moving ? task.taskListId : draft.taskListId,
          taskId: task.id,
          completed: completed,
          occurrenceKey: draft.observedTask?.occurrenceKey,
        ),
      );
    }
  }

  Widget _buildEditor({
    required TasksRepository repository,
    required TaskEntity task,
    required List<TaskListEntity> taskLists,
    required TaskCollectionCapabilities capabilities,
    required String localTimeZone,
    required AccountEntity account,
    required List<String> categorySuggestions,
    required TaskHierarchySnapshot hierarchy,
  }) {
    return Column(
      children: [
        if (_taskLoadWarning != null)
          Row(
            children: [
              Expanded(child: Text(_taskLoadWarning!)),
              BusyMaxPushButton.standard(
                onPressed: _retryTaskStream,
                child: Text(context.l10n.retry),
              ),
            ],
          ),
        Expanded(
          key: const ValueKey('mounted-task-editor'),
          child: TaskDetailsEditor(
            task: task,
            provider: account.provider,
            taskLists: taskLists,
            capabilities: capabilities,
            localTimeZone: localTimeZone,
            categorySuggestions: categorySuggestions,
            accountLabel: _accountEditorLabel(context, account),
            onRefresh: () => unawaited(_refreshTask(repository, task)),
            onSave: (draft, patch) =>
                _saveDraft(repository, task, draft, patch),
            hierarchy: hierarchy,
            onCreateSubtask: (title) => _createSubtask(repository, task, title),
            onHierarchyTaskSelected: (selectedTask) =>
                _selectHierarchyTask(selectedTask),
            onSubtaskCompletionChanged: (subtask, completed) =>
                _setSubtaskCompleted(repository, task, subtask, completed),
            onChecklistSubtaskRenamed: (subtask, title) =>
                _renameChecklistSubtask(repository, task, subtask, title),
            onChecklistSubtaskDeleted: (subtask) =>
                _deleteChecklistSubtask(repository, task, subtask),
            onMoveToTop: () {
              unawaited(_moveToTop(repository, task));
            },
            onDuplicate: () => _duplicateTask(repository, task),
            onExport: () => _exportTask(repository, task),
            onDelete: () async {
              await repository.deleteTask(
                task.taskListId,
                task.id,
                confirmedAssignedSourceDeletion:
                    task.googleAssignment.isAssigned,
              );
              await widget.onTaskMutationCommitted?.call(
                TaskMutationResult(
                  kind: TaskMutationKind.deleted,
                  accountId: task.accountId,
                  taskListId: task.taskListId,
                  taskId: task.id,
                ),
              );
              widget.onClose?.call();
            },
            onCancel: () => widget.onClose?.call(),
            onSaved: () => widget.onClose?.call(),
            onTaskSwitchCancelled: widget.onTaskSwitchCancelled,
            onDirtyChanged: _setEditorDirty,
            externalLocationLauncher: widget.externalLocationLauncher,
            dialogBarrierColor: widget.dialogBarrierColor,
            canSaveDraft: (_) => !_taskUnavailable,
          ),
        ),
      ],
    );
  }

  void _closeIfUnavailable() {
    if (!widget.closeWhenUnavailable) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.closeWhenUnavailable) widget.onClose?.call();
    });
  }

  TaskEditorKey get _taskKey => (
    accountId: _effectiveAccountId,
    listId: _effectiveTaskListId,
    taskId: _effectiveTaskId,
  );

  void _retryTaskStream() => ref.invalidate(editorTaskProvider(_taskKey));

  Future<void> _createSubtask(
    TasksRepository repository,
    TaskEntity task,
    String title,
  ) async {
    try {
      await repository.createSubtask(
        taskListId: task.taskListId,
        parentTaskId: task.id,
        title: title,
      );
      await widget.onTaskMutationCommitted?.call(
        TaskMutationResult(
          kind: TaskMutationKind.createdSubtask,
          accountId: task.accountId,
          taskListId: task.taskListId,
          taskId: task.id,
        ),
      );
    } on Object catch (error) {
      _showTaskMutationError(error);
    }
  }

  Future<void> _selectHierarchyTask(TaskEntity task) {
    return _confirmSelectionChange(
      accountId: task.accountId,
      taskListId: task.taskListId,
      taskId: task.id,
    );
  }

  Future<void> _setSubtaskCompleted(
    TasksRepository repository,
    TaskEntity parent,
    TaskSubtaskEntity subtask,
    bool completed,
  ) async {
    try {
      if (subtask.kind == TaskSubtaskKind.task) {
        final task = subtask.task!;
        await repository.patchTask(
          task.taskListId,
          task.id,
          TaskPatchInput.completion(
            completed,
            observedOccurrenceKey: task.occurrenceKey,
          ),
        );
      } else {
        await repository.patchChecklistSubtask(
          taskListId: parent.taskListId,
          parentTaskId: parent.id,
          checklistItemId: subtask.id,
          completed: completed,
        );
      }
      final affectedTask = subtask.task;
      await widget.onTaskMutationCommitted?.call(
        TaskMutationResult(
          kind: TaskMutationKind.completion,
          accountId: parent.accountId,
          taskListId: affectedTask?.taskListId ?? parent.taskListId,
          taskId: affectedTask?.id ?? parent.id,
          checklistItemId: subtask.kind == TaskSubtaskKind.checklistItem
              ? subtask.id
              : null,
          completed: completed,
          occurrenceKey: affectedTask?.occurrenceKey,
        ),
      );
    } on Object catch (error) {
      _showTaskMutationError(error);
    }
  }

  Future<void> _renameChecklistSubtask(
    TasksRepository repository,
    TaskEntity parent,
    TaskSubtaskEntity subtask,
    String title,
  ) async {
    try {
      await repository.patchChecklistSubtask(
        taskListId: parent.taskListId,
        parentTaskId: parent.id,
        checklistItemId: subtask.id,
        observedItem: subtask.checklistItem,
        title: title,
      );
      await widget.onTaskMutationCommitted?.call(
        TaskMutationResult(
          kind: TaskMutationKind.checklistUpdated,
          accountId: parent.accountId,
          taskListId: parent.taskListId,
          taskId: parent.id,
          checklistItemId: subtask.id,
        ),
      );
    } on Object catch (error) {
      _showTaskMutationError(error);
    }
  }

  Future<void> _deleteChecklistSubtask(
    TasksRepository repository,
    TaskEntity parent,
    TaskSubtaskEntity subtask,
  ) async {
    try {
      await repository.deleteChecklistSubtask(
        taskListId: parent.taskListId,
        parentTaskId: parent.id,
        checklistItemId: subtask.id,
        observedItem: subtask.checklistItem,
      );
      await widget.onTaskMutationCommitted?.call(
        TaskMutationResult(
          kind: TaskMutationKind.checklistDeleted,
          accountId: parent.accountId,
          taskListId: parent.taskListId,
          taskId: parent.id,
          checklistItemId: subtask.id,
        ),
      );
    } on Object catch (error) {
      _showTaskMutationError(error);
    }
  }

  void _showTaskMutationError(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error is TaskOccurrenceChangedException
              ? context.l10n.taskDraftConflict
              : context.l10n.syncFailed(
                  syncFailureMessage(
                    error,
                    networkUnavailableMessage:
                        context.l10n.networkOfflineTryAgain,
                  ),
                ),
        ),
      ),
    );
  }

  Future<void> _moveToTop(TasksRepository repository, TaskEntity task) async {
    try {
      await repository.moveTask(
        TaskMoveInput(sourceTaskListId: task.taskListId, taskId: task.id),
      );
      await widget.onTaskMutationCommitted?.call(
        TaskMutationResult(
          kind: TaskMutationKind.reordered,
          accountId: task.accountId,
          taskListId: task.taskListId,
          taskId: task.id,
        ),
      );
    } on Object catch (error) {
      _showTaskMutationError(error);
    }
  }

  Future<void> _duplicateTask(
    TasksRepository repository,
    TaskEntity task,
  ) async {
    try {
      final needsConsent = await repository
          .taskDuplicationRequiresSchedulingConsent(task.taskListId, task.id);
      if (!mounted) return;
      final allowed =
          !needsConsent ||
          await showBusyMaxConfirm(
            context,
            title: context.l10n.duplicateTask,
            message: context.l10n.caldavTaskDuplicationSchedulingWarning,
            confirmLabel: context.l10n.duplicateTask,
          );
      if (!allowed ||
          !mounted ||
          _effectiveTaskId != task.id ||
          _effectiveAccountId != task.accountId) {
        return;
      }
      final duplicateId = await repository.duplicateTask(
        task.taskListId,
        task.id,
        allowScheduling: needsConsent && allowed,
      );
      await widget.onTaskMutationCommitted?.call(
        TaskMutationResult(
          kind: TaskMutationKind.duplicated,
          accountId: task.accountId,
          taskListId: task.taskListId,
          taskId: task.id,
          createdTaskId: duplicateId,
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.taskDuplicated)));
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.taskDuplicateFailed(
              syncFailureMessage(
                error,
                networkUnavailableMessage: context.l10n.networkOfflineTryAgain,
              ),
            ),
          ),
        ),
      );
    }
  }

  Future<void> _exportTask(TasksRepository repository, TaskEntity task) async {
    try {
      final raw = await repository.nativeTaskExport(task.taskListId, task.id);
      if (raw == null) {
        throw StateError('The native iCalendar task data is unavailable.');
      }
      final file = await exportICalendarWithSaveDialog(
        suggestedName: taskExportFileName(
          title: task.title,
          dueDate: task.dueUtc,
        ),
        calendarData: raw,
      );
      if (file == null || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.exportedFile(file.path))),
      );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.exportFailed(
              syncFailureMessage(
                error,
                networkUnavailableMessage: context.l10n.networkOfflineTryAgain,
              ),
            ),
          ),
        ),
      );
    }
  }

  void _setEditorDirty(bool dirty) {
    if (!mounted) {
      return;
    }
    _editorDirty = dirty;
    widget.onDirtyChanged?.call(dirty);
  }

  bool _matchesEffectiveSelection(
    String accountId,
    String taskListId,
    String taskId,
  ) {
    return _effectiveAccountId == accountId &&
        _effectiveTaskListId == taskListId &&
        _effectiveTaskId == taskId;
  }

  void _applyEffectiveSelection({
    required String accountId,
    required String taskListId,
    required String taskId,
  }) {
    _effectiveAccountId = accountId;
    _effectiveTaskListId = taskListId;
    _effectiveTaskId = taskId;
    _lastTask = null;
    _taskLoadWarning = null;
    _taskUnavailable = false;
  }

  Future<void> _confirmSelectionChange({
    required String accountId,
    required String taskListId,
    required String taskId,
  }) async {
    if (_confirmingTaskSwitch ||
        _matchesEffectiveSelection(accountId, taskListId, taskId)) {
      return;
    }
    if (!_editorDirty) {
      setState(() {
        _applyEffectiveSelection(
          accountId: accountId,
          taskListId: taskListId,
          taskId: taskId,
        );
      });
      return;
    }
    _confirmingTaskSwitch = true;
    final previousTask = _lastTask;
    final discard = await showBusyMaxConfirm(
      context,
      title: context.l10n.discardChanges,
      message: context.l10n.discardChangesConfirmation,
      confirmLabel: context.l10n.discardChangesAction,
      destructive: true,
    );
    if (!mounted) {
      return;
    }
    _confirmingTaskSwitch = false;
    if (discard) {
      setState(() {
        _editorDirty = false;
        _applyEffectiveSelection(
          accountId: accountId,
          taskListId: taskListId,
          taskId: taskId,
        );
      });
    } else if (previousTask != null) {
      widget.onTaskSwitchCancelled?.call(previousTask);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _buildContent(context, ref);
  }
}

AccountEntity? _accountForId(List<AccountEntity> accounts, String accountId) {
  for (final account in accounts) {
    if (account.id == accountId) {
      return account;
    }
  }
  return null;
}

String _accountEditorLabel(BuildContext context, AccountEntity account) {
  final metadata = _accountMetadata(account);
  final email = _firstDisplayIdentity([
    account.email,
    metadata['email'],
    metadata['mail'],
    metadata['userPrincipalName'],
  ]);
  if (email != null) {
    return email;
  }

  final providerAccountId = account.providerAccountId.trim();
  if (providerAccountId.isNotEmpty && providerAccountId.contains('@')) {
    return providerAccountId;
  }

  final name = _firstDisplayIdentity([
    account.displayName,
    metadata['displayName'],
    metadata['name'],
  ]);
  if (name != null && name != account.provider.displayName.trim()) {
    return name;
  }

  return _providerEditorLabel(context, account.provider);
}

String _providerEditorLabel(BuildContext context, BusyProvider provider) {
  final l10n = context.l10n;
  return switch (provider) {
    BusyProvider.google => l10n.googleTasksProvider,
    BusyProvider.microsoft => l10n.microsoftTodoProvider,
    BusyProvider.appleICloud => 'Apple iCloud',
    BusyProvider.nextcloud => 'Nextcloud Tasks',
    BusyProvider.caldav => 'CalDAV',
    BusyProvider.deviceCalendars => 'Device calendars',
    BusyProvider.webCal => 'WebCal',
  };
}

Map<String, String> _accountMetadata(AccountEntity account) {
  final jsonText = account.providerMetadataJson;
  if (jsonText == null || jsonText.trim().isEmpty) {
    return const {};
  }
  try {
    final decoded = jsonDecode(jsonText);
    if (decoded is! Map) {
      return const {};
    }
    return {
      for (final entry in decoded.entries)
        if (entry.key is String &&
            entry.value is String &&
            (entry.value as String).trim().isNotEmpty)
          entry.key as String: (entry.value as String).trim(),
    };
  } on FormatException {
    return const {};
  }
}

String? _firstDisplayIdentity(Iterable<String?> values) {
  for (final value in values) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      continue;
    }
    if (trimmed.startsWith('google-') || trimmed.startsWith('microsoft-')) {
      continue;
    }
    return trimmed;
  }
  return null;
}
