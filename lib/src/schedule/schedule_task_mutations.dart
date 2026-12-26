import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../features/tasks/data/tasks_repository.dart';
import '../features/tasks/domain/task_mutation_result.dart';
import 'schedule_item.dart';
import 'task_list_mutation_intent.dart';

/// One per schedule surface. A slow write can finish after a different row
/// starts animating, so only its own presentation may be rolled back.
final class ScheduleTaskMutations {
  ScheduleTaskMutations({
    required this.repositoryFor,
    required this.onChanged,
    this.includeCompletedTimestamp = true,
  });

  final TasksRepository Function(String accountId) repositoryFor;
  final VoidCallback onChanged;
  final bool includeCompletedTimestamp;
  final _pending = <String>{};
  late final Set<String> pending = UnmodifiableSetView(_pending);
  int _generation = 0;
  TaskListMutationIntent? _current;
  TaskListMutationIntent? get current => _current;

  TaskListMutationIntent begin({
    required TaskListMutationPresentation presentation,
    required String accountId,
    required String taskListId,
    required String taskId,
    String? checklistItemId,
    bool? completed,
    String? occurrenceKey,
    bool coalesce = false,
  }) {
    final current = _current;
    if (coalesce &&
        current != null &&
        current.presentation == presentation &&
        current.accountId == accountId &&
        current.taskListId == taskListId &&
        current.taskId == taskId &&
        current.occurrenceKey == occurrenceKey &&
        current.checklistItemId == checklistItemId &&
        current.completed == completed) {
      return current;
    }
    final intent = TaskListMutationIntent(
      presentation: presentation,
      accountId: accountId,
      taskListId: taskListId,
      taskId: taskId,
      checklistItemId: checklistItemId,
      completed: completed,
      occurrenceKey: occurrenceKey,
      generation: ++_generation,
    );
    _current = intent;
    onChanged();
    return intent;
  }

  // Editors can report the same mutation at submission and commit.
  void fromEditor(TaskMutationResult change) {
    final presentation = switch (change.kind) {
      TaskMutationKind.deleted ||
      TaskMutationKind.moved => TaskListMutationPresentation.removal,
      TaskMutationKind.duplicated => TaskListMutationPresentation.insertion,
      _ => TaskListMutationPresentation.completion,
    };
    final id = change.createdTaskId ?? change.taskId;
    begin(
      presentation: presentation,
      accountId: change.accountId,
      taskListId: change.taskListId,
      taskId: id,
      coalesce: true,
      checklistItemId: change.checklistItemId,
      completed: change.completed,
      occurrenceKey: change.occurrenceKey,
    );
  }

  void consume(TaskListMutationIntent intent) {
    if (_current?.generation == intent.generation) clear();
  }

  void clear() {
    if (_current == null) return;
    _current = null;
    onChanged();
  }

  Future<void> delete(TaskScheduleItem task) async {
    final intent = begin(
      presentation: TaskListMutationPresentation.removal,
      accountId: task.accountId,
      taskListId: task.sourceId,
      taskId: task.id,
    );
    try {
      await repositoryFor(task.accountId).deleteTask(
        task.sourceId,
        task.id,
        confirmedAssignedSourceDeletion: task.isAssigned,
      );
    } on Object {
      consume(intent);
      rethrow;
    }
  }

  Future<void> setChecklistCompleted(
    TaskScheduleItem parent,
    String id,
    bool completed,
  ) async {
    final intent = begin(
      presentation: TaskListMutationPresentation.completion,
      accountId: parent.accountId,
      taskListId: parent.sourceId,
      taskId: parent.id,
      checklistItemId: id,
      completed: completed,
    );
    try {
      await repositoryFor(parent.accountId).patchChecklistSubtask(
        taskListId: parent.sourceId,
        parentTaskId: parent.id,
        checklistItemId: id,
        completed: completed,
      );
    } on Object {
      consume(intent);
      rethrow;
    }
  }

  Future<bool> setCompleted(TaskScheduleItem task, bool completed) async {
    final key = '${task.accountId}\u0000${task.sourceId}\u0000${task.id}';
    if (!task.capabilities.canEdit || !_pending.add(key)) return false;
    final intent = begin(
      presentation: TaskListMutationPresentation.completion,
      accountId: task.accountId,
      taskListId: task.sourceId,
      taskId: task.id,
      completed: completed,
      occurrenceKey: task.occurrenceKey,
    );
    try {
      await repositoryFor(task.accountId).patchTask(
        task.sourceId,
        task.id,
        TaskPatchInput.completion(
          completed,
          includeCompletedTimestamp: includeCompletedTimestamp,
          observedOccurrenceKey: task.occurrenceKey,
        ),
      );
      return true;
    } on Object {
      consume(intent);
      rethrow;
    } finally {
      _pending.remove(key);
      onChanged();
    }
  }
}
