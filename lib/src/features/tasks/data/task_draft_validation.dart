import 'dart:convert';

import 'package:collection/collection.dart';

import '../../../google_tasks/api/google_tasks_json.dart';
import 'task_entity.dart';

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

void validateObservedTask(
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
