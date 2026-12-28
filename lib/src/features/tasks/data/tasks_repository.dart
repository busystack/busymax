import 'dart:convert';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import '../../../core/http/page_guard.dart';
import '../../../db/app_database.dart';
import '../../../db/creation_receipt_store.dart';
import '../../../google_tasks/api/google_tasks_json.dart';
import '../../notifications/notification_schedule_service.dart';
import '../../sync/task_mutation_barrier.dart';
import '../domain/dav_task_assignment_draft.dart';
import '../domain/google_task_assignment_policy.dart';
import '../domain/task_checklist_item.dart';
import '../domain/task_remote_client.dart';
import '../domain/task_remote_models.dart';
import 'dav_task_store.dart';
import 'task_draft_validation.dart';
import 'task_entity.dart';
import 'task_mapper.dart';
import 'task_row_store.dart';
import 'task_tree.dart';

export 'task_entity.dart';
export 'task_mapper.dart';

class TasksRepository {
  TasksRepository({
    required AppDatabase database,
    required String accountId,
    TaskRemoteClient? apiClient,
    void Function()? onMutationQueued,
    Future<void> Function()? onNotificationScheduleChanged,
    Future<void> Function(Object error, StackTrace stackTrace)?
    onAuxiliaryFailure,
    Future<void> Function()? beforeChecklistDeleteTransaction,
    Uuid uuid = const Uuid(),
    DateTime Function()? nowUtc,
  }) : _database = database,
       _accountId = accountId,
       _apiClient = apiClient,
       _onMutationQueued = onMutationQueued,
       _onNotificationScheduleChanged = onNotificationScheduleChanged,
       _onAuxiliaryFailure = onAuxiliaryFailure,
       _beforeChecklistDeleteTransaction = beforeChecklistDeleteTransaction,
       _uuid = uuid,
       _nowUtc = nowUtc ?? (() => DateTime.now().toUtc());

  final AppDatabase _database;
  final String _accountId;
  final TaskRemoteClient? _apiClient;
  final void Function()? _onMutationQueued;
  final Future<void> Function()? _onNotificationScheduleChanged;
  final Future<void> Function(Object error, StackTrace stackTrace)?
  _onAuxiliaryFailure;
  final Future<void> Function()? _beforeChecklistDeleteTransaction;
  final Uuid _uuid;
  final DateTime Function() _nowUtc;

  late final _rows = TaskRowStore(_database, _accountId);
  late final _dav = DavTaskStore(
    _rows,
    _uuid,
    _nowUtc,
    rebuildNotifications: _rebuildTaskNotifications,
    onMutationQueued: _onMutationQueued,
  );

  Future<bool> taskDuplicationRequiresSchedulingConsent(
    String taskListId,
    String taskId,
  ) => _dav.taskDuplicationRequiresSchedulingConsent(taskListId, taskId);

  Future<String> duplicateTask(
    String taskListId,
    String taskId, {
    bool allowScheduling = false,
  }) =>
      _dav.duplicateTask(taskListId, taskId, allowScheduling: allowScheduling);

  Future<String?> nativeTaskExport(
    String taskListId,
    String taskId, {
    bool forDisplay = false,
  }) => _dav.nativeTaskExport(taskListId, taskId, forDisplay: forDisplay);

  Future<void> respondToDavTask(
    String taskListId,
    String taskId, {
    required String attendeeAddress,
    required DavTaskAssignmentResponse response,
    required String? observedRecurrenceIdKey,
    int? progress,
  }) => _dav.respondToDavTask(
    taskListId,
    taskId,
    attendeeAddress: attendeeAddress,
    response: response,
    observedRecurrenceIdKey: observedRecurrenceIdKey,
    progress: progress,
  );

  Stream<List<TaskTreeNode>> watchTaskTree(
    String taskListId,
    TaskViewFilter filter,
  ) {
    return _database.tasksDao.watchTaskTree(_accountId, taskListId).map((rows) {
      final visible = rows.where((row) => matchesTaskFilter(row, filter));
      return buildTaskTree(visible.map(TaskEntity.fromRow).toList());
    });
  }

  Stream<TaskHierarchySnapshot> watchTaskHierarchy(
    String taskListId,
    String taskId,
  ) {
    return _database.tasksDao.watchTaskTree(_accountId, taskListId).map((rows) {
      final entities = rows
          .where((row) => row.deleted != true && row.hidden != true)
          .map(TaskEntity.fromRow)
          .toList();
      final current = entities.firstWhereOrNull(
        (task) => task.matchesIdentity(taskId),
      );
      if (current == null) {
        return const TaskHierarchySnapshot(parent: null, subtasks: []);
      }
      final parent = entities.firstWhereOrNull(
        (task) =>
            task.recurrenceIdKey == null &&
            (task.id == current.parent ||
                (current.parentUid != null &&
                    task.icalUid == current.parentUid)),
      );
      final taskChildren =
          entities
              .where(
                (task) =>
                    task.recurrenceIdKey == null &&
                    (task.parent == current.id ||
                        (current.icalUid != null &&
                            task.parentUid == current.icalUid)),
              )
              .toList()
            ..sort(compareTaskOrder);
      final taskSubtasks = [
        for (final child in taskChildren)
          TaskSubtaskEntity.task(
            child,
            hasChildren:
                entities.any(
                  (candidate) =>
                      candidate.recurrenceIdKey == null &&
                      (candidate.parent == child.id ||
                          (child.icalUid != null &&
                              candidate.parentUid == child.icalUid)),
                ) ||
                child.microsoftChecklistItems.isNotEmpty,
          ),
      ];
      final checklistSubtasks = [
        for (final item in current.microsoftChecklistItems)
          TaskSubtaskEntity.checklistItem(item),
      ];
      return TaskHierarchySnapshot(
        parent: parent,
        subtasks: [...taskSubtasks, ...checklistSubtasks],
      );
    });
  }

  Stream<List<TaskTreeGroup>> watchAllTaskTreeGroups(
    List<String> accountIds,
    TaskViewFilter filter,
  ) {
    if (accountIds.isEmpty) {
      return Stream.value(const []);
    }

    return _database.tasksDao.watchAllTaskTrees(accountIds).map((rows) {
      final visibleRows = rows.where(
        (row) => matchesTaskFilter(row.task, filter, taskList: row.taskList),
      );
      final byList = groupBy(
        visibleRows,
        (row) => '${row.task.accountId}\u0000${row.task.taskListId}',
      );

      return [
        for (final rows in byList.values)
          if (rows.isNotEmpty)
            TaskTreeGroup(
              accountId: rows.first.account.id,
              accountLabel: _accountLabel(rows.first.account),
              provider: BusyProviderCodec.requireStorageValue(
                rows.first.account.provider,
              ),
              taskListId: rows.first.taskList.id,
              taskListTitle: rows.first.taskList.title,
              nodes: buildTaskTree(
                rows.map((row) => TaskEntity.fromRow(row.task)).toList(),
              ),
            ),
      ];
    });
  }

  Stream<TaskEntity?> watchTask(String taskListId, String taskId) {
    final query = _database.select(_database.tasks)
      ..where(
        (row) =>
            row.accountId.equals(_accountId) &
            row.taskListId.equals(taskListId) &
            row.pendingDelete.equals(false) &
            row.serverMissing.equals(false),
      );
    return query.watch().map((rows) {
      final row = matchingTaskIdentity(rows, taskId);
      return row == null ? null : TaskEntity.fromRow(row);
    });
  }

  Future<TaskEntity?> readTask(String taskListId, String taskId) async {
    final row = await _rows.baseline(taskListId, taskId);
    return row == null || row.pendingDelete || row.serverMissing
        ? null
        : TaskEntity.fromRow(row);
  }

  /// Used within selective-discard's transaction to overlay retained intent.
  /// It deliberately neither queues a request nor changes its original baseline.
  Future<void> restorePendingTaskProjection(
    String taskListId,
    String taskId,
    Map<String, Object?> fields,
    String nowUtc,
  ) => _rows.patch(taskListId, taskId, fields, nowUtc);

  Stream<List<String>> watchCategorySuggestions() {
    final query = _database.select(_database.tasks)
      ..where(
        (row) =>
            row.accountId.equals(_accountId) &
            row.pendingDelete.equals(false) &
            row.serverMissing.equals(false) &
            row.categoriesJson.isNotNull(),
      );
    return query.watch().map((rows) {
      final categories = <String>{};
      for (final row in rows) {
        categories.addAll(stringListFromJson(row.categoriesJson));
      }
      return categories.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    });
  }

  Future<String> createTask(String taskListId, TaskCreateInput input) async {
    final creationId = input.creationId;
    final result = creationId == null
        ? (resultId: await _createTask(taskListId, input), created: true)
        : await CreationReceiptStore(_database).createOnce(
            kind: CreationKind.task,
            id: creationId,
            create: () => _createTask(taskListId, input),
          );
    if (result.created) {
      await _rebuildTaskNotifications();
      _onMutationQueued?.call();
    }
    return result.resultId;
  }

  Future<String> _createTask(String taskListId, TaskCreateInput input) async {
    final taskList = await _rows.requireList(taskListId);
    if (taskList.davCollectionId != null) {
      return _dav.create(taskList, input);
    }
    if (input.fields.containsKey('taskAssignment') ||
        input.fields.containsKey('taskParticipants')) {
      throw UnsupportedError(
        'The destination does not support these DAV task people changes.',
      );
    }
    if (input.locationChange.changed) {
      throw UnsupportedError(
        'This task collection does not support locations.',
      );
    }
    if (input.parentTaskId != null && await _rows.isGoogleAccount()) {
      GoogleTaskAssignmentPolicy.fromJson(
        (await _rows.requireTask(
          taskListId,
          input.parentTaskId!,
        )).assignmentInfoJson,
      ).checkCanBeParent();
    }
    final now = _now();
    final localId = 'local-task-${_uuid.v4()}';
    final fields = input.toFields();
    var parentTaskId = input.parentTaskId;
    var previousSiblingTaskId = input.previousSiblingTaskId;
    final title = fields['title']?.toString() ?? input.title;
    await _database.transaction(() async {
      await _rows.requireList(taskListId);
      if (parentTaskId != null) {
        parentTaskId = (await _rows.requireTask(taskListId, parentTaskId!)).id;
      }
      if (previousSiblingTaskId != null) {
        previousSiblingTaskId =
            (await _rows.baseline(taskListId, previousSiblingTaskId!))?.id ??
            previousSiblingTaskId;
      }
      await _database.tasksDao.upsertTask(
        TasksCompanion.insert(
          accountId: _accountId,
          taskListId: taskListId,
          id: localId,
          title: title,
          status: Value(fields['status']?.toString() ?? 'needsAction'),
          parent: Value(parentTaskId),
          rawJson: jsonEncode({'id': localId, 'title': title}),
          localDirty: const Value(true),
          localCreated: const Value(true),
          createdLocalAtUtc: now,
          updatedLocalAtUtc: now,
        ),
      );
      await _rows.patch(taskListId, localId, fields, now);
      final parentCreate = parentTaskId == null
          ? null
          : await _pendingTaskCreate(parentTaskId!);
      final createOperationId = await _enqueue(
        operation: 'create_task',
        taskListId: taskListId,
        taskId: localId,
        localTempId: localId,
        request: {
          'body': _remoteTaskFields(fields),
          if (parentTaskId != null) 'parent': parentTaskId,
          if (previousSiblingTaskId != null) 'previous': previousSiblingTaskId,
        },
        createdAtUtc: now,
        dependsOnOpId: parentCreate?.id,
      );
      if (parentTaskId != null) {
        final moveCreatedAt = DateTime.parse(now)
            .add(const Duration(milliseconds: 1))
            .toIso8601String();
        await _enqueue(
          operation: 'move_task',
          taskListId: taskListId,
          taskId: localId,
          request: {
            'parent': parentTaskId,
            if (previousSiblingTaskId != null)
              'previous': previousSiblingTaskId,
          },
          createdAtUtc: moveCreatedAt,
          dependsOnOpId: createOperationId,
        );
      }
    });
    return localId;
  }

  Future<void> createSubtask({
    required String taskListId,
    required String parentTaskId,
    required String title,
  }) async {
    final normalizedTitle = title.trim();
    if (normalizedTitle.isEmpty) {
      throw ArgumentError.value(title, 'title');
    }
    if (_apiClient is TaskChecklistRemoteClient) {
      await _createChecklistSubtask(
        taskListId: taskListId,
        parentTaskId: parentTaskId,
        title: normalizedTitle,
      );
      return;
    }
    await createTask(
      taskListId,
      TaskCreateInput(title: normalizedTitle, parentTaskId: parentTaskId),
    );
  }

  Future<void> patchChecklistSubtask({
    required String taskListId,
    required String parentTaskId,
    required String checklistItemId,
    String? title,
    bool? completed,
    TaskChecklistItemEntity? observedItem,
  }) async {
    if (_apiClient is! TaskChecklistRemoteClient) {
      throw UnsupportedError('This provider does not use checklist subtasks.');
    }
    final normalizedTitle = title?.trim();
    if (normalizedTitle != null && normalizedTitle.isEmpty) {
      throw ArgumentError.value(title, 'title');
    }
    if (normalizedTitle == null && completed == null) return;

    final task = await _rows.requireTask(taskListId, parentTaskId);
    final items = List<TaskChecklistItemEntity>.of(
      decodeTaskChecklistItems(task.microsoftChecklistItemsJson),
    );
    final index = items.indexWhere(
      (item) => item.matchesIdentity(checklistItemId),
    );
    if (index < 0) {
      throw StateError('The checklist subtask is unavailable.');
    }
    final now = _now();
    final body = <String, Object?>{
      if (normalizedTitle != null) 'displayName': normalizedTitle,
      if (completed != null) 'isChecked': completed,
    };
    await _database.transaction(() async {
      final currentTask = await _rows.requireTask(taskListId, parentTaskId);
      parentTaskId = currentTask.id;
      final currentItems = List<TaskChecklistItemEntity>.of(
        decodeTaskChecklistItems(currentTask.microsoftChecklistItemsJson),
      );
      final currentIndex = currentItems.indexWhere(
        (item) => item.matchesIdentity(checklistItemId),
      );
      if (currentIndex < 0) {
        throw StateError('The checklist subtask is unavailable.');
      }
      final originalItem = currentItems[currentIndex];
      if (observedItem != null &&
          ((normalizedTitle != null &&
                  observedItem.title != originalItem.title) ||
              (completed != null &&
                  observedItem.completed != originalItem.completed))) {
        throw StateError(
          'The checklist step changed while it was being edited. '
          'Your changes have been retained.',
        );
      }
      final currentItemId = originalItem.id;
      final raw = currentItems[currentIndex].toJson();
      if (normalizedTitle != null) raw['displayName'] = normalizedTitle;
      if (completed != null) {
        raw['isChecked'] = completed;
        if (completed) {
          raw['checkedDateTime'] = now;
        } else {
          raw.remove('checkedDateTime');
        }
      }
      currentItems[currentIndex] = TaskChecklistItemEntity.fromJson(raw);
      await _writeChecklistProjection(
        taskListId,
        parentTaskId,
        currentItems,
        now,
      );
      await _enqueueChecklistOperation(
        operation: 'patch_task_checklist_item',
        taskListId: taskListId,
        parentTaskId: parentTaskId,
        checklistItemId: currentItemId,
        request: {'checklistItemId': currentItemId, 'body': body},
        baselineRawJson: jsonEncode(originalItem.toJson()),
        createdAtUtc: now,
      );
    });
    _onMutationQueued?.call();
  }

  Future<void> deleteChecklistSubtask({
    required String taskListId,
    required String parentTaskId,
    required String checklistItemId,
    TaskChecklistItemEntity? observedItem,
  }) async {
    if (_apiClient is! TaskChecklistRemoteClient) {
      throw UnsupportedError('This provider does not use checklist subtasks.');
    }
    final now = _now();
    await _beforeChecklistDeleteTransaction?.call();
    await _database.transaction(() async {
      final currentTask = await _rows.requireTask(taskListId, parentTaskId);
      parentTaskId = currentTask.id;
      final currentItems = decodeTaskChecklistItems(
        currentTask.microsoftChecklistItemsJson,
      );
      final currentItem = currentItems.firstWhereOrNull(
        (item) => item.matchesIdentity(checklistItemId),
      );
      if (currentItem == null) {
        throw StateError('The checklist subtask is unavailable.');
      }
      if (observedItem != null &&
          (observedItem.title != currentItem.title ||
              observedItem.completed != currentItem.completed)) {
        throw StateError('The checklist step changed before deletion.');
      }
      final currentItemId = currentItem.id;
      await _writeChecklistProjection(taskListId, parentTaskId, [
        for (final item in currentItems)
          if (item.id != currentItemId) item,
      ], now);
      final pendingCreate = await _pendingChecklistCreate(
        taskListId,
        parentTaskId,
        currentItemId,
      );
      var cancelled = false;
      if (pendingCreate != null &&
          pendingCreate.state == 'pending' &&
          pendingCreate.attemptCount == 0) {
        cancelled = await _deleteChecklistOperationChain(
          create: pendingCreate,
          parentTaskId: parentTaskId,
          checklistItemId: currentItemId,
        );
      }
      if (!cancelled) {
        await _enqueueChecklistOperation(
          operation: 'delete_task_checklist_item',
          taskListId: taskListId,
          parentTaskId: parentTaskId,
          checklistItemId: currentItemId,
          request: {'checklistItemId': currentItemId},
          baselineRawJson: jsonEncode(currentItem.toJson()),
          createdAtUtc: now,
        );
      }
    });
    _onMutationQueued?.call();
  }

  Future<void> _createChecklistSubtask({
    required String taskListId,
    required String parentTaskId,
    required String title,
  }) async {
    // Validate availability early, but do not carry this projection/identity
    // across the transaction boundary: creation acknowledgement can replace it.
    await _rows.requireTask(taskListId, parentTaskId);
    final now = _now();
    final localId = 'local-checklist-${_uuid.v4()}';
    await _database.transaction(() async {
      await _rows.requireList(taskListId);
      final task = await _rows.requireTask(taskListId, parentTaskId);
      parentTaskId = task.id;
      final items = [
        ...decodeTaskChecklistItems(task.microsoftChecklistItemsJson),
        TaskChecklistItemEntity.fromJson({
          'id': localId,
          'displayName': title,
          'isChecked': false,
          'createdDateTime': now,
        }),
      ];
      await _writeChecklistProjection(taskListId, parentTaskId, items, now);
      await _enqueueChecklistOperation(
        operation: 'create_task_checklist_item',
        taskListId: taskListId,
        parentTaskId: parentTaskId,
        checklistItemId: localId,
        localTempId: localId,
        request: {
          'checklistItemId': localId,
          'body': {'displayName': title, 'isChecked': false},
        },
        createdAtUtc: now,
      );
    });
    _onMutationQueued?.call();
  }

  Future<void> patchTask(
    String taskListId,
    String taskId,
    TaskPatchInput input,
  ) async {
    final taskList = await _rows.requireList(taskListId);
    if (input.fields.isEmpty &&
        !input.locationChange.changed &&
        input.completionIntent == null) {
      await _rows.requireTask(taskListId, taskId);
      return;
    }
    if (taskList.davCollectionId != null) {
      final fields = {
        for (final entry in input.fields.entries)
          if (input.completionIntent == null ||
              !const {
                'status',
                'completed',
                'taskStatus',
                'completedAtUtc',
                'percentComplete',
              }.contains(entry.key))
            entry.key: entry.value,
        if (input.completionIntent != null)
          'percentComplete': input.completionIntent! ? 100 : 0,
        if (input.locationChange.changed)
          'locationPoint': input.locationChange.selection?.point.toJson(),
      };
      await _dav.updateWithHierarchy(
        taskList,
        taskId,
        fields,
        beforeMutation: () async {
          final current = TaskEntity.fromRow(
            await _rows.requireTask(taskListId, taskId),
          );
          if (input.observedOccurrenceKey != null &&
              input.observedOccurrenceKey != current.occurrenceKey) {
            throw const TaskOccurrenceChangedException();
          }
          await _dav.validateObserved(input.observedTask, current, fields);
        },
      );
      return;
    }
    if (input.fields.containsKey('taskAssignment') ||
        input.fields.containsKey('taskParticipants')) {
      throw UnsupportedError(
        'The destination does not support these DAV task people changes.',
      );
    }
    if (input.locationChange.changed) {
      throw UnsupportedError(
        'This task collection does not support locations.',
      );
    }
    if (input.fields.containsKey('notes') && await _rows.isGoogleAccount()) {
      GoogleTaskAssignmentPolicy.fromJson(
        (await _rows.requireTask(taskListId, taskId)).assignmentInfoJson,
      ).checkNotes(input.fields['notes']);
    }
    final now = _now();
    await _database.transaction(() async {
      await _rows.requireList(taskListId);
      final baseline = await _rows.requireTask(taskListId, taskId);
      taskId = baseline.id;
      validateObservedTask(
        input.observedTask,
        TaskEntity.fromRow(baseline),
        input.fields.keys,
      );
      if (input.fields.isEmpty) return;
      await _rows.patch(taskListId, taskId, input.fields, now);
      await _enqueue(
        operation: 'patch_task',
        taskListId: taskListId,
        taskId: taskId,
        request: _remoteTaskFields(input.fields),
        baselineUpdatedUtc: baseline.updatedUtc,
        baselineRawJson: baseline.rawJson,
        createdAtUtc: now,
      );
    });
    await _rebuildTaskNotifications();
    _onMutationQueued?.call();
  }

  Future<void> updateTaskFull(
    String taskListId,
    String taskId,
    TaskPutInput input,
  ) async {
    final taskList = await _rows.requireList(taskListId);
    if (taskList.davCollectionId != null) {
      return _dav.updateWithHierarchy(taskList, taskId, input.fields);
    }
    if (input.fields.containsKey('notes') && await _rows.isGoogleAccount()) {
      GoogleTaskAssignmentPolicy.fromJson(
        (await _rows.requireTask(taskListId, taskId)).assignmentInfoJson,
      ).checkNotes(input.fields['notes']);
    }
    final now = _now();
    await _database.transaction(() async {
      await _rows.requireList(taskListId);
      final baseline = await _rows.requireTask(taskListId, taskId);
      taskId = baseline.id;
      await _rows.patch(taskListId, taskId, input.fields, now);
      await _enqueue(
        operation: 'update_task',
        taskListId: taskListId,
        taskId: taskId,
        request: _remoteTaskFields(input.fields),
        baselineUpdatedUtc: baseline.updatedUtc,
        baselineRawJson: baseline.rawJson,
        createdAtUtc: now,
      );
    });
    await _rebuildTaskNotifications();
    _onMutationQueued?.call();
  }

  Future<void> deleteTask(
    String taskListId,
    String taskId, {
    bool confirmedAssignedSourceDeletion = false,
  }) async {
    final taskList = await _rows.requireList(taskListId);
    if (taskList.davCollectionId != null) {
      await _dav.delete(taskList, taskId);
      await _rebuildTaskNotifications();
      _onMutationQueued?.call();
      return;
    }
    final now = _now();
    var queuedRemoteDelete = false;
    await _database.transaction(() async {
      await _rows.requireList(taskListId);
      taskId = (await _rows.requireTask(taskListId, taskId)).id;
      final pendingCreate = await _pendingUnsentTaskCreate(taskId);
      if (pendingCreate != null) {
        await _cancelPendingTaskCreation(pendingCreate);
        return;
      }
      if (await _rows.isGoogleAccount()) {
        final assignment = GoogleTaskAssignmentPolicy.fromJson(
          (await _rows.requireTask(taskListId, taskId)).assignmentInfoJson,
        );
        if (assignment.isAssigned && !confirmedAssignedSourceDeletion) {
          throw UnsupportedError(
            'Deleting this assigned task also deletes its original task in '
            'Docs or Chat Spaces. Confirm that consequence first.',
          );
        }
      }
      final baseline = await _rows.baseline(taskListId, taskId);
      await _rows.write(
        taskListId,
        taskId,
        TasksCompanion(
          pendingDelete: const Value(true),
          localDirty: const Value(true),
          updatedLocalAtUtc: Value(now),
        ),
      );
      await _enqueue(
        operation: 'delete_task',
        taskListId: taskListId,
        taskId: taskId,
        request: {
          if (confirmedAssignedSourceDeletion)
            'confirmedAssignedSourceDeletion': true,
        },
        baselineUpdatedUtc: baseline?.updatedUtc,
        baselineRawJson: baseline?.rawJson,
        createdAtUtc: now,
      );
      queuedRemoteDelete = true;
    });
    await _rebuildTaskNotifications();
    if (queuedRemoteDelete) {
      _onMutationQueued?.call();
    }
  }

  Future<void> moveTask(TaskMoveInput input) async {
    final taskList = await _rows.requireList(input.sourceTaskListId);
    if (taskList.davCollectionId != null) {
      await _dav.move(taskList, input);
      await _rebuildTaskNotifications();
      _onMutationQueued?.call();
      return;
    }
    if (await _rows.isGoogleAccount()) {
      GoogleTaskAssignmentPolicy.fromJson(
        (await _rows.requireTask(
          input.sourceTaskListId,
          input.taskId,
        )).assignmentInfoJson,
      ).checkCanBeChild(input.parentTaskId);
      if (input.parentTaskId case final parentId?) {
        GoogleTaskAssignmentPolicy.fromJson(
          (await _rows.requireTask(
            input.destinationTaskListId ?? input.sourceTaskListId,
            parentId,
          )).assignmentInfoJson,
        ).checkCanBeParent();
      }
    }
    final now = _now();
    await _database.transaction(() async {
      await _rows.requireList(input.sourceTaskListId);
      if (input.destinationTaskListId != null) {
        await _rows.requireList(input.destinationTaskListId!);
      }
      final baseline = await _rows.requireTask(
        input.sourceTaskListId,
        input.taskId,
      );
      final parentId = input.parentTaskId == null
          ? null
          : (await _rows.requireTask(
              input.destinationTaskListId ?? input.sourceTaskListId,
              input.parentTaskId!,
            )).id;
      final previousId = input.previousSiblingTaskId == null
          ? null
          : (await _rows.baseline(
                  input.destinationTaskListId ?? input.sourceTaskListId,
                  input.previousSiblingTaskId!,
                ))?.id ??
                input.previousSiblingTaskId;
      await _rows.write(
        input.sourceTaskListId,
        baseline.id,
        TasksCompanion(
          taskListId: Value(
            input.destinationTaskListId ?? input.sourceTaskListId,
          ),
          providerMetadataJson:
              input.destinationTaskListId != null &&
                  input.destinationTaskListId != input.sourceTaskListId
              ? Value(taskMetadataAfterListMove(baseline))
              : const Value.absent(),
          parent: Value(parentId),
          pendingMove: const Value(true),
          localDirty: const Value(true),
          updatedLocalAtUtc: Value(now),
        ),
      );
      await _enqueue(
        operation: 'move_task',
        taskListId: input.sourceTaskListId,
        taskId: baseline.id,
        request: {
          if (parentId != null) 'parent': parentId,
          if (previousId != null) 'previous': previousId,
          if (input.destinationTaskListId != null)
            'destinationTasklist': input.destinationTaskListId,
        },
        baselineUpdatedUtc: baseline.updatedUtc,
        baselineRawJson: baseline.rawJson,
        createdAtUtc: now,
      );
    });
    _onMutationQueued?.call();
  }

  Future<void> clearCompleted(String taskListId) async {
    final taskList = await _rows.requireList(taskListId);
    if (taskList.davCollectionId != null) {
      return _dav.clearCompleted(taskList);
    }
    final now = _now();
    await _database.transaction(() async {
      await _rows.requireList(taskListId);
      final rows =
          await (_database.select(_database.tasks)..where(
                (row) =>
                    row.accountId.equals(_accountId) &
                    row.taskListId.equals(taskListId) &
                    row.status.equals('completed') &
                    row.serverMissing.equals(false) &
                    row.pendingDelete.equals(false) &
                    (row.deleted.isNull() | row.deleted.equals(false)) &
                    (row.hidden.isNull() | row.hidden.equals(false)),
              ))
              .get();
      final operations = await (_database.select(
        _database.pendingOps,
      )..where((row) => row.accountId.equals(_accountId))).get();
      await _enqueue(
        operation: 'clear_completed_tasks',
        taskListId: taskListId,
        request: {
          '_busymaxCompletedTaskBaselines': {
            for (final row in rows)
              row.id: {
                'updatedUtc': row.updatedUtc,
                'rawJson': jsonDecode(row.rawJson),
              },
          },
          taskBarrierOperationIdsKey: [
            for (final operation in operations)
              if (taskOperationTouchesList(operation, taskListId)) operation.id,
          ],
        },
        baselineUpdatedUtc: await _completedTasksBaselineUpdatedUtc(taskListId),
        createdAtUtc: now,
      );
    });
    _onMutationQueued?.call();
  }

  Future<int> countClearCompleted(String taskListId) async {
    final taskList = await _rows.requireList(taskListId);
    if (taskList.davCollectionId != null) {
      return (await _dav.closedRoots(taskList)).length;
    }
    final tasks = await _database.tasksDao.listTasks(_accountId, taskListId);
    return tasks
        .where(
          (task) =>
              task.status == 'completed' &&
              !task.pendingDelete &&
              !task.serverMissing &&
              task.hidden != true &&
              task.deleted != true,
        )
        .length;
  }

  Future<void> refreshTask(String taskListId, String taskId) async {
    final apiClient = _apiClient;
    if (apiClient == null) {
      return;
    }

    final dto = await apiClient.getTask(taskListId: taskListId, taskId: taskId);
    List<TaskChecklistItemEntity>? checklistItems;
    if (apiClient is TaskChecklistRemoteClient) {
      final checklistClient = apiClient as TaskChecklistRemoteClient;
      final serverItems = <TaskChecklistItemDto>[];
      final pages = PageGuard();
      String? pageToken;
      do {
        pages.visit(pageToken);
        final page = await checklistClient.listChecklistItemsPage(
          taskListId: taskListId,
          taskId: taskId,
          pageToken: pageToken,
        );
        serverItems.addAll(page.items);
        pageToken = page.nextPageToken;
      } while (pageToken != null && pageToken.isNotEmpty);
      final localTask = await _rows.baseline(taskListId, taskId);
      final pending = await _pendingChecklistOperations(taskListId, taskId);
      checklistItems = mergeTaskChecklistProjection(
        serverItems: serverItems,
        localItems: decodeTaskChecklistItems(
          localTask?.microsoftChecklistItemsJson,
        ),
        pendingOperations: pending,
      );
    }
    final now = _now();
    await _database.transaction(() async {
      await _database.tasksDao.upsertTask(
        taskFromDto(_accountId, taskListId, dto, now),
      );
      if (checklistItems != null) {
        await _writeChecklistProjection(
          taskListId,
          taskId,
          checklistItems,
          now,
        );
      }
    });
  }

  Future<void> _rebuildTaskNotifications() async {
    try {
      await NotificationScheduleService(
        database: _database,
        nowUtc: _nowUtc,
      ).rebuildUpcomingTaskNotifications(_accountId);
      await _onNotificationScheduleChanged?.call();
    } on Object catch (error, stackTrace) {
      // The task/outbox transaction has committed. Report this auxiliary
      // failure separately so a caller never repeats an already durable write.
      Logger('TasksRepository').warning(
        'Task committed; notification schedule refresh failed.',
        error,
        stackTrace,
      );
      try {
        await _onAuxiliaryFailure?.call(error, stackTrace);
      } on Object catch (reportError, reportStack) {
        Logger('TasksRepository').warning(
          'Could not report the notification refresh failure.',
          reportError,
          reportStack,
        );
      }
    }
  }

  Future<void> _writeChecklistProjection(
    String taskListId,
    String parentTaskId,
    Iterable<TaskChecklistItemEntity> items,
    String now,
  ) {
    return _rows.write(
      taskListId,
      parentTaskId,
      TasksCompanion(
        microsoftChecklistItemsJson: Value(encodeTaskChecklistItems(items)),
        updatedLocalAtUtc: Value(now),
      ),
    );
  }

  Future<void> _enqueueChecklistOperation({
    required String operation,
    required String taskListId,
    required String parentTaskId,
    required String checklistItemId,
    required Map<String, Object?> request,
    required String createdAtUtc,
    String? localTempId,
    String? baselineRawJson,
  }) async {
    final predecessor = await _latestPendingChecklistOperation(
      taskListId,
      parentTaskId,
      checklistItemId,
    );
    final parentCreation = predecessor == null
        ? await _pendingTaskCreate(parentTaskId)
        : null;
    if (parentCreation != null && parentCreation.taskListId != taskListId) {
      throw StateError('The checklist parent is unavailable.');
    }
    await _database.pendingOpsDao.enqueue(
      PendingOpsCompanion.insert(
        id: _uuid.v4(),
        accountId: _accountId,
        entityType: 'task_checklist_item',
        operation: operation,
        taskListId: Value(taskListId),
        taskId: Value(parentTaskId),
        localTempId: Value(localTempId),
        dependsOnOpId: Value(predecessor?.id ?? parentCreation?.id),
        requestJson: jsonEncode(request),
        baselineRawJson: Value(baselineRawJson),
        createdAtUtc: createdAtUtc,
        updatedAtUtc: createdAtUtc,
      ),
    );
  }

  Future<List<PendingOp>> _pendingChecklistOperations(
    String taskListId,
    String parentTaskId,
  ) {
    final query = _database.select(_database.pendingOps)
      ..where(
        (row) =>
            row.accountId.equals(_accountId) &
            row.entityType.equals('task_checklist_item') &
            row.taskListId.equals(taskListId) &
            row.taskId.equals(parentTaskId),
      )
      ..orderBy([
        (row) => OrderingTerm.asc(row.createdAtUtc),
        (row) => OrderingTerm.asc(row.updatedAtUtc),
      ]);
    return query.get();
  }

  Future<PendingOp?> _latestPendingChecklistOperation(
    String taskListId,
    String parentTaskId,
    String checklistItemId,
  ) async {
    final operations = await _pendingChecklistOperations(
      taskListId,
      parentTaskId,
    );
    for (final operation in operations.reversed) {
      if (_checklistItemIdFromOperation(operation) == checklistItemId) {
        return operation;
      }
    }
    return null;
  }

  Future<PendingOp?> _pendingChecklistCreate(
    String taskListId,
    String parentTaskId,
    String checklistItemId,
  ) async {
    final operations = await _pendingChecklistOperations(
      taskListId,
      parentTaskId,
    );
    return operations.firstWhereOrNull(
      (operation) =>
          operation.operation == 'create_task_checklist_item' &&
          _checklistItemIdFromOperation(operation) == checklistItemId,
    );
  }

  Future<bool> _deleteChecklistOperationChain({
    required PendingOp create,
    required String parentTaskId,
    required String checklistItemId,
  }) async {
    final deletedCreate =
        await (_database.delete(_database.pendingOps)..where(
              (row) =>
                  row.id.equals(create.id) &
                  row.state.equals(create.state) &
                  row.attemptCount.equals(create.attemptCount) &
                  row.requestJson.equals(create.requestJson) &
                  row.updatedAtUtc.equals(create.updatedAtUtc),
            ))
            .go();
    if (deletedCreate != 1) return false;
    final operations =
        await (_database.select(_database.pendingOps)..where(
              (row) =>
                  row.accountId.equals(_accountId) &
                  row.entityType.equals('task_checklist_item') &
                  row.taskId.equals(parentTaskId),
            ))
            .get();
    for (final operation in operations) {
      if (operation.id != create.id &&
          _checklistItemIdFromOperation(operation) == checklistItemId) {
        await _database.pendingOpsDao.deleteOp(operation.id);
      }
    }
    return true;
  }

  Future<String> _enqueue({
    required String operation,
    required Map<String, Object?> request,
    required String createdAtUtc,
    String? taskListId,
    String? taskId,
    String? localTempId,
    String? baselineUpdatedUtc,
    String? baselineRawJson,
    String? dependsOnOpId,
  }) async {
    final operationId = _uuid.v4();
    await _database.transaction(() async {
      final predecessor = await _latestPendingTaskOperation(
        operation: operation,
        taskListId: taskListId,
        taskId: taskId,
      );
      await _database.pendingOpsDao.enqueue(
        PendingOpsCompanion.insert(
          id: operationId,
          accountId: _accountId,
          entityType: 'task',
          operation: operation,
          taskListId: Value(taskListId),
          taskId: Value(taskId),
          localTempId: Value(localTempId),
          dependsOnOpId: Value(dependsOnOpId ?? predecessor?.id),
          requestJson: jsonEncode(request),
          baselineUpdatedUtc: Value(baselineUpdatedUtc),
          baselineRawJson: Value(baselineRawJson),
          createdAtUtc: createdAtUtc,
          updatedAtUtc: createdAtUtc,
        ),
      );
    });
    return operationId;
  }

  Future<PendingOp?> _latestPendingTaskOperation({
    required String operation,
    required String? taskListId,
    required String? taskId,
  }) async {
    if (!_taskMutationOperations.contains(operation) ||
        taskListId == null ||
        taskId == null) {
      return null;
    }
    final query = _database.select(_database.pendingOps)
      ..where(
        (row) =>
            row.accountId.equals(_accountId) &
            row.entityType.equals('task') &
            row.operation.isIn(_taskMutationPredecessorOperations) &
            (row.taskId.equals(taskId) | row.localTempId.equals(taskId)),
      )
      ..orderBy([
        (row) => OrderingTerm.desc(row.createdAtUtc),
        (row) => OrderingTerm.desc(row.updatedAtUtc),
        (row) => OrderingTerm.desc(row.id),
      ]);
    final allOperations = await query.get();
    final relevantListIds = <String>{taskListId};
    var expanded = true;
    while (expanded) {
      expanded = false;
      for (final candidate in allOperations) {
        if (candidate.operation != 'move_task' ||
            candidate.taskListId == null) {
          continue;
        }
        final source = candidate.taskListId!;
        final destination = _pendingRequestOrNull(
          candidate,
        )?['destinationTasklist']?.toString();
        if (!relevantListIds.contains(source) &&
            (destination == null || !relevantListIds.contains(destination))) {
          continue;
        }
        if (relevantListIds.add(source)) expanded = true;
        if (destination != null && relevantListIds.add(destination)) {
          expanded = true;
        }
      }
    }
    final operations = allOperations
        .where(
          (candidate) =>
              candidate.taskListId == null ||
              relevantListIds.contains(candidate.taskListId),
        )
        .toList(growable: false);
    final predecessorIds = {
      for (final operation in operations)
        if (operation.dependsOnOpId != null) operation.dependsOnOpId!,
    };
    for (final operation in operations) {
      if (!predecessorIds.contains(operation.id)) {
        return operation;
      }
    }
    return operations.isEmpty ? null : operations.first;
  }

  Future<PendingOp?> _pendingTaskCreate(String taskId) {
    final query = _database.select(_database.pendingOps)
      ..where(
        (row) =>
            row.accountId.equals(_accountId) &
            row.entityType.equals('task') &
            row.operation.equals('create_task') &
            (row.taskId.equals(taskId) | row.localTempId.equals(taskId)),
      )
      ..orderBy([(row) => OrderingTerm.asc(row.createdAtUtc)]);
    return query.get().then((operations) => operations.firstOrNull);
  }

  Future<PendingOp?> _pendingUnsentTaskCreate(String taskId) async {
    final create = await _pendingTaskCreate(taskId);
    return create != null &&
            create.state == 'pending' &&
            create.attemptCount == 0
        ? create
        : null;
  }

  Future<void> _cancelPendingTaskCreation(PendingOp create) async {
    final localTaskId = create.localTempId ?? create.taskId;
    if (localTaskId == null) return;
    final operations = await (_database.select(
      _database.pendingOps,
    )..where((row) => row.accountId.equals(_accountId))).get();
    final discardedIds = <String>{create.id};
    var changed = true;
    while (changed) {
      changed = false;
      for (final operation in operations) {
        final targetsLocalTask =
            (operation.entityType == 'task' ||
                operation.entityType == 'task_checklist_item') &&
            (operation.taskId == localTaskId ||
                operation.localTempId == localTaskId);
        if (discardedIds.contains(operation.id) ||
            (!targetsLocalTask &&
                !discardedIds.contains(operation.dependsOnOpId))) {
          continue;
        }
        discardedIds.add(operation.id);
        changed = true;
      }
    }
    final discardedLocalTaskIds = {
      localTaskId,
      for (final operation in operations)
        if (discardedIds.contains(operation.id) &&
            operation.operation == 'create_task')
          operation.localTempId ?? operation.taskId,
    }..remove(null);
    await (_database.delete(
      _database.pendingOps,
    )..where((row) => row.id.isIn(discardedIds))).go();
    await (_database.delete(_database.tasks)..where(
          (row) =>
              row.accountId.equals(_accountId) &
              row.id.isIn(discardedLocalTaskIds.cast<String>()),
        ))
        .go();
  }

  Future<String?> _completedTasksBaselineUpdatedUtc(String taskListId) async {
    final rows =
        await (_database.select(_database.tasks)..where(
              (row) =>
                  row.accountId.equals(_accountId) &
                  row.taskListId.equals(taskListId) &
                  row.status.equals('completed') &
                  (row.deleted.isNull() | row.deleted.equals(false)),
            ))
            .get();

    DateTime? latest;
    for (final row in rows) {
      final updated = DateTime.tryParse(row.updatedUtc ?? '')?.toUtc();
      if (updated != null && (latest == null || updated.isAfter(latest))) {
        latest = updated;
      }
    }
    return latest?.toIso8601String();
  }

  String _now() => _nowUtc().toIso8601String();
}

const _taskMutationOperations = {
  'patch_task',
  'update_task',
  'move_task',
  'delete_task',
};

const _taskMutationPredecessorOperations = {
  'create_task',
  ..._taskMutationOperations,
};

TaskChecklistItemEntity taskChecklistItemFromDto(TaskChecklistItemDto dto) {
  final raw = <String, Object?>{
    ...dto.rawJson,
    'id': dto.id,
    'displayName': dto.title,
    'isChecked': dto.completed,
    if (dto.createdAtUtc != null)
      'createdDateTime': dto.createdAtUtc!.toIso8601String(),
    if (dto.completedAtUtc != null)
      'checkedDateTime': dto.completedAtUtc!.toIso8601String(),
  };
  return TaskChecklistItemEntity.fromJson(raw);
}

List<TaskChecklistItemEntity> mergeTaskChecklistProjection({
  required Iterable<TaskChecklistItemDto> serverItems,
  required Iterable<TaskChecklistItemEntity> localItems,
  required Iterable<PendingOp> pendingOperations,
}) {
  final localById = {for (final item in localItems) item.id: item};
  final items = <String, TaskChecklistItemEntity>{};
  for (final serverItem in serverItems.map(taskChecklistItemFromDto)) {
    var merged = serverItem;
    for (final alias
        in localById[serverItem.id]?.localIdentityAliases ?? const <String>{}) {
      merged = merged.withLocalIdentityAlias(alias);
    }
    items[serverItem.id] = merged;
  }
  for (final operation in pendingOperations) {
    final itemId = _checklistItemIdFromOperation(operation);
    if (itemId == null) continue;
    final request = _pendingRequestOrNull(operation);
    if (request == null) continue;
    switch (operation.operation) {
      case 'create_task_checklist_item':
        final local = localById[itemId];
        if (local != null) {
          items[itemId] = local;
          continue;
        }
        final body = request['body'];
        if (body is Map) {
          items[itemId] = TaskChecklistItemEntity.fromJson({
            ...body.cast<String, Object?>(),
            'id': itemId,
          });
        }
      case 'patch_task_checklist_item':
        final current = items[itemId];
        final body = request['body'];
        if (current == null || body is! Map) continue;
        items[itemId] = TaskChecklistItemEntity.fromJson({
          ...current.toJson(),
          ...body.cast<String, Object?>(),
        });
      case 'delete_task_checklist_item':
        items.remove(itemId);
    }
  }
  return List.unmodifiable(items.values);
}

String? _checklistItemIdFromOperation(PendingOp operation) {
  final request = _pendingRequestOrNull(operation);
  return request?['checklistItemId']?.toString() ?? operation.localTempId;
}

Map<String, Object?>? _pendingRequestOrNull(PendingOp operation) {
  try {
    final decoded = jsonDecode(operation.requestJson);
    return decoded is Map ? decoded.cast<String, Object?>() : null;
  } on FormatException {
    return null;
  }
}

String _accountLabel(Account account) {
  final name = account.displayName?.trim();
  if (name != null && name.isNotEmpty) {
    return name;
  }
  final address = account.email?.trim();
  if (address != null && address.isNotEmpty) {
    return address;
  }
  return BusyProviderCodec.requireStorageValue(account.provider).displayName;
}

Map<String, Object?> _remoteTaskFields(Map<String, Object?> fields) {
  return {
    for (final entry in fields.entries)
      entry.key: entry.key == 'due' && entry.value != null
          ? _remoteDueValue(entry.value!)
          : entry.value,
  };
}

Object? _remoteDueValue(Object value) {
  if (value is DateTime) {
    return encodeGoogleDueDate(value);
  }
  final normalized = normalizeGoogleDueDateValue(value);
  if (normalized == null) {
    return null;
  }
  return '${normalized}T00:00:00.000Z';
}
