import 'dart:convert';

import 'package:busymax/src/providers/busy_provider.dart';

import '../../../db/app_database.dart';
import '../../maps/domain/geographic_point.dart';
import '../../maps/domain/location_result.dart';
import '../domain/google_task_assignment_policy.dart';
import '../domain/task_checklist_item.dart';
import '../domain/task_occurrence.dart';
import '../domain/task_source_links.dart';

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
    final native = davNativeTaskFields(row.providerMetadataJson);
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
      taskPreviousListIds(providerMetadataJson);

  bool matchesIdentity(String taskId) =>
      id == taskId ||
      taskIdentityAliases(providerMetadataJson).contains(taskId);

  Set<String> get identityIds => {
    id,
    ...taskIdentityAliases(providerMetadataJson),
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

({
  String? dueDateTime,
  String? dueTimeZone,
  String? startDateTime,
  String? startTimeZone,
})
davNativeTaskFields(String? source) {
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

List<String> stringListFromJson(String? value) {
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

Set<String> taskIdentityAliases(String? metadata) {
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

Set<String> taskPreviousListIds(String? metadata) {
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
      ...taskPreviousListIds(source),
      sourceListId ?? task.taskListId,
    }.toList(),
  });
}
