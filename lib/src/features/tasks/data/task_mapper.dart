import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../db/app_database.dart';
import '../../../google_tasks/api/google_tasks_json.dart';
import '../domain/task_remote_models.dart';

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
        ? Value(jsonOrNull(dto.rawJson['checklistItems']))
        : const Value.absent(),
    recurrenceJson: Value(jsonOrNull(dto.rawJson['recurrence'])),
    importance: Value(_stringOrNull(dto.rawJson['importance'])),
    categoriesJson: Value(jsonOrNull(dto.rawJson['categories'])),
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

String? microsoftDateTimeField(Object? value) {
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

String? jsonOrNull(Object? value) {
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
