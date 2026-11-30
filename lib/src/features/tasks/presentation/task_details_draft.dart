import '../../../dav/ical/ical_attachments.dart';
import '../../../dav/ical/ical_people.dart';
import '../../../dav/mutation/dav_mutation_patch.dart';

import 'dart:convert';

import '../../../providers/busy_provider.dart';
import '../../recurrence/domain/event_recurrence_codec.dart';
import '../../recurrence/domain/recurrence_rule.dart';
import '../../maps/domain/geographic_point.dart';
import '../../maps/domain/location_result.dart';

import '../../../core/time/provider_date_time.dart';
import '../../../dav/ical/ical_task_alarm.dart';
import '../../../google_tasks/api/google_tasks_json.dart';

import 'package:busymax/src/features/tasks/domain/task_capabilities.dart';

import '../data/tasks_repository.dart';
import '../domain/dav_task_assignment_draft.dart';

enum TaskScheduleIssue { none, dueBeforeStart, mixedTimeModes }

enum TaskRecurrenceIssue { none, unsupportedDestination, missingDate }

class TaskDetailsDraft {
  /// Re-evaluated when Add reminder is invoked. A due-day morning is useful
  /// only while it is still ahead; otherwise give ten minutes to finish saving.
  static DateTime newReminderDefault({
    String? dueDate,
    required String timeZone,
    required DateTime now,
  }) {
    final morning = providerDateTimeAsUtcInstant(
      dueDate == null ? null : '${dueDate}T09:00:00',
      timeZone,
    );
    final instant = morning != null && morning.isAfter(now.toUtc())
        ? morning
        : now.toUtc().add(const Duration(minutes: 10));
    return providerUtcInstantAsWallTime(instant, timeZone);
  }

  /// Preserve historical saved/imported alarms. Only a newly enabled or edited
  /// alarm is validated, allowing the current minute to cross its trigger.
  bool hasNewPastReminder({
    TaskEntity? original,
    required TaskCollectionCapabilities capabilities,
    required String localTimeZone,
    required DateTime now,
  }) {
    final minuteStart = now.toUtc().subtract(
      Duration(
        seconds: now.second,
        milliseconds: now.millisecond,
        microseconds: now.microsecond,
      ),
    );
    if (capabilities.supportsReminderDateTime && microsoftReminderEnabled) {
      final changed =
          original == null ||
          toPatch(
            original,
            capabilities,
            localTimeZone: localTimeZone,
          ).containsKey('microsoftReminderDateTime');
      if (changed) {
        final instant = providerDateTimeAsUtcInstant(
          '${microsoftReminderDate ?? ''}T${microsoftReminderTime ?? ''}:00',
          microsoftReminderTimeZone ?? localTimeZone,
        );
        if (instant == null || instant.isBefore(minuteStart)) return true;
      }
    }
    if (capabilities.supportsMultipleReminders) {
      final previous = original == null
          ? const <IcalTaskAlarm>[]
          : decodeIcalTaskAlarms(original.taskAlarmsJson);
      for (final alarm in alarms) {
        if (previous.any(
          (item) => jsonEncode(item.toJson()) == jsonEncode(alarm.toJson()),
        )) {
          continue;
        }
        final reference = reminderReferenceUtc(
          due: alarm.isRelatedToDue,
          localTimeZone: localTimeZone,
        );
        final instant =
            alarm.absoluteUtc ??
            (reference == null || alarm.relativeOffset == null
                ? null
                : reference.add(alarm.relativeOffset!));
        if (instant != null && instant.isBefore(minuteStart)) return true;
      }
    }
    return false;
  }

  const TaskDetailsDraft({
    required this.taskListId,
    required this.taskId,
    required this.title,
    required this.notes,
    required this.dueDate,
    required this.microsoftDueTime,
    required this.microsoftDueTimeZone,
    required this.microsoftStartDate,
    required this.microsoftStartTime,
    required this.microsoftStartTimeZone,
    required this.microsoftReminderEnabled,
    required this.microsoftReminderDate,
    required this.microsoftReminderTime,
    required this.microsoftReminderTimeZone,
    required this.recurrenceJson,
    this.creationRecurrence,
    required this.importance,
    required this.categories,
    required this.icalPriority,
    required this.percentComplete,
    required this.taskStatus,
    required this.completedDate,
    required this.completedTime,
    required this.location,
    required this.originalLocation,
    this.locationPoint,
    this.locationChange = const LocationChange.unchanged(),
    required this.taskUrl,
    this.attachments,
    this.attachmentsBaseline,
    this.assignment,
    this.participants,
    required this.classification,
    required this.pinned,
    required this.hideSubtasks,
    required this.hideCompletedSubtasks,
    required this.alarms,
    this.observedTask,
  });

  /// Creation uses the same validation and capability-aware serializer as edits.
  factory TaskDetailsDraft.forCreation({
    required String taskListId,
    required BusyProvider provider,
    required String timeZone,
    String title = '',
    String notes = '',
    DateTime? due,
    DateTime? start,
    DateTime? reminder,
    bool scheduledAllDay = true,
    List<IcalTaskAlarm> alarms = const [],
    RecurrenceRule recurrence = const RecurrenceRule.none(),
    String importance = 'normal',
    String status = '',
    int priority = 0,
    int progress = 0,
    String location = '',
    String taskUrl = '',
    String classification = 'PUBLIC',
    bool pinned = false,
    bool hideSubtasks = false,
    bool hideCompletedSubtasks = false,
    List<String> categories = const [],
  }) {
    String? date(DateTime? value) => value == null
        ? null
        : providerWallTimeIso8601String(value).substring(0, 10);
    String? time(DateTime? value) => value == null
        ? null
        : providerWallTimeIso8601String(value).substring(11, 16);
    return TaskDetailsDraft(
      taskListId: taskListId,
      taskId: '',
      title: title,
      notes: notes,
      dueDate: date(due),
      microsoftDueTime: scheduledAllDay ? null : time(due),
      microsoftDueTimeZone: timeZone,
      microsoftStartDate: date(start),
      microsoftStartTime: scheduledAllDay ? null : time(start),
      microsoftStartTimeZone: timeZone,
      microsoftReminderEnabled: reminder != null,
      microsoftReminderDate: date(reminder),
      microsoftReminderTime: time(reminder),
      microsoftReminderTimeZone: timeZone,
      recurrenceJson: null,
      creationRecurrence: (provider: provider, rule: recurrence),
      importance: importance,
      categories: categories,
      icalPriority: priority,
      percentComplete: progress,
      taskStatus: status.isEmpty ? null : status,
      completedDate: null,
      completedTime: null,
      location: location,
      originalLocation: '',
      taskUrl: taskUrl,
      classification: classification,
      pinned: pinned,
      hideSubtasks: hideSubtasks,
      hideCompletedSubtasks: hideCompletedSubtasks,
      alarms: alarms,
    );
  }

  bool get hasDetailedProgress =>
      (taskStatus != null && taskStatus != 'NEEDS-ACTION') ||
      percentComplete != 0 ||
      completedDate != null;

  bool get hasProviderOptions =>
      icalPriority != 0 ||
      importance != 'normal' ||
      categories.isNotEmpty ||
      location.isNotEmpty ||
      taskUrl.isNotEmpty ||
      (attachments?.isNotEmpty ?? false) ||
      assignment != null ||
      participants != null ||
      classification != 'PUBLIC' ||
      pinned ||
      hideSubtasks ||
      hideCompletedSubtasks;

  factory TaskDetailsDraft.fromTask(TaskEntity task, String localTimeZone) {
    final due = _editableProviderDateTime(
      task.microsoftDueDateTime,
      task.microsoftDueTimeZone,
      localTimeZone,
    );
    final start = _editableProviderDateTime(
      task.microsoftStartDateTime,
      task.microsoftStartTimeZone,
      localTimeZone,
    );
    final reminder = _editableProviderDateTime(
      task.microsoftReminderDateTime,
      task.microsoftReminderTimeZone,
      localTimeZone,
    );
    return TaskDetailsDraft(
      taskListId: task.taskListId,
      taskId: task.id,
      observedTask: task,
      title: task.title,
      notes: task.notes ?? '',
      dueDate:
          due.date ??
          (task.davCollectionId == null ? _dateOnly(task.dueUtc) : null),
      microsoftDueTime: due.time,
      microsoftDueTimeZone: due.timeZone,
      microsoftStartDate: start.date,
      microsoftStartTime: start.time,
      microsoftStartTimeZone: start.timeZone,
      microsoftReminderEnabled: task.microsoftIsReminderOn ?? false,
      microsoftReminderDate: reminder.date,
      microsoftReminderTime: reminder.time,
      microsoftReminderTimeZone: reminder.timeZone,
      recurrenceJson: task.recurrenceJson,
      importance: _importanceValue(task.importance),
      categories: _categories(task.categoriesJson),
      icalPriority: (task.icalPriority ?? 0).clamp(0, 9),
      percentComplete: (task.percentComplete ?? 0).clamp(0, 100),
      taskStatus: _icalStatus(task.providerStatus),
      completedDate: _localDatePart(task.completedUtc),
      completedTime: _localTimePart(task.completedUtc),
      location: task.taskLocation ?? '',
      originalLocation: task.taskLocation ?? '',
      locationPoint: task.locationPoint,
      taskUrl: task.taskUrl ?? '',
      classification: _classificationValue(task.taskClassification),
      pinned: task.taskPinned ?? false,
      hideSubtasks: task.taskHideSubtasks ?? false,
      hideCompletedSubtasks: task.taskHideCompletedSubtasks ?? false,
      alarms: decodeIcalTaskAlarms(task.taskAlarmsJson),
    );
  }

  final String taskListId;
  final String taskId;
  final TaskEntity? observedTask;
  final String title;
  final String notes;
  final String? dueDate;
  final String? microsoftDueTime;
  final String? microsoftDueTimeZone;
  final String? microsoftStartDate;
  final String? microsoftStartTime;
  final String? microsoftStartTimeZone;
  final bool microsoftReminderEnabled;
  final String? microsoftReminderDate;
  final String? microsoftReminderTime;
  final String? microsoftReminderTimeZone;
  final String? recurrenceJson;

  /// Retain the user's rule until save, even when a new destination cannot
  /// represent it. Constructing a draft must not serialize provider payloads.
  final ({BusyProvider provider, RecurrenceRule rule})? creationRecurrence;
  final String importance;
  final List<String> categories;
  final int icalPriority;
  final int percentComplete;
  final String? taskStatus;
  final String? completedDate;
  final String? completedTime;
  final String location;
  final String originalLocation;
  final GeographicPoint? locationPoint;
  final LocationChange locationChange;
  GeographicPoint? get effectiveLocationPoint =>
      locationChange.changed ? locationChange.selection?.point : locationPoint;
  final String taskUrl;
  final List<DavRawPropertyValue>? attachments;
  final String? attachmentsBaseline;
  final DavTaskAssignmentDraft? assignment;
  final DavParticipantsDraft? participants;
  final String classification;
  final bool pinned;
  final bool hideSubtasks;
  final bool hideCompletedSubtasks;
  final List<IcalTaskAlarm> alarms;

  bool get hasValidTaskUrl =>
      taskUrl.trim().isEmpty ||
      safeIcalWebUri(taskUrl) != null ||
      (taskUrl == observedTask?.taskUrl && isIcalAbsoluteUri(taskUrl));

  bool hasValidTaskUrlFor(TaskCollectionCapabilities capabilities) =>
      !capabilities.supportsUrl || hasValidTaskUrl;

  TaskScheduleIssue scheduleIssueFor(TaskCollectionCapabilities capabilities) =>
      capabilities.supportsDueDate && capabilities.supportsStartDateTime
      ? scheduleIssue
      : TaskScheduleIssue.none;

  TaskRecurrenceIssue recurrenceIssueFor(
    TaskCollectionCapabilities capabilities,
  ) {
    final recurrence = creationRecurrence;
    if (recurrence == null || !recurrence.rule.repeats) {
      return TaskRecurrenceIssue.none;
    }
    if (!capabilities.supportsRecurrence ||
        !EventRecurrenceCodec.canEncode(recurrence.provider, recurrence.rule)) {
      return TaskRecurrenceIssue.unsupportedDestination;
    }
    if (_recurrenceBaseDate(capabilities) == null) {
      return TaskRecurrenceIssue.missingDate;
    }
    return TaskRecurrenceIssue.none;
  }

  DateTime? _recurrenceBaseDate(TaskCollectionCapabilities capabilities) =>
      (capabilities.supportsStartDateTime
          ? DateTime.tryParse(microsoftStartDate ?? '')
          : null) ??
      (capabilities.supportsDueDate ? DateTime.tryParse(dueDate ?? '') : null);

  DateTime? reminderReferenceUtc({
    required bool due,
    required String localTimeZone,
  }) {
    final date = DateTime.tryParse(
      due ? dueDate ?? '' : microsoftStartDate ?? '',
    );
    if (date == null) return null;
    final time = due ? microsoftDueTime : microsoftStartTime;
    final zone = due ? microsoftDueTimeZone : microsoftStartTimeZone;
    return _taskScheduleInstant(
      date,
      time ?? '00:00',
      time == null ? localTimeZone : zone ?? localTimeZone,
    );
  }

  TaskScheduleIssue get scheduleIssue {
    final due = DateTime.tryParse(dueDate ?? '');
    final start = DateTime.tryParse(microsoftStartDate ?? '');
    if (due == null || start == null) {
      return TaskScheduleIssue.none;
    }
    final dueHasTime = microsoftDueTime != null;
    final startHasTime = microsoftStartTime != null;
    if (dueHasTime != startHasTime) {
      return TaskScheduleIssue.mixedTimeModes;
    }
    if (!dueHasTime) {
      return _dateOnlyValue(due).isBefore(_dateOnlyValue(start))
          ? TaskScheduleIssue.dueBeforeStart
          : TaskScheduleIssue.none;
    }
    final dueInstant = _taskScheduleInstant(
      due,
      microsoftDueTime!,
      microsoftDueTimeZone,
    );
    final startInstant = _taskScheduleInstant(
      start,
      microsoftStartTime!,
      microsoftStartTimeZone,
    );
    if (dueInstant == null || startInstant == null) {
      return TaskScheduleIssue.none;
    }
    return dueInstant.isBefore(startInstant)
        ? TaskScheduleIssue.dueBeforeStart
        : TaskScheduleIssue.none;
  }

  bool hasSameValues(TaskDetailsDraft other) {
    return taskListId == other.taskListId &&
        taskId == other.taskId &&
        title == other.title &&
        notes == other.notes &&
        dueDate == other.dueDate &&
        microsoftDueTime == other.microsoftDueTime &&
        microsoftDueTimeZone == other.microsoftDueTimeZone &&
        microsoftStartDate == other.microsoftStartDate &&
        microsoftStartTime == other.microsoftStartTime &&
        microsoftStartTimeZone == other.microsoftStartTimeZone &&
        microsoftReminderEnabled == other.microsoftReminderEnabled &&
        microsoftReminderDate == other.microsoftReminderDate &&
        microsoftReminderTime == other.microsoftReminderTime &&
        microsoftReminderTimeZone == other.microsoftReminderTimeZone &&
        recurrenceJson == other.recurrenceJson &&
        creationRecurrence == other.creationRecurrence &&
        importance == other.importance &&
        _sameStrings(categories, other.categories) &&
        icalPriority == other.icalPriority &&
        percentComplete == other.percentComplete &&
        taskStatus == other.taskStatus &&
        completedDate == other.completedDate &&
        completedTime == other.completedTime &&
        location == other.location &&
        originalLocation == other.originalLocation &&
        locationPoint == other.locationPoint &&
        locationChange == other.locationChange &&
        taskUrl == other.taskUrl &&
        attachments == other.attachments &&
        attachmentsBaseline == other.attachmentsBaseline &&
        assignment == other.assignment &&
        participants == other.participants &&
        classification == other.classification &&
        pinned == other.pinned &&
        hideSubtasks == other.hideSubtasks &&
        hideCompletedSubtasks == other.hideCompletedSubtasks &&
        _sameAlarms(alarms, other.alarms);
  }

  bool differsFrom(
    TaskEntity task,
    TaskCollectionCapabilities capabilities, {
    required String localTimeZone,
  }) {
    if (taskListId != task.taskListId) {
      return true;
    }
    return toPatch(task, capabilities, localTimeZone: localTimeZone).isNotEmpty;
  }

  Map<String, Object?> toPatch(
    TaskEntity original,
    TaskCollectionCapabilities capabilities, {
    required String localTimeZone,
    bool useObservedBaseline = true,
  }) {
    if (useObservedBaseline) original = observedTask ?? original;
    final fields = <String, Object?>{};

    if (title != original.title) {
      fields['title'] = title;
    }
    if (notes != (original.notes ?? '')) {
      fields['notes'] = notes;
    }

    final originalDue = _editableProviderDateTime(
      original.microsoftDueDateTime,
      original.microsoftDueTimeZone,
      localTimeZone,
    );
    final originalDueDate =
        originalDue.date ??
        (original.davCollectionId == null ? _dateOnly(original.dueUtc) : null);
    final dueChanged = dueDate != originalDueDate;
    if (dueChanged) {
      fields['due'] = dueDate;
    }
    if (capabilities.supportsDueTime) {
      final dueTimeChanged = microsoftDueTime != originalDue.time;
      final dueZoneChanged = microsoftDueTimeZone != originalDue.timeZone;
      if (dueChanged || dueTimeChanged || dueZoneChanged) {
        final date = dueDate;
        if (date == null || date.isEmpty) {
          fields['microsoftDueDateTime'] = null;
        } else {
          fields['microsoftDueDateTime'] = _graphDateTime(
            date,
            microsoftDueTime,
            microsoftDueTimeZone ?? localTimeZone,
          );
        }
        fields['microsoftDueTimeZone'] = microsoftDueTimeZone ?? localTimeZone;
      }
    }

    if (capabilities.supportsStartDateTime) {
      _putDateTimePatch(
        fields,
        original: _editableProviderDateTime(
          original.microsoftStartDateTime,
          original.microsoftStartTimeZone,
          localTimeZone,
        ),
        date: microsoftStartDate,
        time: microsoftStartTime,
        timeZone: microsoftStartTimeZone ?? localTimeZone,
        dateTimeField: 'microsoftStartDateTime',
        timeZoneField: 'microsoftStartTimeZone',
      );
    }

    if (capabilities.supportsReminderDateTime) {
      final originalEnabled = original.microsoftIsReminderOn ?? false;
      final originalReminder = _editableProviderDateTime(
        original.microsoftReminderDateTime,
        original.microsoftReminderTimeZone,
        localTimeZone,
      );
      final reminderChanged =
          microsoftReminderEnabled != originalEnabled ||
          microsoftReminderDate != originalReminder.date ||
          microsoftReminderTime != originalReminder.time ||
          (microsoftReminderTimeZone ?? localTimeZone) !=
              originalReminder.timeZone;
      if (reminderChanged) {
        fields['microsoftIsReminderOn'] = microsoftReminderEnabled;
        if (!microsoftReminderEnabled) {
          fields['microsoftReminderDateTime'] = null;
        } else {
          fields['microsoftReminderDateTime'] = _graphDateTime(
            microsoftReminderDate ?? _todayDateOnly(),
            microsoftReminderTime ?? _currentTimeString(),
            microsoftReminderTimeZone ?? localTimeZone,
          );
        }
        fields['microsoftReminderTimeZone'] =
            microsoftReminderTimeZone ?? localTimeZone;
      }
    }

    if (capabilities.supportsRecurrence &&
        recurrenceJson != original.recurrenceJson) {
      fields['recurrence'] = recurrenceJson == null
          ? null
          : jsonDecode(recurrenceJson!);
    }
    if (capabilities.supportsImportance &&
        !capabilities.supportsIcalPriority &&
        importance != _importanceValue(original.importance)) {
      fields['importance'] = importance;
    }
    if (capabilities.supportsCategories &&
        !_sameStrings(categories, _categories(original.categoriesJson))) {
      fields['categories'] = categories;
    }
    if (capabilities.supportsIcalPriority &&
        icalPriority != (original.icalPriority ?? 0).clamp(0, 9)) {
      fields['icalPriority'] = icalPriority;
    }
    if (capabilities.supportsPercentComplete &&
        percentComplete != (original.percentComplete ?? 0).clamp(0, 100)) {
      fields['percentComplete'] = percentComplete;
    }
    if (capabilities.supportsTaskStatus &&
        taskStatus != _icalStatus(original.providerStatus)) {
      fields['taskStatus'] = taskStatus;
    }
    if (capabilities.supportsCompletedDateTime) {
      final desiredCompleted = _completedUtc(completedDate, completedTime);
      if (!_sameInstant(desiredCompleted, original.completedUtc)) {
        fields['completedAtUtc'] = desiredCompleted;
      }
    }
    if (capabilities.supportsLocation &&
        location != (original.taskLocation ?? '')) {
      fields['location'] = location;
    }
    if (capabilities.supportsLocation && locationChange.changed) {
      fields['locationPoint'] = locationChange.selection?.point.toJson();
    }
    if (assignment != null) fields['taskAssignment'] = assignment!.toJson();
    if (participants != null) {
      fields['taskParticipants'] = participants!.toJson();
    }
    if (capabilities.supportsUrl && attachments != null) {
      fields['icalAttachments'] = [
        for (final attachment in attachments!) attachment.toJson(),
      ];
      if (attachmentsBaseline != null) {
        fields['attachmentsBaseline'] = attachmentsBaseline;
      }
    }
    if (capabilities.supportsUrl && taskUrl != (original.taskUrl ?? '')) {
      fields['taskUrl'] = taskUrl;
      fields['observedTaskUrl'] = original.taskUrl ?? '';
    }
    if (capabilities.supportsClassification &&
        capabilities.canUpdateClassification &&
        classification != _classificationValue(original.taskClassification)) {
      fields['taskClassification'] = classification;
    }
    if (capabilities.supportsPinning &&
        pinned != (original.taskPinned ?? false)) {
      fields['taskPinned'] = pinned;
    }
    if (capabilities.supportsSubtaskVisibility &&
        hideSubtasks != (original.taskHideSubtasks ?? false)) {
      fields['taskHideSubtasks'] = hideSubtasks;
    }
    if (capabilities.supportsSubtaskVisibility &&
        hideCompletedSubtasks !=
            (original.taskHideCompletedSubtasks ?? false)) {
      fields['taskHideCompletedSubtasks'] = hideCompletedSubtasks;
    }
    if (capabilities.supportsMultipleReminders &&
        !_sameAlarms(alarms, decodeIcalTaskAlarms(original.taskAlarmsJson))) {
      fields['taskAlarms'] = [for (final alarm in alarms) alarm.toJson()];
    }

    return fields;
  }

  TaskCreateInput toCreateInput(
    TaskCollectionCapabilities capabilities, {
    required String localTimeZone,
    String? creationId,
  }) {
    if ((assignment != null && !capabilities.supportsAssignedTasks) ||
        !hasValidTaskUrlFor(capabilities) ||
        scheduleIssueFor(capabilities) != TaskScheduleIssue.none ||
        recurrenceIssueFor(capabilities) != TaskRecurrenceIssue.none) {
      throw StateError('The task draft is not valid for this destination.');
    }
    final baseline = TaskEntity(
      accountId: '',
      taskListId: taskListId,
      id: taskId,
      title: '',
      notes: '',
      status: 'needsAction',
      localDirty: false,
      pendingDelete: false,
      pendingMove: false,
      rawJson: '{}',
      updatedLocalAtUtc: '',
    );
    final fields = toPatch(
      baseline,
      capabilities,
      localTimeZone: localTimeZone,
      useObservedBaseline: false,
    );
    final trimmedTitle = title.trim();
    fields['title'] = trimmedTitle;
    final recurrence = creationRecurrence;
    if (recurrence != null && recurrence.rule.repeats) {
      fields['recurrence'] = recurrence.provider.isDav
          ? jsonDecode(recurrence.rule.toJsonString())
          : EventRecurrenceCodec.encode(
              recurrence.provider,
              recurrence.rule,
              baseDate: _recurrenceBaseDate(capabilities)!,
              allDay: microsoftStartTime == null && microsoftDueTime == null,
              timeZone:
                  microsoftStartTimeZone ??
                  microsoftDueTimeZone ??
                  localTimeZone,
            );
    }

    return TaskCreateInput(
      title: trimmedTitle,
      creationId: creationId,
      notes: notes.trim().isEmpty ? null : notes,
      dueUtc: dueDate == null ? null : DateTime.tryParse(dueDate!),
      categories: categories,
      fields: fields,
      locationChange: capabilities.supportsLocation
          ? locationChange
          : const LocationChange.unchanged(),
    );
  }

  TaskDetailsDraft copyWith({
    String? taskId,
    TaskEntity? observedTask,
    LocationChange? locationChange,
    String? taskListId,
    String? title,
    String? notes,
    Object? dueDate = _unchanged,
    Object? microsoftDueTime = _unchanged,
    String? microsoftDueTimeZone,
    Object? microsoftStartDate = _unchanged,
    Object? microsoftStartTime = _unchanged,
    String? microsoftStartTimeZone,
    bool? microsoftReminderEnabled,
    Object? microsoftReminderDate = _unchanged,
    Object? microsoftReminderTime = _unchanged,
    String? microsoftReminderTimeZone,
    Object? recurrenceJson = _unchanged,
    ({BusyProvider provider, RecurrenceRule rule})? creationRecurrence,
    String? importance,
    List<String>? categories,
    int? icalPriority,
    int? percentComplete,
    Object? taskStatus = _unchanged,
    Object? completedDate = _unchanged,
    Object? completedTime = _unchanged,
    String? location,
    String? taskUrl,
    List<DavRawPropertyValue>? attachments,
    String? attachmentsBaseline,
    DavTaskAssignmentDraft? assignment,
    DavParticipantsDraft? participants,
    String? classification,
    bool? pinned,
    bool? hideSubtasks,
    bool? hideCompletedSubtasks,
    List<IcalTaskAlarm>? alarms,
  }) {
    return TaskDetailsDraft(
      taskListId: taskListId ?? this.taskListId,
      taskId: taskId ?? this.taskId,
      observedTask: observedTask ?? this.observedTask,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      dueDate: dueDate == _unchanged ? this.dueDate : dueDate as String?,
      microsoftDueTime: microsoftDueTime == _unchanged
          ? this.microsoftDueTime
          : microsoftDueTime as String?,
      microsoftDueTimeZone: microsoftDueTimeZone ?? this.microsoftDueTimeZone,
      microsoftStartDate: microsoftStartDate == _unchanged
          ? this.microsoftStartDate
          : microsoftStartDate as String?,
      microsoftStartTime: microsoftStartTime == _unchanged
          ? this.microsoftStartTime
          : microsoftStartTime as String?,
      microsoftStartTimeZone:
          microsoftStartTimeZone ?? this.microsoftStartTimeZone,
      microsoftReminderEnabled:
          microsoftReminderEnabled ?? this.microsoftReminderEnabled,
      microsoftReminderDate: microsoftReminderDate == _unchanged
          ? this.microsoftReminderDate
          : microsoftReminderDate as String?,
      microsoftReminderTime: microsoftReminderTime == _unchanged
          ? this.microsoftReminderTime
          : microsoftReminderTime as String?,
      microsoftReminderTimeZone:
          microsoftReminderTimeZone ?? this.microsoftReminderTimeZone,
      recurrenceJson: recurrenceJson == _unchanged
          ? this.recurrenceJson
          : recurrenceJson as String?,
      creationRecurrence: creationRecurrence ?? this.creationRecurrence,
      importance: importance ?? this.importance,
      categories: categories ?? this.categories,
      icalPriority: icalPriority ?? this.icalPriority,
      percentComplete: percentComplete ?? this.percentComplete,
      taskStatus: taskStatus == _unchanged
          ? this.taskStatus
          : taskStatus as String?,
      completedDate: completedDate == _unchanged
          ? this.completedDate
          : completedDate as String?,
      completedTime: completedTime == _unchanged
          ? this.completedTime
          : completedTime as String?,
      location: location ?? this.location,
      originalLocation: originalLocation,
      locationPoint: locationPoint,
      locationChange:
          locationChange ??
          (location == null
              ? this.locationChange
              : location != originalLocation
              ? const LocationChange.clear()
              : const LocationChange.unchanged()),
      taskUrl: taskUrl ?? this.taskUrl,
      attachments: attachments ?? this.attachments,
      attachmentsBaseline: attachmentsBaseline ?? this.attachmentsBaseline,
      assignment: assignment ?? this.assignment,
      participants: participants ?? this.participants,
      classification: classification ?? this.classification,
      pinned: pinned ?? this.pinned,
      hideSubtasks: hideSubtasks ?? this.hideSubtasks,
      hideCompletedSubtasks:
          hideCompletedSubtasks ?? this.hideCompletedSubtasks,
      alarms: List.unmodifiable(alarms ?? this.alarms),
    );
  }
}

const _unchanged = Object();

DateTime _dateOnlyValue(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);

DateTime? _taskScheduleInstant(DateTime date, String time, String? timeZoneId) {
  final parts = time.split(':');
  if (parts.length < 2) {
    return null;
  }
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  final second = parts.length > 2 ? int.tryParse(parts[2]) ?? 0 : 0;
  if (hour == null ||
      minute == null ||
      hour < 0 ||
      hour > 23 ||
      minute < 0 ||
      minute > 59 ||
      second < 0 ||
      second > 59) {
    return null;
  }
  try {
    return providerWallTimeToInstant(
      providerCivilDateTime(
        DateTime.utc(date.year, date.month, date.day, hour, minute, second),
      ),
      timeZoneId,
    );
  } on UnsupportedError {
    return null;
  }
}

final class _EditableProviderDateTime {
  const _EditableProviderDateTime({
    required this.date,
    required this.time,
    required this.timeZone,
  });

  final String? date;
  final String? time;
  final String timeZone;
}

_EditableProviderDateTime _editableProviderDateTime(
  String? value,
  String? providerTimeZone,
  String localTimeZone,
) {
  final editorTimeZone = _editorTimeZone(
    value,
    providerTimeZone,
    localTimeZone,
  );
  if (value == null || value.isEmpty) {
    return _EditableProviderDateTime(
      date: null,
      time: null,
      timeZone: editorTimeZone,
    );
  }
  if (!value.contains('T')) {
    return _EditableProviderDateTime(
      date: _datePart(value),
      time: null,
      timeZone: editorTimeZone,
    );
  }
  final DateTime? wall;
  if (providerDateTimeIsInstant(value, providerTimeZone)) {
    final instant = providerDateTimeAsUtcInstant(value, providerTimeZone);
    wall = instant == null
        ? null
        : providerInstantInTimeZone(instant, editorTimeZone);
  } else {
    wall = providerDateTimeAsCivilTime(value, providerTimeZone);
  }
  if (wall == null) {
    return _EditableProviderDateTime(
      date: _datePart(value),
      time: _timePart(value),
      timeZone: editorTimeZone,
    );
  }
  return _EditableProviderDateTime(
    date:
        '${wall.year.toString().padLeft(4, '0')}-'
        '${wall.month.toString().padLeft(2, '0')}-'
        '${wall.day.toString().padLeft(2, '0')}',
    time:
        '${wall.hour.toString().padLeft(2, '0')}:'
        '${wall.minute.toString().padLeft(2, '0')}',
    timeZone: editorTimeZone,
  );
}

void _putDateTimePatch(
  Map<String, Object?> fields, {
  required _EditableProviderDateTime original,
  required String? date,
  required String? time,
  required String timeZone,
  required String dateTimeField,
  required String timeZoneField,
}) {
  final changed =
      date != original.date ||
      time != original.time ||
      timeZone != original.timeZone;
  if (!changed) {
    return;
  }

  if ((date == null || date.isEmpty) && (time == null || time.isEmpty)) {
    fields[dateTimeField] = null;
  } else {
    fields[dateTimeField] = _graphDateTime(
      date ?? _todayDateOnly(),
      time,
      timeZone,
    );
  }
  fields[timeZoneField] = timeZone;
}

String? _dateOnly(String? value) {
  if (value == null || value.length < 10) {
    return null;
  }
  return value.substring(0, 10);
}

String? _datePart(String? value) {
  if (value == null || value.length < 10) {
    return null;
  }
  return value.substring(0, 10);
}

String? _timePart(String? value) {
  if (value == null || value.isEmpty) {
    return null;
  }
  final separatorIndex = value.indexOf('T');
  if (separatorIndex < 0 || separatorIndex + 1 >= value.length) {
    return null;
  }
  final time = value.substring(separatorIndex + 1);
  if (time.length < 5) {
    return null;
  }
  return time.substring(0, 5);
}

String _editorTimeZone(
  String? value,
  String? providerTimeZone,
  String localTimeZone,
) {
  if (providerDateTimeIsInstant(value, providerTimeZone)) {
    return localTimeZone;
  }
  return providerTimeZone ?? localTimeZone;
}

Map<String, Object?> _graphDateTime(
  String date,
  String? time,
  String timeZone,
) {
  return {
    'dateTime': time == null ? date : '${date}T${_timeForGraph(time)}',
    'timeZone': timeZone,
  };
}

String _timeForGraph(String time) {
  if (time.length == 5) {
    return '$time:00';
  }
  return time.length >= 8 ? time.substring(0, 8) : time;
}

String _todayDateOnly() {
  return encodeGoogleDateOnly(DateTime.now());
}

String _currentTimeString() {
  final now = DateTime.now();
  return '${now.hour.toString().padLeft(2, '0')}:'
      '${now.minute.toString().padLeft(2, '0')}:00';
}

String _importanceValue(String? value) {
  return switch (value) {
    'low' || 'high' => value!,
    _ => 'normal',
  };
}

List<String> _categories(String? categoriesJson) {
  if (categoriesJson == null || categoriesJson.isEmpty) {
    return const [];
  }
  try {
    final decoded = jsonDecode(categoriesJson);
    if (decoded is List) {
      return decoded.map((item) => item.toString()).toList();
    }
  } on FormatException {
    return const [];
  }
  return const [];
}

bool _sameStrings(List<String> left, List<String> right) {
  if (left.length != right.length) {
    return false;
  }
  for (var index = 0; index < left.length; index += 1) {
    if (left[index] != right[index]) {
      return false;
    }
  }
  return true;
}

bool _sameAlarms(List<IcalTaskAlarm> left, List<IcalTaskAlarm> right) {
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index += 1) {
    if (left[index] != right[index]) return false;
  }
  return true;
}

String? _icalStatus(String? value) => switch (value?.toUpperCase()) {
  'NEEDS-ACTION' ||
  'IN-PROCESS' ||
  'COMPLETED' ||
  'CANCELLED' => value!.toUpperCase(),
  _ => null,
};

String _classificationValue(String? value) => switch (value?.toUpperCase()) {
  'PRIVATE' || 'CONFIDENTIAL' => value!.toUpperCase(),
  _ => 'PUBLIC',
};

String? _localDatePart(String? value) {
  final parsed = DateTime.tryParse(value ?? '');
  if (parsed == null) return null;
  final local = parsed.toLocal();
  return '${local.year.toString().padLeft(4, '0')}-'
      '${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')}';
}

String? _localTimePart(String? value) {
  final parsed = DateTime.tryParse(value ?? '');
  if (parsed == null) return null;
  final local = parsed.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
}

String? _completedUtc(String? date, String? time) {
  if (date == null || date.isEmpty) return null;
  final parsed = DateTime.tryParse('${date}T${time ?? '00:00'}:00');
  return parsed?.toUtc().toIso8601String();
}

bool _sameInstant(String? left, String? right) {
  if (left == null || right == null) return left == right;
  final leftValue = DateTime.tryParse(left);
  final rightValue = DateTime.tryParse(right);
  if (leftValue == null || rightValue == null) return left == right;
  return leftValue.toUtc() == rightValue.toUtc();
}
