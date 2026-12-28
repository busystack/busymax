import 'dart:convert';

import '../../dav/ical/ical_people.dart';
import '../../dav/ical/ical_task_alarm.dart';
import '../../dav/mutation/dav_mutation_patch.dart';
import '../../features/recurrence/domain/recurrence_rule.dart';
import '../../features/tasks/data/task_entity.dart';
import '../../features/tasks/domain/dav_task_assignment_draft.dart';
import '../../features/tasks/presentation/task_details_draft.dart';
import '../../providers/busy_provider.dart';
import '../android_creation_recovery.dart';
import '../android_draft_recovery.dart';

String androidTaskRecoveryKey(
  String accountId,
  String taskListId,
  String taskId,
) =>
    'busymax.android.task-draft.v2.'
    '${base64Url.encode(utf8.encode(jsonEncode([accountId, taskListId, taskId])))}';

/// Legacy keys omitted list or date scope. Verify the payload and any
/// surviving task in a previous list before taking ownership of a draft.
Future<({String key, String raw, Map<String, Object?> data})?>
findAndroidTaskDraft({
  required AndroidDraftReader read,
  required String currentKey,
  required String accountId,
  required String initialListId,
  required TaskEntity? task,
  required bool allowLegacyCreation,
  required Future<TaskEntity?> Function(String listId, String taskId) readTask,
}) async {
  final keys = <String>{currentKey};

  if (task != null) {
    for (final listId in [task.taskListId, ...task.previousTaskListIds]) {
      for (final identity in task.identityIds) {
        keys.add(androidTaskRecoveryKey(accountId, listId, identity));
      }
    }
    // Existing v2 records used an account/task key. Their payload still
    // has the list scope, so only a verified scope may claim that record.
    for (final identity in task.identityIds) {
      keys.add('busymax.android.task-draft.$accountId.$identity');
    }
  } else if (allowLegacyCreation) {
    keys.add(
      'busymax.android.task-draft.$accountId.'
      'new-$initialListId',
    );
  }
  for (final key in keys) {
    final candidate = await read(key);
    if (candidate == null) {
      continue;
    }
    final Object? value;
    try {
      value = jsonDecode(candidate);
    } on FormatException {
      continue;
    }
    if (value is! Map) {
      continue;
    }
    final listId = value['taskListId'];
    final scopeMatches = task == null
        ? listId == initialListId
        : listId == task.taskListId ||
              task.previousTaskListIds.contains(listId);
    if (value['accountId'] != accountId ||
        !scopeMatches ||
        (task != null &&
            value['taskId'] != null &&
            !task.matchesIdentity(value['taskId'].toString()))) {
      // Another list may legitimately contain the same provider ID. It
      // keeps both its draft and ownership of its original recovery key.
      continue;
    }
    if (task != null && listId != task.taskListId && listId is String) {
      final source = await readTask(
        listId,
        value['taskId']?.toString() ?? task.id,
      );
      if (source != null) {
        continue;
      }
    }

    return (key: key, raw: candidate, data: value.cast<String, Object?>());
  }
  return null;
}

Map<String, Object?> androidTaskDraftValues(
  TaskDetailsDraft draft, {
  ({int? index, String text})? pendingLink,
}) => {
  'title': draft.title,
  'notes': draft.notes,
  'dueDate': draft.dueDate,
  'dueTime': draft.microsoftDueTime,
  'dueTimeZone': draft.microsoftDueTimeZone,
  'startDate': draft.microsoftStartDate,
  'startTime': draft.microsoftStartTime,
  'startTimeZone': draft.microsoftStartTimeZone,
  'reminderEnabled': draft.microsoftReminderEnabled,
  'reminderDate': draft.microsoftReminderDate,
  'reminderTime': draft.microsoftReminderTime,
  'reminderTimeZone': draft.microsoftReminderTimeZone,
  'recurrenceJson': draft.recurrenceJson,
  'importance': draft.importance,
  'categories': draft.categories,
  'icalPriority': draft.icalPriority,
  'percentComplete': draft.percentComplete,
  'taskStatus': draft.taskStatus,
  'completedDate': draft.completedDate,
  'completedTime': draft.completedTime,
  'location': draft.location,
  'taskUrl': draft.taskUrl,
  if (draft.attachments case final attachments?)
    'icalAttachments': [for (final item in attachments) item.toJson()],
  if (draft.attachmentsBaseline case final baseline?)
    'attachmentsBaseline': baseline,
  if (draft.participants case final participants?)
    'taskParticipants': participants.toJson(),
  if (draft.assignment case final assignment?)
    'taskAssignment': assignment.toJson(),
  if (pendingLink case final pending?)
    'pendingAttachmentLink': {'index': pending.index, 'text': pending.text},
  'classification': draft.classification,
  'pinned': draft.pinned,
  'hideSubtasks': draft.hideSubtasks,
  'hideCompletedSubtasks': draft.hideCompletedSubtasks,
  'alarms': [for (final alarm in draft.alarms) alarm.toJson()],
};

/// Overlay edited fields on today's values. Keep the original baseline for
/// each edited group so a concurrent server change still triggers a conflict.
({Map<String, Object?> values, TaskEntity? observed}) mergeAndroidTaskDraft({
  required TaskEntity? task,
  required TaskEntity? recoveredObserved,
  required Map<String, Object?> map,
  required Map<String, Object?> currentValues,
  required Map<String, Object?> baselineValues,
}) {
  if (task == null) return (values: map, observed: recoveredObserved);
  final restoredValues = <String, Object?>{...currentValues};
  for (final key in currentValues.keys) {
    if (map.containsKey(key) &&
        jsonEncode(map[key]) != jsonEncode(baselineValues[key])) {
      restoredValues[key] = map[key];
    }
  }
  // These fields belong to the recovered editor session. An existing
  // task's fresh draft has no value for them, even when it has attachments.
  for (final key in const [
    'icalAttachments',
    'attachmentsBaseline',
    'taskAssignment',
    'taskParticipants',
    'pendingAttachmentLink',
  ]) {
    if (map.containsKey(key)) restoredValues[key] = map[key];
  }
  if (recoveredObserved != null) {
    final original = recoveredObserved.toDraftBaselineJson();
    final composed = task.toDraftBaselineJson();
    for (final field in ['rawJson', 'etag', 'updatedUtc']) {
      composed[field] = original[field];
    }
    const due = ['dueUtc', 'microsoftDueDateTime', 'microsoftDueTimeZone'];
    const start = ['microsoftStartDateTime', 'microsoftStartTimeZone'];
    const reminder = [
      'microsoftIsReminderOn',
      'microsoftReminderDateTime',
      'microsoftReminderTimeZone',
    ];
    const completion = [
      'percentComplete',
      'providerStatus',
      'status',
      'completedUtc',
    ];
    const groups = <String, List<String>>{
      'title': ['title'],
      'notes': ['notes', 'bodyContent', 'bodyContentType'],
      'dueDate': due,
      'dueTime': due,
      'dueTimeZone': due,
      'startDate': start,
      'startTime': start,
      'startTimeZone': start,
      'reminderEnabled': reminder,
      'reminderDate': reminder,
      'reminderTime': reminder,
      'reminderTimeZone': reminder,
      'recurrenceJson': ['recurrenceJson'],
      'importance': ['importance'],
      'categories': ['categoriesJson'],
      'icalPriority': ['icalPriority'],
      'percentComplete': completion,
      'taskStatus': completion,
      'completedDate': completion,
      'completedTime': completion,
      'location': ['taskLocation', 'locationLatitude', 'locationLongitude'],
      'taskUrl': ['taskUrl'],
      'classification': ['taskClassification'],
      'pinned': ['taskPinned'],
      'hideSubtasks': ['taskHideSubtasks'],
      'hideCompletedSubtasks': ['taskHideCompletedSubtasks'],
      'alarms': ['taskAlarmsJson'],
    };
    for (final entry in groups.entries) {
      if (map.containsKey(entry.key) &&
          jsonEncode(map[entry.key]) != jsonEncode(baselineValues[entry.key])) {
        for (final field in entry.value) {
          composed[field] = original[field];
        }
      }
    }
    recoveredObserved = TaskEntity.fromDraftBaselineJson(composed);
  }

  return (values: restoredValues, observed: recoveredObserved);
}

/// Fully decode before updating any live fields, including moved tasks and
/// draft-only fields that have no corresponding persisted task property.
typedef RecoveredAndroidTask = ({
  TaskDetailsDraft draft,
  String? creationId,
  String accountId,
  BusyProvider provider,
  bool baselineUnavailable,
  String? baseTitle,
  TaskEntity? comparison,
  ({int? index, String text})? pendingLink,
  String? moveDestination,
  bool allDay,
  bool conflict,
});

Future<RecoveredAndroidTask?> readAndroidTaskRecovery({
  required String raw,
  required String key,
  required Map<String, Object?> map,
  required TaskEntity? task,
  required TaskDetailsDraft initial,
  required String accountId,
  required BusyProvider provider,
  required String localTimeZone,
  required Future<bool> Function(String creationId) hasCommitted,
  required DateTime now,
}) async {
  if (androidDraftExpired(map, now) || map['v'] != 2) {
    return null;
  }
  final creationId = task == null
      ? recoverAndroidCreationId(map['creationId'], key, raw)
      : null;
  if (creationId != null && await hasCommitted(creationId)) {
    return null;
  }
  TaskEntity? recoveredObserved;
  final rawObserved = map['observedTask'];
  final recoveryBaselineUnavailable = task != null && rawObserved is! Map;
  final recoveryOriginalBaseTitle = map['baseTitle'] as String?;
  if (task != null && rawObserved is Map) {
    recoveredObserved = TaskEntity.fromDraftBaselineJson(
      rawObserved.cast<String, Object?>(),
    );
    if (recoveredObserved.accountId != accountId ||
        !task.matchesIdentity(recoveredObserved.id)) {
      return null;
    }
  }
  final rawComparison = map['originalObservedTask'];
  final recoveryComparisonTask = rawComparison is Map
      ? TaskEntity.fromDraftBaselineJson(rawComparison.cast<String, Object?>())
      : recoveredObserved;
  final currentValues = androidTaskDraftValues(initial);
  final baselineValues = recoveredObserved == null
      ? {...currentValues, 'title': map['baseTitle']}
      : androidTaskDraftValues(
          TaskDetailsDraft.fromTask(recoveredObserved, localTimeZone),
        );
  final merged = mergeAndroidTaskDraft(
    task: task,
    recoveredObserved: recoveredObserved,
    map: map,
    currentValues: currentValues,
    baselineValues: baselineValues,
  );
  recoveredObserved = merged.observed;
  final recoveredConcurrentState =
      task != null &&
      (map['baseTitle'] != initial.title ||
          map['taskListId'] != initial.taskListId ||
          (recoveredObserved != null &&
              jsonEncode(baselineValues) != jsonEncode(currentValues)));
  final values = merged.values;
  final alarms = <IcalTaskAlarm>[];
  for (final rawAlarm in values['alarms'] as List? ?? const []) {
    if (rawAlarm is Map) {
      alarms.add(IcalTaskAlarm.fromJson(rawAlarm.cast<String, Object?>()));
    }
  }
  final recoveredAccountId = task == null
      ? map['destinationAccountId']?.toString() ?? accountId
      : accountId;
  final recoveredProvider = task == null
      ? BusyProvider.values
                .where((p) => p.name == map['destinationProvider'])
                .firstOrNull ??
            provider
      : provider;
  var recovered = initial.copyWith(
    taskListId: task == null
        ? map['destinationTaskListId']?.toString() ?? initial.taskListId
        : initial.taskListId,
    observedTask: recoveredObserved ?? initial.observedTask,
    title: values['title']?.toString() ?? initial.title,
    notes: values['notes']?.toString() ?? initial.notes,
    dueDate: values['dueDate'],
    microsoftDueTime: values['dueTime'],
    microsoftDueTimeZone: values['dueTimeZone']?.toString(),
    microsoftStartDate: values['startDate'],
    microsoftStartTime: values['startTime'],
    microsoftStartTimeZone: values['startTimeZone']?.toString(),
    microsoftReminderEnabled:
        values['reminderEnabled'] as bool? ?? initial.microsoftReminderEnabled,
    microsoftReminderDate: values['reminderDate'],
    microsoftReminderTime: values['reminderTime'],
    microsoftReminderTimeZone: values['reminderTimeZone']?.toString(),
    recurrenceJson: values['recurrenceJson'],
    importance: values['importance']?.toString(),
    categories: (values['categories'] as List? ?? const [])
        .map((value) => value.toString())
        .toList(),
    icalPriority: values['icalPriority'] as int?,
    percentComplete: values['percentComplete'] as int?,
    taskStatus: values['taskStatus'],
    completedDate: values['completedDate'],
    completedTime: values['completedTime'],
    location: values['location']?.toString(),
    taskUrl: values['taskUrl']?.toString(),
    attachments: DavRawPropertyValue.listFromJson(values['icalAttachments']),
    attachmentsBaseline: values['attachmentsBaseline'] as String?,
    assignment: DavTaskAssignmentDraft.fromJson(values['taskAssignment']),
    participants: DavParticipantsDraft.fromJson(values['taskParticipants']),
    classification: values['classification']?.toString(),
    pinned: values['pinned'] as bool?,
    hideSubtasks: values['hideSubtasks'] as bool?,
    hideCompletedSubtasks: values['hideCompletedSubtasks'] as bool?,
    alarms: alarms,
  );
  final rawPendingLink = values['pendingAttachmentLink'];
  final ({int? index, String text})? recoveredPendingLink =
      rawPendingLink is Map && rawPendingLink['text'] is String
      ? (
          index: rawPendingLink['index'] as int?,
          text: rawPendingLink['text'] as String,
        )
      : null;
  final rawCreationRecurrence = map['creationRecurrence'];
  if (task == null && rawCreationRecurrence is Map) {
    final raw = rawCreationRecurrence;
    final creation = raw.cast<String, Object?>();
    final provider = BusyProvider.values
        .where((value) => value.name == creation['provider'])
        .firstOrNull;
    final base = DateTime.tryParse(recovered.dueDate ?? '') ?? now;
    final creationRule = RecurrenceRule.fromJson(
      creation['rule']?.toString(),
      baseDate: base,
    );
    if (provider != recoveredProvider || !creationRule.isSupported) {
      return null;
    }
    recovered = recovered.copyWith(
      creationRecurrence: (provider: provider!, rule: creationRule),
    );
  }
  final pendingMoveDestinationId = map['pendingMoveDestinationId'] as String?;
  final allDay = map['scheduledAllDay'] as bool? ?? true;

  return (
    draft: recovered,
    creationId: creationId,
    accountId: recoveredAccountId,
    provider: recoveredProvider,
    baselineUnavailable: recoveryBaselineUnavailable,
    baseTitle: recoveryOriginalBaseTitle,
    comparison: recoveryComparisonTask,
    pendingLink: recoveredPendingLink,
    moveDestination: pendingMoveDestinationId == recovered.taskListId
        ? null
        : pendingMoveDestinationId,
    allDay: allDay,
    conflict: recoveredConcurrentState,
  );
}
