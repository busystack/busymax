import '../../dav/dav_errors.dart';
import '../../dav/mutation/dav_mutation_patch.dart';
import '../../features/attachments/presentation/dav_attachments_section.dart';
import '../../journal/presentation/journal_desktop_files.dart';
import 'windows_journal_page.dart';

import 'dart:async';

import 'windows_time_picker.dart';

import 'package:busymax/src/l10n/time_format_scope.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../app/app_bootstrap.dart';
import '../../dav/ical/ical_task_alarm.dart';
import '../../features/recurrence/domain/event_recurrence_codec.dart';
import '../../features/recurrence/domain/recurrence_rule.dart';
import '../../features/task_lists/data/task_lists_repository.dart';
import '../../features/tasks/domain/task_capabilities.dart';
import '../../providers/busy_provider.dart';
import '../common/busymax_glyph.dart';
import '../common/editor_state_builder.dart';
import 'windows_busymax_glyphs.dart';
import 'windows_editor_fields.dart';
import 'windows_recurrence_dialog.dart';
import '../../dav/ical/ical_people.dart';
import '../../features/people/presentation/dav_item_participants_editor.dart';
import '../../features/tasks/domain/dav_task_assignment_draft.dart';
import '../../features/tasks/presentation/dav_task_assignment_editor.dart';
import '../../features/tasks/presentation/task_details_draft.dart';
import 'windows_time_zone_dialog.dart';

class WindowsTaskEditorResult {
  const WindowsTaskEditorResult({
    required this.accountId,
    required this.taskListId,
    required this.taskId,
  });

  final String accountId;
  final String taskListId;
  final String taskId;
}

Future<WindowsTaskEditorResult?> showWindowsTaskEditorDialog(
  BuildContext context,
  WidgetRef ref, {
  String? initialAccountId,
  String? initialTaskListId,
  DateTime? initialDate,
}) async {
  final accounts = await ref
      .read(accountsRepositoryProvider)
      .watchAccounts()
      .first;
  final accountsById = {for (final account in accounts) account.id: account};
  final capabilities = <String, TaskCollectionCapabilities>{};
  final lists = <TaskListEntity>[];
  for (final account in accounts.where((account) => account.isTaskCapable)) {
    final accountLists = await ref
        .read(taskListsRepositoryForAccountProvider(account.id))
        .listTaskLists();
    for (final list in accountLists) {
      if (list.pendingDelete) continue;
      final value = account.provider.isDav
          ? await ref.read(
                  davTaskCollectionCapabilitiesProvider((
                    accountId: account.id,
                    taskListId: list.id,
                  )).future,
                ) ??
                noTaskCollectionCapabilities
          : adapterDefaultTaskCapabilities(account.provider);
      if (value.canCreateTasks) {
        lists.add(list);
        capabilities['${list.accountId}/${list.id}'] = value;
      }
    }
  }
  if (!context.mounted) return null;
  if (lists.isEmpty) {
    await showDialog<void>(
      context: context,
      builder: (context) => ContentDialog(
        title: Text(AppLocalizations.of(context).newTask),
        content: Text(AppLocalizations.of(context).noTaskListsSynced),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).close),
          ),
        ],
      ),
    );
    return null;
  }

  final title = TextEditingController();
  final notes = TextEditingController();
  final location = TextEditingController();
  final attachmentsKey = GlobalKey<CalDavAttachmentsSectionState>();
  DavTaskAssignmentDraft? assignment;
  DavParticipantsDraft? participants;
  List<DavRawPropertyValue>? attachments;
  DavPendingAttachmentLink? pendingAttachmentLink;
  final taskUrl = TextEditingController();
  final categories = TextEditingController();
  final settings = ref.read(appSettingsControllerProvider);
  var selectedList = lists.firstWhere(
    (list) =>
        (initialAccountId == null || list.accountId == initialAccountId) &&
        (initialTaskListId == null || list.id == initialTaskListId),
    orElse: () =>
        preferredCreationDestination(
          lists,
          selected: settings.defaultTaskList,
          lastUsed: settings.lastUsedTaskList,
          destinationOf: (list) =>
              CreationDestination(accountId: list.accountId, id: list.id),
        ) ??
        lists.first,
  );
  var selectedTimeZone = ref.read(localTimeZoneProvider);
  DateTime? due = initialDate == null
      ? null
      : DateTime(initialDate.year, initialDate.month, initialDate.day);
  final initialDue = due;
  DateTime? start;
  var scheduledAllDay = true;
  DateTime? reminder;
  var alarms = <IcalTaskAlarm>[];
  var recurrence = const RecurrenceRule.none();
  var importance = 'normal';
  var status = '';
  var priority = 0;
  var progress = 0;
  var classification = 'PUBLIC';
  var pinned = false;
  var hideSubtasks = false;
  var hideCompletedSubtasks = false;
  var saving = false;
  WindowsTaskEditorResult? result;
  var allowPop = false;
  String? error;
  final initialListId = selectedList.id;
  final originalAccountId = selectedList.accountId;
  final initialTimeZone = selectedTimeZone;
  TaskDetailsDraft currentDraft() =>
      TaskDetailsDraft.forCreation(
        taskListId: selectedList.id,
        provider: accountsById[selectedList.accountId]!.provider,
        timeZone: selectedTimeZone,
        title: title.text,
        notes: notes.text,
        due: due,
        start: start,
        reminder: reminder,
        alarms: alarms,
        scheduledAllDay: scheduledAllDay,
        recurrence: recurrence,
        importance: importance,
        status: status,
        priority: priority,
        progress: progress,
        location: location.text,
        taskUrl: taskUrl.text,
        classification: classification,
        pinned: pinned,
        hideSubtasks: hideSubtasks,
        hideCompletedSubtasks: hideCompletedSubtasks,
        categories: _categories(categories.text),
      ).copyWith(
        attachments: attachments,
        assignment: assignment,
        participants: participants,
      );
  bool hasPendingEdits() =>
      selectedList.id != initialListId ||
      selectedList.accountId != originalAccountId ||
      selectedTimeZone != initialTimeZone ||
      title.text.isNotEmpty ||
      notes.text.isNotEmpty ||
      location.text.isNotEmpty ||
      taskUrl.text.isNotEmpty ||
      attachments != null ||
      assignment != null ||
      participants != null ||
      (pendingAttachmentLink?.text.isNotEmpty ?? false) ||
      categories.text.isNotEmpty ||
      due != initialDue ||
      start != null ||
      !scheduledAllDay ||
      reminder != null ||
      alarms.isNotEmpty ||
      recurrence.repeats ||
      importance != 'normal' ||
      status.isNotEmpty ||
      priority != 0 ||
      progress != 0 ||
      classification != 'PUBLIC' ||
      pinned ||
      hideSubtasks ||
      hideCompletedSubtasks;

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => EditorStateBuilder(
      textControllers: [title, notes, location, taskUrl, categories],
      builder: (context, setState) {
        final l10n = AppLocalizations.of(context);
        final capability =
            capabilities['${selectedList.accountId}/${selectedList.id}'] ??
            noTaskCollectionCapabilities;
        final provider =
            accountsById[selectedList.accountId]?.provider ??
            BusyProvider.google;
        final draft = currentDraft();
        final validUrl = draft.hasValidTaskUrlFor(capability);
        final validSchedule =
            draft.scheduleIssueFor(capability) == TaskScheduleIssue.none;
        final recurrenceIssue = draft.recurrenceIssueFor(capability);
        void closeDialog() {
          setState(() => allowPop = true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (dialogContext.mounted) Navigator.pop(dialogContext);
          });
        }

        return PopScope<void>(
          canPop: allowPop || (!saving && !hasPendingEdits()),
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop || saving || allowPop) return;
            if (await _confirmDiscardNewTaskChanges(context) &&
                context.mounted) {
              closeDialog();
            }
          },
          child: ContentDialog(
            title: Text(l10n.newTask),
            constraints: const BoxConstraints(maxWidth: 620, maxHeight: 760),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  windowsEditorTitleField(
                    l10n.title,
                    title,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  InfoLabel(
                    label: l10n.taskLists,
                    child: ComboBox<TaskListEntity>(
                      isExpanded: true,
                      value: selectedList,
                      items: [
                        for (final list in lists)
                          ComboBoxItem(
                            value: list,
                            child: Text(
                              '${accountsById[list.accountId]?.selectorLabel ?? list.accountId} · ${list.title}',
                            ),
                          ),
                      ],
                      onChanged: saving
                          ? null
                          : (list) {
                              if (list != null) {
                                setState(() {
                                  selectedList = list;
                                });
                              }
                            },
                    ),
                  ),
                  if (recurrenceIssue != TaskRecurrenceIssue.none) ...[
                    const SizedBox(height: 12),
                    InfoBar(
                      title: Text(
                        recurrenceIssue == TaskRecurrenceIssue.missingDate
                            ? l10n.taskRecurrenceRequiresDate
                            : l10n.taskRecurrenceDestinationUnsupported,
                      ),
                      severity: InfoBarSeverity.warning,
                      action: Button(
                        onPressed: saving
                            ? null
                            : () async {
                                final value = await showWindowsRecurrenceDialog(
                                  context,
                                  initial: recurrence,
                                  baseDate: start ?? due ?? DateTime.now(),
                                  allDay: scheduledAllDay,
                                  timeZone: selectedTimeZone,
                                  providerLabel: provider.displayName,
                                  limits: EventRecurrenceCodec.limitsFor(
                                    provider,
                                  ),
                                );
                                if (value != null && context.mounted) {
                                  setState(() => recurrence = value);
                                }
                              },
                        child: Text(l10n.repeat),
                      ),
                    ),
                  ],
                  if (capability.supportsDueDate) ...[
                    const SizedBox(height: 12),
                    _DateTimeField(
                      label: l10n.dueDate,
                      value: due,
                      showTime: capability.supportsDueTime && !scheduledAllDay,
                      enabled: !saving,
                      onChanged: (value) => setState(() => due = value),
                    ),
                  ],
                  if (capability.supportsStartDateTime) ...[
                    const SizedBox(height: 12),
                    _DateTimeField(
                      label: l10n.startDateTime,
                      value: start,
                      showTime: !scheduledAllDay,
                      enabled: !saving,
                      onChanged: (value) => setState(() => start = value),
                    ),
                  ],
                  if ((due != null || start != null) &&
                      (capability.supportsDueTime ||
                          capability.supportsStartDateTime)) ...[
                    const SizedBox(height: 8),
                    ToggleSwitch(
                      checked: scheduledAllDay,
                      onChanged: saving
                          ? null
                          : (value) => setState(() => scheduledAllDay = value),
                      content: Text(l10n.allDay),
                    ),
                  ],
                  if (capability.supportsDueTime ||
                      capability.supportsStartDateTime ||
                      capability.supportsReminderDateTime) ...[
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: l10n.selectTimeZone,
                      child: Button(
                        onPressed: saving
                            ? null
                            : () async {
                                final value = await showWindowsTimeZoneDialog(
                                  context,
                                  selectedTimeZone: selectedTimeZone,
                                );
                                if (value != null) {
                                  setState(() => selectedTimeZone = value);
                                }
                              },
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(selectedTimeZone),
                        ),
                      ),
                    ),
                  ],
                  if (!validSchedule) ...[
                    const SizedBox(height: 12),
                    InfoBar(
                      title: Text(l10n.taskDueBeforeStart),
                      severity: InfoBarSeverity.warning,
                    ),
                  ],
                  const SizedBox(height: 12),
                  windowsEditorDescriptionField(l10n.notes, notes),
                  if (capability.supportsReminderDateTime ||
                      capability.supportsRecurrence) ...[
                    const SizedBox(height: 12),
                    Expander(
                      key: const ValueKey('task-reminders-recurrence'),
                      header: Text('${l10n.reminderGroup} · ${l10n.repeat}'),
                      initiallyExpanded: false,
                      content: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (capability.supportsReminderDateTime &&
                              !capability.supportsMultipleReminders) ...[
                            const SizedBox(height: 12),
                            ToggleSwitch(
                              checked: reminder != null,
                              onChanged: saving
                                  ? null
                                  : (enabled) => setState(
                                      () => reminder = enabled
                                          ? TaskDetailsDraft.newReminderDefault(
                                              dueDate: due
                                                  ?.toIso8601String()
                                                  .substring(0, 10),
                                              timeZone: selectedTimeZone,
                                              now: DateTime.now(),
                                            )
                                          : null,
                                    ),
                              content: Text(l10n.reminder),
                            ),
                            if (reminder != null) ...[
                              const SizedBox(height: 8),
                              _DateTimeField(
                                label: l10n.reminderTime,
                                value: reminder,
                                showTime: true,
                                enabled: !saving,
                                onChanged: (value) =>
                                    setState(() => reminder = value),
                              ),
                            ],
                          ],
                          if (capability.supportsMultipleReminders) ...[
                            const SizedBox(height: 12),
                            InfoLabel(
                              label: l10n.reminder,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (
                                    var index = 0;
                                    index < alarms.length;
                                    index += 1
                                  )
                                    ListTile(
                                      title: Text(
                                        _newTaskAlarmLabel(
                                          context,
                                          alarms[index],
                                        ),
                                      ),
                                      onPressed: saving
                                          ? null
                                          : () async {
                                              final value =
                                                  await _showTaskReminderDialog(
                                                    context,
                                                    initial: alarms[index]
                                                        .absoluteUtc!
                                                        .toLocal(),
                                                  );
                                              if (value != null) {
                                                setState(() {
                                                  alarms[index] = alarms[index]
                                                      .withAbsoluteTrigger(
                                                        value.toUtc(),
                                                      );
                                                });
                                              }
                                            },
                                      trailing: IconButton(
                                        icon: Icon(
                                          windowsBusyMaxGlyph(
                                            BusyMaxGlyph.delete,
                                          ),
                                        ),
                                        onPressed: saving
                                            ? null
                                            : () => setState(
                                                () => alarms.removeAt(index),
                                              ),
                                      ),
                                    ),
                                  Button(
                                    onPressed: saving
                                        ? null
                                        : () async {
                                            final value =
                                                await _showTaskReminderDialog(
                                                  context,
                                                  initial: DateTime.now().add(
                                                    const Duration(minutes: 10),
                                                  ),
                                                );
                                            if (value != null) {
                                              setState(() {
                                                alarms = [
                                                  ...alarms,
                                                  IcalTaskAlarm.displayAbsolute(
                                                    value.toUtc(),
                                                  ),
                                                ];
                                              });
                                            }
                                          },
                                    child: Text(l10n.addReminder),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (capability.supportsRecurrence &&
                              (due != null || start != null)) ...[
                            const SizedBox(height: 12),
                            InfoLabel(
                              label: l10n.repeat,
                              child: capability.supportsAdvancedRecurrence
                                  ? Button(
                                      onPressed: saving
                                          ? null
                                          : () async {
                                              final value =
                                                  await showWindowsRecurrenceDialog(
                                                    context,
                                                    initial: recurrence,
                                                    baseDate: start ?? due!,
                                                    allDay: scheduledAllDay,
                                                    timeZone: selectedTimeZone,
                                                    providerLabel:
                                                        provider.displayName,
                                                    limits: RecurrenceRuleLimits
                                                        .rfc5545,
                                                  );
                                              if (value != null) {
                                                setState(
                                                  () => recurrence = value,
                                                );
                                              }
                                            },
                                      child: Align(
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        child: Text(
                                          _recurrenceLabel(
                                            l10n,
                                            recurrence.frequency,
                                          ),
                                        ),
                                      ),
                                    )
                                  : ComboBox<RecurrenceFrequency>(
                                      isExpanded: true,
                                      value: recurrence.frequency,
                                      items: [
                                        for (final frequency
                                            in RecurrenceFrequency.values)
                                          ComboBoxItem(
                                            value: frequency,
                                            child: Text(
                                              _recurrenceLabel(l10n, frequency),
                                            ),
                                          ),
                                      ],
                                      onChanged: saving
                                          ? null
                                          : (frequency) {
                                              if (frequency != null) {
                                                setState(
                                                  () => recurrence =
                                                      _simpleRecurrenceRule(
                                                        frequency,
                                                        start ?? due!,
                                                      ),
                                                );
                                              }
                                            },
                                    ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (capability.supportsUrl) ...[
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: l10n.taskUrl,
                      child: TextBox(
                        controller: taskUrl,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    if (!validUrl)
                      InfoBar(
                        title: Text(l10n.invalidTaskUrl),
                        severity: InfoBarSeverity.warning,
                      ),
                  ],
                  if (selectedList.davCollectionId != null)
                    DavTaskAssignmentEditor(
                      key: ValueKey((selectedList.accountId, selectedList.id)),
                      accountId: selectedList.accountId,
                      listId: selectedList.id,
                      taskId: null,
                      layout: const WindowsJournalControls(),
                      draft: assignment,
                      onChanged: !saving && capability.canCreateTasks
                          ? (value) => setState(() => assignment = value)
                          : null,
                    ),
                  if (selectedList.davCollectionId != null)
                    DavTaskParticipantsEditor(
                      target: (
                        accountId: selectedList.accountId,
                        taskListId: selectedList.id,
                        taskId: null,
                      ),
                      controls: const WindowsJournalControls(),
                      layout: const WindowsJournalControls(),
                      draft: participants,
                      onChanged: !saving && capability.canCreateTasks
                          ? (value) => setState(() => participants = value)
                          : null,
                    ),
                  if (capability.supportsUrl)
                    DavItemAttachmentsEditor(
                      sectionKey: attachmentsKey,
                      properties:
                          attachments
                              ?.map((value) => value.toProperty('ATTACH'))
                              .toList() ??
                          const [],
                      layout: const WindowsJournalControls(),
                      controls: const WindowsJournalControls(),
                      files: journalDesktopFiles,
                      pendingLink: pendingAttachmentLink,
                      onPendingLinkChanged: (pending) =>
                          setState(() => pendingAttachmentLink = pending),
                      onChanged: !saving && capability.canCreateTasks
                          ? (properties) => setState(() {
                              attachments = properties
                                  .map(DavRawPropertyValue.fromProperty)
                                  .toList();
                            })
                          : null,
                    ),
                  if (capability.supportsProgressDetails ||
                      capability.supportsOrganizationDetails) ...[
                    const SizedBox(height: 12),
                    Expander(
                      key: const ValueKey('task-secondary-properties'),
                      header: Text(
                        capability.supportsProgressDetails
                            ? '${l10n.statusSection} · ${l10n.organizationSection}'
                            : l10n.organizationSection,
                      ),
                      initiallyExpanded: false,
                      content: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (capability.supportsImportance &&
                              !capability.supportsIcalPriority) ...[
                            const SizedBox(height: 12),
                            _StringCombo(
                              label: l10n.importance,
                              value: importance,
                              values: {
                                'low': l10n.importanceLow,
                                'normal': l10n.importanceNormal,
                                'high': l10n.importanceHigh,
                              },
                              enabled: !saving,
                              onChanged: (value) =>
                                  setState(() => importance = value),
                            ),
                          ],
                          if (capability.supportsCategories) ...[
                            const SizedBox(height: 12),
                            InfoLabel(
                              label: l10n.categories,
                              child: TextBox(controller: categories),
                            ),
                          ],
                          if (capability.supportsTaskStatus) ...[
                            const SizedBox(height: 12),
                            _StringCombo(
                              label: l10n.taskStatus,
                              value: status,
                              values: {
                                '': l10n.taskStatusNone,
                                'NEEDS-ACTION': l10n.taskStatusNeedsAction,
                                'IN-PROCESS': l10n.taskStatusInProcess,
                                'COMPLETED': l10n.taskStatusCompleted,
                                'CANCELLED': l10n.taskStatusCancelled,
                              },
                              enabled: !saving,
                              onChanged: (value) =>
                                  setState(() => status = value),
                            ),
                          ],
                          if (capability.supportsPercentComplete) ...[
                            const SizedBox(height: 12),
                            Text(l10n.completionPercent(progress)),
                            Slider(
                              value: progress.toDouble(),
                              max: 100,
                              divisions: 100,
                              onChanged: saving
                                  ? null
                                  : (value) => setState(
                                      () => progress = value.round(),
                                    ),
                            ),
                          ],
                          if (capability.supportsIcalPriority) ...[
                            const SizedBox(height: 12),
                            Text(_priorityLabel(l10n, priority)),
                            Slider(
                              value: priority.toDouble(),
                              max: 9,
                              divisions: 9,
                              onChanged: saving
                                  ? null
                                  : (value) => setState(
                                      () => priority = value.round(),
                                    ),
                            ),
                          ],
                          if (capability.supportsLocation) ...[
                            const SizedBox(height: 12),
                            InfoLabel(
                              label: l10n.location,
                              child: TextBox(
                                key: const ValueKey(
                                  'windows-new-task-location-field',
                                ),
                                controller: location,
                                enabled: !saving,
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                          ],
                          if (capability.supportsClassification) ...[
                            const SizedBox(height: 12),
                            _StringCombo(
                              label: l10n.classification,
                              value: classification,
                              values: {
                                'PUBLIC': l10n.classificationPublic,
                                'CONFIDENTIAL': l10n.classificationConfidential,
                                'PRIVATE': l10n.classificationPrivate,
                              },
                              enabled: !saving,
                              onChanged: (value) =>
                                  setState(() => classification = value),
                            ),
                          ],
                          if (capability.supportsPinning) ...[
                            const SizedBox(height: 12),
                            ToggleSwitch(
                              checked: pinned,
                              onChanged: saving
                                  ? null
                                  : (value) => setState(() => pinned = value),
                              content: Text(l10n.pinTask),
                            ),
                          ],
                          if (capability.supportsSubtaskVisibility) ...[
                            const SizedBox(height: 8),
                            ToggleSwitch(
                              checked: hideSubtasks,
                              onChanged: saving
                                  ? null
                                  : (value) =>
                                        setState(() => hideSubtasks = value),
                              content: Text(l10n.hideSubtasks),
                            ),
                            const SizedBox(height: 8),
                            ToggleSwitch(
                              checked: hideCompletedSubtasks,
                              onChanged: saving
                                  ? null
                                  : (value) => setState(
                                      () => hideCompletedSubtasks = value,
                                    ),
                              content: Text(l10n.hideClosedSubtasks),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    InfoBar(
                      title: Text(error!),
                      severity: InfoBarSeverity.error,
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              Button(
                onPressed: saving
                    ? null
                    : () async {
                        if (hasPendingEdits() &&
                            !await _confirmDiscardNewTaskChanges(context)) {
                          return;
                        }
                        closeDialog();
                      },
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed:
                    saving ||
                        title.text.trim().isEmpty ||
                        !validUrl ||
                        !validSchedule ||
                        recurrenceIssue != TaskRecurrenceIssue.none
                    ? null
                    : () async {
                        if (currentDraft().hasNewPastReminder(
                          capabilities: capability,
                          localTimeZone: selectedTimeZone,
                          now: DateTime.now(),
                        )) {
                          setState(() => error = l10n.reminderTimeInPast);
                          return;
                        }
                        if (attachmentsKey.currentState?.finishLink() ==
                            false) {
                          return;
                        }
                        setState(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          final taskId = await ref
                              .read(
                                tasksRepositoryForAccountProvider(
                                  selectedList.accountId,
                                ),
                              )
                              .createTask(
                                selectedList.id,
                                currentDraft().toCreateInput(
                                  capability,
                                  localTimeZone: selectedTimeZone,
                                ),
                              );
                          unawaited(
                            ref
                                .read(appSettingsControllerProvider.notifier)
                                .rememberTaskList(
                                  CreationDestination(
                                    accountId: selectedList.accountId,
                                    id: selectedList.id,
                                  ),
                                ),
                          );
                          result = WindowsTaskEditorResult(
                            accountId: selectedList.accountId,
                            taskListId: selectedList.id,
                            taskId: taskId,
                          );
                          closeDialog();
                        } on Object catch (failure) {
                          setState(() {
                            saving = false;
                            error =
                                failure is DavException &&
                                    failure.kind ==
                                        DavErrorKind.maximumResourceSize
                                ? failure.safeMessage
                                : l10n.operationFailed;
                          });
                        }
                      },
                child: saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: ProgressRing(),
                      )
                    : Text(l10n.create),
              ),
            ],
          ),
        );
      },
    ),
  );
  title.dispose();
  notes.dispose();
  location.dispose();
  taskUrl.dispose();
  categories.dispose();
  return result;
}

class _DateTimeField extends StatelessWidget {
  const _DateTimeField({
    required this.label,
    required this.value,
    required this.showTime,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final DateTime? value;
  final bool showTime;
  final bool enabled;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) => InfoLabel(
    label: label,
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        DatePicker(
          selected: value,
          onChanged: enabled
              ? (date) => onChanged(
                  DateTime(
                    date.year,
                    date.month,
                    date.day,
                    value?.hour ?? 9,
                    value?.minute ?? 0,
                  ),
                )
              : null,
        ),
        if (showTime && value != null)
          WindowsTimePicker(
            selected: value,
            onChanged: enabled
                ? (time) => onChanged(
                    DateTime(
                      value!.year,
                      value!.month,
                      value!.day,
                      time.hour,
                      time.minute,
                    ),
                  )
                : null,
          ),
        if (value != null)
          IconButton(
            icon: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.close)),
            onPressed: enabled ? () => onChanged(null) : null,
          ),
      ],
    ),
  );
}

class _StringCombo extends StatelessWidget {
  const _StringCombo({
    required this.label,
    required this.value,
    required this.values,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final String value;
  final Map<String, String> values;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => InfoLabel(
    label: label,
    child: ComboBox<String>(
      isExpanded: true,
      value: value,
      items: [
        for (final entry in values.entries)
          ComboBoxItem(value: entry.key, child: Text(entry.value)),
      ],
      onChanged: enabled
          ? (value) {
              if (value != null) onChanged(value);
            }
          : null,
    ),
  );
}

String _newTaskAlarmLabel(BuildContext context, IcalTaskAlarm alarm) {
  final l10n = AppLocalizations.of(context);
  final locale = Localizations.localeOf(context).toLanguageTag();
  final local = alarm.absoluteUtc!.toLocal();
  return l10n.dateTimeDisplay(
    DateFormat.yMMMd(locale).format(local),
    BusyMaxTimeFormatScope.of(context).format(local),
  );
}

Future<DateTime?> _showTaskReminderDialog(
  BuildContext context, {
  required DateTime initial,
}) {
  var value = initial;
  String? error;
  return showDialog<DateTime>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => ContentDialog(
        title: Text(AppLocalizations.of(context).reminderTime),
        content: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (error != null)
              InfoBar(title: Text(error!), severity: InfoBarSeverity.warning),
            DatePicker(
              selected: value,
              onChanged: (date) => setState(() {
                value = DateTime(
                  date.year,
                  date.month,
                  date.day,
                  value.hour,
                  value.minute,
                );
              }),
            ),
            WindowsTimePicker(
              selected: value,
              onChanged: (time) => setState(() {
                value = DateTime(
                  value.year,
                  value.month,
                  value.day,
                  time.hour,
                  time.minute,
                );
              }),
            ),
          ],
        ),
        actions: [
          Button(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () {
              final now = DateTime.now();
              final minute = DateTime(
                now.year,
                now.month,
                now.day,
                now.hour,
                now.minute,
              );
              if (value.isBefore(minute) && value != initial) {
                setState(
                  () => error = AppLocalizations.of(context).reminderTimeInPast,
                );
              } else {
                Navigator.pop(dialogContext, value);
              }
            },
            child: Text(AppLocalizations.of(context).save),
          ),
        ],
      ),
    ),
  );
}

Future<bool> _confirmDiscardNewTaskChanges(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => ContentDialog(
          title: Text(l10n.discardChanges),
          content: Text(l10n.discardChangesConfirmation),
          actions: [
            Button(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(l10n.discardChangesAction),
            ),
          ],
        ),
      ) ??
      false;
}

RecurrenceRule _simpleRecurrenceRule(
  RecurrenceFrequency frequency,
  DateTime baseDate,
) {
  if (frequency == RecurrenceFrequency.none) {
    return const RecurrenceRule.none();
  }
  return RecurrenceRule(
    frequency: frequency,
    interval: 1,
    byDay: frequency == RecurrenceFrequency.weekly
        ? [rfcWeekdays[baseDate.weekday - 1]]
        : const [],
    byMonth: frequency == RecurrenceFrequency.yearly
        ? [baseDate.month]
        : const [],
    byMonthDay:
        frequency == RecurrenceFrequency.monthly ||
            frequency == RecurrenceFrequency.yearly
        ? [baseDate.day]
        : const [],
    bySetPosition: null,
    count: null,
    untilRaw: null,
    recurrenceDates: const [],
    exceptionDates: const [],
    rawRules: const [],
    isSupported: true,
  );
}

String _recurrenceLabel(AppLocalizations l10n, RecurrenceFrequency frequency) =>
    switch (frequency) {
      RecurrenceFrequency.none => l10n.repeatNone,
      RecurrenceFrequency.daily => l10n.repeatDaily,
      RecurrenceFrequency.weekly => l10n.repeatWeekly,
      RecurrenceFrequency.monthly => l10n.repeatMonthly,
      RecurrenceFrequency.yearly => l10n.repeatYearly,
    };

String _priorityLabel(AppLocalizations l10n, int priority) => priority == 0
    ? l10n.priorityNone
    : priority <= 4
    ? l10n.priorityHighValue(priority)
    : priority == 5
    ? l10n.priorityMediumValue(priority)
    : l10n.priorityLowValue(priority);

List<String> _categories(String value) => [
  for (final category in value.split(','))
    if (category.trim().isNotEmpty) category.trim(),
];
