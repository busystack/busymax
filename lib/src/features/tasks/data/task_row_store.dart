import 'dart:convert';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:collection/collection.dart';
import 'package:drift/drift.dart';

import '../../../db/app_database.dart';
import '../../../google_tasks/api/google_tasks_json.dart';
import '../../maps/domain/geographic_point.dart';
import 'dav_task_mutation.dart';
import 'task_entity.dart';
import 'task_mapper.dart';

/// Account-scoped access to rows, including IDs replaced during a sync.
final class TaskRowStore {
  const TaskRowStore(this.database, this.accountId);
  final AppDatabase database;
  final String accountId;

  Future<TaskList> requireList(String taskListId) async {
    final taskList =
        await (database.select(database.taskLists)..where(
              (row) =>
                  row.accountId.equals(accountId) & row.id.equals(taskListId),
            ))
            .getSingleOrNull();
    if (taskList == null || taskList.serverMissing || taskList.pendingDelete) {
      throw StateError('The task list is unavailable.');
    }
    return taskList;
  }

  Future<bool> isGoogleAccount() async {
    final account = await (database.select(
      database.accounts,
    )..where((row) => row.id.equals(accountId))).getSingleOrNull();
    return account?.provider == BusyProvider.google.storageValue;
  }

  Future<Task> requireTask(String taskListId, String taskId) async {
    final task = await baseline(taskListId, taskId);
    if (task == null || task.serverMissing || task.pendingDelete) {
      throw StateError('The task is unavailable.');
    }
    return task;
  }

  Future<void> patch(
    String taskListId,
    String taskId,
    Map<String, Object?> fields,
    String now,
  ) async {
    final current = await baseline(taskListId, taskId);
    final davState = current?.davCollectionId == null
        ? null
        : localDavTaskState(current!, fields, now);
    await write(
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
            ? Value(davProviderStatus(fields['status']))
            : const Value.absent(),
        bodyContent: fields.containsKey('bodyContent')
            ? Value(fields['bodyContent']?.toString())
            : const Value.absent(),
        bodyContentType: fields.containsKey('bodyContentType')
            ? Value(fields['bodyContentType']?.toString())
            : const Value.absent(),
        microsoftDueDateTime: fields.containsKey('microsoftDueDateTime')
            ? Value(microsoftDateTimeField(fields['microsoftDueDateTime']))
            : const Value.absent(),
        microsoftDueTimeZone: fields.containsKey('microsoftDueTimeZone')
            ? Value(fields['microsoftDueTimeZone']?.toString())
            : const Value.absent(),
        microsoftStartDateTime: fields.containsKey('microsoftStartDateTime')
            ? Value(microsoftDateTimeField(fields['microsoftStartDateTime']))
            : const Value.absent(),
        microsoftStartTimeZone: fields.containsKey('microsoftStartTimeZone')
            ? Value(fields['microsoftStartTimeZone']?.toString())
            : const Value.absent(),
        microsoftReminderDateTime:
            fields.containsKey('microsoftReminderDateTime')
            ? Value(microsoftDateTimeField(fields['microsoftReminderDateTime']))
            : const Value.absent(),
        microsoftReminderTimeZone:
            fields.containsKey('microsoftReminderTimeZone')
            ? Value(fields['microsoftReminderTimeZone']?.toString())
            : const Value.absent(),
        microsoftIsReminderOn: fields.containsKey('microsoftIsReminderOn')
            ? Value(fields['microsoftIsReminderOn'] as bool?)
            : const Value.absent(),
        recurrenceJson: fields.containsKey('recurrence')
            ? Value(jsonOrNull(fields['recurrence']))
            : const Value.absent(),
        importance: fields.containsKey('importance')
            ? Value(fields['importance']?.toString())
            : const Value.absent(),
        icalPriority: fields.containsKey('icalPriority')
            ? Value(exactDavPriority(fields['icalPriority']))
            : fields.containsKey('importance')
            ? Value(davPriority(fields['importance']))
            : const Value.absent(),
        percentComplete: davState != null
            ? Value(davState.percentComplete)
            : fields.containsKey('percentComplete') ||
                  fields.containsKey('status')
            ? Value(davPercentComplete(fields))
            : const Value.absent(),
        taskLocation: fields.containsKey('location')
            ? Value(trimmedOrNull(fields['location']))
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
            ? Value(trimmedOrNull(fields['taskUrl']))
            : const Value.absent(),
        taskClassification: fields.containsKey('taskClassification')
            ? Value(davClassification(fields['taskClassification']))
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
            ? Value(jsonOrNull(fields['categories']))
            : const Value.absent(),
        deleted: fields.containsKey('deleted')
            ? Value(fields['deleted'] as bool?)
            : const Value.absent(),
        localDirty: const Value(true),
        updatedLocalAtUtc: Value(now),
      ),
    );
  }

  Future<void> write(
    String taskListId,
    String taskId,
    TasksCompanion companion,
  ) async {
    final current = await requireTask(taskListId, taskId);
    final update = database.update(database.tasks)
      ..where(
        (row) =>
            row.accountId.equals(accountId) &
            row.taskListId.equals(taskListId) &
            row.id.equals(current.id),
      );
    final count = await update.write(companion);
    if (count != 1) throw StateError('The task is unavailable.');
  }

  Future<Task?> baseline(String taskListId, String taskId) async {
    final exact =
        await (database.select(database.tasks)..where(
              (row) =>
                  row.accountId.equals(accountId) &
                  row.taskListId.equals(taskListId) &
                  row.id.equals(taskId),
            ))
            .getSingleOrNull();
    if (exact != null) return exact;

    // Older drafts may still reference an ID replaced during sync.
    final rows =
        await (database.select(database.tasks)..where(
              (row) =>
                  row.accountId.equals(accountId) &
                  row.taskListId.equals(taskListId),
            ))
            .get();
    return matchingTaskIdentity(rows, taskId);
  }
}

Task? matchingTaskIdentity(Iterable<Task> rows, String taskId) {
  final exact = rows.where((task) => task.id == taskId).firstOrNull;
  if (exact != null) return exact;
  final matches = rows
      .where(
        (task) =>
            taskIdentityAliases(task.providerMetadataJson).contains(taskId),
      )
      .toList();
  if (matches.length > 1) throw StateError('The task identity is ambiguous.');
  return matches.firstOrNull;
}
