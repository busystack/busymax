import 'dart:convert';

import 'package:logging/logging.dart';

import '../../maps/domain/geographic_point.dart';
import '../../maps/domain/location_result.dart';
import '../../maps/data/location_resolution_repository.dart';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../dav/ical/ical_document.dart';
import '../../../dav/ical/ical_semantics.dart';
import '../../../dav/ical/ical_timezone.dart';
import '../../../dav/mutation/dav_conditional_mutation_service.dart';
import '../../../dav/mutation/dav_mutation_patch.dart';
import '../../../dav/nextcloud/nextcloud_meeting_mutations.dart';
import '../../../dav/nextcloud/nextcloud_scheduling_policy.dart';
import '../../../dav/nextcloud/nextcloud_scheduling_mutations.dart';
import '../../../dav/mutation/dav_pending_operations.dart';
import '../../../dav/mutation/dav_projection_mutations.dart';
import '../../../dav/storage/dav_object_repository.dart';
import '../../../db/app_database.dart';
import '../../../db/creation_receipt_store.dart';
import '../../../google_tasks/api/google_tasks_json.dart';
import '../domain/task_checklist_item.dart';
import '../domain/dav_task_assignment_draft.dart';
import '../domain/task_remote_client.dart';
import '../domain/task_remote_models.dart';
import '../domain/google_task_assignment_policy.dart';
import '../domain/task_source_links.dart';
import '../domain/task_occurrence.dart';

import 'package:busymax/src/providers/busy_provider.dart';

import '../../notifications/notification_schedule_service.dart';
import '../../sync/task_mutation_barrier.dart';

class TaskTreeNode {
  const TaskTreeNode({required this.task, required this.children});

  final TaskEntity task;
  final List<TaskTreeNode> children;
}

enum TaskSubtaskKind { task, checklistItem }

class TaskSubtaskEntity {
  const TaskSubtaskEntity._({
    required this.kind,
    required this.id,
    required this.title,
    required this.completed,
    required this.hasChildren,
    this.task,
    this.checklistItem,
  });

  factory TaskSubtaskEntity.task(TaskEntity task, {required bool hasChildren}) {
    return TaskSubtaskEntity._(
      kind: TaskSubtaskKind.task,
      id: task.id,
      title: task.title,
      completed: task.status == 'completed',
      hasChildren: hasChildren,
      task: task,
    );
  }

  factory TaskSubtaskEntity.checklistItem(TaskChecklistItemEntity item) {
    return TaskSubtaskEntity._(
      kind: TaskSubtaskKind.checklistItem,
      id: item.id,
      title: item.title,
      completed: item.completed,
      hasChildren: false,
      checklistItem: item,
    );
  }

  final TaskSubtaskKind kind;
  final String id;
  final String title;
  final bool completed;
  final bool hasChildren;
  final TaskEntity? task;
  final TaskChecklistItemEntity? checklistItem;
}

class TaskHierarchySnapshot {
  const TaskHierarchySnapshot({required this.parent, required this.subtasks});

  final TaskEntity? parent;
  final List<TaskSubtaskEntity> subtasks;
}

class TaskTreeGroup {
  const TaskTreeGroup({
    required this.accountId,
    required this.accountLabel,
    required this.provider,
    required this.taskListId,
    required this.taskListTitle,
    required this.nodes,
  });

  final String accountId;
  final String accountLabel;
  final BusyProvider provider;
  final String taskListId;
  final String taskListTitle;
  final List<TaskTreeNode> nodes;
}

class TaskEntity {
  const TaskEntity({
    required this.accountId,
    required this.taskListId,
    required this.id,
    required this.title,
    required this.localDirty,
    required this.pendingDelete,
    required this.pendingMove,
    required this.rawJson,
    required this.updatedLocalAtUtc,
    this.davCollectionId,
    this.davObjectId,
    this.icalUid,
    this.recurrenceIdKey,
    this.icalPriority,
    this.percentComplete,
    this.taskLocation,
    this.locationPoint,
    this.taskUrl,
    this.taskClassification,
    this.taskPinned,
    this.taskHideSubtasks,
    this.taskHideCompletedSubtasks,
    this.taskAlarmsJson,
    this.parentUid,
    this.sortOrder,
    this.etag,
    this.updatedUtc,
    this.selfLink,
    this.parent,
    this.position,
    this.notes,
    this.status,
    this.dueUtc,
    this.completedUtc,
    this.providerStatus,
    this.bodyContent,
    this.bodyContentType,
    this.microsoftDueDateTime,
    this.microsoftDueTimeZone,
    this.microsoftStartDateTime,
    this.microsoftStartTimeZone,
    this.microsoftReminderDateTime,
    this.microsoftReminderTimeZone,
    this.microsoftIsReminderOn,
    this.microsoftCompletedDateTime,
    this.microsoftCompletedTimeZone,
    this.microsoftChecklistItems = const [],
    this.recurrenceJson,
    this.importance,
    this.categoriesJson,
    this.hasAttachments,
    this.providerMetadataJson,
    this.deleted,
    this.hidden,
    this.linksJson,
    this.webViewLink,
    this.assignmentInfoJson,
  });

  factory TaskEntity.fromRow(Task row) {
    final native = _davNativeTaskFields(row.providerMetadataJson);
    return TaskEntity(
      accountId: row.accountId,
      taskListId: row.taskListId,
      id: row.id,
      title: row.title,
      localDirty: row.localDirty,
      pendingDelete: row.pendingDelete,
      pendingMove: row.pendingMove,
      rawJson: row.rawJson,
      updatedLocalAtUtc: row.updatedLocalAtUtc,
      davCollectionId: row.davCollectionId,
      davObjectId: row.davObjectId,
      icalUid: row.icalUid,
      recurrenceIdKey: row.recurrenceIdKey,
      icalPriority: row.icalPriority,
      percentComplete: row.percentComplete,
      taskLocation: row.taskLocation,
      locationPoint: GeographicPoint.tryParse(
        latitude: row.locationLatitude,
        longitude: row.locationLongitude,
      ),
      taskUrl: row.taskUrl,
      taskClassification: row.taskClassification,
      taskPinned: row.taskPinned,
      taskHideSubtasks: row.taskHideSubtasks,
      taskHideCompletedSubtasks: row.taskHideCompletedSubtasks,
      taskAlarmsJson: row.taskAlarmsJson,
      parentUid: row.parentUid,
      sortOrder: row.sortOrder,
      etag: row.etag,
      updatedUtc: row.updatedUtc,
      selfLink: row.selfLink,
      parent: row.parent,
      position: row.position,
      notes: row.notes,
      status: row.status,
      dueUtc: row.dueUtc,
      completedUtc: row.completedUtc,
      providerStatus: row.providerStatus,
      bodyContent: row.bodyContent,
      bodyContentType: row.bodyContentType,
      microsoftDueDateTime: row.microsoftDueDateTime ?? native.dueDateTime,
      microsoftDueTimeZone: row.microsoftDueTimeZone ?? native.dueTimeZone,
      microsoftStartDateTime:
          row.microsoftStartDateTime ?? native.startDateTime,
      microsoftStartTimeZone:
          row.microsoftStartTimeZone ?? native.startTimeZone,
      microsoftReminderDateTime: row.microsoftReminderDateTime,
      microsoftReminderTimeZone: row.microsoftReminderTimeZone,
      microsoftIsReminderOn: row.microsoftIsReminderOn,
      microsoftCompletedDateTime: row.microsoftCompletedDateTime,
      microsoftCompletedTimeZone: row.microsoftCompletedTimeZone,
      microsoftChecklistItems: decodeTaskChecklistItems(
        row.microsoftChecklistItemsJson,
      ),
      recurrenceJson: row.recurrenceJson,
      importance: row.importance,
      categoriesJson: row.categoriesJson,
      hasAttachments: row.hasAttachments,
      providerMetadataJson: row.providerMetadataJson,
      deleted: row.deleted,
      hidden: row.hidden,
      linksJson: row.linksJson,
      webViewLink: row.webViewLink,
      assignmentInfoJson: row.assignmentInfoJson,
    );
  }

  final String accountId;
  final String taskListId;
  final String id;
  final String title;
  final bool localDirty;
  final bool pendingDelete;
  final bool pendingMove;
  final String rawJson;
  final String updatedLocalAtUtc;
  final String? davCollectionId;
  final String? davObjectId;
  final String? icalUid;
  final String? recurrenceIdKey;
  final int? icalPriority;
  final int? percentComplete;
  final String? taskLocation;
  final GeographicPoint? locationPoint;
  final String? taskUrl;
  final String? taskClassification;
  final bool? taskPinned;
  final bool? taskHideSubtasks;
  final bool? taskHideCompletedSubtasks;
  final String? taskAlarmsJson;
  final String? parentUid;
  final int? sortOrder;
  final String? etag;
  final String? updatedUtc;
  final String? selfLink;
  final String? parent;
  final String? position;
  final String? notes;
  final String? status;
  final String? dueUtc;
  final String? completedUtc;
  final String? providerStatus;
  final String? bodyContent;
  final String? bodyContentType;
  final String? microsoftDueDateTime;
  final String? microsoftDueTimeZone;
  final String? microsoftStartDateTime;
  final String? microsoftStartTimeZone;
  final String? microsoftReminderDateTime;
  final String? microsoftReminderTimeZone;
  final bool? microsoftIsReminderOn;
  final String? microsoftCompletedDateTime;
  final String? microsoftCompletedTimeZone;
  final List<TaskChecklistItemEntity> microsoftChecklistItems;
  final String? recurrenceJson;
  final String? importance;
  final String? categoriesJson;
  final bool? hasAttachments;
  final String? providerMetadataJson;
  final bool? deleted;
  final bool? hidden;
  final String? linksJson;
  final String? webViewLink;
  final String? assignmentInfoJson;

  String? get occurrenceKey => davTaskOccurrenceKey(
    davCollectionId: davCollectionId,
    recurrenceJson: recurrenceJson,
    recurrenceIdKey: recurrenceIdKey,
    providerMetadataJson: providerMetadataJson,
  );

  /// Prior local scopes established by supported moves of this exact task.
  /// Equal IDs or a missing source row alone do not establish this relationship.
  Set<String> get previousTaskListIds =>
      _taskPreviousListIds(providerMetadataJson);

  bool matchesIdentity(String taskId) =>
      id == taskId ||
      _taskIdentityAliases(providerMetadataJson).contains(taskId);

  Set<String> get identityIds => {
    id,
    ..._taskIdentityAliases(providerMetadataJson),
  };

  /// The observed editable projection travels with a recoverable draft. This
  /// does not replace the provider's complete resource or its conflict ETag.
  Map<String, Object?> toDraftBaselineJson() => {
    'accountId': accountId,
    'taskListId': taskListId,
    'id': id,
    'title': title,
    'notes': notes,
    'rawJson': rawJson,
    'updatedUtc': updatedUtc,
    'etag': etag,
    'updatedLocalAtUtc': updatedLocalAtUtc,
    'localDirty': localDirty,
    'pendingDelete': pendingDelete,
    'pendingMove': pendingMove,
    'davCollectionId': davCollectionId,
    'davObjectId': davObjectId,
    'icalUid': icalUid,
    'recurrenceIdKey': recurrenceIdKey,
    'parent': parent,
    'parentUid': parentUid,
    'position': position,
    'sortOrder': sortOrder,
    'status': status,
    'providerStatus': providerStatus,
    'dueUtc': dueUtc,
    'completedUtc': completedUtc,
    'bodyContent': bodyContent,
    'bodyContentType': bodyContentType,
    'microsoftDueDateTime': microsoftDueDateTime,
    'microsoftDueTimeZone': microsoftDueTimeZone,
    'microsoftStartDateTime': microsoftStartDateTime,
    'microsoftStartTimeZone': microsoftStartTimeZone,
    'microsoftReminderDateTime': microsoftReminderDateTime,
    'microsoftReminderTimeZone': microsoftReminderTimeZone,
    'microsoftIsReminderOn': microsoftIsReminderOn,
    'recurrenceJson': recurrenceJson,
    'importance': importance,
    'categoriesJson': categoriesJson,
    'icalPriority': icalPriority,
    'percentComplete': percentComplete,
    'taskLocation': taskLocation,
    'locationLatitude': locationPoint?.latitude,
    'locationLongitude': locationPoint?.longitude,
    'taskUrl': taskUrl,
    'taskClassification': taskClassification,
    'taskPinned': taskPinned,
    'taskHideSubtasks': taskHideSubtasks,
    'taskHideCompletedSubtasks': taskHideCompletedSubtasks,
    'taskAlarmsJson': taskAlarmsJson,
    'providerMetadataJson': providerMetadataJson,
    'assignmentInfoJson': assignmentInfoJson,
  };

  factory TaskEntity.fromDraftBaselineJson(Map<String, Object?> json) =>
      TaskEntity.fromRow(
        Task.fromJson({
          'projectionVersion': 1,
          'serverMissing': false,
          'localDirty': false,
          'pendingDelete': false,
          'pendingMove': false,
          'localCreated': false,
          'createdLocalAtUtc': '',
          'updatedLocalAtUtc': '',
          ...json,
        }),
      );

  GoogleTaskAssignmentPolicy get googleAssignment =>
      GoogleTaskAssignmentPolicy.fromJson(assignmentInfoJson);

  List<TaskSourceLink> get googleSourceLinks => googleTaskSourceLinks(
    assignmentInfoJson: assignmentInfoJson,
    linksJson: linksJson,
    webViewLink: webViewLink,
  );
}

class TaskCreateInput {
  const TaskCreateInput({
    required this.title,
    this.notes,
    this.status,
    this.dueUtc,
    this.categories = const [],
    this.fields = const {},
    this.parentTaskId,
    this.previousSiblingTaskId,
    this.creationId,
    this.locationChange = const LocationChange.unchanged(),
  });

  final String title;
  final String? notes;
  final String? status;
  final DateTime? dueUtc;
  final List<String> categories;
  final Map<String, Object?> fields;
  final String? parentTaskId;
  final String? previousSiblingTaskId;
  final String? creationId;
  final LocationChange locationChange;

  Map<String, Object?> toFields() {
    final trimmedCategories = [
      for (final category in categories)
        if (category.trim().isNotEmpty) category.trim(),
    ];
    return {
      'title': title,
      if (notes != null) 'notes': notes,
      if (status != null) 'status': status,
      if (dueUtc != null) 'due': dueUtc,
      if (trimmedCategories.isNotEmpty) 'categories': trimmedCategories,
      ...fields,
      if (locationChange.changed)
        'locationPoint': locationChange.selection?.point.toJson(),
    };
  }
}

class TaskPatchInput {
  const TaskPatchInput(
    this.fields, {
    this.locationChange = const LocationChange.unchanged(),
    this.observedTask,
    this.completionIntent,
    this.observedOccurrenceKey,
  });

  factory TaskPatchInput.completion(
    bool completed, {
    bool includeCompletedTimestamp = true,
    String? observedOccurrenceKey,
  }) => TaskPatchInput(
    {
      'status': completed ? 'completed' : 'needsAction',
      if (includeCompletedTimestamp)
        'completed': completed
            ? DateTime.now().toUtc().toIso8601String()
            : null,
    },
    completionIntent: completed,
    observedOccurrenceKey: observedOccurrenceKey,
  );

  final Map<String, Object?> fields;
  final LocationChange locationChange;
  final TaskEntity? observedTask;
  final bool? completionIntent;
  final String? observedOccurrenceKey;
}

/// A checkbox action is bound to the occurrence that supplied its row.
class TaskOccurrenceChangedException implements Exception {
  const TaskOccurrenceChangedException();

  @override
  String toString() => 'This task now represents another occurrence.';
}

/// A draft may only replace fields that still match what its editor observed.
class TaskDraftConflictException implements Exception {
  const TaskDraftConflictException(this.fields, this.observed, this.current);

  final Set<String> fields;
  final TaskEntity observed;
  final TaskEntity current;

  @override
  String toString() =>
      'The task changed while it was being edited. '
      'Your unsaved changes have been retained.';
}

class TaskSavePartialException implements Exception {
  const TaskSavePartialException(this.committedTask, this.cause);
  final TaskEntity committedTask;
  final Object cause;

  @override
  String toString() => 'Task changes were saved, but the move failed.';
}

class TaskPutInput {
  const TaskPutInput(this.fields);

  final Map<String, Object?> fields;
}

class TaskMoveInput {
  const TaskMoveInput({
    required this.sourceTaskListId,
    required this.taskId,
    this.parentTaskId,
    this.previousSiblingTaskId,
    this.destinationTaskListId,
  });

  final String sourceTaskListId;
  final String taskId;
  final String? parentTaskId;
  final String? previousSiblingTaskId;
  final String? destinationTaskListId;
}

class DavTaskBatchMutationException implements Exception {
  const DavTaskBatchMutationException({
    required this.appliedCount,
    required this.failedCount,
  });

  final int appliedCount;
  final int failedCount;

  @override
  String toString() =>
      'Some completed tasks could not be queued for deletion '
      '($appliedCount queued, $failedCount failed).';
}

class TaskViewFilter {
  const TaskViewFilter({
    this.showCompleted = true,
    this.showDeleted = false,
    this.showHidden = false,
    this.showAssigned = true,
    this.searchQuery = '',
    this.completedMin,
    this.completedMax,
    this.dueMin,
    this.dueMax,
    this.updatedMin,
  });

  final bool showCompleted;
  final bool showDeleted;
  final bool showHidden;
  final bool showAssigned;
  final String searchQuery;
  final DateTime? completedMin;
  final DateTime? completedMax;
  final DateTime? dueMin;
  final DateTime? dueMax;
  final DateTime? updatedMin;
}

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

  Stream<List<TaskTreeNode>> watchTaskTree(
    String taskListId,
    TaskViewFilter filter,
  ) {
    return _database.tasksDao.watchTaskTree(_accountId, taskListId).map((rows) {
      final visible = rows.where((row) => _matchesFilter(row, filter));
      return _buildTree(visible.map(TaskEntity.fromRow).toList());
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
            ..sort(_compareTaskOrder);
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
        (row) => _matchesFilter(row.task, filter, taskList: row.taskList),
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
              nodes: _buildTree(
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
      final row = _matchingIdentityRow(rows, taskId);
      return row == null ? null : TaskEntity.fromRow(row);
    });
  }

  Future<TaskEntity?> readTask(String taskListId, String taskId) async {
    final row = await _baselineRow(taskListId, taskId);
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
  ) => _patchLocalTask(taskListId, taskId, fields, nowUtc);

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
        categories.addAll(_stringListFromJson(row.categoriesJson));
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
    final taskList = await _requiredTaskList(taskListId);
    if (taskList.davCollectionId != null) {
      return _createDavTask(taskList, input);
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
    if (input.parentTaskId != null && await _isGoogleAccount()) {
      GoogleTaskAssignmentPolicy.fromJson(
        (await _requiredTask(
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
      await _requiredTaskList(taskListId);
      if (parentTaskId != null) {
        parentTaskId = (await _requiredTask(taskListId, parentTaskId!)).id;
      }
      if (previousSiblingTaskId != null) {
        previousSiblingTaskId =
            (await _baselineRow(taskListId, previousSiblingTaskId!))?.id ??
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
      await _patchLocalTask(taskListId, localId, fields, now);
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

    final task = await _requiredTask(taskListId, parentTaskId);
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
      final currentTask = await _requiredTask(taskListId, parentTaskId);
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
      final currentTask = await _requiredTask(taskListId, parentTaskId);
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
    await _requiredTask(taskListId, parentTaskId);
    final now = _now();
    final localId = 'local-checklist-${_uuid.v4()}';
    await _database.transaction(() async {
      await _requiredTaskList(taskListId);
      final task = await _requiredTask(taskListId, parentTaskId);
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
    final taskList = await _requiredTaskList(taskListId);
    if (input.fields.isEmpty &&
        !input.locationChange.changed &&
        input.completionIntent == null) {
      await _requiredTask(taskListId, taskId);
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
      await _updateDavTaskWithHierarchy(
        taskList,
        taskId,
        fields,
        beforeMutation: () async {
          final current = TaskEntity.fromRow(
            await _requiredTask(taskListId, taskId),
          );
          if (input.observedOccurrenceKey != null &&
              input.observedOccurrenceKey != current.occurrenceKey) {
            throw const TaskOccurrenceChangedException();
          }
          await _validateObservedDavTask(input.observedTask, current, fields);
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
    if (input.fields.containsKey('notes') && await _isGoogleAccount()) {
      GoogleTaskAssignmentPolicy.fromJson(
        (await _requiredTask(taskListId, taskId)).assignmentInfoJson,
      ).checkNotes(input.fields['notes']);
    }
    final now = _now();
    await _database.transaction(() async {
      await _requiredTaskList(taskListId);
      final baseline = await _requiredTask(taskListId, taskId);
      taskId = baseline.id;
      _validateObservedTask(
        input.observedTask,
        TaskEntity.fromRow(baseline),
        input.fields.keys,
      );
      if (input.fields.isEmpty) return;
      await _patchLocalTask(taskListId, taskId, input.fields, now);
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
    final taskList = await _requiredTaskList(taskListId);
    if (taskList.davCollectionId != null) {
      return _updateDavTaskWithHierarchy(taskList, taskId, input.fields);
    }
    if (input.fields.containsKey('notes') && await _isGoogleAccount()) {
      GoogleTaskAssignmentPolicy.fromJson(
        (await _requiredTask(taskListId, taskId)).assignmentInfoJson,
      ).checkNotes(input.fields['notes']);
    }
    final now = _now();
    await _database.transaction(() async {
      await _requiredTaskList(taskListId);
      final baseline = await _requiredTask(taskListId, taskId);
      taskId = baseline.id;
      await _patchLocalTask(taskListId, taskId, input.fields, now);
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
    final taskList = await _requiredTaskList(taskListId);
    if (taskList.davCollectionId != null) {
      await _deleteDavTask(taskList, taskId);
      await _rebuildTaskNotifications();
      _onMutationQueued?.call();
      return;
    }
    final now = _now();
    var queuedRemoteDelete = false;
    await _database.transaction(() async {
      await _requiredTaskList(taskListId);
      taskId = (await _requiredTask(taskListId, taskId)).id;
      final pendingCreate = await _pendingUnsentTaskCreate(taskId);
      if (pendingCreate != null) {
        await _cancelPendingTaskCreation(pendingCreate);
        return;
      }
      if (await _isGoogleAccount()) {
        final assignment = GoogleTaskAssignmentPolicy.fromJson(
          (await _requiredTask(taskListId, taskId)).assignmentInfoJson,
        );
        if (assignment.isAssigned && !confirmedAssignedSourceDeletion) {
          throw UnsupportedError(
            'Deleting this assigned task also deletes its original task in '
            'Docs or Chat Spaces. Confirm that consequence first.',
          );
        }
      }
      final baseline = await _baselineRow(taskListId, taskId);
      await _writeLocalTask(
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
    final taskList = await _requiredTaskList(input.sourceTaskListId);
    if (taskList.davCollectionId != null) {
      await _moveDavTask(taskList, input);
      await _rebuildTaskNotifications();
      _onMutationQueued?.call();
      return;
    }
    if (await _isGoogleAccount()) {
      GoogleTaskAssignmentPolicy.fromJson(
        (await _requiredTask(
          input.sourceTaskListId,
          input.taskId,
        )).assignmentInfoJson,
      ).checkCanBeChild(input.parentTaskId);
      if (input.parentTaskId case final parentId?) {
        GoogleTaskAssignmentPolicy.fromJson(
          (await _requiredTask(
            input.destinationTaskListId ?? input.sourceTaskListId,
            parentId,
          )).assignmentInfoJson,
        ).checkCanBeParent();
      }
    }
    final now = _now();
    await _database.transaction(() async {
      await _requiredTaskList(input.sourceTaskListId);
      if (input.destinationTaskListId != null) {
        await _requiredTaskList(input.destinationTaskListId!);
      }
      final baseline = await _requiredTask(
        input.sourceTaskListId,
        input.taskId,
      );
      final parentId = input.parentTaskId == null
          ? null
          : (await _requiredTask(
              input.destinationTaskListId ?? input.sourceTaskListId,
              input.parentTaskId!,
            )).id;
      final previousId = input.previousSiblingTaskId == null
          ? null
          : (await _baselineRow(
                  input.destinationTaskListId ?? input.sourceTaskListId,
                  input.previousSiblingTaskId!,
                ))?.id ??
                input.previousSiblingTaskId;
      await _writeLocalTask(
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
    final taskList = await _requiredTaskList(taskListId);
    if (taskList.davCollectionId != null) {
      return _clearCompletedDavTasks(taskList);
    }
    final now = _now();
    await _database.transaction(() async {
      await _requiredTaskList(taskListId);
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
    final taskList = await _requiredTaskList(taskListId);
    if (taskList.davCollectionId != null) {
      return (await _closedDavTaskRoots(taskList)).length;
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

  Future<bool> taskDuplicationRequiresSchedulingConsent(
    String taskListId,
    String taskId,
  ) async {
    final account = await (_database.select(
      _database.accounts,
    )..where((r) => r.id.equals(_accountId))).getSingle();
    if (account.provider != 'caldav') return false;
    final list = await _requiredTaskList(taskListId);
    final visited = <String>{};
    Future<bool> inspect(Task task) async {
      if (!visited.add(task.id)) {
        throw StateError('The DAV task hierarchy contains a cycle.');
      }
      final raw = await nativeTaskExport(taskListId, task.id);
      if (raw != null && icalHasAttendees(raw)) return true;
      for (final child in await _davChildren(list.id, task)) {
        if (await inspect(child)) return true;
      }
      return false;
    }

    return inspect(await _requiredTask(taskListId, taskId));
  }

  Future<String> duplicateTask(
    String taskListId,
    String taskId, {
    bool allowScheduling = false,
  }) async {
    final taskList = await _requiredTaskList(taskListId);
    if (taskList.davCollectionId == null) {
      throw UnsupportedError(
        'Native task duplication is only available for DAV task lists.',
      );
    }
    final source = await _requiredTask(taskList.id, taskId);
    if (source.recurrenceIdKey != null) {
      throw UnsupportedError(
        'An individual recurring DAV task occurrence cannot be duplicated.',
      );
    }
    final existingParent = await _davParentTask(taskList.id, source);
    final result = await _duplicateDavTaskNode(
      taskList,
      source,
      parentId: existingParent?.id,
      parentUid: existingParent?.icalUid,
      dependsOnOperationId: null,
      allowScheduling: allowScheduling,
    );
    await _rebuildTaskNotifications();
    _onMutationQueued?.call();
    return result.localId;
  }

  Future<String?> nativeTaskExport(
    String taskListId,
    String taskId, {
    bool forDisplay = false,
  }) async {
    final taskList = await _requiredTaskList(taskListId);
    if (taskList.davCollectionId == null) return null;
    final task = await _requiredTask(taskList.id, taskId);
    final objectId = task.davObjectId;
    if (objectId == null) {
      final create = await _pendingDavCreateForProjection(task.id);
      return create == null ? null : _pendingDavCreateRawIcs(create);
    }
    final queue = DavPendingOperationQueue(
      database: _database,
      idFactory: _uuid.v4,
      nowUtc: _nowUtc,
    );
    final read = forDisplay
        ? queue.visibleRawIcsForObject
        : queue.exportRawIcsForObject;
    return read(
      accountId: _accountId,
      collectionId: taskList.davCollectionId!,
      objectId: objectId,
    );
  }

  Future<String?> _taskAssignmentOrganizer(
    String collectionId,
    Map<String, Object?> fields,
  ) async {
    if (!fields.containsKey('taskAssignment')) return null;
    final collection =
        await (_database.select(_database.davCollections)..where(
              (row) =>
                  row.accountId.equals(_accountId) &
                  row.id.equals(collectionId),
            ))
            .getSingle();
    final account = await (_database.select(
      _database.accounts,
    )..where((row) => row.id.equals(_accountId))).getSingle();
    final policy = await NextcloudSchedulingPolicy.loadForProvider(
      _database,
      collection,
      BusyProviderCodec.requireStorageValue(account.provider),
    );
    if (policy?.canInvite != true || policy?.organizerAddress == null) {
      throw schedulingDenied('DavTaskAssignmentDenied');
    }
    return policy!.organizerAddress;
  }

  Future<String> _createDavTask(
    TaskList taskList,
    TaskCreateInput input,
  ) async {
    final collectionId = taskList.davCollectionId!;
    final fields = Map<String, Object?>.from(input.toFields());
    await _ensureDavCreateAllowed(taskList, fields);
    final parent = await _davParent(
      taskList.id,
      input.parentTaskId,
      childTaskId: null,
    );
    final assignmentOrganizer = await _taskAssignmentOrganizer(
      collectionId,
      fields,
    );
    final object = buildDavTaskObject(
      fields,
      assignmentOrganizer: assignmentOrganizer,
      parentUid: parent?.icalUid,
      idFactory: _uuid.v4,
      nowUtc: _nowUtc,
    );
    final semantic = IcalSemanticDocument.parse(object.rawIcs);
    final master = semantic.components.single;
    final sortOrder = nextcloudTaskSortOrder(master);
    final now = _now();
    final localId = 'dav-local-task-${_uuid.v4()}';
    final metadata = jsonEncode({
      'transport': 'caldav',
      'uid': object.uid,
      'localPendingCreate': true,
      ...davTaskTemporalMetadata(
        start: master.start,
        due: master.due,
        timeZoneResolver: IcalTimeZoneResolver.fromDocument(semantic),
      ),
    });
    await _database.transaction(() async {
      if (parent != null &&
          !_requestsDavTaskCompletion(fields) &&
          _davTaskCompleted(parent)) {
        await _updateDavTaskHierarchyNode(taskList, parent.id, const {
          'percentComplete': 0,
        }, visited: <String>{});
      }
      await _database.tasksDao.upsertTask(
        TasksCompanion.insert(
          accountId: _accountId,
          taskListId: taskList.id,
          id: localId,
          davCollectionId: Value(collectionId),
          icalUid: Value(object.uid),
          parentUid: Value(parent?.icalUid),
          sortOrder: Value(sortOrder),
          title: input.title.trim(),
          status: Value(fields['status']?.toString() ?? 'needsAction'),
          parent: Value(parent?.id),
          position: Value('$sortOrder'),
          providerMetadataJson: Value(metadata),
          rawJson: metadata,
          localDirty: const Value(true),
          localCreated: const Value(true),
          createdLocalAtUtc: now,
          updatedLocalAtUtc: now,
        ),
      );
      await _patchLocalTask(taskList.id, localId, fields, now);
      await DavPendingOperationQueue(
        database: _database,
        idFactory: _uuid.v4,
        nowUtc: _nowUtc,
      ).enqueueCreate(
        accountId: _accountId,
        collectionId: collectionId,
        object: object,
        allowScheduling: assignmentOrganizer != null,
        localProjectionId: localId,
      );
    });
    return localId;
  }

  Future<({String localId, String uid, String lastOperationId})>
  _duplicateDavTaskNode(
    TaskList taskList,
    Task source, {
    required String? parentId,
    required String? parentUid,
    required String? dependsOnOperationId,
    bool preflight = true,
    required bool allowScheduling,
  }) async {
    if (preflight) {
      return _database.transaction(() async {
        await _preflightDavTaskTree(taskList, source);
        return _duplicateDavTaskNode(
          taskList,
          source,
          parentId: parentId,
          parentUid: parentUid,
          dependsOnOperationId: dependsOnOperationId,
          preflight: false,
          allowScheduling: allowScheduling,
        );
      });
    }
    await _ensureDavTaskMutable(taskList, source);
    final collectionId = taskList.davCollectionId!;
    final sourceUid = source.icalUid;
    if (sourceUid == null || sourceUid.isEmpty) {
      throw StateError('The DAV task UID is unavailable.');
    }
    final queue = DavPendingOperationQueue(
      database: _database,
      idFactory: _uuid.v4,
      nowUtc: _nowUtc,
    );
    final sourceRaw = source.davObjectId == null
        ? _pendingDavCreateRawIcs(
            await _pendingDavCreateForProjection(source.id) ??
                (throw StateError('The pending DAV task is unavailable.')),
          )
        : await queue.editableRawIcsForObject(
            accountId: _accountId,
            collectionId: collectionId,
            objectId: source.davObjectId!,
          );
    var copySourceRaw = sourceRaw;
    if (GeographicPoint.tryParse(
          latitude: source.locationLatitude,
          longitude: source.locationLongitude,
        ) ==
        null) {
      final remembered = await LocationResolutionRepository(_database).load(
        LocationItemIdentity(
          kind: LocationItemKind.task,
          accountId: _accountId,
          sourceId: source.taskListId,
          itemId: source.id,
        ),
        source.taskLocation ?? '',
      );
      if (remembered != null) {
        final patch = buildDavTaskUpdatePatch(
          target: IcalComponentKey(
            componentType: 'VTODO',
            uid: sourceUid,
            recurrenceIdKey: source.recurrenceIdKey,
          ),
          baselineRawIcs: sourceRaw,
          fields: {'locationPoint': remembered.point.toJson()},
          nowUtc: _nowUtc,
        );
        if (patch != null) {
          copySourceRaw = patch.applyTo(sourceRaw, nowUtc: _nowUtc());
        }
      }
    }
    final newUid = _uuid.v4();
    final duplicatedRaw = _duplicateDavTaskResource(
      copySourceRaw,
      sourceUid: sourceUid,
      newUid: newUid,
      parentUid: parentUid,
      nowUtc: _nowUtc(),
    );
    final duplicatedSemantic = IcalSemanticDocument.parse(duplicatedRaw);
    final duplicatedMaster = duplicatedSemantic.components.singleWhere(
      (component) => component.recurrenceIdKey == null,
    );
    final sortOrder = nextcloudTaskSortOrder(duplicatedMaster);
    final localId = 'dav-local-task-${_uuid.v4()}';
    final metadata = jsonEncode({
      'transport': 'caldav',
      'uid': newUid,
      'localPendingCreate': true,
      'duplicatedFromUid': sourceUid,
      ...davTaskTemporalMetadata(
        start: duplicatedMaster.start,
        due: duplicatedMaster.due,
        timeZoneResolver: IcalTimeZoneResolver.fromDocument(duplicatedSemantic),
      ),
    });
    final now = _now();
    late final String operationId;
    await _database.transaction(() async {
      await _database.tasksDao.upsertTask(
        TasksCompanion.insert(
          accountId: _accountId,
          taskListId: taskList.id,
          id: localId,
          davCollectionId: Value(collectionId),
          icalUid: Value(newUid),
          icalPriority: Value(source.icalPriority),
          percentComplete: Value(source.percentComplete),
          taskLocation: Value(source.taskLocation),
          locationLatitude: Value(duplicatedMaster.locationPoint?.latitude),
          locationLongitude: Value(duplicatedMaster.locationPoint?.longitude),
          taskUrl: Value(source.taskUrl),
          taskClassification: Value(source.taskClassification),
          taskPinned: Value(source.taskPinned),
          taskHideSubtasks: Value(source.taskHideSubtasks),
          taskHideCompletedSubtasks: Value(source.taskHideCompletedSubtasks),
          taskAlarmsJson: Value(source.taskAlarmsJson),
          parentUid: Value(parentUid),
          sortOrder: Value(sortOrder),
          title: source.title,
          notes: Value(source.notes),
          status: Value(source.status),
          dueUtc: Value(source.dueUtc),
          completedUtc: Value(source.completedUtc),
          providerStatus: Value(source.providerStatus),
          microsoftDueDateTime: Value(source.microsoftDueDateTime),
          microsoftDueTimeZone: Value(source.microsoftDueTimeZone),
          microsoftStartDateTime: Value(source.microsoftStartDateTime),
          microsoftStartTimeZone: Value(source.microsoftStartTimeZone),
          recurrenceJson: Value(source.recurrenceJson),
          importance: Value(source.importance),
          categoriesJson: Value(source.categoriesJson),
          parent: Value(parentId),
          position: Value('$sortOrder'),
          providerMetadataJson: Value(metadata),
          rawJson: metadata,
          localDirty: const Value(true),
          localCreated: const Value(true),
          createdLocalAtUtc: now,
          updatedLocalAtUtc: now,
        ),
      );
      operationId = await queue.enqueueCreate(
        accountId: _accountId,
        collectionId: collectionId,
        allowScheduling: allowScheduling,
        object: DavNewObject(
          uid: newUid,
          initialMemberName: '${_uuid.v4()}.ics',
          rawIcs: duplicatedRaw,
          componentType: 'VTODO',
        ),
        localProjectionId: localId,
        dependsOnOperationId: dependsOnOperationId,
      );
    });

    var lastOperationId = operationId;
    for (final child in await _davChildren(taskList.id, source)) {
      final duplicate = await _duplicateDavTaskNode(
        taskList,
        child,
        parentId: localId,
        parentUid: newUid,
        dependsOnOperationId: lastOperationId,
        preflight: false,
        allowScheduling: allowScheduling,
      );
      lastOperationId = duplicate.lastOperationId;
    }
    return (localId: localId, uid: newUid, lastOperationId: lastOperationId);
  }

  Future<void> _updateDavTask(
    TaskList taskList,
    String taskId,
    Map<String, Object?> requestedFields, {
    bool announce = true,
  }) async {
    final task = await _requiredTask(taskList.id, taskId);
    await _ensureDavTaskMutable(
      taskList,
      task,
      changesClassification: requestedFields.containsKey('taskClassification'),
    );
    if (task.recurrenceIdKey != null &&
        !requestedFields.keys.every(
          const {'taskAssignment', 'taskParticipants'}.contains,
        )) {
      throw UnsupportedError(
        'Editing an individual recurring DAV task occurrence is disabled.',
      );
    }
    final collectionId = taskList.davCollectionId!;
    final uid = task.icalUid;
    if (uid == null) throw StateError('The DAV task UID is unavailable.');
    final fields = Map<String, Object?>.from(requestedFields);
    String? parentUid;
    if (fields.containsKey('parentUid')) {
      final parent = await _davParent(
        taskList.id,
        fields['parentUid']?.toString(),
        childTaskId: task.id,
      );
      parentUid = parent?.icalUid;
      fields['parentUid'] = parentUid;
    }
    final target = IcalComponentKey(
      componentType: 'VTODO',
      uid: uid,
      recurrenceIdKey: task.recurrenceIdKey,
    );
    final queue = DavPendingOperationQueue(
      database: _database,
      idFactory: _uuid.v4,
      nowUtc: _nowUtc,
    );
    final objectId = task.davObjectId;
    late final String baselineRawIcs;
    if (objectId == null) {
      final create = await _pendingDavCreateForProjection(task.id);
      if (create == null) {
        throw StateError('The pending DAV task create is unavailable.');
      }
      baselineRawIcs = _pendingDavCreateRawIcs(create);
    } else {
      baselineRawIcs = await queue.editableRawIcsForObject(
        accountId: _accountId,
        collectionId: collectionId,
        objectId: objectId,
      );
    }
    final mutationNow = _nowUtc().toUtc();
    final assignmentOrganizer = await _taskAssignmentOrganizer(
      collectionId,
      fields,
    );
    final patch = _buildDavTaskMutationPatch(
      target: target,
      baselineRawIcs: baselineRawIcs,
      fields: fields,
      assignmentOrganizer: assignmentOrganizer,
      parentUid: parentUid,
      mutationNowUtc: mutationNow,
    );
    if (patch == null) return;
    final durablePatch = patch.materialize(mutationNow);
    final candidate = durablePatch.applyTo(baselineRawIcs, nowUtc: mutationNow);
    final now = mutationNow.toIso8601String();
    await _database.transaction(() async {
      if (objectId == null) {
        final updated = await queue.updateUnsentCreate(
          accountId: _accountId,
          collectionId: collectionId,
          localProjectionId: task.id,
          patch: durablePatch,
          allowScheduling: assignmentOrganizer != null,
        );
        if (!updated) {
          throw StateError(
            'The pending DAV task create is no longer editable.',
          );
        }
      } else {
        await queue.enqueueUpdate(
          accountId: _accountId,
          collectionId: collectionId,
          objectId: objectId,
          patch: durablePatch,
        );
      }
      if (objectId == null) {
        await _patchLocalTask(taskList.id, task.id, fields, now);
        final currentCreate = await _pendingDavCreateForProjection(task.id);
        if (currentCreate == null) {
          throw StateError('The pending DAV task create is unavailable.');
        }
        final semantic = IcalSemanticDocument.parse(
          _pendingDavCreateRawIcs(currentCreate),
        );
        final master = semantic.components.singleWhere(
          (component) =>
              component.componentType == 'VTODO' &&
              component.uid == uid &&
              component.recurrenceId == null,
        );
        final metadata =
            Map<String, Object?>.from(
                jsonDecode(task.providerMetadataJson!) as Map,
              )
              ..remove('nativeStart')
              ..remove('nativeDue')
              ..remove('startUtc')
              ..remove('dueUtc');
        metadata.addAll(
          davTaskTemporalMetadata(
            start: master.start,
            due: master.due,
            timeZoneResolver: IcalTimeZoneResolver.fromDocument(semantic),
          ),
        );
        final metadataJson = jsonEncode(metadata);
        final temporal = _davNativeTaskFields(metadataJson);
        final history = completedDavTaskCurrentInstance(semantic, master);
        final state = history?.taskUiState ?? master.taskUiState;
        final completed = history?.completed ?? master.completed;
        await _writeLocalTask(
          taskList.id,
          task.id,
          TasksCompanion(
            providerMetadataJson: Value(metadataJson),
            status: Value(switch (state) {
              IcalTaskUiState.open => 'needsAction',
              IcalTaskUiState.inProgress => 'inProcess',
              IcalTaskUiState.completed => 'completed',
              IcalTaskUiState.cancelled => 'cancelled',
            }),
            providerStatus: Value(
              history != null ? 'COMPLETED' : master.status,
            ),
            percentComplete: Value(
              history != null ? 100 : master.percentComplete,
            ),
            completedUtc: Value(
              completed?.localValue.toUtc().toIso8601String(),
            ),
            dueUtc: Value(temporal.dueDateTime ?? temporal.startDateTime),
            microsoftDueDateTime: Value(temporal.dueDateTime),
            microsoftDueTimeZone: Value(temporal.dueTimeZone),
            microsoftStartDateTime: Value(temporal.startDateTime),
            microsoftStartTimeZone: Value(temporal.startTimeZone),
          ),
        );
      } else {
        final account = await (_database.select(
          _database.accounts,
        )..where((row) => row.id.equals(_accountId))).getSingle();
        await DavObjectRepository(database: _database)
            .projectLocalMutationCandidate(
              accountId: _accountId,
              collectionId: collectionId,
              provider: BusyProviderCodec.requireStorageValue(account.provider),
              objectId: objectId,
              candidateRawIcs: candidate,
              projectedAtUtc: mutationNow,
            );
      }
    });
    if (announce) {
      await _rebuildTaskNotifications();
      _onMutationQueued?.call();
    }
  }

  /// Replies as the selected assignee on their copy of the component.
  Future<void> respondToDavTask(
    String taskListId,
    String taskId, {
    required String attendeeAddress,
    required DavTaskAssignmentResponse response,
    required String? observedRecurrenceIdKey,
    int? progress,
  }) async {
    if (progress != null &&
        (progress < 0 ||
            progress > 100 ||
            response !=
                (progress == 100
                    ? DavTaskAssignmentResponse.complete
                    : DavTaskAssignmentResponse.inProgress))) {
      throw ArgumentError.value(progress, 'progress');
    }
    final changed = await _database.transaction(() async {
      final list = await _requiredTaskList(taskListId);
      final task = await _requiredTask(list.id, taskId);
      final collectionId = list.davCollectionId;
      final objectId = task.davObjectId;
      final uid = task.icalUid;
      if (collectionId == null ||
          objectId == null ||
          uid == null ||
          task.pendingDelete == true ||
          task.serverMissing == true ||
          task.providerStatus?.toUpperCase() == 'CANCELLED' ||
          task.recurrenceIdKey != observedRecurrenceIdKey) {
        throw schedulingDenied('DavTaskAssignmentDenied');
      }
      await _ensureDavTaskMutable(list, task);
      final collection =
          await (_database.select(_database.davCollections)..where(
                (row) =>
                    row.accountId.equals(_accountId) &
                    row.id.equals(collectionId),
              ))
              .getSingle();
      final account = await (_database.select(
        _database.accounts,
      )..where((row) => row.id.equals(_accountId))).getSingle();
      final provider = BusyProviderCodec.requireStorageValue(account.provider);
      final policy = await NextcloudSchedulingPolicy.loadForProvider(
        _database,
        collection,
        provider,
      );
      final queue = DavPendingOperationQueue(
        database: _database,
        idFactory: _uuid.v4,
        nowUtc: _nowUtc,
      );
      final baseline = await queue.editableRawIcsForObject(
        accountId: _accountId,
        collectionId: collectionId,
        objectId: objectId,
      );
      final key = IcalComponentKey(
        componentType: 'VTODO',
        uid: uid,
        recurrenceIdKey: task.recurrenceIdKey,
      );
      final component = IcalDocumentPatcher(IcalDocument.parse(baseline))
          .requireComponent(key);
      final address = normalizeCalendarAddress(attendeeAddress);
      final matching =
          policy
              ?.replyAttendees(component)
              .where((row) => normalizeCalendarAddress(row.rawValue) == address)
              .toSet() ??
          {};
      if (matching.isEmpty) throw schedulingDenied('DavTaskAssignmentDenied');
      final percentage = component.firstProperty('PERCENT-COMPLETE');
      final completed = component.firstProperty('COMPLETED');
      if (progress != null &&
          (percentage?.isDerived == true || completed?.isDerived == true)) {
        throw schedulingDenied('DavTaskAssignmentDenied');
      }
      final progressChanged =
          progress != null &&
          (percentage?.rawValue != '$progress' ||
              (completed != null) != (progress == 100));
      if (matching.every(
            (row) => row.parameterValue('PARTSTAT') == response.status,
          ) &&
          !progressChanged) {
        return false;
      }
      final now = _nowUtc().toUtc();
      final stamp = nextcloudIcalUtc(now);
      final patch = DavMutationPatch(
        target: key,
        requiresScheduling: true,
        scope: task.recurrenceIdKey == null
            ? DavMutationScope.recurrenceMaster
            : DavMutationScope.recurrenceException,
        operations: [
          DavPatchOperation.replaceRepeatedRaw('ATTENDEE', [
            for (final row in component.propertiesNamed('ATTENDEE'))
              matching.contains(row)
                  ? davAttendeeResponse(row, response.status)
                  : DavRawPropertyValue.fromProperty(row),
          ]),
          if (progressChanged) ...[
            DavPatchOperation.setRaw(
              'PERCENT-COMPLETE',
              '$progress',
              preserveParameters: true,
            ),
            DavPatchOperation.setRaw(
              'COMPLETED',
              progress == 100 ? completed?.rawValue ?? stamp : null,
              preserveParameters: true,
            ),
          ],
          DavPatchOperation.setRaw('DTSTAMP', stamp),
          DavPatchOperation.setRaw('LAST-MODIFIED', stamp),
        ],
      );
      await queue.enqueueUpdate(
        accountId: _accountId,
        collectionId: collectionId,
        objectId: objectId,
        patch: patch,
      );
      await DavObjectRepository(database: _database)
          .projectLocalMutationCandidate(
            accountId: _accountId,
            collectionId: collectionId,
            provider: provider,
            objectId: objectId,
            candidateRawIcs: patch.applyTo(baseline, nowUtc: now),
            projectedAtUtc: now,
          );
      return true;
    });
    if (changed) _onMutationQueued?.call();
  }

  Future<void> _validateObservedDavTask(
    TaskEntity? observed,
    TaskEntity current,
    Map<String, Object?> fields,
  ) async {
    if (observed == null) return;
    const lifecycleFields = {
      'status',
      'completed',
      'taskStatus',
      'percentComplete',
      'completedAtUtc',
    };
    if (!fields.keys.any(lifecycleFields.contains)) {
      _validateObservedTask(observed, current, fields.keys);
      return;
    }
    final objectId = current.davObjectId;
    final String baseline;
    if (objectId == null) {
      final create = await _pendingDavCreateForProjection(current.id);
      if (create == null) {
        throw StateError('The pending DAV task create is unavailable.');
      }
      baseline = _pendingDavCreateRawIcs(create);
    } else {
      baseline = await DavPendingOperationQueue(database: _database)
          .editableRawIcsForObject(
            accountId: _accountId,
            collectionId: current.davCollectionId!,
            objectId: objectId,
          );
    }
    final patch = _buildDavTaskMutationPatch(
      target: IcalComponentKey(
        componentType: 'VTODO',
        uid: current.icalUid!,
        recurrenceIdKey: current.recurrenceIdKey,
      ),
      baselineRawIcs: baseline,
      fields: Map.of(fields)..remove('taskAssignment'),
      mutationNowUtc: _nowUtc().toUtc(),
    );
    final properties = patch?.changedProperties ?? const <String>{};
    // A percentage/completion transition writes all three lifecycle values.
    // An explicit cancellation writes STATUS only. Derive that distinction
    // from the actual patch so an untouched timestamp remains mergeable.
    final affected = {
      for (final field in fields.keys)
        if (!lifecycleFields.contains(field)) field,
      if (properties.contains('STATUS')) 'taskStatus',
      if (properties.contains('PERCENT-COMPLETE')) 'percentComplete',
      if (properties.contains('COMPLETED')) 'completedAtUtc',
      // Recurring completion can write a detached history component while
      // leaving the advancing master's wire state open. Its effective local
      // lifecycle still belongs to the editor's observed occurrence.
      if (properties.contains('COMPONENT-SET')) ...{
        'taskStatus',
        'percentComplete',
        'completedAtUtc',
      },
    };
    _validateObservedTask(observed, current, affected);
  }

  Future<void> _updateDavTaskWithHierarchy(
    TaskList taskList,
    String taskId,
    Map<String, Object?> fields, {
    Future<void> Function()? beforeMutation,
  }) async {
    await _database.transaction(() async {
      await beforeMutation?.call();
      await _updateDavTaskHierarchyNode(
        taskList,
        taskId,
        fields,
        visited: <String>{},
      );
    });
    await _rebuildTaskNotifications();
    _onMutationQueued?.call();
  }

  Future<void> _updateDavTaskHierarchyNode(
    TaskList taskList,
    String taskId,
    Map<String, Object?> fields, {
    required Set<String> visited,
  }) async {
    if (!visited.add(taskId)) {
      throw StateError('The DAV task hierarchy contains a cycle.');
    }
    final task = await _requiredTask(taskList.id, taskId);
    try {
      if (fields.containsKey('percentComplete')) {
        final percent = fields['percentComplete'];
        if (percent is! int || percent < 0 || percent > 100) {
          throw ArgumentError.value(percent, 'percentComplete');
        }
        if (percent < 100) {
          final parent = await _davParentTask(taskList.id, task);
          if (parent != null && _davTaskClosed(parent)) {
            await _updateDavTaskHierarchyNode(taskList, parent.id, const {
              'percentComplete': 0,
            }, visited: visited);
          }
        } else {
          for (final child in await _davChildren(taskList.id, task)) {
            if (!_davTaskClosed(child)) {
              await _updateDavTaskHierarchyNode(taskList, child.id, const {
                'percentComplete': 100,
              }, visited: visited);
            }
          }
        }
      } else if (fields.containsKey('taskStatus') ||
          fields.containsKey('status')) {
        final requested = fields.containsKey('taskStatus')
            ? fields['taskStatus']
            : fields['status'];
        final status = _davProviderStatus(requested);
        if (status != 'CANCELLED' && !_davTaskCompleted(task)) {
          final parent = await _davParentTask(taskList.id, task);
          if (parent != null && _davTaskClosed(parent)) {
            await _updateDavTaskHierarchyNode(taskList, parent.id, const {
              'taskStatus': 'IN-PROCESS',
            }, visited: visited);
          }
        } else {
          for (final child in await _davChildren(taskList.id, task)) {
            if (!_davTaskClosed(child)) {
              await _updateDavTaskHierarchyNode(taskList, child.id, const {
                'taskStatus': 'CANCELLED',
              }, visited: visited);
            }
          }
        }
      }
      await _updateDavTask(taskList, task.id, fields, announce: false);
    } finally {
      visited.remove(taskId);
    }
  }

  Future<String?> _deleteDavTask(
    TaskList taskList,
    String taskId, {
    String? dependsOnOperationId,
    bool preflight = true,
  }) async {
    final task = await _requiredTask(taskList.id, taskId);
    if (preflight) {
      return _database.transaction(() async {
        await _preflightDavTaskTree(taskList, task);
        return _deleteDavTask(
          taskList,
          task.id,
          dependsOnOperationId: dependsOnOperationId,
          preflight: false,
        );
      });
    }
    await _ensureDavTaskMutable(taskList, task);
    if (task.recurrenceIdKey != null) {
      throw UnsupportedError(
        'Deleting an individual recurring DAV task occurrence is disabled.',
      );
    }
    final collectionId = taskList.davCollectionId!;
    final uid = task.icalUid;
    if (uid == null) throw StateError('The DAV task UID is unavailable.');
    final children = await _davChildren(taskList.id, task);
    var dependency = dependsOnOperationId;
    for (final child in children) {
      dependency = await _deleteDavTask(
        taskList,
        child.id,
        dependsOnOperationId: dependency,
        preflight: false,
      );
    }
    final queue = DavPendingOperationQueue(
      database: _database,
      idFactory: _uuid.v4,
      nowUtc: _nowUtc,
    );
    final objectId = task.davObjectId;
    String? operationId;
    await _database.transaction(() async {
      if (objectId == null) {
        final cancelled = await queue.cancelUnsentCreate(
          accountId: _accountId,
          collectionId: collectionId,
          localProjectionId: task.id,
        );
        if (!cancelled) {
          throw StateError(
            'The DAV task create may already be in progress and cannot be '
            'cancelled locally.',
          );
        }
        await (_database.delete(_database.tasks)..where(
              (row) =>
                  row.accountId.equals(_accountId) &
                  row.taskListId.equals(taskList.id) &
                  row.id.equals(task.id),
            ))
            .go();
      } else {
        final object = await (_database.select(
          _database.davObjects,
        )..where((row) => row.id.equals(objectId))).getSingleOrNull();
        if (object == null || object.collectionId != collectionId) {
          throw StateError('The DAV task baseline is unavailable.');
        }
        final semantic = IcalSemanticDocument.parse(object.rawIcsBody);
        final components = semantic.components
            .where(
              (component) =>
                  component.componentType == 'VTODO' && component.uid == uid,
            )
            .toList(growable: false);
        if (components.isEmpty) {
          throw StateError('The DAV task component is unavailable.');
        }
        final targets = [
          for (final component in components)
            IcalComponentKey(
              componentType: component.componentType,
              uid: uid,
              recurrenceIdKey: component.recurrenceIdKey,
            ),
        ];
        final targetDocumentComponents = {
          for (final component in components) component.documentComponent,
        };
        final hasUntargetedCalendarComponent = semantic
            .document
            .calendarComponents
            .any(
              (component) =>
                  component.name != 'VTIMEZONE' &&
                  !targetDocumentComponents.contains(component),
            );
        final scope = components.length > 1
            ? DavMutationScope.recurrenceMaster
            : DavMutationScope.object;
        if (!hasUntargetedCalendarComponent) {
          operationId = await queue.enqueueDelete(
            accountId: _accountId,
            collectionId: collectionId,
            objectId: objectId,
            target: targets.first,
            scope: scope,
            dependsOnOperationId: dependency,
          );
          await (_database.update(
            _database.tasks,
          )..where((row) => row.davObjectId.equals(objectId))).write(
            TasksCompanion(
              pendingDelete: const Value(true),
              localDirty: const Value(true),
              updatedLocalAtUtc: Value(_now()),
            ),
          );
        } else {
          final patch = buildDavComponentRemovalPatch(
            targets: targets,
            scope: scope,
          );
          final candidate = patch.applyTo(object.rawIcsBody, nowUtc: _nowUtc());
          operationId = await queue.enqueueUpdate(
            accountId: _accountId,
            collectionId: collectionId,
            objectId: objectId,
            patch: patch,
            dependsOnOperationId: dependency,
          );
          final account = await (_database.select(
            _database.accounts,
          )..where((row) => row.id.equals(_accountId))).getSingle();
          await DavObjectRepository(
            database: _database,
          ).projectLocalMutationCandidate(
            accountId: _accountId,
            collectionId: collectionId,
            provider: BusyProviderCodec.requireStorageValue(account.provider),
            objectId: objectId,
            candidateRawIcs: candidate,
            projectedAtUtc: _nowUtc(),
          );
        }
      }
    });
    return operationId ?? dependency;
  }

  Future<void> _moveDavTask(TaskList taskList, TaskMoveInput input) async {
    final destination = input.destinationTaskListId;
    final task = await _requiredTask(taskList.id, input.taskId);
    await _ensureDavTaskMutable(taskList, task);
    if (task.recurrenceIdKey != null) {
      throw UnsupportedError(
        'An individual recurring DAV task occurrence cannot be moved.',
      );
    }
    if (destination != null && destination != taskList.id) {
      final destinationList = await _requiredTaskList(destination);
      if (destinationList.davCollectionId == null) {
        throw UnsupportedError(
          'Tasks cannot be moved between DAV and non-DAV task lists.',
        );
      }
      final parent = await _davParent(
        destinationList.id,
        input.parentTaskId,
        childTaskId: null,
      );
      await _ensureDavDestinationAllowsTask(destinationList, task);
      await _moveDavTaskTreeToCollection(
        sourceList: taskList,
        destinationList: destinationList,
        task: task,
        parentId: parent?.id,
        parentUid: parent?.icalUid,
        completeSubtree: parent != null && _davTaskCompleted(parent),
        dependsOnOperationId: null,
      );
      return;
    }
    await _database.transaction(() async {
      final task = await _requiredTask(taskList.id, input.taskId);
      await _ensureDavTaskMutable(taskList, task);
      final parent = await _davParent(
        taskList.id,
        input.parentTaskId,
        childTaskId: task.id,
      );
      final ordering = await _davSortOrderForMove(
        taskList.id,
        parentId: parent?.id,
        previousSiblingTaskId: input.previousSiblingTaskId,
        movingTaskId: task.id,
      );
      for (final adjustment in ordering.adjustments) {
        await _ensureDavTaskMutable(
          taskList,
          await _requiredTask(taskList.id, adjustment.taskId),
        );
      }
      if (parent != null &&
          _davTaskCompleted(parent) &&
          !_davTaskCompleted(task)) {
        final visited = <String>{};
        Future<void> preflightCompletion(Task member) async {
          if (!visited.add(member.id)) {
            throw StateError('The DAV task hierarchy contains a cycle.');
          }
          await _ensureDavTaskMutable(taskList, member);
          for (final child in await _davChildren(taskList.id, member)) {
            if (!_davTaskClosed(child)) await preflightCompletion(child);
          }
        }

        await preflightCompletion(task);
      }
      for (final adjustment in ordering.adjustments) {
        await _updateDavTask(taskList, adjustment.taskId, {
          'sortOrder': adjustment.sortOrder,
        }, announce: false);
      }
      final sortOrder = ordering.movingSortOrder;
      final fields = <String, Object?>{
        'parentUid': parent?.icalUid,
        'sortOrder': sortOrder,
      };
      await _updateDavTask(taskList, task.id, fields, announce: false);
      if (parent != null &&
          _davTaskCompleted(parent) &&
          !_davTaskCompleted(task)) {
        await _updateDavTaskHierarchyNode(taskList, task.id, const {
          'percentComplete': 100,
        }, visited: <String>{});
      }
      await _writeLocalTask(
        taskList.id,
        task.id,
        TasksCompanion(
          parent: Value(parent?.id),
          parentUid: Value(parent?.icalUid),
          sortOrder: Value(sortOrder),
          position: Value('$sortOrder'),
          pendingMove: const Value(true),
          localDirty: const Value(true),
          updatedLocalAtUtc: Value(_now()),
        ),
      );
    });
  }

  Future<String> _moveDavTaskTreeToCollection({
    required TaskList sourceList,
    required TaskList destinationList,
    required Task task,
    required String? parentId,
    required String? parentUid,
    required bool completeSubtree,
    required String? dependsOnOperationId,
    bool preflight = true,
  }) async {
    if (preflight) {
      return _database.transaction(() async {
        await _preflightDavTaskTree(
          sourceList,
          task,
          destination: destinationList,
        );
        return _moveDavTaskTreeToCollection(
          sourceList: sourceList,
          destinationList: destinationList,
          task: task,
          parentId: parentId,
          parentUid: parentUid,
          completeSubtree: completeSubtree,
          dependsOnOperationId: dependsOnOperationId,
          preflight: false,
        );
      });
    }
    await _ensureDavTaskMutable(sourceList, task);
    await _ensureDavDestinationAllowsTask(destinationList, task);
    var dependency = dependsOnOperationId;
    final children = await _davChildren(sourceList.id, task);
    for (final child in children) {
      dependency = await _moveDavTaskTreeToCollection(
        sourceList: sourceList,
        destinationList: destinationList,
        task: child,
        parentId: task.id,
        parentUid: task.icalUid,
        completeSubtree: completeSubtree,
        dependsOnOperationId: dependency,
        preflight: false,
      );
    }

    final queue = DavPendingOperationQueue(
      database: _database,
      idFactory: _uuid.v4,
      nowUtc: _nowUtc,
    );
    final fields = <String, Object?>{
      if (task.parentUid != parentUid) 'parentUid': parentUid,
      if (completeSubtree && !_davTaskCompleted(task)) 'percentComplete': 100,
    };
    if (GeographicPoint.tryParse(
          latitude: task.locationLatitude,
          longitude: task.locationLongitude,
        ) ==
        null) {
      final remembered = await LocationResolutionRepository(_database).load(
        LocationItemIdentity(
          kind: LocationItemKind.task,
          accountId: _accountId,
          sourceId: sourceList.id,
          itemId: task.id,
        ),
        task.taskLocation ?? '',
      );
      if (remembered != null) {
        fields['locationPoint'] = remembered.point.toJson();
      }
    }
    final uid = task.icalUid;
    if (uid == null || uid.isEmpty) {
      throw StateError('The DAV task UID is unavailable.');
    }
    final objectId = task.davObjectId;
    DavMutationPatch? postMovePatch;
    String? candidateRawIcs;
    late final String operationId;
    if (objectId == null) {
      final create = await _pendingDavCreateForProjection(task.id);
      if (create == null) {
        throw StateError('The pending DAV task create is unavailable.');
      }
      final sourceObject = _pendingDavCreateObject(create);
      var movedRaw = sourceObject.rawIcs;
      if (fields.isNotEmpty) {
        final patch = buildDavTaskUpdatePatch(
          target: IcalComponentKey(componentType: 'VTODO', uid: uid),
          baselineRawIcs: movedRaw,
          fields: fields,
          parentUid: parentUid,
          nowUtc: _nowUtc,
        );
        if (patch != null) {
          movedRaw = patch.applyTo(movedRaw, nowUtc: _nowUtc().toUtc());
        }
      }
      final cancelled = await queue.cancelUnsentCreate(
        accountId: _accountId,
        collectionId: sourceList.davCollectionId!,
        localProjectionId: task.id,
      );
      if (!cancelled) {
        throw StateError(
          'The pending DAV task create can no longer be moved locally.',
        );
      }
      operationId = await queue.enqueueCreate(
        accountId: _accountId,
        collectionId: destinationList.davCollectionId!,
        object: DavNewObject(
          uid: sourceObject.uid,
          initialMemberName: sourceObject.initialMemberName,
          rawIcs: movedRaw,
          componentType: sourceObject.componentType,
        ),
        localProjectionId: task.id,
        dependsOnOperationId: dependency,
      );
    } else {
      final editableRaw = await queue.editableRawIcsForObject(
        accountId: _accountId,
        collectionId: sourceList.davCollectionId!,
        objectId: objectId,
      );
      postMovePatch = fields.isEmpty
          ? null
          : buildDavTaskUpdatePatch(
              target: IcalComponentKey(componentType: 'VTODO', uid: uid),
              baselineRawIcs: editableRaw,
              fields: fields,
              parentUid: parentUid,
              nowUtc: _nowUtc,
            );
      candidateRawIcs =
          postMovePatch?.applyTo(editableRaw, nowUtc: _nowUtc().toUtc()) ??
          editableRaw;
    }

    final now = _now();
    if (objectId == null) {
      await _writeLocalTask(
        sourceList.id,
        task.id,
        TasksCompanion(
          taskListId: Value(destinationList.id),
          davCollectionId: Value(destinationList.davCollectionId),
          providerMetadataJson: Value(taskMetadataAfterListMove(task)),
          locationLatitude: fields.containsKey('locationPoint')
              ? Value(
                  GeographicPoint.fromJson(fields['locationPoint'])?.latitude,
                )
              : const Value.absent(),
          locationLongitude: fields.containsKey('locationPoint')
              ? Value(
                  GeographicPoint.fromJson(fields['locationPoint'])?.longitude,
                )
              : const Value.absent(),
          parent: Value(parentId),
          parentUid: Value(parentUid),
          status: completeSubtree
              ? const Value('completed')
              : const Value.absent(),
          providerStatus: completeSubtree
              ? const Value('COMPLETED')
              : const Value.absent(),
          percentComplete: completeSubtree
              ? const Value(100)
              : const Value.absent(),
          completedUtc: completeSubtree
              ? Value(task.completedUtc ?? now)
              : const Value.absent(),
          pendingMove: const Value(true),
          localDirty: const Value(true),
          updatedLocalAtUtc: Value(now),
        ),
      );
    } else {
      final account = await (_database.select(
        _database.accounts,
      )..where((row) => row.id.equals(_accountId))).getSingle();
      await _database.transaction(() async {
        operationId = await queue.enqueueMove(
          accountId: _accountId,
          sourceCollectionId: sourceList.davCollectionId!,
          destinationCollectionId: destinationList.davCollectionId!,
          objectId: objectId,
          target: IcalComponentKey(componentType: 'VTODO', uid: uid),
          localProjectionId: task.id,
          postMovePatch: postMovePatch,
          dependsOnOperationId: dependency,
        );
        await DavObjectRepository(database: _database)
            .projectLocalMutationCandidate(
              accountId: _accountId,
              collectionId: sourceList.davCollectionId!,
              provider: BusyProviderCodec.requireStorageValue(account.provider),
              objectId: objectId,
              candidateRawIcs: candidateRawIcs!,
              projectedAtUtc: _nowUtc(),
            );
        await (_database.update(_database.tasks)..where(
              (row) =>
                  row.accountId.equals(_accountId) &
                  row.davObjectId.equals(objectId),
            ))
            .write(
              TasksCompanion(
                taskListId: Value(destinationList.id),
                davCollectionId: Value(destinationList.davCollectionId),
                parent: Value(parentId),
                parentUid: Value(parentUid),
                status: completeSubtree
                    ? const Value('completed')
                    : const Value.absent(),
                providerStatus: completeSubtree
                    ? const Value('COMPLETED')
                    : const Value.absent(),
                percentComplete: completeSubtree
                    ? const Value(100)
                    : const Value.absent(),
                completedUtc: completeSubtree
                    ? Value(task.completedUtc ?? now)
                    : const Value.absent(),
                pendingMove: const Value(true),
                localDirty: const Value(true),
                updatedLocalAtUtc: Value(now),
              ),
            );
        final movedRows =
            await (_database.select(_database.tasks)..where(
                  (row) =>
                      row.accountId.equals(_accountId) &
                      row.davObjectId.equals(objectId),
                ))
                .get();
        for (final moved in movedRows) {
          // Each history projection has its own native temporal metadata.
          // Add only the established source scope to that row's metadata.
          await (_database.update(_database.tasks)..where(
                (row) =>
                    row.accountId.equals(_accountId) &
                    row.taskListId.equals(destinationList.id) &
                    row.id.equals(moved.id),
              ))
              .write(
                TasksCompanion(
                  providerMetadataJson: Value(
                    taskMetadataAfterListMove(
                      moved,
                      sourceListId: sourceList.id,
                    ),
                  ),
                ),
              );
        }
      });
    }
    return operationId;
  }

  Future<List<Task>> _closedDavTaskRoots(TaskList taskList) async {
    final rows =
        await (_database.select(_database.tasks)..where(
              (row) =>
                  row.accountId.equals(_accountId) &
                  row.taskListId.equals(taskList.id) &
                  row.recurrenceIdKey.isNull() &
                  row.pendingDelete.equals(false) &
                  row.serverMissing.equals(false),
            ))
            .get();
    final ids = {for (final task in rows) task.id};
    final uids = {
      for (final task in rows)
        if (task.icalUid case final uid?) uid,
    };
    return rows
        .where((task) {
          if (!_davTaskClosed(task)) return false;
          final parent = task.parent;
          final parentUid = task.parentUid;
          final parentAvailable =
              (parent != null && ids.contains(parent)) ||
              (parentUid != null && uids.contains(parentUid));
          return !parentAvailable;
        })
        .toList(growable: false);
  }

  Future<void> _clearCompletedDavTasks(TaskList taskList) async {
    final roots = await _closedDavTaskRoots(taskList);
    final failures = <String>[];
    var queued = 0;
    for (final task in roots) {
      try {
        await _deleteDavTask(taskList, task.id);
        queued += 1;
      } on Object {
        failures.add(task.id);
      }
    }
    if (queued > 0) {
      await _rebuildTaskNotifications();
      _onMutationQueued?.call();
    }
    if (failures.isNotEmpty) {
      throw DavTaskBatchMutationException(
        appliedCount: queued,
        failedCount: failures.length,
      );
    }
  }

  Future<TaskList> _requiredTaskList(String taskListId) async {
    final taskList =
        await (_database.select(_database.taskLists)..where(
              (row) =>
                  row.accountId.equals(_accountId) & row.id.equals(taskListId),
            ))
            .getSingleOrNull();
    if (taskList == null || taskList.serverMissing || taskList.pendingDelete) {
      throw StateError('The task list is unavailable.');
    }
    return taskList;
  }

  Future<bool> _isGoogleAccount() async {
    final account = await (_database.select(
      _database.accounts,
    )..where((row) => row.id.equals(_accountId))).getSingleOrNull();
    return account?.provider == BusyProvider.google.storageValue;
  }

  Future<Task> _requiredTask(String taskListId, String taskId) async {
    final task = await _baselineRow(taskListId, taskId);
    if (task == null || task.serverMissing || task.pendingDelete) {
      throw StateError('The task is unavailable.');
    }
    return task;
  }

  Future<Task?> _davParent(
    String taskListId,
    String? parentTaskId, {
    required String? childTaskId,
  }) async {
    if (parentTaskId == null || parentTaskId.isEmpty) return null;
    final rows =
        await (_database.select(_database.tasks)..where(
              (row) =>
                  row.accountId.equals(_accountId) &
                  row.taskListId.equals(taskListId) &
                  row.recurrenceIdKey.isNull() &
                  row.serverMissing.equals(false) &
                  row.pendingDelete.equals(false),
            ))
            .get();
    final parent = rows.firstWhereOrNull(
      (row) => row.id == parentTaskId || row.icalUid == parentTaskId,
    );
    if (parent == null || parent.icalUid == null) {
      throw StateError('The DAV parent task is unavailable.');
    }
    if (childTaskId != null &&
        _wouldCreateDavCycle(rows, childTaskId, parent)) {
      throw ArgumentError('A task cannot be moved beneath its own subtree.');
    }
    return parent;
  }

  Future<List<Task>> _davChildren(String taskListId, Task task) {
    return (_database.select(_database.tasks)
          ..where(
            (row) =>
                row.accountId.equals(_accountId) &
                row.taskListId.equals(taskListId) &
                row.recurrenceIdKey.isNull() &
                row.pendingDelete.equals(false) &
                row.serverMissing.equals(false) &
                (row.parent.equals(task.id) |
                    (task.icalUid == null
                        ? const Constant(false)
                        : row.parentUid.equals(task.icalUid!))),
          )
          ..orderBy([(row) => OrderingTerm.asc(row.sortOrder)]))
        .get();
  }

  Future<Task?> _davParentTask(String taskListId, Task task) async {
    final parentId = task.parent;
    final parentUid = task.parentUid;
    if ((parentId == null || parentId.isEmpty) &&
        (parentUid == null || parentUid.isEmpty)) {
      return null;
    }
    return (_database.select(_database.tasks)
          ..where(
            (row) =>
                row.accountId.equals(_accountId) &
                row.taskListId.equals(taskListId) &
                row.recurrenceIdKey.isNull() &
                row.pendingDelete.equals(false) &
                row.serverMissing.equals(false) &
                ((parentId == null
                        ? const Constant(false)
                        : row.id.equals(parentId)) |
                    (parentUid == null
                        ? const Constant(false)
                        : row.icalUid.equals(parentUid))),
          )
          ..limit(1))
        .getSingleOrNull();
  }

  /// Validate the whole actionable tree before queueing its first member.
  /// Detached history belongs to each master's complete resource and never
  /// becomes a second hierarchy action. The surrounding transaction also
  /// rolls back later queue/candidate validation failures.
  Future<void> _preflightDavTaskTree(
    TaskList taskList,
    Task root, {
    TaskList? destination,
  }) async {
    final active = <String>{};
    final visited = <String>{};
    Future<void> visit(Task task) async {
      if (!active.add(task.id)) {
        throw StateError('The DAV task hierarchy contains a cycle.');
      }
      if (!visited.add(task.id)) {
        active.remove(task.id);
        return;
      }
      if (task.recurrenceIdKey != null) {
        throw UnsupportedError(
          'An individual recurring DAV task occurrence cannot be mutated.',
        );
      }
      await _ensureDavTaskMutable(taskList, task);
      if (destination != null) {
        await _ensureDavDestinationAllowsTask(destination, task);
      }
      if (task.icalUid == null || task.icalUid!.isEmpty) {
        throw StateError('The DAV task UID is unavailable.');
      }
      if (task.davObjectId == null) {
        if (await _pendingDavCreateForProjection(task.id) == null) {
          throw StateError('The pending DAV task is unavailable.');
        }
      } else {
        final object = await (_database.select(
          _database.davObjects,
        )..where((row) => row.id.equals(task.davObjectId!))).getSingleOrNull();
        if (object == null || object.collectionId != taskList.davCollectionId) {
          throw StateError('The DAV task baseline is unavailable.');
        }
      }
      for (final child in await _davChildren(taskList.id, task)) {
        await visit(child);
      }
      active.remove(task.id);
    }

    await visit(root);
  }

  Future<void> _ensureDavCreateAllowed(
    TaskList taskList,
    Map<String, Object?> fields,
  ) async {
    if (!await _davCollectionIsShared(taskList.davCollectionId!)) return;
    final classification = _davClassification(fields['taskClassification']);
    if (classification != null && classification != 'PUBLIC') {
      throw UnsupportedError(
        'Private and confidential tasks cannot be created in a calendar '
        'shared with this account.',
      );
    }
  }

  Future<void> _ensureDavTaskMutable(
    TaskList taskList,
    Task task, {
    bool changesClassification = false,
  }) async {
    if (!await _davCollectionIsShared(taskList.davCollectionId!)) return;
    final classification =
        task.taskClassification?.trim().toUpperCase() ?? 'PUBLIC';
    if (classification != 'PUBLIC') {
      throw UnsupportedError(
        'Private and confidential tasks in a shared calendar are read-only.',
      );
    }
    if (changesClassification) {
      throw UnsupportedError(
        'Task classification cannot be changed in a calendar shared with '
        'this account.',
      );
    }
  }

  Future<void> _ensureDavDestinationAllowsTask(
    TaskList destination,
    Task task,
  ) async {
    if (!await _davCollectionIsShared(destination.davCollectionId!)) return;
    final classification =
        task.taskClassification?.trim().toUpperCase() ?? 'PUBLIC';
    if (classification != 'PUBLIC') {
      throw UnsupportedError(
        'Private and confidential tasks cannot be moved into a calendar '
        'shared with this account.',
      );
    }
  }

  Future<bool> _davCollectionIsShared(String collectionId) async {
    final collection = await (_database.select(
      _database.davCollections,
    )..where((row) => row.id.equals(collectionId))).getSingle();
    final service = await (_database.select(
      _database.davAccountServices,
    )..where((row) => row.accountId.equals(_accountId))).getSingleOrNull();
    final owner = _davHrefPath(collection.ownerHref);
    final principal = _davHrefPath(service?.principalHref);
    return owner != null && principal != null && owner != principal;
  }

  Future<
    ({int movingSortOrder, List<({String taskId, int sortOrder})> adjustments})
  >
  _davSortOrderForMove(
    String taskListId, {
    required String? parentId,
    required String? previousSiblingTaskId,
    required String movingTaskId,
  }) async {
    final rows =
        await (_database.select(_database.tasks)..where(
              (row) =>
                  row.accountId.equals(_accountId) &
                  row.taskListId.equals(taskListId) &
                  row.id.equals(movingTaskId).not() &
                  row.recurrenceIdKey.isNull() &
                  row.pendingDelete.equals(false) &
                  row.serverMissing.equals(false),
            ))
            .get();
    final siblings = rows.where((row) => row.parent == parentId).toList()
      ..sort((left, right) {
        final order = (left.sortOrder ?? 0).compareTo(right.sortOrder ?? 0);
        return order != 0 ? order : left.id.compareTo(right.id);
      });
    if (siblings.isEmpty) {
      return (
        movingSortOrder: 0,
        adjustments: const <({String taskId, int sortOrder})>[],
      );
    }
    final insertIndex = previousSiblingTaskId == null
        ? 0
        : siblings.indexWhere((row) => row.id == previousSiblingTaskId) + 1;
    if (previousSiblingTaskId != null && insertIndex == 0) {
      throw ArgumentError('The previous DAV task sibling is unavailable.');
    }
    final previous = insertIndex == 0 ? null : siblings[insertIndex - 1];
    final next = insertIndex < siblings.length ? siblings[insertIndex] : null;
    final previousOrder = previous?.sortOrder ?? 0;
    final nextOrder = next?.sortOrder ?? 0;
    var proposedOrder =
        next != null && (previous == null || nextOrder - 1 > previousOrder)
        ? nextOrder - 1
        : previousOrder + 1;
    if (proposedOrder < 0) proposedOrder = 0;

    final adjustments = <({String taskId, int sortOrder})>[];
    int? priorOrder;
    var movingSortOrder = proposedOrder;
    for (var index = 0; index <= siblings.length; index += 1) {
      final moving = index == insertIndex;
      final sibling = moving
          ? null
          : siblings[index < insertIndex ? index : index - 1];
      final currentOrder = moving ? proposedOrder : sibling!.sortOrder ?? 0;
      final normalizedOrder = priorOrder != null && currentOrder <= priorOrder
          ? priorOrder + 1
          : currentOrder;
      if (moving) {
        movingSortOrder = normalizedOrder;
      } else if (normalizedOrder != currentOrder) {
        adjustments.add((taskId: sibling!.id, sortOrder: normalizedOrder));
      }
      priorOrder = normalizedOrder;
    }
    return (
      movingSortOrder: movingSortOrder,
      adjustments: List<({String taskId, int sortOrder})>.unmodifiable(
        adjustments,
      ),
    );
  }

  Future<PendingOp?> _pendingDavCreateForProjection(String projectionId) {
    return (_database.select(_database.pendingOps)
          ..where(
            (row) =>
                row.taskId.equals(projectionId) &
                row.operationType.equals('dav.create') &
                row.state.isIn(const ['pending', 'failed']) &
                row.attemptCount.equals(0),
          )
          ..orderBy([(row) => OrderingTerm.asc(row.createdAtUtc)]))
        .get()
        .then(
          (operations) =>
              operations.firstWhereOrNull(isDavCreateLocallyEditable),
        );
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
      String? pageToken;
      do {
        final page = await checklistClient.listChecklistItemsPage(
          taskListId: taskListId,
          taskId: taskId,
          pageToken: pageToken,
        );
        serverItems.addAll(page.items);
        pageToken = page.nextPageToken;
      } while (pageToken != null && pageToken.isNotEmpty);
      final localTask = await _baselineRow(taskListId, taskId);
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

  Future<void> _patchLocalTask(
    String taskListId,
    String taskId,
    Map<String, Object?> fields,
    String now,
  ) async {
    final current = await _baselineRow(taskListId, taskId);
    final davState = current?.davCollectionId == null
        ? null
        : _localDavTaskState(current!, fields, now);
    await _writeLocalTask(
      taskListId,
      taskId,
      TasksCompanion(
        title: fields.containsKey('title')
            ? Value(fields['title']?.toString() ?? '')
            : const Value.absent(),
        notes: fields.containsKey('notes')
            ? Value(fields['notes']?.toString())
            : const Value.absent(),
        status: davState != null
            ? Value(davState.status)
            : fields.containsKey('status')
            ? Value(fields['status']?.toString())
            : const Value.absent(),
        dueUtc: fields.containsKey('due')
            ? Value(normalizeGoogleDueDateValue(fields['due']))
            : const Value.absent(),
        completedUtc: davState != null
            ? Value(davState.completedUtc)
            : fields.containsKey('completed')
            ? Value(fields['completed']?.toString())
            : fields.containsKey('status')
            ? Value(
                fields['status']?.toString().toLowerCase() == 'completed'
                    ? now
                    : null,
              )
            : const Value.absent(),
        providerStatus: davState != null
            ? Value(davState.providerStatus)
            : fields.containsKey('providerStatus')
            ? Value(fields['providerStatus']?.toString())
            : fields.containsKey('status')
            ? Value(_davProviderStatus(fields['status']))
            : const Value.absent(),
        bodyContent: fields.containsKey('bodyContent')
            ? Value(fields['bodyContent']?.toString())
            : const Value.absent(),
        bodyContentType: fields.containsKey('bodyContentType')
            ? Value(fields['bodyContentType']?.toString())
            : const Value.absent(),
        microsoftDueDateTime: fields.containsKey('microsoftDueDateTime')
            ? Value(_microsoftDateTimeField(fields['microsoftDueDateTime']))
            : const Value.absent(),
        microsoftDueTimeZone: fields.containsKey('microsoftDueTimeZone')
            ? Value(fields['microsoftDueTimeZone']?.toString())
            : const Value.absent(),
        microsoftStartDateTime: fields.containsKey('microsoftStartDateTime')
            ? Value(_microsoftDateTimeField(fields['microsoftStartDateTime']))
            : const Value.absent(),
        microsoftStartTimeZone: fields.containsKey('microsoftStartTimeZone')
            ? Value(fields['microsoftStartTimeZone']?.toString())
            : const Value.absent(),
        microsoftReminderDateTime:
            fields.containsKey('microsoftReminderDateTime')
            ? Value(
                _microsoftDateTimeField(fields['microsoftReminderDateTime']),
              )
            : const Value.absent(),
        microsoftReminderTimeZone:
            fields.containsKey('microsoftReminderTimeZone')
            ? Value(fields['microsoftReminderTimeZone']?.toString())
            : const Value.absent(),
        microsoftIsReminderOn: fields.containsKey('microsoftIsReminderOn')
            ? Value(fields['microsoftIsReminderOn'] as bool?)
            : const Value.absent(),
        recurrenceJson: fields.containsKey('recurrence')
            ? Value(_jsonOrNull(fields['recurrence']))
            : const Value.absent(),
        importance: fields.containsKey('importance')
            ? Value(fields['importance']?.toString())
            : const Value.absent(),
        icalPriority: fields.containsKey('icalPriority')
            ? Value(_exactDavPriority(fields['icalPriority']))
            : fields.containsKey('importance')
            ? Value(_davPriority(fields['importance']))
            : const Value.absent(),
        percentComplete: davState != null
            ? Value(davState.percentComplete)
            : fields.containsKey('percentComplete') ||
                  fields.containsKey('status')
            ? Value(_davPercentComplete(fields))
            : const Value.absent(),
        taskLocation: fields.containsKey('location')
            ? Value(_trimmedOrNull(fields['location']))
            : const Value.absent(),
        locationLatitude:
            fields.containsKey('locationPoint') ||
                fields.containsKey('location')
            ? Value(GeographicPoint.fromJson(fields['locationPoint'])?.latitude)
            : const Value.absent(),
        locationLongitude:
            fields.containsKey('locationPoint') ||
                fields.containsKey('location')
            ? Value(
                GeographicPoint.fromJson(fields['locationPoint'])?.longitude,
              )
            : const Value.absent(),
        taskUrl: fields.containsKey('taskUrl')
            ? Value(_trimmedOrNull(fields['taskUrl']))
            : const Value.absent(),
        taskClassification: fields.containsKey('taskClassification')
            ? Value(_davClassification(fields['taskClassification']))
            : const Value.absent(),
        taskPinned: fields.containsKey('taskPinned')
            ? Value(fields['taskPinned'] == true)
            : const Value.absent(),
        taskHideSubtasks: fields.containsKey('taskHideSubtasks')
            ? Value(fields['taskHideSubtasks'] == true)
            : const Value.absent(),
        taskHideCompletedSubtasks:
            fields.containsKey('taskHideCompletedSubtasks')
            ? Value(fields['taskHideCompletedSubtasks'] == true)
            : const Value.absent(),
        taskAlarmsJson: fields.containsKey('taskAlarms')
            ? Value(jsonEncode(fields['taskAlarms']))
            : const Value.absent(),
        parentUid: fields.containsKey('parentUid')
            ? Value(fields['parentUid']?.toString())
            : const Value.absent(),
        sortOrder: fields.containsKey('sortOrder')
            ? Value(fields['sortOrder'] as int?)
            : const Value.absent(),
        categoriesJson: fields.containsKey('categories')
            ? Value(_jsonOrNull(fields['categories']))
            : const Value.absent(),
        deleted: fields.containsKey('deleted')
            ? Value(fields['deleted'] as bool?)
            : const Value.absent(),
        localDirty: const Value(true),
        updatedLocalAtUtc: Value(now),
      ),
    );
  }

  Future<void> _writeLocalTask(
    String taskListId,
    String taskId,
    TasksCompanion companion,
  ) async {
    final current = await _requiredTask(taskListId, taskId);
    final update = _database.update(_database.tasks)
      ..where(
        (row) =>
            row.accountId.equals(_accountId) &
            row.taskListId.equals(taskListId) &
            row.id.equals(current.id),
      );
    final count = await update.write(companion);
    if (count != 1) throw StateError('The task is unavailable.');
  }

  Future<void> _writeChecklistProjection(
    String taskListId,
    String parentTaskId,
    Iterable<TaskChecklistItemEntity> items,
    String now,
  ) {
    return _writeLocalTask(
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

  Future<Task?> _baselineRow(String taskListId, String taskId) async {
    final rows =
        await (_database.select(_database.tasks)..where(
              (row) =>
                  row.accountId.equals(_accountId) &
                  row.taskListId.equals(taskListId),
            ))
            .get();
    return _matchingIdentityRow(rows, taskId);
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

  bool _matchesFilter(Task row, TaskViewFilter filter, {TaskList? taskList}) {
    if (!isVisibleTaskProjection(row)) return false;
    if (!filter.showCompleted && row.status == 'completed') {
      return false;
    }
    if (!filter.showDeleted && row.deleted == true) {
      return false;
    }
    if (!filter.showHidden && row.hidden == true) {
      return false;
    }
    if (!filter.showAssigned && row.assignmentInfoJson != null) {
      return false;
    }
    return _matchesSearch(row, filter.searchQuery, taskList: taskList);
  }

  bool _matchesSearch(Task row, String query, {TaskList? taskList}) {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) {
      return true;
    }

    return [
      row.title,
      row.notes,
      row.bodyContent,
      row.categoriesJson,
      taskList?.title,
    ].whereType<String>().any(
      (value) => value.toLowerCase().contains(normalizedQuery),
    );
  }

  List<TaskTreeNode> _buildTree(List<TaskEntity> tasks) {
    final byId = {for (final task in tasks) task.id: task};
    final byUid = {
      for (final task in tasks)
        if (task.icalUid != null && task.icalUid!.isNotEmpty)
          task.icalUid!: task,
    };
    TaskEntity? parentOf(TaskEntity task) {
      final parentId = task.parent;
      final parentUid = task.parentUid;
      return (parentId == null ? null : byId[parentId] ?? byUid[parentId]) ??
          (parentUid == null ? null : byUid[parentUid] ?? byId[parentUid]);
    }

    final byParent = <String, List<TaskEntity>>{};
    final roots = <TaskEntity>[];
    for (final task in tasks) {
      final parent = parentOf(task);
      if (parent == null || parent.id == task.id) {
        roots.add(task);
      } else {
        byParent.putIfAbsent(parent.id, () => []).add(task);
      }
    }
    roots.sort(_compareTaskOrder);
    for (final children in byParent.values) {
      children.sort(_compareTaskOrder);
    }

    final emitted = <String>{};
    TaskTreeNode buildNode(TaskEntity task, Set<String> ancestors) {
      emitted.add(task.id);
      if (!ancestors.add(task.id)) {
        return TaskTreeNode(task: task, children: const []);
      }
      final children = <TaskTreeNode>[];
      for (final child in byParent[task.id] ?? const <TaskEntity>[]) {
        if (!ancestors.contains(child.id)) {
          children.add(buildNode(child, ancestors));
        }
      }
      ancestors.remove(task.id);
      return TaskTreeNode(task: task, children: children);
    }

    final nodes = [for (final root in roots) buildNode(root, <String>{})];
    for (final task in tasks..sort(_compareTaskOrder)) {
      if (!emitted.contains(task.id)) {
        nodes.add(buildNode(task, <String>{}));
      }
    }
    return nodes;
  }

  int _compareTaskOrder(TaskEntity left, TaskEntity right) {
    if (left.sortOrder != null && right.sortOrder != null) {
      final sortOrderCompare = left.sortOrder!.compareTo(right.sortOrder!);
      if (sortOrderCompare != 0) return sortOrderCompare;
    }
    final positionCompare = (left.position ?? '').compareTo(
      right.position ?? '',
    );
    if (positionCompare != 0) {
      return positionCompare;
    }
    return left.title.compareTo(right.title);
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

String _duplicateDavTaskResource(
  String sourceRawIcs, {
  required String sourceUid,
  required String newUid,
  required String? parentUid,
  required DateTime nowUtc,
}) {
  final semantic = IcalSemanticDocument.parse(sourceRawIcs);
  final sourceComponents = semantic.components
      .where(
        (component) =>
            component.componentType == 'VTODO' && component.uid == sourceUid,
      )
      .toList(growable: false);
  if (sourceComponents.isEmpty ||
      sourceComponents
              .where((component) => component.recurrenceIdKey == null)
              .length !=
          1) {
    throw StateError('The DAV task recurrence set is unavailable.');
  }

  // RFC 5545 requires every component in a recurrence set to share its UID.
  // Nextcloud changes the duplicated task's UID; update detached instances as
  // well so a recurring duplicate remains one valid calendar object resource.
  final patcher = IcalDocumentPatcher(semantic.document);
  for (final component in sourceComponents) {
    patcher.replaceSingletonRaw(
      IcalComponentKey(
        componentType: 'VTODO',
        uid: sourceUid,
        recurrenceIdKey: component.recurrenceIdKey,
      ),
      'UID',
      newUid,
    );
  }

  final timestamp = _utcIcalTimestamp(nowUtc);
  final duplicated = DavMutationPatch(
    target: IcalComponentKey(componentType: 'VTODO', uid: newUid),
    scope: DavMutationScope.recurrenceMaster,
    operations: [
      DavPatchOperation.setRaw('CREATED', timestamp),
      DavPatchOperation.setRaw('LAST-MODIFIED', timestamp),
      DavPatchOperation.setRaw('DTSTAMP', timestamp),
      DavPatchOperation.setTaskParent(parentUid),
    ],
  ).applyTo(semantic.document.serialize(), nowUtc: nowUtc.toUtc());
  final result = IcalSemanticDocument.parse(duplicated);
  if (result.primaryUid != newUid ||
      result.components.any(
        (component) =>
            component.componentType == 'VTODO' && component.uid != newUid,
      )) {
    throw StateError('The duplicated DAV task is invalid.');
  }
  return duplicated;
}

String _utcIcalTimestamp(DateTime value) {
  final utc = value.toUtc();
  String two(int part) => part.toString().padLeft(2, '0');
  return '${utc.year.toString().padLeft(4, '0')}'
      '${two(utc.month)}${two(utc.day)}T'
      '${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
}

bool _wouldCreateDavCycle(
  List<Task> tasks,
  String childTaskId,
  Task proposedParent,
) {
  final byId = {for (final task in tasks) task.id: task};
  final byUid = {
    for (final task in tasks)
      if (task.icalUid != null) task.icalUid!: task,
  };
  final seen = <String>{};
  Task? cursor = proposedParent;
  while (cursor != null && seen.add(cursor.id)) {
    if (cursor.id == childTaskId) return true;
    final parentKey = cursor.parentUid ?? cursor.parent;
    cursor = parentKey == null ? null : byId[parentKey] ?? byUid[parentKey];
  }
  return false;
}

String? _davHrefPath(String? source) {
  final value = source?.trim();
  if (value == null || value.isEmpty) return null;
  final uri = Uri.tryParse(value);
  if (uri == null) return null;
  var path = uri.path;
  while (path.length > 1 && path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  return path;
}

bool _davTaskCompleted(Task task) =>
    task.providerStatus?.toUpperCase() == 'COMPLETED' ||
    task.completedUtc != null;

bool _davTaskClosed(Task task) =>
    _davTaskCompleted(task) ||
    task.providerStatus?.toUpperCase() == 'CANCELLED';

DavMutationPatch? _buildDavTaskMutationPatch({
  required IcalComponentKey target,
  required String baselineRawIcs,
  required Map<String, Object?> fields,
  required DateTime mutationNowUtc,
  String? parentUid,
  String? assignmentOrganizer,
}) {
  DavMutationPatch? regular(Map<String, Object?> values) =>
      buildDavTaskUpdatePatch(
        target: target,
        baselineRawIcs: baselineRawIcs,
        fields: values,
        parentUid: parentUid,
        assignmentOrganizer: assignmentOrganizer,
        nowUtc: () => mutationNowUtc,
      );

  if (!_requestsDavTaskCompletion(fields)) return regular(fields);
  final nonCompletionFields = Map<String, Object?>.from(fields)
    ..remove('status')
    ..remove('taskStatus')
    ..remove('percentComplete')
    ..remove('completedAtUtc')
    ..remove('completed');
  final preceding = regular(nonCompletionFields);
  final preparedRawIcs = preceding == null
      ? baselineRawIcs
      : preceding.applyTo(baselineRawIcs, nowUtc: mutationNowUtc);
  final prepared = IcalSemanticDocument.parse(preparedRawIcs);
  final master = prepared.components.firstWhereOrNull(
    (component) =>
        component.componentType == 'VTODO' &&
        component.uid == target.uid &&
        component.recurrenceIdKey == null,
  );
  final completedHistory = master == null
      ? null
      : completedDavTaskCurrentInstance(prepared, master);
  final completedAt = _requestedDavCompletionDate(fields);
  if (completedHistory != null && completedAt == null) {
    return preceding;
  }
  if (master == null ||
      master.recurrenceRules.isEmpty ||
      (master.taskUiState == IcalTaskUiState.completed &&
          completedHistory == null)) {
    return regular(fields);
  }
  final completion = buildDavRecurringTaskCompletionPatch(
    target: target,
    baselineRawIcs: preparedRawIcs,
    completedAtUtc: completedAt,
    nowUtc: () => mutationNowUtc,
  );
  if (preceding == null) return completion;
  return DavMutationPatch(
    target: target,
    scope: DavMutationScope.recurrenceMaster,
    requiresScheduling: preceding.requiresScheduling,
    operations: [...preceding.operations, ...completion.operations],
  );
}

bool _requestsDavTaskCompletion(Map<String, Object?> fields) {
  if (fields['completedAtUtc'] != null || fields['completed'] != null) {
    return true;
  }
  if (fields['percentComplete'] == 100) return true;
  final value = fields.containsKey('taskStatus')
      ? fields['taskStatus']
      : fields['status'];
  return switch (value?.toString().trim().toUpperCase()) {
    'COMPLETED' => true,
    _ => false,
  };
}

DateTime? _requestedDavCompletionDate(Map<String, Object?> fields) {
  final value = fields['completedAtUtc'] ?? fields['completed'];
  if (value == null) return null;
  final parsed = value is DateTime
      ? value
      : DateTime.tryParse(value.toString());
  if (parsed == null) throw ArgumentError.value(value, 'completedAtUtc');
  return parsed.toUtc();
}

String _pendingDavCreateRawIcs(PendingOp operation) {
  return _pendingDavCreateObject(operation).rawIcs;
}

DavNewObject _pendingDavCreateObject(PendingOp operation) {
  try {
    final decoded = jsonDecode(operation.requestJson);
    if (decoded is Map &&
        decoded['uid'] is String &&
        decoded['initialMemberName'] is String &&
        decoded['rawIcs'] is String &&
        decoded['componentType'] is String) {
      return DavNewObject(
        uid: decoded['uid']! as String,
        initialMemberName: decoded['initialMemberName']! as String,
        rawIcs: decoded['rawIcs']! as String,
        componentType: decoded['componentType']! as String,
      );
    }
  } on FormatException {
    // Invalid pending payloads use the same local-state error.
  }
  throw StateError('The pending DAV task body is invalid.');
}

int? _davPriority(Object? importance) => switch (importance?.toString()) {
  'high' => 1,
  'low' => 9,
  'normal' || null => null,
  _ => null,
};

int? _exactDavPriority(Object? value) {
  if (value == null) return null;
  if (value is! int || value < 0 || value > 9) {
    throw ArgumentError.value(value, 'icalPriority');
  }
  return value == 0 ? null : value;
}

({
  String status,
  String? providerStatus,
  int? percentComplete,
  String? completedUtc,
})?
_localDavTaskState(Task current, Map<String, Object?> fields, String now) {
  final hasStatus =
      fields.containsKey('taskStatus') || fields.containsKey('status');
  final hasPercent = fields.containsKey('percentComplete');
  final hasCompleted = fields.containsKey('completedAtUtc');
  if (!hasStatus && !hasPercent && !hasCompleted) return null;

  final currentPercent = current.percentComplete ?? 0;
  final completedValue = fields['completedAtUtc'];
  if (hasCompleted && completedValue != null) {
    final parsed = DateTime.tryParse(completedValue.toString());
    if (parsed == null) throw ArgumentError.value(completedValue);
    return (
      status: 'completed',
      providerStatus: 'COMPLETED',
      percentComplete: 100,
      completedUtc: parsed.toUtc().toIso8601String(),
    );
  }
  if (hasPercent) {
    final percent = fields['percentComplete'];
    if (percent is! int || percent < 0 || percent > 100) {
      throw ArgumentError.value(percent, 'percentComplete');
    }
    if (percent == 100) {
      return (
        status: 'completed',
        providerStatus: 'COMPLETED',
        percentComplete: 100,
        completedUtc: current.completedUtc ?? now,
      );
    }
    if (percent == 0) {
      return (
        status: 'needsAction',
        providerStatus: 'NEEDS-ACTION',
        percentComplete: null,
        completedUtc: null,
      );
    }
    return (
      status: 'inProcess',
      providerStatus: 'IN-PROCESS',
      percentComplete: percent,
      completedUtc: null,
    );
  }
  if (hasStatus) {
    final raw = fields.containsKey('taskStatus')
        ? fields['taskStatus']
        : fields['status'];
    final providerStatus = _davProviderStatus(raw);
    return switch (providerStatus) {
      'COMPLETED' => (
        status: 'completed',
        providerStatus: 'COMPLETED',
        percentComplete: 100,
        completedUtc: current.completedUtc ?? now,
      ),
      'IN-PROCESS' => (
        status: 'inProcess',
        providerStatus: 'IN-PROCESS',
        percentComplete: currentPercent == 100
            ? 99
            : currentPercent == 0
            ? 1
            : currentPercent,
        completedUtc: null,
      ),
      'CANCELLED' => (
        status: 'cancelled',
        providerStatus: 'CANCELLED',
        percentComplete: current.percentComplete,
        completedUtc: current.completedUtc,
      ),
      'NEEDS-ACTION' || null => (
        status: 'needsAction',
        providerStatus: providerStatus,
        percentComplete: currentPercent == 100 ? 99 : current.percentComplete,
        completedUtc: null,
      ),
      _ => throw ArgumentError.value(raw, 'taskStatus'),
    };
  }
  if (currentPercent == 100) {
    return (
      status: 'inProcess',
      providerStatus: 'IN-PROCESS',
      percentComplete: 99,
      completedUtc: null,
    );
  }
  return (
    status: current.status ?? 'needsAction',
    providerStatus: current.providerStatus,
    percentComplete: current.percentComplete,
    completedUtc: null,
  );
}

String? _trimmedOrNull(Object? value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}

String? _davClassification(Object? value) =>
    switch (value?.toString().toUpperCase()) {
      'PUBLIC' => 'PUBLIC',
      'PRIVATE' => 'PRIVATE',
      'CONFIDENTIAL' => 'CONFIDENTIAL',
      null || '' => null,
      _ => throw ArgumentError.value(value, 'taskClassification'),
    };

int _davPercentComplete(Map<String, Object?> fields) {
  final explicit = fields['percentComplete'];
  if (explicit is int) return explicit.clamp(0, 100);
  return switch (fields['status']?.toString().toLowerCase()) {
    'completed' => 100,
    'inprocess' || 'in-process' => 50,
    _ => 0,
  };
}

String? _davProviderStatus(Object? status) =>
    switch (status?.toString().toLowerCase()) {
      'completed' => 'COMPLETED',
      'inprocess' || 'in-process' => 'IN-PROCESS',
      'needsaction' || 'needs-action' => 'NEEDS-ACTION',
      null => null,
      final value => value.toUpperCase(),
    };

({
  String? dueDateTime,
  String? dueTimeZone,
  String? startDateTime,
  String? startTimeZone,
})
_davNativeTaskFields(String? source) {
  const empty = (
    dueDateTime: null,
    dueTimeZone: null,
    startDateTime: null,
    startTimeZone: null,
  );
  if (source == null || source.isEmpty) return empty;
  try {
    final decoded = jsonDecode(source);
    if (decoded is! Map) return empty;
    final due = _davNativeTemporal(decoded['nativeDue']);
    final start = _davNativeTemporal(decoded['nativeStart']);
    return (
      dueDateTime: due.dateTime,
      dueTimeZone: due.timeZone,
      startDateTime: start.dateTime,
      startTimeZone: start.timeZone,
    );
  } on FormatException {
    return empty;
  }
}

({String? dateTime, String? timeZone}) _davNativeTemporal(Object? source) {
  if (source is! Map) return (dateTime: null, timeZone: null);
  final raw = source['raw']?.toString();
  if (raw == null || raw.isEmpty) return (dateTime: null, timeZone: null);
  final kind = source['kind']?.toString();
  final date = RegExp(r'^(\d{4})(\d{2})(\d{2})$').firstMatch(raw);
  if (date != null) {
    return (
      dateTime: '${date.group(1)}-${date.group(2)}-${date.group(3)}',
      timeZone: null,
    );
  }
  final dateTime = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z?)$')
      .firstMatch(raw);
  if (dateTime == null) return (dateTime: null, timeZone: null);
  final normalized =
      '${dateTime.group(1)}-${dateTime.group(2)}-${dateTime.group(3)}'
      'T${dateTime.group(4)}:${dateTime.group(5)}:${dateTime.group(6)}'
      '${dateTime.group(7)}';
  return (
    dateTime: normalized,
    timeZone: kind == 'utcDateTime' ? 'UTC' : source['timeZoneId']?.toString(),
  );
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

Set<String> _taskIdentityAliases(String? metadata) {
  if (metadata == null) return const {};
  try {
    final json = jsonDecode(metadata);
    final aliases = json is Map ? json['_busymaxTaskIdAliases'] : null;
    return aliases is List
        ? aliases
              .whereType<String>()
              .where(
                (id) =>
                    id.startsWith('local-task-') || id.startsWith('dav-task-'),
              )
              .toSet()
        : const {};
  } on FormatException {
    return const {};
  }
}

Set<String> _taskPreviousListIds(String? metadata) {
  if (metadata == null) return const {};
  try {
    final json = jsonDecode(metadata);
    final scopes = json is Map ? json['_busymaxTaskPreviousListIds'] : null;
    return scopes is List ? scopes.whereType<String>().toSet() : const {};
  } on FormatException {
    return const {};
  }
}

/// Preserves the previous list identity for drafts and reminders after a move.
String taskMetadataAfterListMove(Task task, {String? sourceListId}) {
  final source = task.providerMetadataJson;
  final metadata = source == null
      ? <String, Object?>{}
      : (jsonDecode(source) as Map).cast<String, Object?>();
  return jsonEncode({
    ...metadata,
    '_busymaxTaskPreviousListIds': {
      ..._taskPreviousListIds(source),
      sourceListId ?? task.taskListId,
    }.toList(),
  });
}

Task? _matchingIdentityRow(Iterable<Task> rows, String taskId) {
  final exact = rows.where((task) => task.id == taskId).firstOrNull;
  if (exact != null) return exact;
  final matches = rows
      .where(
        (task) =>
            _taskIdentityAliases(task.providerMetadataJson).contains(taskId),
      )
      .toList();
  if (matches.length > 1) throw StateError('The task identity is ambiguous.');
  return matches.firstOrNull;
}

Object? _draftJsonValue(String? json) => json == null ? null : jsonDecode(json);

Map<String, Object?> _taskDraftSnapshot(TaskEntity task) => {
  'title': task.title,
  'notes': task.notes ?? '',
  'due': normalizeGoogleDueDateValue(task.dueUtc),
  'status': task.status,
  'completed': task.completedUtc,
  'bodyContent': task.bodyContent,
  'bodyContentType': task.bodyContentType,
  'microsoftDueDateTime': {
    'dateTime': task.microsoftDueDateTime,
    'timeZone': task.microsoftDueTimeZone,
  },
  'microsoftDueTimeZone': task.microsoftDueTimeZone,
  'microsoftStartDateTime': {
    'dateTime': task.microsoftStartDateTime,
    'timeZone': task.microsoftStartTimeZone,
  },
  'microsoftStartTimeZone': task.microsoftStartTimeZone,
  'microsoftReminderDateTime': {
    'dateTime': task.microsoftReminderDateTime,
    'timeZone': task.microsoftReminderTimeZone,
  },
  'microsoftReminderTimeZone': task.microsoftReminderTimeZone,
  'microsoftIsReminderOn': task.microsoftIsReminderOn ?? false,
  'recurrence': _draftJsonValue(task.recurrenceJson),
  'importance': task.importance ?? 'normal',
  'categories': _draftJsonValue(task.categoriesJson) ?? const [],
  'icalPriority': task.icalPriority ?? 0,
  'percentComplete': task.percentComplete ?? 0,
  'taskStatus': task.providerStatus,
  'completedAtUtc': task.completedUtc,
  'location': task.taskLocation ?? '',
  'locationPoint': task.locationPoint?.toJson(),
  'taskUrl': task.taskUrl ?? '',
  'taskClassification': task.taskClassification ?? 'PUBLIC',
  'taskPinned': task.taskPinned ?? false,
  'taskHideSubtasks': task.taskHideSubtasks ?? false,
  'taskHideCompletedSubtasks': task.taskHideCompletedSubtasks ?? false,
  'taskAlarms': _draftJsonValue(task.taskAlarmsJson) ?? const [],
};

void _validateObservedTask(
  TaskEntity? observed,
  TaskEntity current,
  Iterable<String> fields,
) {
  if (observed == null) return;
  if (observed.accountId != current.accountId ||
      !(current.matchesIdentity(observed.id) ||
          observed.matchesIdentity(current.id))) {
    throw StateError('The draft belongs to another task.');
  }
  final before = _taskDraftSnapshot(observed);
  final latest = _taskDraftSnapshot(current);
  final conflicts = fields
      .where(
        (field) => !const DeepCollectionEquality().equals(
          before[field],
          latest[field],
        ),
      )
      .toSet();
  if (conflicts.isNotEmpty) {
    throw TaskDraftConflictException(conflicts, observed, current);
  }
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

List<String> _stringListFromJson(String? value) {
  if (value == null || value.isEmpty) {
    return const [];
  }
  try {
    final decoded = jsonDecode(value);
    if (decoded is List) {
      return [
        for (final item in decoded)
          if (item != null && item.toString().trim().isNotEmpty)
            item.toString().trim(),
      ];
    }
  } on FormatException {
    return const [];
  }
  return const [];
}

TasksCompanion taskFromDto(
  String accountId,
  String taskListId,
  TaskDto dto,
  String nowUtc,
) {
  return TasksCompanion.insert(
    accountId: accountId,
    taskListId: taskListId,
    id: dto.id,
    kind: Value(dto.kind),
    etag: Value(dto.etag),
    title: dto.title,
    updatedUtc: Value(dto.updated?.toIso8601String()),
    selfLink: Value(dto.selfLink),
    parent: Value(dto.parent),
    position: Value(dto.position),
    notes: Value(dto.notes),
    status: Value(dto.status),
    dueUtc: Value(_providerNeutralDueDate(dto)),
    completedUtc: Value(dto.completed?.toIso8601String()),
    providerStatus: Value(_stringOrNull(dto.rawJson['status'])),
    bodyContent: Value(_bodyContent(dto.rawJson)),
    bodyContentType: Value(_bodyContentType(dto.rawJson)),
    microsoftDueDateTime: Value(
      _dateTimeTimeZoneDateTime(dto.rawJson['dueDateTime']),
    ),
    microsoftDueTimeZone: Value(
      _dateTimeTimeZoneTimeZone(dto.rawJson['dueDateTime']),
    ),
    microsoftStartDateTime: Value(
      _dateTimeTimeZoneDateTime(dto.rawJson['startDateTime']),
    ),
    microsoftStartTimeZone: Value(
      _dateTimeTimeZoneTimeZone(dto.rawJson['startDateTime']),
    ),
    microsoftReminderDateTime: Value(
      _dateTimeTimeZoneDateTime(dto.rawJson['reminderDateTime']),
    ),
    microsoftReminderTimeZone: Value(
      _dateTimeTimeZoneTimeZone(dto.rawJson['reminderDateTime']),
    ),
    microsoftIsReminderOn: Value(_boolOrNull(dto.rawJson['isReminderOn'])),
    microsoftCompletedDateTime: Value(
      _dateTimeTimeZoneDateTime(dto.rawJson['completedDateTime']),
    ),
    microsoftCompletedTimeZone: Value(
      _dateTimeTimeZoneTimeZone(dto.rawJson['completedDateTime']),
    ),
    microsoftChecklistItemsJson: dto.rawJson.containsKey('checklistItems')
        ? Value(_jsonOrNull(dto.rawJson['checklistItems']))
        : const Value.absent(),
    recurrenceJson: Value(_jsonOrNull(dto.rawJson['recurrence'])),
    importance: Value(_stringOrNull(dto.rawJson['importance'])),
    categoriesJson: Value(_jsonOrNull(dto.rawJson['categories'])),
    hasAttachments: Value(_boolOrNull(dto.rawJson['hasAttachments'])),
    providerMetadataJson: Value(_providerMetadataJson(dto.rawJson)),
    deleted: Value(dto.deleted),
    hidden: Value(dto.hidden),
    linksJson: Value(
      jsonEncode(dto.links.map((link) => link.rawJson).toList()),
    ),
    webViewLink: Value(dto.webViewLink),
    assignmentInfoJson: Value(
      dto.assignmentInfo == null ? null : jsonEncode(dto.assignmentInfo),
    ),
    rawJson: jsonEncode(dto.rawJson),
    serverMissing: const Value(false),
    localDirty: const Value(false),
    pendingDelete: const Value(false),
    pendingMove: const Value(false),
    localCreated: const Value(false),
    lastSyncedAtUtc: Value(nowUtc),
    createdLocalAtUtc: nowUtc,
    updatedLocalAtUtc: nowUtc,
  );
}

String? _providerNeutralDueDate(TaskDto dto) {
  final microsoftDue = _dateTimeTimeZoneDateTime(dto.rawJson['dueDateTime']);
  if (microsoftDue != null && microsoftDue.length >= 10) {
    return microsoftDue.substring(0, 10);
  }
  return normalizeGoogleDueDateValue(dto.rawJson['due'] ?? dto.due);
}

String? _microsoftDateTimeField(Object? value) {
  if (value is Map) {
    return value['dateTime']?.toString();
  }
  return value?.toString();
}

String? _dateTimeTimeZoneDateTime(Object? value) {
  if (value is Map) {
    return value['dateTime']?.toString();
  }
  return null;
}

String? _dateTimeTimeZoneTimeZone(Object? value) {
  if (value is Map) {
    return value['timeZone']?.toString();
  }
  return null;
}

String? _bodyContent(Map<String, Object?> rawJson) {
  final body = rawJson['body'];
  if (body is Map) {
    return body['content']?.toString();
  }
  return null;
}

String? _bodyContentType(Map<String, Object?> rawJson) {
  final body = rawJson['body'];
  if (body is Map) {
    return body['contentType']?.toString();
  }
  return null;
}

String? _jsonOrNull(Object? value) {
  if (value == null) {
    return null;
  }
  return jsonEncode(value);
}

String? _stringOrNull(Object? value) {
  final text = value?.toString();
  if (text == null || text.isEmpty) {
    return null;
  }
  return text;
}

bool? _boolOrNull(Object? value) {
  if (value is bool) {
    return value;
  }
  if (value == null) {
    return null;
  }
  return value.toString() == 'true';
}

String? _providerMetadataJson(Map<String, Object?> rawJson) {
  final metadata = <String, Object?>{
    if (rawJson.containsKey('createdDateTime'))
      'createdDateTime': rawJson['createdDateTime'],
    if (rawJson.containsKey('lastModifiedDateTime'))
      'lastModifiedDateTime': rawJson['lastModifiedDateTime'],
    if (rawJson.containsKey('bodyLastModifiedDateTime'))
      'bodyLastModifiedDateTime': rawJson['bodyLastModifiedDateTime'],
    if (rawJson.containsKey('@removed')) '@removed': rawJson['@removed'],
  };
  return metadata.isEmpty ? null : jsonEncode(metadata);
}
