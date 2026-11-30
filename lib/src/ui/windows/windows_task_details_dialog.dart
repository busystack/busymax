import '../../dav/ical/ical_attachments.dart';
import '../../dav/mutation/dav_mutation_patch.dart';
import '../../features/attachments/presentation/dav_attachments_section.dart';
import '../../journal/presentation/journal_desktop_files.dart';
import 'windows_journal_page.dart';
import '../../features/attachments/dav_attachment_providers.dart';
import '../../features/tasks/application/save_task_draft.dart';

import 'package:busymax/src/core/auth/authorization_attempt.dart';

import 'windows_time_picker.dart';

import 'package:busymax/src/l10n/time_format_scope.dart';

import '../../features/tasks/presentation/task_recurrence.dart';

import 'dart:async';
import 'dart:convert';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../app/app_bootstrap.dart';
import '../../dav/ical/ical_task_alarm.dart';
import '../../dav/dav_errors.dart';
import '../../features/tasks/domain/task_capabilities.dart';
import '../../features/tasks/domain/task_mutation_result.dart';
import '../../features/tasks/data/tasks_repository.dart';
import '../../features/tasks/domain/task_source_links.dart';
import '../../dav/ical/ical_people.dart';
import '../../features/people/presentation/dav_item_participants_editor.dart';
import '../../features/people/dav_item_people_providers.dart';
import '../../features/people/presentation/dav_item_people_details.dart';
import '../../features/tasks/domain/dav_task_assignment_draft.dart';
import '../../features/tasks/presentation/dav_task_assignment_editor.dart';
import '../../features/tasks/presentation/task_details_draft.dart';
import '../../core/time/provider_date_time.dart';
import '../../features/schedule/presentation/schedule_item_exporter.dart';
import '../../features/schedule/presentation/schedule_event_details_format.dart';
import '../../features/schedule/presentation/attachment_download.dart';
import '../../features/schedule/application/attachment_upload_coordinator.dart';
import '../../microsoft_todo/api/microsoft_todo_api_client.dart';
import '../../microsoft_todo/api/microsoft_todo_api_models.dart';
import '../../microsoft_calendar/microsoft_calendar_models.dart';
import '../../features/maps/domain/location_result.dart';
import '../../features/maps/application/external_location_launcher.dart';
import '../../features/maps/application/location_destination_resolver.dart';
import '../../features/task_lists/data/task_lists_repository.dart';
import '../../providers/busy_provider.dart';
import '../../schedule/schedule_item.dart';
import '../common/busymax_glyph.dart';
import '../common/editor_state_builder.dart';
import 'windows_busymax_glyphs.dart';
import 'windows_time_zone_dialog.dart';
import 'windows_recurrence_dialog.dart';
import '../../features/recurrence/domain/recurrence_rule.dart';
import '../../features/recurrence/domain/event_recurrence_codec.dart';
import '../../features/recurrence/presentation/recurrence_summary.dart';

Future<bool> showWindowsTaskDetailsDialog(
  BuildContext context,
  WidgetRef ref,
  TaskScheduleItem task, {
  ExternalLocationLauncher externalLocationLauncher =
      const ExternalLocationLauncher(
        platform: _windowsExternalLocationPlatform,
      ),
  TaskMutationCommittedCallback? onTaskMutationStarted,
  TaskMutationCommittedCallback? onTaskMutationCommitted,
  VoidCallback? onTaskMutationFailed,
  DateTime Function()? now,
}) async {
  final clock = now ?? DateTime.now;
  final repository = ref.read(
    tasksRepositoryForAccountProvider(task.accountId),
  );
  final loadedTask = await repository.watchTask(task.sourceId, task.id).first;
  final accounts = await ref
      .read(accountsRepositoryProvider)
      .watchAccounts()
      .first;
  final account = accounts
      .where((value) => value.id == task.accountId)
      .firstOrNull;
  if (loadedTask == null || account == null || !context.mounted) return false;
  var original = loadedTask;
  var capabilities = switch (account.provider) {
    BusyProvider.nextcloud || BusyProvider.caldav =>
      await ref.read(
            davTaskCollectionCapabilitiesProvider((
              accountId: task.accountId,
              taskListId: task.sourceId,
            )).future,
          ) ??
          noTaskCollectionCapabilities,
    BusyProvider.google ||
    BusyProvider.microsoft => adapterDefaultTaskCapabilities(account.provider),
    BusyProvider.appleICloud ||
    BusyProvider.webCal => noTaskCollectionCapabilities,
  };
  if (original.recurrenceIdKey != null &&
      !capabilities.supportsRecurringTaskOccurrenceEditing) {
    capabilities = capabilities.asReadOnly();
  }
  if (original.davObjectId != null && capabilities.canUpdateTasks) {
    try {
      final people = await ref.read(
        davTaskPeopleProvider((
          accountId: original.accountId,
          taskListId: original.taskListId,
          taskId: original.id,
        )).future,
      );
      if (people?.canEditPeople == false) {
        capabilities = capabilities.asReadOnly();
      }
    } on Object {
      capabilities = capabilities.asReadOnly();
    }
  }
  final taskLists = await ref
      .read(taskListsRepositoryForAccountProvider(task.accountId))
      .listTaskLists();
  var hierarchy = capabilities.supportsTaskHierarchy
      ? await repository.watchTaskHierarchy(task.sourceId, task.id).first
      : const TaskHierarchySnapshot(parent: null, subtasks: []);
  if (!context.mounted) return false;
  final localTimeZone = ref.read(localTimeZoneProvider);
  var originalDraft = TaskDetailsDraft.fromTask(original, localTimeZone);
  final savedDestination = capabilities.supportsLocation
      ? await LocationDestinationResolver(
          ref.read(locationResolutionRepositoryProvider),
        ).resolveSaved(
          location: originalDraft.location,
          nativePoint: originalDraft.locationPoint,
          identity: LocationItemIdentity(
            kind: LocationItemKind.task,
            accountId: original.accountId,
            sourceId: original.taskListId,
            itemId: original.id,
          ),
        )
      : null;
  if (!context.mounted) return false;
  final native = account.provider.isDav && original.davCollectionId != null;
  final storedLinks = native
      ? await AsyncValue.guard(
          () => ref.read(
            davTaskItemLinksProvider((
              accountId: original.accountId,
              taskListId: original.taskListId,
              taskId: original.id,
            )).future,
          ),
        )
      : null;
  if (!context.mounted) return false;
  final title = TextEditingController(text: original.title);
  final notes = TextEditingController(text: original.notes);
  final categories = TextEditingController(
    text: originalDraft.categories.join(', '),
  );
  final location = TextEditingController(text: originalDraft.location);
  final attachmentsKey = GlobalKey<CalDavAttachmentsSectionState>();
  DavTaskAssignmentDraft? assignment;
  DavParticipantsDraft? participants;
  List<DavRawPropertyValue>? attachments;
  String? attachmentsBaseline;
  DavPendingAttachmentLink? pendingAttachmentLink;
  final taskUrl = TextEditingController(text: originalDraft.taskUrl);
  final subtaskTitle = TextEditingController();
  var completed = original.status == 'completed';
  bool? checkboxCompletionIntent;
  var selectedTaskListId = original.taskListId;
  var due = _taskDueDateTime(originalDraft);
  var dueHasTime = originalDraft.microsoftDueTime != null;
  var dueTimeZone = originalDraft.microsoftDueTimeZone ?? localTimeZone;
  var start = _taskDateTime(
    originalDraft.microsoftStartDate,
    originalDraft.microsoftStartTime,
  );
  var startHasTime = originalDraft.microsoftStartTime != null;
  var startTimeZone = originalDraft.microsoftStartTimeZone ?? localTimeZone;
  var reminder = _taskDateTime(
    originalDraft.microsoftReminderDate,
    originalDraft.microsoftReminderTime,
  );
  var reminderEnabled = originalDraft.microsoftReminderEnabled;
  var reminderTimeZone =
      originalDraft.microsoftReminderTimeZone ?? localTimeZone;
  var recurrenceType = _recurrenceType(originalDraft.recurrenceJson);
  var recurrenceJson = originalDraft.recurrenceJson;
  var importance = originalDraft.importance;
  var priority = originalDraft.icalPriority;
  var taskStatus = originalDraft.taskStatus ?? '';
  var progress = originalDraft.percentComplete;
  var completedAt = _taskDateTime(
    originalDraft.completedDate,
    originalDraft.completedTime,
  );
  var classification = originalDraft.classification;
  var pinned = originalDraft.pinned;
  var hideSubtasks = originalDraft.hideSubtasks;
  var hideCompletedSubtasks = originalDraft.hideCompletedSubtasks;
  var alarms = [...originalDraft.alarms];
  var locationChange = originalDraft.locationChange;
  var busy = false;
  var changed = false;
  var allowPop = false;
  TaskScheduleItem? nextTask;
  String? error;
  String? message;
  Future<List<TaskSourceLink>>? linkedResourcesFuture;
  Future<List<MicrosoftTodoAttachmentDto>>? attachmentsFuture;
  TaskDetailsDraft currentDraft() => originalDraft.copyWith(
    taskListId: selectedTaskListId,
    title: title.text.trim(),
    notes: notes.text,
    dueDate: due == null ? null : _dateOnly(due!),
    microsoftDueTime:
        due == null || !capabilities.supportsDueTime || !dueHasTime
        ? null
        : _timeOnly(due!),
    microsoftDueTimeZone: dueTimeZone,
    microsoftStartDate: start == null ? null : _dateOnly(start!),
    microsoftStartTime: start == null || !startHasTime
        ? null
        : _timeOnly(start!),
    microsoftStartTimeZone: startTimeZone,
    microsoftReminderEnabled: reminderEnabled,
    microsoftReminderDate: !reminderEnabled || reminder == null
        ? null
        : _dateOnly(reminder!),
    microsoftReminderTime: !reminderEnabled || reminder == null
        ? null
        : _timeOnly(reminder!),
    microsoftReminderTimeZone: reminderTimeZone,
    recurrenceJson: recurrenceJson,
    importance: importance,
    // The display separator may be part of an existing category value.
    categories: categories.text == originalDraft.categories.join(', ')
        ? originalDraft.categories
        : _categories(categories.text),
    icalPriority: priority,
    percentComplete: progress,
    taskStatus: taskStatus.isEmpty ? null : taskStatus,
    completedDate: completedAt == null ? null : _dateOnly(completedAt!),
    completedTime: completedAt == null ? null : _timeOnly(completedAt!),
    location: location.text,
    locationChange: locationChange,
    taskUrl: taskUrl.text,
    assignment: assignment,
    participants: participants,
    attachments: attachments,
    attachmentsBaseline: attachmentsBaseline,
    classification: classification,
    pinned: pinned,
    hideSubtasks: hideSubtasks,
    hideCompletedSubtasks: hideCompletedSubtasks,
    alarms: alarms,
  );
  void retainCommittedPatch(TaskEntity committed) {
    original = committed;
    originalDraft = TaskDetailsDraft.fromTask(committed, localTimeZone);
    title.text = originalDraft.title;
    notes.text = originalDraft.notes;
    categories.text = originalDraft.categories.join(', ');
    location.text = originalDraft.location;
    taskUrl.text = originalDraft.taskUrl;
    assignment = null;
    participants = null;
    attachments = null;
    attachmentsBaseline = null;
    pendingAttachmentLink = null;
    due = _taskDueDateTime(originalDraft);
    dueHasTime = originalDraft.microsoftDueTime != null;
    dueTimeZone = originalDraft.microsoftDueTimeZone ?? localTimeZone;
    start = _taskDateTime(
      originalDraft.microsoftStartDate,
      originalDraft.microsoftStartTime,
    );
    startHasTime = originalDraft.microsoftStartTime != null;
    startTimeZone = originalDraft.microsoftStartTimeZone ?? localTimeZone;
    reminder = _taskDateTime(
      originalDraft.microsoftReminderDate,
      originalDraft.microsoftReminderTime,
    );
    reminderEnabled = originalDraft.microsoftReminderEnabled;
    reminderTimeZone = originalDraft.microsoftReminderTimeZone ?? localTimeZone;
    recurrenceJson = originalDraft.recurrenceJson;
    recurrenceType = _recurrenceType(recurrenceJson);
    importance = originalDraft.importance;
    priority = originalDraft.icalPriority;
    taskStatus = originalDraft.taskStatus ?? '';
    progress = originalDraft.percentComplete;
    completedAt = _taskDateTime(
      originalDraft.completedDate,
      originalDraft.completedTime,
    );
    classification = originalDraft.classification;
    pinned = originalDraft.pinned;
    hideSubtasks = originalDraft.hideSubtasks;
    hideCompletedSubtasks = originalDraft.hideCompletedSubtasks;
    alarms = [...originalDraft.alarms];
    locationChange = originalDraft.locationChange;
    completed = committed.status == 'completed';
    checkboxCompletionIntent = null;
  }

  RecurrenceRule currentAdvancedRecurrence() => RecurrenceRule.fromJson(
    recurrenceJson,
    baseDate: taskDraftRecurrenceReference(
      currentDraft(),
      localTimeZone: localTimeZone,
    )?.dateTime,
  );
  bool hasPendingEdits() =>
      !currentDraft().hasSameValues(originalDraft) ||
      subtaskTitle.text.isNotEmpty ||
      (pendingAttachmentLink?.text.isNotEmpty ?? false) ||
      (!capabilities.supportsTaskStatus &&
          completed != (original.status == 'completed'));
  void report(
    TaskMutationCommittedCallback? callback,
    TaskMutationResult result,
  ) {
    if (callback == null) return;
    Future<void>.sync(() async => callback(result)).ignore();
  }

  AuthorizationCancellation? consentCancellation;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => EditorStateBuilder(
      textControllers: [
        title,
        notes,
        categories,
        location,
        taskUrl,
        subtaskTitle,
      ],
      builder: (context, setState) {
        final l10n = AppLocalizations.of(context);
        final attachmentUploadKey = AttachmentUploadCoordinator.taskKey(
          original.accountId,
          original.taskListId,
          original.id,
        );
        final uploads = ref.watch(attachmentUploadCoordinatorProvider);
        final enabled = !busy && capabilities.canUpdateTasks;
        final provisionalDraft = currentDraft();
        final validUrl = provisionalDraft.hasValidTaskUrlFor(capabilities);
        final links = storedLinks?.valueOrNull;
        void closeDialog() {
          setState(() => allowPop = true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (dialogContext.mounted) Navigator.pop(dialogContext);
          });
        }

        Future<void> openSavedLocation() async {
          try {
            final result = await externalLocationLauncher.open(
              savedDestination,
            );
            if (result != ExternalLocationLaunchResult.opened &&
                context.mounted) {
              setState(() => error = l10n.externalLocationOpenFailed);
            }
          } catch (_) {
            if (context.mounted) {
              setState(() => error = l10n.externalLocationOpenFailed);
            }
          }
        }

        return PopScope<void>(
          canPop: allowPop || (!busy && !hasPendingEdits()),
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop || busy || allowPop) return;
            if (await _confirmDiscardTaskChanges(context) && context.mounted) {
              closeDialog();
            }
          },
          child: ContentDialog(
            title: Text(l10n.editTask),
            constraints: const BoxConstraints(maxWidth: 620, maxHeight: 760),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InfoLabel(
                    label: l10n.title,
                    child: TextBox(
                      controller: title,
                      enabled: enabled,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Checkbox(
                    checked: completed,
                    onChanged: busy || !capabilities.canUpdateTasks
                        ? null
                        : (value) => setState(() {
                            completed = value ?? false;
                            checkboxCompletionIntent = completed;
                            if (capabilities.supportsTaskStatus) {
                              taskStatus = completed
                                  ? 'COMPLETED'
                                  : 'NEEDS-ACTION';
                              progress = completed ? 100 : 0;
                              completedAt = completed ? DateTime.now() : null;
                            }
                          }),
                    content: Text(l10n.completed),
                  ),
                  if (capabilities.supportsDueDate) ...[
                    const SizedBox(height: 12),
                    _TaskDateTimeField(
                      label: l10n.dueDate,
                      value: due,
                      showTime: capabilities.supportsDueTime && dueHasTime,
                      timeZone: capabilities.supportsDueTime && dueHasTime
                          ? dueTimeZone
                          : null,
                      enabled: enabled,
                      onChanged: (value) => setState(() => due = value),
                      onChooseTimeZone: () async {
                        final value = await showWindowsTimeZoneDialog(
                          context,
                          selectedTimeZone: dueTimeZone,
                        );
                        if (value != null) setState(() => dueTimeZone = value);
                      },
                    ),
                    if (due != null && capabilities.supportsDueTime) ...[
                      const SizedBox(height: 8),
                      ToggleSwitch(
                        checked: !dueHasTime,
                        onChanged: enabled
                            ? (value) => setState(() => dueHasTime = !value)
                            : null,
                        content: Text(l10n.allDay),
                      ),
                    ],
                  ],
                  if (taskLists.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _TaskListCombo(
                      taskLists: taskLists,
                      selectedTaskListId: selectedTaskListId,
                      enabled: enabled && capabilities.supportsCrossListMove,
                      onChanged: (value) =>
                          setState(() => selectedTaskListId = value),
                    ),
                  ],
                  if (capabilities.supportsStartDateTime) ...[
                    const SizedBox(height: 12),
                    _TaskDateTimeField(
                      label: l10n.startDateTime,
                      value: start,
                      showTime: startHasTime,
                      timeZone: startHasTime ? startTimeZone : null,
                      enabled: enabled,
                      onChanged: (value) => setState(() => start = value),
                      onChooseTimeZone: () async {
                        final value = await showWindowsTimeZoneDialog(
                          context,
                          selectedTimeZone: startTimeZone,
                        );
                        if (value != null) {
                          setState(() => startTimeZone = value);
                        }
                      },
                    ),
                    if (start != null) ...[
                      const SizedBox(height: 8),
                      ToggleSwitch(
                        checked: !startHasTime,
                        onChanged: enabled
                            ? (value) => setState(() => startHasTime = !value)
                            : null,
                        content: Text(l10n.allDay),
                      ),
                    ],
                  ],
                  const SizedBox(height: 12),
                  InfoLabel(
                    label: l10n.notes,
                    child: TextBox(
                      controller: notes,
                      enabled:
                          !busy &&
                          capabilities.canUpdateTasks &&
                          !original.googleAssignment.isFromDocument,
                      maxLines: 5,
                    ),
                  ),
                  if (capabilities.supportsUrl) ...[
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: l10n.taskUrl,
                      child: TextBox(
                        controller: taskUrl,
                        readOnly:
                            !enabled ||
                            (native && links == null) ||
                            links?.url?.isDerived == true,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    if (!validUrl)
                      InfoBar(
                        title: Text(l10n.invalidTaskUrl),
                        severity: InfoBarSeverity.warning,
                      ),
                  ],
                  if (native)
                    if (original.recurrenceIdKey != null)
                      DavTaskPeopleDetails(
                        target: (
                          accountId: original.accountId,
                          taskListId: original.taskListId,
                          taskId: original.id,
                        ),
                        layout: const WindowsJournalControls(),
                        controls: const WindowsJournalControls(),
                      )
                    else
                      DavTaskReplyControls(
                        target: (
                          accountId: original.accountId,
                          taskListId: original.taskListId,
                          taskId: original.id,
                        ),
                        layout: const WindowsJournalControls(),
                      ),
                  if (native && original.recurrenceIdKey == null)
                    DavTaskAssignmentEditor(
                      key: ValueKey((
                        original.accountId,
                        original.taskListId,
                        original.id,
                      )),
                      accountId: original.accountId,
                      listId: original.taskListId,
                      taskId: original.id,
                      layout: const WindowsJournalControls(),
                      draft: assignment,
                      onChanged: enabled
                          ? (value) => setState(() => assignment = value)
                          : null,
                    ),
                  if (native && original.recurrenceIdKey == null)
                    DavTaskParticipantsEditor(
                      target: (
                        accountId: original.accountId,
                        taskListId: original.taskListId,
                        taskId: original.id,
                      ),
                      controls: const WindowsJournalControls(),
                      layout: const WindowsJournalControls(),
                      draft: participants,
                      onChanged: enabled
                          ? (value) => setState(() => participants = value)
                          : null,
                    ),
                  if (native && storedLinks?.hasError == true)
                    Text(l10n.attachmentsNotLoaded)
                  else if (native && links != null)
                    DavItemAttachmentsEditor(
                      sectionKey: attachmentsKey,
                      properties:
                          attachments
                              ?.map((value) => value.toProperty('ATTACH'))
                              .toList() ??
                          editableAttachmentProperties(links),
                      layout: const WindowsJournalControls(),
                      controls: const WindowsJournalControls(),
                      files: journalDesktopFiles,
                      pendingLink: pendingAttachmentLink,
                      onPendingLinkChanged: (pending) =>
                          setState(() => pendingAttachmentLink = pending),
                      onChanged: enabled
                          ? (properties) => setState(() {
                              attachmentsBaseline ??=
                                  icalAttachmentInventoryFingerprint(
                                    editableAttachmentProperties(links),
                                  );
                              attachments = properties
                                  .map(DavRawPropertyValue.fromProperty)
                                  .toList();
                            })
                          : null,
                    ),
                  if (account.provider == BusyProvider.google)
                    for (final link in original.googleSourceLinks) ...[
                      const SizedBox(height: 12),
                      Button(
                        onPressed: () async {
                          if (!await openScheduleWebLink(link.url) &&
                              context.mounted) {
                            setState(() => error = l10n.eventLinkOpenFailed);
                          }
                        },
                        child: Text(
                          link.label?.isNotEmpty == true
                              ? link.label!
                              : l10n.openInProvider,
                        ),
                      ),
                    ],
                  if (account.provider == BusyProvider.microsoft) ...[
                    Button(
                      onPressed: () {
                        final key = (
                          accountId: original.accountId,
                          taskListId: original.taskListId,
                          taskId: original.id,
                        );
                        ref.invalidate(
                          microsoftTaskLinkedResourcesProvider(key),
                        );
                        setState(() {
                          linkedResourcesFuture = ref.read(
                            microsoftTaskLinkedResourcesProvider(key).future,
                          );
                        });
                      },
                      child: Text(l10n.linkedResources),
                    ),
                    if (linkedResourcesFuture case final future?)
                      FutureBuilder<List<TaskSourceLink>>(
                        future: future,
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            return Text(l10n.operationFailed);
                          }
                          if (!snapshot.hasData) return const ProgressRing();
                          if (snapshot.data!.isEmpty) {
                            return Text(l10n.noLinkedResources);
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final link in snapshot.data!) ...[
                                const SizedBox(height: 12),
                                Button(
                                  onPressed: () async {
                                    if (!await openScheduleWebLink(link.url) &&
                                        context.mounted) {
                                      setState(
                                        () => error = l10n.eventLinkOpenFailed,
                                      );
                                    }
                                  },
                                  child: Text(
                                    link.label?.isNotEmpty == true
                                        ? link.label!
                                        : l10n.openInProvider,
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                    Button(
                      key: const Key('task-attachments-load'),
                      onPressed: () {
                        final key = (
                          accountId: original.accountId,
                          taskListId: original.taskListId,
                          taskId: original.id,
                        );
                        ref.invalidate(microsoftTaskAttachmentsProvider(key));
                        setState(() {
                          attachmentsFuture = ref.read(
                            microsoftTaskAttachmentsProvider(key).future,
                          );
                        });
                      },
                      child: Text(l10n.attachments),
                    ),
                    if (capabilities.canUpdateTasks &&
                        !original.pendingDelete &&
                        !original.id.startsWith('local-task-'))
                      Button(
                        onPressed:
                            busy ||
                                !ref
                                    .watch(attachmentUploadCoordinatorProvider)
                                    .canSubmit(
                                      AttachmentUploadCoordinator.taskKey(
                                        original.accountId,
                                        original.taskListId,
                                        original.id,
                                      ),
                                    )
                            ? null
                            : () async {
                                final file = await openFile();
                                if (file == null || !context.mounted) return;
                                setState(() => busy = true);
                                try {
                                  final name = safeAttachmentFileName(
                                    file.name,
                                  );
                                  if (name == null) {
                                    throw const FormatException(
                                      'Invalid attachment name.',
                                    );
                                  }
                                  if (await file.length() > 25 * 1024 * 1024) {
                                    throw StateError(
                                      'Task file exceeds 25 MB.',
                                    );
                                  }
                                  final client = ref.read(
                                    microsoftTodoApiClientForAccountProvider(
                                      original.accountId,
                                    ),
                                  );
                                  if (client
                                      is! MicrosoftTodoAttachmentsApiClient) {
                                    throw StateError(
                                      'Microsoft task attachments are unavailable.',
                                    );
                                  }
                                  await ref
                                      .read(attachmentUploadCoordinatorProvider)
                                      .uploadTask(
                                        client:
                                            client
                                                as MicrosoftTodoAttachmentsApiClient,
                                        accountId: original.accountId,
                                        taskListId: original.taskListId,
                                        taskId: original.id,
                                        name: name,
                                        contentType:
                                            file.mimeType ??
                                            'application/octet-stream',
                                        bytes: await file.readAsBytes(),
                                      );
                                  final key = (
                                    accountId: original.accountId,
                                    taskListId: original.taskListId,
                                    taskId: original.id,
                                  );
                                  ref.invalidate(
                                    microsoftTaskAttachmentsProvider(key),
                                  );
                                  attachmentsFuture = ref.read(
                                    microsoftTaskAttachmentsProvider(key)
                                        .future,
                                  );
                                } on Object catch (failure) {
                                  error = l10n.exportFailed('$failure');
                                  final key = (
                                    accountId: original.accountId,
                                    taskListId: original.taskListId,
                                    taskId: original.id,
                                  );
                                  ref.invalidate(
                                    microsoftTaskAttachmentsProvider(key),
                                  );
                                } finally {
                                  if (context.mounted) {
                                    setState(() => busy = false);
                                  }
                                }
                              },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(FluentIcons.add),
                            Text(l10n.attachments),
                          ],
                        ),
                      ),
                    if (ref
                            .watch(attachmentUploadCoordinatorProvider)
                            .retryAfter(
                              AttachmentUploadCoordinator.taskKey(
                                original.accountId,
                                original.taskListId,
                                original.id,
                              ),
                            ) !=
                        null)
                      Text(l10n.attachmentUploadRateLimited),
                    if (ref
                        .watch(attachmentUploadCoordinatorProvider)
                        .needsReconciliation(
                          AttachmentUploadCoordinator.taskKey(
                            original.accountId,
                            original.taskListId,
                            original.id,
                          ),
                        )) ...[
                      Text(
                        uploads.confirmedId(attachmentUploadKey) == null
                            ? l10n.attachmentUploadUnresolved
                            : l10n.completed,
                      ),
                      Button(
                        onPressed: busy
                            ? null
                            : () async {
                                final client = ref.read(
                                  microsoftTodoApiClientForAccountProvider(
                                    original.accountId,
                                  ),
                                );
                                if (client
                                    is! MicrosoftTodoAttachmentsApiClient) {
                                  return;
                                }
                                setState(() => busy = true);
                                try {
                                  await ref
                                      .read(attachmentUploadCoordinatorProvider)
                                      .reconcileTask(
                                        client:
                                            client
                                                as MicrosoftTodoAttachmentsApiClient,
                                        accountId: original.accountId,
                                        taskListId: original.taskListId,
                                        taskId: original.id,
                                      );
                                  final key = (
                                    accountId: original.accountId,
                                    taskListId: original.taskListId,
                                    taskId: original.id,
                                  );
                                  ref.invalidate(
                                    microsoftTaskAttachmentsProvider(key),
                                  );
                                  attachmentsFuture = ref.read(
                                    microsoftTaskAttachmentsProvider(key)
                                        .future,
                                  );
                                } on Object catch (failure) {
                                  error = l10n.exportFailed('$failure');
                                } finally {
                                  if (context.mounted) {
                                    setState(() => busy = false);
                                  }
                                }
                              },
                        child: Text(l10n.refresh),
                      ),
                      if (uploads.hasResumableSession(attachmentUploadKey))
                        Button(
                          onPressed: busy
                              ? null
                              : () async {
                                  final client = ref.read(
                                    microsoftTodoApiClientForAccountProvider(
                                      original.accountId,
                                    ),
                                  );
                                  if (client
                                      is! MicrosoftTodoAttachmentsApiClient) {
                                    return;
                                  }
                                  setState(() => busy = true);
                                  try {
                                    await uploads.cancelTask(
                                      client:
                                          client
                                              as MicrosoftTodoAttachmentsApiClient,
                                      accountId: original.accountId,
                                      taskListId: original.taskListId,
                                      taskId: original.id,
                                    );
                                    final key = (
                                      accountId: original.accountId,
                                      taskListId: original.taskListId,
                                      taskId: original.id,
                                    );
                                    ref.invalidate(
                                      microsoftTaskAttachmentsProvider(key),
                                    );
                                    attachmentsFuture = ref.read(
                                      microsoftTaskAttachmentsProvider(key)
                                          .future,
                                    );
                                  } on Object catch (failure) {
                                    error = l10n.exportFailed('$failure');
                                  } finally {
                                    if (context.mounted) {
                                      setState(() => busy = false);
                                    }
                                  }
                                },
                          child: Text(l10n.cancel),
                        ),
                      if (uploads.canResolveManually(attachmentUploadKey))
                        for (final exists in [true, false])
                          Button(
                            onPressed: busy
                                ? null
                                : () async {
                                    final label = exists
                                        ? l10n.completed
                                        : l10n.retry;
                                    final confirmed = await showDialog<bool>(
                                      context: context,
                                      builder: (dialogContext) => ContentDialog(
                                        title: Text(label),
                                        content: Text(
                                          l10n.attachmentUploadUnresolved,
                                        ),
                                        actions: [
                                          Button(
                                            onPressed: () => Navigator.pop(
                                              dialogContext,
                                              false,
                                            ),
                                            child: Text(l10n.cancel),
                                          ),
                                          FilledButton(
                                            onPressed: () => Navigator.pop(
                                              dialogContext,
                                              true,
                                            ),
                                            child: Text(label),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirmed != true || !context.mounted) {
                                      return;
                                    }
                                    uploads.resolveUncertainManually(
                                      attachmentUploadKey,
                                      exists: exists,
                                    );
                                    final key = (
                                      accountId: original.accountId,
                                      taskListId: original.taskListId,
                                      taskId: original.id,
                                    );
                                    ref.invalidate(
                                      microsoftTaskAttachmentsProvider(key),
                                    );
                                    final future = ref.read(
                                      microsoftTaskAttachmentsProvider(key)
                                          .future,
                                    );
                                    setState(() {
                                      attachmentsFuture = future;
                                    });
                                  },
                            child: Text(exists ? l10n.completed : l10n.retry),
                          ),
                    ],
                    if (attachmentsFuture case final future?)
                      FutureBuilder<List<MicrosoftTodoAttachmentDto>>(
                        future: future,
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            return Text(l10n.attachmentsNotLoaded);
                          }
                          if (!snapshot.hasData) return const ProgressRing();
                          if (snapshot.data!.isEmpty) {
                            return Text(l10n.noneValue);
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final attachment in snapshot.data!)
                                Row(
                                  children: [
                                    Button(
                                      onPressed: attachment.isFile
                                          ? () async {
                                              try {
                                                final name =
                                                    safeAttachmentFileName(
                                                      attachment.name,
                                                    );
                                                if (name == null) {
                                                  throw const FormatException(
                                                    'Invalid attachment name.',
                                                  );
                                                }
                                                final client = ref.read(
                                                  microsoftTodoApiClientForAccountProvider(
                                                    original.accountId,
                                                  ),
                                                );
                                                if (client
                                                    is! MicrosoftTodoAttachmentsApiClient) {
                                                  throw StateError(
                                                    'Microsoft task attachments are unavailable.',
                                                  );
                                                }
                                                final bytes =
                                                    await (client
                                                            as MicrosoftTodoAttachmentsApiClient)
                                                        .downloadTaskAttachment(
                                                          taskListId: original
                                                              .taskListId,
                                                          taskId: original.id,
                                                          attachmentId:
                                                              attachment.id,
                                                        );
                                                await saveAttachmentOnDesktop(
                                                  name: name,
                                                  bytes: bytes,
                                                );
                                              } on Object catch (failure) {
                                                if (context.mounted) {
                                                  setState(
                                                    () => error = l10n
                                                        .exportFailed(
                                                          '$failure',
                                                        ),
                                                  );
                                                }
                                              }
                                            }
                                          : null,
                                      child: Text(attachment.name),
                                    ),
                                    if (capabilities.canUpdateTasks &&
                                        !original.pendingDelete &&
                                        !original.id.startsWith('local-task-'))
                                      Button(
                                        onPressed: busy
                                            ? null
                                            : () async {
                                                setState(() => busy = true);
                                                try {
                                                  final client = ref.read(
                                                    microsoftTodoApiClientForAccountProvider(
                                                      original.accountId,
                                                    ),
                                                  );
                                                  if (client
                                                      is! MicrosoftTodoAttachmentsApiClient) {
                                                    throw StateError(
                                                      'Microsoft task attachments are unavailable.',
                                                    );
                                                  }
                                                  await (client
                                                          as MicrosoftTodoAttachmentsApiClient)
                                                      .deleteTaskAttachment(
                                                        taskListId:
                                                            original.taskListId,
                                                        taskId: original.id,
                                                        attachmentId:
                                                            attachment.id,
                                                      );
                                                  ref
                                                      .read(
                                                        attachmentUploadCoordinatorProvider,
                                                      )
                                                      .attachmentRemoved(
                                                        AttachmentUploadCoordinator.taskKey(
                                                          original.accountId,
                                                          original.taskListId,
                                                          original.id,
                                                        ),
                                                        attachment.id,
                                                      );
                                                  final key = (
                                                    accountId:
                                                        original.accountId,
                                                    taskListId:
                                                        original.taskListId,
                                                    taskId: original.id,
                                                  );
                                                  ref.invalidate(
                                                    microsoftTaskAttachmentsProvider(
                                                      key,
                                                    ),
                                                  );
                                                  attachmentsFuture = ref.read(
                                                    microsoftTaskAttachmentsProvider(
                                                      key,
                                                    ).future,
                                                  );
                                                } on Object catch (failure) {
                                                  error = l10n.exportFailed(
                                                    '$failure',
                                                  );
                                                } finally {
                                                  if (context.mounted) {
                                                    setState(
                                                      () => busy = false,
                                                    );
                                                  }
                                                }
                                              },
                                        child: Text(l10n.delete),
                                      ),
                                  ],
                                ),
                            ],
                          );
                        },
                      ),
                  ],
                  if (capabilities.supportsReminderDateTime ||
                      capabilities.supportsRecurrence) ...[
                    const SizedBox(height: 12),
                    Expander(
                      key: const ValueKey('task-reminders-recurrence'),
                      header: Text('${l10n.reminderGroup} · ${l10n.repeat}'),
                      initiallyExpanded:
                          originalDraft.microsoftReminderEnabled ||
                          originalDraft.alarms.isNotEmpty ||
                          originalDraft.recurrenceJson != null,
                      content: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (capabilities.supportsReminderDateTime &&
                              !capabilities.supportsMultipleReminders) ...[
                            const SizedBox(height: 12),
                            ToggleSwitch(
                              checked: reminderEnabled,
                              onChanged: enabled
                                  ? (value) => setState(() {
                                      final invokedAt = clock();
                                      if (value &&
                                          (reminder == null ||
                                              !providerWallTimeToInstant(
                                                reminder!,
                                                reminderTimeZone,
                                              ).isAfter(invokedAt.toUtc()))) {
                                        reminder =
                                            TaskDetailsDraft.newReminderDefault(
                                              dueDate: due == null
                                                  ? null
                                                  : _dateOnly(due!),
                                              timeZone: reminderTimeZone,
                                              now: invokedAt,
                                            );
                                      }
                                      reminderEnabled = value;
                                    })
                                  : null,
                              content: Text(l10n.reminder),
                            ),
                            if (reminderEnabled) ...[
                              const SizedBox(height: 8),
                              _TaskDateTimeField(
                                label: l10n.reminderTime,
                                value: reminder,
                                showTime: true,
                                timeZone: reminderTimeZone,
                                enabled: enabled,
                                onChanged: (value) => setState(() {
                                  reminder = value;
                                  if (value == null) reminderEnabled = false;
                                }),
                                onChooseTimeZone: () async {
                                  final value = await showWindowsTimeZoneDialog(
                                    context,
                                    selectedTimeZone: reminderTimeZone,
                                  );
                                  if (value != null) {
                                    setState(() => reminderTimeZone = value);
                                  }
                                },
                              ),
                            ],
                          ],
                          if (capabilities.supportsRecurrence &&
                              (due != null || start != null)) ...[
                            const SizedBox(height: 12),
                            if (capabilities.supportsAdvancedRecurrence)
                              InfoLabel(
                                label: l10n.repeat,
                                child: Button(
                                  key: const ValueKey(
                                    'task-advanced-recurrence',
                                  ),
                                  onPressed:
                                      !enabled ||
                                          !currentAdvancedRecurrence()
                                              .isSupported
                                      ? null
                                      : () async {
                                          final reference =
                                              taskDraftRecurrenceReference(
                                                currentDraft(),
                                                localTimeZone: localTimeZone,
                                              );
                                          if (reference == null) return;
                                          final initial =
                                              RecurrenceRule.fromJson(
                                                recurrenceJson,
                                                baseDate: reference.dateTime,
                                              );
                                          final value =
                                              await showWindowsRecurrenceDialog(
                                                context,
                                                initial: initial,
                                                baseDate: reference.dateTime,
                                                allDay: reference.allDay,
                                                timeZone:
                                                    reference.timeZone ??
                                                    localTimeZone,
                                                floating: reference.floating,
                                                providerLabel: account
                                                    .provider
                                                    .displayName,
                                                limits: RecurrenceRuleLimits
                                                    .rfc5545,
                                              );
                                          if (value == null ||
                                              busy ||
                                              !context.mounted ||
                                              value.toJsonString() ==
                                                  initial.toJsonString()) {
                                            return;
                                          }
                                          setState(() {
                                            recurrenceJson = value.repeats
                                                ? value.toJsonString()
                                                : null;
                                            recurrenceType = _recurrenceType(
                                              recurrenceJson,
                                            );
                                          });
                                        },
                                  child: Text(
                                    currentAdvancedRecurrence().isSupported
                                        ? recurrenceRuleSummary(
                                            context,
                                            currentAdvancedRecurrence(),
                                            timeZone: due != null
                                                ? dueTimeZone
                                                : startTimeZone,
                                          )
                                        : l10n.unsupportedRecurrencePreserved,
                                  ),
                                ),
                              )
                            else
                              _StringCombo(
                                label: l10n.repeat,
                                value: recurrenceType,
                                values: {
                                  'none': l10n.repeatNone,
                                  'daily': l10n.repeatDaily,
                                  'weekly': l10n.repeatWeekly,
                                  'absoluteMonthly': l10n.repeatMonthly,
                                  'absoluteYearly': l10n.repeatYearly,
                                  if (recurrenceType == 'unsupported')
                                    'unsupported':
                                        l10n.unsupportedRecurrencePreserved,
                                },
                                enabled:
                                    enabled && recurrenceType != 'unsupported',
                                onChanged: (value) => setState(() {
                                  recurrenceType = value;
                                  recurrenceJson = encodeSimpleTaskRecurrence(
                                    value,
                                    due: due,
                                    start: start,
                                    dav: account.provider.isDav,
                                  );
                                }),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (capabilities.supportsProgressDetails ||
                      capabilities.supportsOrganizationDetails) ...[
                    const SizedBox(height: 12),
                    Expander(
                      key: const ValueKey('task-secondary-properties'),
                      header: Text(
                        capabilities.supportsProgressDetails
                            ? '${l10n.statusSection} · ${l10n.organizationSection}'
                            : l10n.organizationSection,
                      ),
                      initiallyExpanded:
                          originalDraft.hasDetailedProgress ||
                          originalDraft.hasProviderOptions ||
                          savedDestination != null,
                      content: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (capabilities.supportsImportance &&
                              !capabilities.supportsIcalPriority) ...[
                            const SizedBox(height: 12),
                            _StringCombo(
                              label: l10n.importance,
                              value: importance,
                              values: {
                                'low': l10n.importanceLow,
                                'normal': l10n.importanceNormal,
                                'high': l10n.importanceHigh,
                              },
                              enabled: enabled,
                              onChanged: (value) =>
                                  setState(() => importance = value),
                            ),
                          ],
                          if (capabilities.supportsCategories) ...[
                            const SizedBox(height: 12),
                            InfoLabel(
                              label: l10n.categories,
                              child: TextBox(
                                controller: categories,
                                enabled: enabled,
                              ),
                            ),
                            if (account.provider == BusyProvider.microsoft)
                              FutureBuilder<List<MicrosoftMasterCategory>>(
                                future: ref.read(
                                  microsoftMasterCategoriesProvider(
                                    task.accountId,
                                  ).future,
                                ),
                                builder: (context, snapshot) {
                                  final catalog = snapshot.data;
                                  if (catalog == null) {
                                    return snapshot.hasError
                                        ? Button(
                                            onPressed: () async {
                                              consentCancellation?.cancel();
                                              final consent =
                                                  AuthorizationCancellation();
                                              consentCancellation = consent;
                                              try {
                                                try {
                                                  await ref
                                                      .read(
                                                        microsoftCategoryAuthorizationProvider,
                                                      )
                                                      ?.authorizeCategoryAccess(
                                                        task.accountId,
                                                        cancellation: consent,
                                                      );
                                                  if (!context.mounted ||
                                                      consent.isCancelled) {
                                                    return;
                                                  }
                                                  ref.invalidate(
                                                    microsoftMasterCategoriesProvider(
                                                      task.accountId,
                                                    ),
                                                  );
                                                  setState(() {});
                                                } on Object {
                                                  setState(
                                                    () => error = l10n
                                                        .outlookCategoriesUnavailable,
                                                  );
                                                }
                                              } finally {
                                                consent.cancel();
                                                if (identical(
                                                  consentCancellation,
                                                  consent,
                                                )) {
                                                  consentCancellation = null;
                                                }
                                              }
                                            },
                                            child: Text(
                                              l10n.loadOutlookCategories,
                                            ),
                                          )
                                        : Text(l10n.loadOutlookCategories);
                                  }
                                  return Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      for (final category in catalog)
                                        ToggleButton(
                                          checked: _categories(categories.text)
                                              .contains(category.displayName),
                                          onChanged: !enabled
                                              ? null
                                              : (selected) {
                                                  final names = [
                                                    ..._categories(
                                                      categories.text,
                                                    ),
                                                  ];
                                                  if (selected) {
                                                    if (!names.contains(
                                                      category.displayName,
                                                    )) {
                                                      names.add(
                                                        category.displayName,
                                                      );
                                                    }
                                                  } else {
                                                    names.remove(
                                                      category.displayName,
                                                    );
                                                  }
                                                  setState(
                                                    () => categories.text =
                                                        names.join(', '),
                                                  );
                                                },
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (microsoftCategorySwatchArgb(
                                                    category.color,
                                                  )
                                                  case final swatch?) ...[
                                                Container(
                                                  width: 12,
                                                  height: 12,
                                                  color: Color(swatch),
                                                ),
                                                const SizedBox(width: 5),
                                              ],
                                              Text(category.displayName),
                                            ],
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                          ],
                          if (capabilities.supportsTaskStatus) ...[
                            const SizedBox(height: 12),
                            _StringCombo(
                              label: l10n.taskStatus,
                              value: taskStatus,
                              values: {
                                '': l10n.taskStatusNone,
                                'NEEDS-ACTION': l10n.taskStatusNeedsAction,
                                'IN-PROCESS': l10n.taskStatusInProcess,
                                'COMPLETED': l10n.taskStatusCompleted,
                                'CANCELLED': l10n.taskStatusCancelled,
                              },
                              enabled: enabled,
                              onChanged: (value) => setState(() {
                                checkboxCompletionIntent = null;
                                taskStatus = value;
                                if (value == 'COMPLETED') {
                                  progress = 100;
                                  completed = true;
                                  completedAt ??= DateTime.now();
                                } else if (value == 'IN-PROCESS') {
                                  if (progress == 0 || progress == 100) {
                                    progress = 1;
                                  }
                                  completed = false;
                                  completedAt = null;
                                } else if (value == 'NEEDS-ACTION' ||
                                    value.isEmpty) {
                                  if (progress == 100) progress = 0;
                                  completed = false;
                                  completedAt = null;
                                }
                              }),
                            ),
                          ],
                          if (capabilities.supportsPercentComplete) ...[
                            const SizedBox(height: 12),
                            Text(l10n.completionPercent(progress)),
                            Slider(
                              value: progress.toDouble(),
                              max: 100,
                              divisions: 100,
                              onChanged: enabled
                                  ? (value) => setState(() {
                                      checkboxCompletionIntent = null;
                                      progress = value.round();
                                      if (progress == 100) {
                                        taskStatus = 'COMPLETED';
                                        completed = true;
                                        completedAt ??= DateTime.now();
                                      } else if (progress == 0) {
                                        taskStatus = 'NEEDS-ACTION';
                                        completed = false;
                                        completedAt = null;
                                      } else {
                                        taskStatus = 'IN-PROCESS';
                                        completed = false;
                                        completedAt = null;
                                      }
                                    })
                                  : null,
                            ),
                          ],
                          if (capabilities.supportsIcalPriority) ...[
                            const SizedBox(height: 12),
                            Text(_priorityLabel(l10n, priority)),
                            Slider(
                              value: priority.toDouble(),
                              max: 9,
                              divisions: 9,
                              onChanged: enabled
                                  ? (value) =>
                                        setState(() => priority = value.round())
                                  : null,
                            ),
                          ],
                          if (capabilities.supportsLocation) ...[
                            const SizedBox(height: 12),
                            InfoLabel(
                              label: l10n.location,
                              child: TextBox(
                                key: const ValueKey(
                                  'windows-task-details-location-field',
                                ),
                                controller: location,
                                enabled: enabled,
                                onChanged: (value) => setState(() {
                                  locationChange =
                                      value == originalDraft.location
                                      ? const LocationChange.unchanged()
                                      : const LocationChange.clear();
                                }),
                              ),
                            ),
                            if (location.text == originalDraft.location &&
                                savedDestination != null) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  Button(
                                    key: const ValueKey(
                                      'windows-task-location-open',
                                    ),
                                    onPressed: () =>
                                        unawaited(openSavedLocation()),
                                    child: Text(
                                      savedDestination.kind ==
                                              ExternalLocationDestinationKind
                                                  .link
                                          ? l10n.openLink
                                          : l10n.mapsShow,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                          if (capabilities.supportsClassification) ...[
                            const SizedBox(height: 12),
                            _StringCombo(
                              label: l10n.classification,
                              value: classification,
                              values: {
                                'PUBLIC': l10n.classificationPublic,
                                'CONFIDENTIAL': l10n.classificationConfidential,
                                'PRIVATE': l10n.classificationPrivate,
                              },
                              enabled:
                                  enabled &&
                                  capabilities.canUpdateClassification,
                              onChanged: (value) =>
                                  setState(() => classification = value),
                            ),
                          ],
                          if (capabilities.supportsPinning) ...[
                            const SizedBox(height: 12),
                            ToggleSwitch(
                              checked: pinned,
                              onChanged: enabled
                                  ? (value) => setState(() => pinned = value)
                                  : null,
                              content: Text(l10n.pinTask),
                            ),
                          ],
                          if (capabilities.supportsSubtaskVisibility) ...[
                            const SizedBox(height: 8),
                            ToggleSwitch(
                              checked: hideSubtasks,
                              onChanged: enabled
                                  ? (value) =>
                                        setState(() => hideSubtasks = value)
                                  : null,
                              content: Text(l10n.hideSubtasks),
                            ),
                            const SizedBox(height: 8),
                            ToggleSwitch(
                              checked: hideCompletedSubtasks,
                              onChanged: enabled
                                  ? (value) => setState(
                                      () => hideCompletedSubtasks = value,
                                    )
                                  : null,
                              content: Text(l10n.hideClosedSubtasks),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (provisionalDraft.scheduleIssue !=
                      TaskScheduleIssue.none) ...[
                    const SizedBox(height: 12),
                    InfoBar(
                      title: Text(
                        provisionalDraft.scheduleIssue ==
                                TaskScheduleIssue.dueBeforeStart
                            ? l10n.taskDueBeforeStart
                            : l10n.taskStartDueTimeModeMismatch,
                      ),
                      severity: InfoBarSeverity.warning,
                    ),
                  ],
                  if (capabilities.supportsTaskHierarchy) ...[
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: l10n.subtasks,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (hierarchy.parent case final parent?)
                            ListTile(
                              leading: Icon(
                                windowsBusyMaxGlyph(BusyMaxGlyph.previous),
                              ),
                              title: Text(parent.title),
                              subtitle: Text(l10n.parent),
                              onPressed: busy
                                  ? null
                                  : () async {
                                      if (hasPendingEdits() &&
                                          !await _confirmDiscardTaskChanges(
                                            context,
                                          )) {
                                        return;
                                      }
                                      nextTask = _scheduleItemForTask(
                                        parent,
                                        account.provider,
                                      );
                                      closeDialog();
                                    },
                            ),
                          for (final subtask in hierarchy.subtasks)
                            ListTile(
                              leading: Checkbox(
                                checked: subtask.completed,
                                onChanged: enabled
                                    ? (value) async {
                                        setState(() => busy = true);
                                        final affectedTask = subtask.task;
                                        final mutation = TaskMutationResult(
                                          kind: TaskMutationKind.completion,
                                          accountId: task.accountId,
                                          taskListId:
                                              affectedTask?.taskListId ??
                                              original.taskListId,
                                          taskId:
                                              affectedTask?.id ?? original.id,
                                          checklistItemId:
                                              subtask.kind ==
                                                  TaskSubtaskKind.checklistItem
                                              ? subtask.id
                                              : null,
                                          completed: value ?? false,
                                          occurrenceKey:
                                              affectedTask?.occurrenceKey,
                                        );
                                        report(onTaskMutationStarted, mutation);
                                        try {
                                          if (subtask.kind ==
                                              TaskSubtaskKind.task) {
                                            final child = subtask.task!;
                                            await repository.patchTask(
                                              child.taskListId,
                                              child.id,
                                              TaskPatchInput.completion(
                                                value == true,
                                                observedOccurrenceKey:
                                                    child.occurrenceKey,
                                              ),
                                            );
                                          } else {
                                            await repository
                                                .patchChecklistSubtask(
                                                  taskListId:
                                                      original.taskListId,
                                                  parentTaskId: original.id,
                                                  checklistItemId: subtask.id,
                                                  completed: value ?? false,
                                                );
                                          }
                                          report(
                                            onTaskMutationCommitted,
                                            mutation,
                                          );
                                          hierarchy = await repository
                                              .watchTaskHierarchy(
                                                original.taskListId,
                                                original.id,
                                              )
                                              .first;
                                          setState(() {
                                            busy = false;
                                            changed = true;
                                            error = null;
                                          });
                                        } on Object catch (failure) {
                                          onTaskMutationFailed?.call();
                                          setState(() {
                                            busy = false;
                                            error =
                                                failure
                                                    is TaskOccurrenceChangedException
                                                ? l10n.taskDraftConflict
                                                : l10n.operationFailed;
                                          });
                                        }
                                      }
                                    : null,
                              ),
                              title: Text(subtask.title),
                              onPressed:
                                  busy || subtask.kind != TaskSubtaskKind.task
                                  ? null
                                  : () async {
                                      if (hasPendingEdits() &&
                                          !await _confirmDiscardTaskChanges(
                                            context,
                                          )) {
                                        return;
                                      }
                                      nextTask = _scheduleItemForTask(
                                        subtask.task!,
                                        account.provider,
                                      );
                                      closeDialog();
                                    },
                              trailing:
                                  subtask.kind == TaskSubtaskKind.checklistItem
                                  ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: Icon(
                                            windowsBusyMaxGlyph(
                                              BusyMaxGlyph.edit,
                                            ),
                                          ),
                                          onPressed: enabled
                                              ? () async {
                                                  final value =
                                                      await _showTextInputDialog(
                                                        context,
                                                        title: l10n.rename,
                                                        initialValue:
                                                            subtask.title,
                                                      );
                                                  if (value == null ||
                                                      value == subtask.title) {
                                                    return;
                                                  }
                                                  setState(() => busy = true);
                                                  try {
                                                    await repository
                                                        .patchChecklistSubtask(
                                                          taskListId: original
                                                              .taskListId,
                                                          parentTaskId:
                                                              original.id,
                                                          checklistItemId:
                                                              subtask.id,
                                                          title: value,
                                                        );
                                                    hierarchy = await repository
                                                        .watchTaskHierarchy(
                                                          original.taskListId,
                                                          original.id,
                                                        )
                                                        .first;
                                                    setState(() {
                                                      busy = false;
                                                      changed = true;
                                                      error = null;
                                                    });
                                                  } on Object catch (_) {
                                                    setState(() {
                                                      busy = false;
                                                      error =
                                                          l10n.operationFailed;
                                                    });
                                                  }
                                                }
                                              : null,
                                        ),
                                        IconButton(
                                          icon: Icon(
                                            windowsBusyMaxGlyph(
                                              BusyMaxGlyph.delete,
                                            ),
                                          ),
                                          onPressed: enabled
                                              ? () async {
                                                  setState(() => busy = true);
                                                  try {
                                                    await repository
                                                        .deleteChecklistSubtask(
                                                          taskListId: original
                                                              .taskListId,
                                                          parentTaskId:
                                                              original.id,
                                                          checklistItemId:
                                                              subtask.id,
                                                        );
                                                    hierarchy = await repository
                                                        .watchTaskHierarchy(
                                                          original.taskListId,
                                                          original.id,
                                                        )
                                                        .first;
                                                    setState(() {
                                                      busy = false;
                                                      changed = true;
                                                      error = null;
                                                    });
                                                  } on Object catch (_) {
                                                    setState(() {
                                                      busy = false;
                                                      error =
                                                          l10n.operationFailed;
                                                    });
                                                  }
                                                }
                                              : null,
                                        ),
                                      ],
                                    )
                                  : null,
                            ),
                          const SizedBox(height: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextBox(
                                controller: subtaskTitle,
                                enabled:
                                    !busy &&
                                    capabilities.canCreateTasks &&
                                    !original.googleAssignment.isAssigned,
                                placeholder: l10n.createSubtask,
                                onChanged: (_) => setState(() {}),
                              ),
                              const SizedBox(height: 8),
                              Button(
                                onPressed:
                                    busy ||
                                        !capabilities.canCreateTasks ||
                                        original.googleAssignment.isAssigned ||
                                        subtaskTitle.text.trim().isEmpty
                                    ? null
                                    : () async {
                                        setState(() => busy = true);
                                        try {
                                          await repository.createSubtask(
                                            taskListId: original.taskListId,
                                            parentTaskId: original.id,
                                            title: subtaskTitle.text,
                                          );
                                          subtaskTitle.clear();
                                          hierarchy = await repository
                                              .watchTaskHierarchy(
                                                original.taskListId,
                                                original.id,
                                              )
                                              .first;
                                          setState(() {
                                            busy = false;
                                            changed = true;
                                            error = null;
                                          });
                                        } on Object catch (_) {
                                          setState(() {
                                            busy = false;
                                            error = l10n.operationFailed;
                                          });
                                        }
                                      },
                                child: Text(l10n.createSubtask),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (capabilities.supportsTaskReparenting ||
                      capabilities.supportsDuplicate ||
                      capabilities.supportsNativeExport) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (capabilities.supportsTaskReparenting)
                          Button(
                            onPressed: enabled
                                ? () async {
                                    setState(() => busy = true);
                                    try {
                                      await repository.moveTask(
                                        TaskMoveInput(
                                          sourceTaskListId: original.taskListId,
                                          taskId: original.id,
                                        ),
                                      );
                                      hierarchy = await repository
                                          .watchTaskHierarchy(
                                            original.taskListId,
                                            original.id,
                                          )
                                          .first;
                                      setState(() {
                                        busy = false;
                                        changed = true;
                                        error = null;
                                      });
                                    } on Object catch (_) {
                                      setState(() {
                                        busy = false;
                                        error = l10n.operationFailed;
                                      });
                                    }
                                  }
                                : null,
                            child: Text(l10n.moveToTop),
                          ),
                        if (capabilities.supportsDuplicate)
                          Button(
                            onPressed: !busy && capabilities.canCreateTasks
                                ? () async {
                                    setState(() => busy = true);
                                    try {
                                      final needsConsent = await repository
                                          .taskDuplicationRequiresSchedulingConsent(
                                            original.taskListId,
                                            original.id,
                                          );
                                      if (!context.mounted) return;
                                      final allowed =
                                          !needsConsent ||
                                          await showDialog<bool>(
                                                context: context,
                                                builder: (dialog) => ContentDialog(
                                                  title: Text(
                                                    l10n.duplicateTask,
                                                  ),
                                                  content: Text(
                                                    l10n.caldavTaskDuplicationSchedulingWarning,
                                                  ),
                                                  actions: [
                                                    Button(
                                                      autofocus: true,
                                                      onPressed: () =>
                                                          Navigator.pop(
                                                            dialog,
                                                            false,
                                                          ),
                                                      child: Text(l10n.cancel),
                                                    ),
                                                    FilledButton(
                                                      onPressed: () =>
                                                          Navigator.pop(
                                                            dialog,
                                                            true,
                                                          ),
                                                      child: Text(
                                                        l10n.duplicateTask,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ) ==
                                              true;
                                      if (!context.mounted) return;
                                      if (!allowed) {
                                        setState(() => busy = false);
                                        return;
                                      }
                                      final duplicateId = await repository
                                          .duplicateTask(
                                            original.taskListId,
                                            original.id,
                                            allowScheduling:
                                                needsConsent && allowed,
                                          );
                                      report(
                                        onTaskMutationCommitted,
                                        TaskMutationResult(
                                          kind: TaskMutationKind.duplicated,
                                          accountId: task.accountId,
                                          taskListId: original.taskListId,
                                          taskId: original.id,
                                          createdTaskId: duplicateId,
                                        ),
                                      );
                                      setState(() {
                                        busy = false;
                                        changed = true;
                                        error = null;
                                        message = l10n.taskDuplicated;
                                      });
                                    } on Object catch (_) {
                                      setState(() {
                                        busy = false;
                                        error = l10n.operationFailed;
                                      });
                                    }
                                  }
                                : null,
                            child: Text(l10n.duplicateTask),
                          ),
                        if (capabilities.supportsNativeExport)
                          Button(
                            onPressed: busy
                                ? null
                                : () async {
                                    try {
                                      final raw = await repository
                                          .nativeTaskExport(
                                            original.taskListId,
                                            original.id,
                                          );
                                      if (raw == null) {
                                        throw StateError(
                                          'Native iCalendar data unavailable.',
                                        );
                                      }
                                      final file =
                                          await exportICalendarWithSaveDialog(
                                            suggestedName: taskExportFileName(
                                              title: original.title,
                                              dueDate: original.dueUtc,
                                            ),
                                            calendarData: raw,
                                          );
                                      if (file != null) {
                                        setState(() {
                                          error = null;
                                          message = l10n.exportedFile(
                                            file.path,
                                          );
                                        });
                                      }
                                    } on Object catch (_) {
                                      setState(() {
                                        error = l10n.operationFailed;
                                      });
                                    }
                                  },
                            child: Text(l10n.export),
                          ),
                      ],
                    ),
                  ],
                  if (message != null) ...[
                    const SizedBox(height: 12),
                    InfoBar(
                      title: Text(message!),
                      severity: InfoBarSeverity.success,
                    ),
                  ],
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    InfoBar(
                      title: Text(error!),
                      severity: InfoBarSeverity.error,
                    ),
                  ],
                  if (capabilities.supportsMultipleReminders) ...[
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: l10n.reminder,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var index = 0; index < alarms.length; index += 1)
                            ListTile(
                              title: Text(_alarmLabel(context, alarms[index])),
                              subtitle: alarms[index].absoluteUtc == null
                                  ? Text(l10n.unsupportedReminder)
                                  : null,
                              onPressed:
                                  !enabled || alarms[index].absoluteUtc == null
                                  ? null
                                  : () async {
                                      final value =
                                          await _showAbsoluteReminderDialog(
                                            context,
                                            initial: alarms[index].absoluteUtc!
                                                .toLocal(),
                                            now: clock,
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
                                  windowsBusyMaxGlyph(BusyMaxGlyph.delete),
                                ),
                                onPressed: enabled
                                    ? () =>
                                          setState(() => alarms.removeAt(index))
                                    : null,
                              ),
                            ),
                          Button(
                            onPressed: enabled
                                ? () async {
                                    final value =
                                        await _showAbsoluteReminderDialog(
                                          context,
                                          initial: providerWallTimeToInstant(
                                            TaskDetailsDraft.newReminderDefault(
                                              dueDate: due == null
                                                  ? null
                                                  : _dateOnly(due!),
                                              timeZone: localTimeZone,
                                              now: clock(),
                                            ),
                                            localTimeZone,
                                          ).toLocal(),
                                          now: clock,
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
                                  }
                                : null,
                            child: Text(l10n.addReminder),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              Button(
                onPressed: busy || !capabilities.canDeleteTasks
                    ? null
                    : () async {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (context) => ContentDialog(
                            title: Text(l10n.deleteTask),
                            content: Text(
                              original.googleAssignment.isAssigned
                                  ? '${l10n.deleteTaskConfirmation(task.title)}\n\n${l10n.deleteAssignedTaskWarning}'
                                  : l10n.deleteTaskConfirmation(task.title),
                            ),
                            actions: [
                              Button(
                                onPressed: () => Navigator.pop(context, false),
                                child: Text(l10n.cancel),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: Text(l10n.delete),
                              ),
                            ],
                          ),
                        );
                        if (!(confirmed ?? false)) return;
                        setState(() => busy = true);
                        final mutation = TaskMutationResult(
                          kind: TaskMutationKind.deleted,
                          accountId: task.accountId,
                          taskListId: task.sourceId,
                          taskId: task.id,
                        );
                        report(onTaskMutationStarted, mutation);
                        try {
                          await repository.deleteTask(
                            task.sourceId,
                            task.id,
                            confirmedAssignedSourceDeletion:
                                original.googleAssignment.isAssigned,
                          );
                          report(onTaskMutationCommitted, mutation);
                          changed = true;
                          closeDialog();
                        } on Object catch (failure) {
                          onTaskMutationFailed?.call();
                          setState(() {
                            busy = false;
                            error = failure is TaskDraftConflictException
                                ? l10n.taskDraftConflict
                                : failure is DavException &&
                                      failure.code ==
                                          'DavTaskReminderRequiresAnchor'
                                ? l10n.taskReminderRequiresAnchor
                                : failure is DavException &&
                                      failure.code ==
                                          'DavTaskDurationRequiresStart'
                                ? l10n.taskDurationRequiresStart
                                : l10n.operationFailed;
                          });
                        }
                      },
                child: Text(l10n.delete),
              ),
              Button(
                onPressed: busy
                    ? null
                    : () async {
                        if (hasPendingEdits() &&
                            !await _confirmDiscardTaskChanges(context)) {
                          return;
                        }
                        closeDialog();
                      },
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed:
                    busy ||
                        !capabilities.canUpdateTasks ||
                        title.text.trim().isEmpty ||
                        !validUrl ||
                        provisionalDraft.scheduleIssue != TaskScheduleIssue.none
                    ? null
                    : () async {
                        if (attachmentsKey.currentState?.finishLink() ==
                            false) {
                          return;
                        }
                        setState(() => busy = true);
                        try {
                          final updatedDraft = currentDraft();
                          if (updatedDraft.hasNewPastReminder(
                            original: original,
                            capabilities: capabilities,
                            localTimeZone: localTimeZone,
                            now: clock(),
                          )) {
                            setState(() {
                              busy = false;
                              error = l10n.reminderTimeInPast;
                            });
                            return;
                          }
                          if (updatedDraft.scheduleIssue !=
                              TaskScheduleIssue.none) {
                            setState(() {
                              busy = false;
                              error = switch (updatedDraft.scheduleIssue) {
                                TaskScheduleIssue.dueBeforeStart =>
                                  l10n.taskDueBeforeStart,
                                TaskScheduleIssue.mixedTimeModes =>
                                  l10n.taskStartDueTimeModeMismatch,
                                TaskScheduleIssue.none => null,
                              };
                            });
                            return;
                          }
                          final patch = updatedDraft.toPatch(
                            original,
                            capabilities,
                            localTimeZone: localTimeZone,
                          );
                          if (!capabilities.supportsTaskStatus &&
                              completed != (original.status == 'completed')) {
                            patch
                              ..['status'] = completed
                                  ? 'completed'
                                  : 'needsAction'
                              ..['completed'] = completed
                                  ? DateTime.now().toUtc().toIso8601String()
                                  : null;
                          }
                          final moving =
                              selectedTaskListId != original.taskListId;
                          final completionChanged =
                              completed != (original.status == 'completed');
                          final mutation = TaskMutationResult(
                            kind: moving
                                ? TaskMutationKind.moved
                                : completionChanged
                                ? TaskMutationKind.completion
                                : TaskMutationKind.updated,
                            accountId: task.accountId,
                            taskListId: original.taskListId,
                            taskId: task.id,
                            completed: completionChanged ? completed : null,
                            occurrenceKey: original.occurrenceKey,
                          );
                          report(onTaskMutationStarted, mutation);
                          try {
                            await saveTaskDraftChanges(
                              repository: repository,
                              sourceListId: original.taskListId,
                              taskId: original.id,
                              destinationListId: selectedTaskListId,
                              patch: taskDraftPatch(
                                patch,
                                locationChange: updatedDraft.locationChange,
                                observedTask: updatedDraft.observedTask,
                                completionIntent: checkboxCompletionIntent,
                              ),
                            );
                          } on TaskSavePartialException catch (partial) {
                            final committed = partial.committedTask;
                            retainCommittedPatch(committed);
                            changed = true;
                            report(
                              onTaskMutationCommitted,
                              TaskMutationResult(
                                kind: TaskMutationKind.updated,
                                accountId: committed.accountId,
                                taskListId: committed.taskListId,
                                taskId: committed.id,
                              ),
                            );
                            setState(() {
                              busy = false;
                              error = l10n.taskMoveAfterSaveFailed;
                            });
                            return;
                          }
                          report(onTaskMutationCommitted, mutation);
                          changed = true;
                          closeDialog();
                        } on Object catch (failure) {
                          onTaskMutationFailed?.call();
                          setState(() {
                            busy = false;
                            error =
                                failure is TaskDraftConflictException ||
                                    failure is TaskOccurrenceChangedException
                                ? l10n.taskDraftConflict
                                : failure is DavException &&
                                      failure.code ==
                                          'DavTaskReminderRequiresAnchor'
                                ? l10n.taskReminderRequiresAnchor
                                : failure is DavException &&
                                      failure.code ==
                                          'DavTaskDurationRequiresStart'
                                ? l10n.taskDurationRequiresStart
                                : failure is DavException &&
                                      failure.kind ==
                                          DavErrorKind.maximumResourceSize
                                ? failure.safeMessage
                                : l10n.operationFailed;
                          });
                        }
                      },
                child: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: ProgressRing(),
                      )
                    : Text(l10n.save),
              ),
            ],
          ),
        );
      },
    ),
  );
  consentCancellation?.cancel();
  title.dispose();
  notes.dispose();
  categories.dispose();
  location.dispose();
  taskUrl.dispose();
  subtaskTitle.dispose();
  if (nextTask case final taskToOpen?) {
    if (!context.mounted) return changed;
    return await showWindowsTaskDetailsDialog(
          context,
          ref,
          taskToOpen,
          externalLocationLauncher: externalLocationLauncher,
          onTaskMutationStarted: onTaskMutationStarted,
          onTaskMutationCommitted: onTaskMutationCommitted,
          onTaskMutationFailed: onTaskMutationFailed,
          now: clock,
        ) ||
        changed;
  }
  return changed;
}

ExternalLocationPlatform _windowsExternalLocationPlatform() =>
    ExternalLocationPlatform.windows;

TaskScheduleItem _scheduleItemForTask(
  TaskEntity task,
  BusyProvider provider,
) => TaskScheduleItem(
  id: task.id,
  accountId: task.accountId,
  provider: provider,
  sourceId: task.taskListId,
  title: task.title,
  completed: task.status == 'completed' || task.status == 'COMPLETED',
  // The dialog reloads the provider-native schedule fields before rendering.
  allDay: true,
);

class _TaskListCombo extends StatelessWidget {
  const _TaskListCombo({
    required this.taskLists,
    required this.selectedTaskListId,
    required this.enabled,
    required this.onChanged,
  });

  final List<TaskListEntity> taskLists;
  final String selectedTaskListId;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => InfoLabel(
    label: AppLocalizations.of(context).list,
    child: ComboBox<String>(
      isExpanded: true,
      value: selectedTaskListId,
      items: [
        for (final taskList in taskLists)
          ComboBoxItem(value: taskList.id, child: Text(taskList.title)),
      ],
      onChanged: enabled
          ? (value) {
              if (value != null) onChanged(value);
            }
          : null,
    ),
  );
}

String _dateOnly(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

String _timeOnly(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:'
    '${value.minute.toString().padLeft(2, '0')}';

DateTime? _taskDueDateTime(TaskDetailsDraft draft) {
  return _taskDateTime(draft.dueDate, draft.microsoftDueTime);
}

DateTime? _taskDateTime(String? dateValue, String? timeValue) {
  final date = DateTime.tryParse(dateValue ?? '');
  if (date == null) return null;
  final parts = timeValue?.split(':');
  return DateTime(
    date.year,
    date.month,
    date.day,
    parts == null || parts.isEmpty ? 0 : int.tryParse(parts[0]) ?? 0,
    parts == null || parts.length < 2 ? 0 : int.tryParse(parts[1]) ?? 0,
  );
}

class _TaskDateTimeField extends StatelessWidget {
  const _TaskDateTimeField({
    required this.label,
    required this.value,
    required this.showTime,
    required this.timeZone,
    required this.enabled,
    required this.onChanged,
    required this.onChooseTimeZone,
  });

  final String label;
  final DateTime? value;
  final bool showTime;
  final String? timeZone;
  final bool enabled;
  final ValueChanged<DateTime?> onChanged;
  final Future<void> Function() onChooseTimeZone;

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
        if (showTime && value != null) ...[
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
          if (timeZone != null)
            Button(
              onPressed: enabled ? onChooseTimeZone : null,
              child: Text(timeZone!),
            ),
        ],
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

String _alarmLabel(BuildContext context, IcalTaskAlarm alarm) {
  final l10n = AppLocalizations.of(context);
  final locale = Localizations.localeOf(context).toLanguageTag();
  final absolute = alarm.absoluteUtc;
  if (absolute != null) {
    final local = absolute.toLocal();
    return l10n.dateTimeDisplay(
      DateFormat.yMMMd(locale).format(local),
      BusyMaxTimeFormatScope.of(context).format(local),
    );
  }
  final offset = alarm.relativeOffset;
  if (offset == Duration.zero) {
    return alarm.isRelatedToDue
        ? l10n.reminderAtTaskDue
        : l10n.reminderAtTaskStart;
  }
  if (offset != null && offset.isNegative) {
    final minutes = offset.inMinutes.abs();
    const minutesPerDay = Duration.minutesPerHour * Duration.hoursPerDay;
    if (minutes % minutesPerDay == 0) {
      return l10n.reminderDaysBefore(minutes ~/ minutesPerDay);
    }
    if (minutes % Duration.minutesPerHour == 0) {
      return l10n.reminderHoursBefore(minutes ~/ Duration.minutesPerHour);
    }
    return l10n.reminderMinutesBefore(minutes);
  }
  return l10n.unsupportedReminder;
}

Future<DateTime?> _showAbsoluteReminderDialog(
  BuildContext context, {
  required DateTime initial,
  required DateTime Function() now,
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
            if (error != null)
              InfoBar(title: Text(error!), severity: InfoBarSeverity.error),
          ],
        ),
        actions: [
          Button(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () {
              final instant = now().toUtc();
              final minute = instant.subtract(
                Duration(
                  seconds: instant.second,
                  milliseconds: instant.millisecond,
                  microseconds: instant.microsecond,
                ),
              );
              if (value.toUtc().isBefore(minute) && value != initial) {
                setState(
                  () => error = AppLocalizations.of(context).reminderTimeInPast,
                );
                return;
              }
              Navigator.pop(dialogContext, value);
            },
            child: Text(AppLocalizations.of(context).save),
          ),
        ],
      ),
    ),
  );
}

Future<String?> _showTextInputDialog(
  BuildContext context, {
  required String title,
  required String initialValue,
}) async {
  final controller = TextEditingController(text: initialValue);
  String? result;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => ContentDialog(
        title: Text(title),
        content: TextBox(
          controller: controller,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          onSubmitted: (value) {
            final normalized = value.trim();
            if (normalized.isEmpty) return;
            result = normalized;
            Navigator.pop(dialogContext);
          },
        ),
        actions: [
          Button(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: controller.text.trim().isEmpty
                ? null
                : () {
                    result = controller.text.trim();
                    Navigator.pop(dialogContext);
                  },
            child: Text(AppLocalizations.of(context).save),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  return result;
}

Future<bool> _confirmDiscardTaskChanges(BuildContext context) async {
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

String _recurrenceType(String? recurrenceJson) {
  if (recurrenceJson == null || recurrenceJson.isEmpty) return 'none';
  try {
    final decoded = jsonDecode(recurrenceJson);
    if (decoded is Map) {
      final pattern = decoded['pattern'];
      if (pattern is Map) {
        return switch (pattern['type']) {
          'daily' => 'daily',
          'weekly' => 'weekly',
          'absoluteMonthly' => 'absoluteMonthly',
          'absoluteYearly' => 'absoluteYearly',
          _ => 'unsupported',
        };
      }
      final rules = decoded['rules'];
      if (rules is List && rules.isNotEmpty) {
        final rule = rules.first.toString().toUpperCase();
        if (rule.contains('FREQ=DAILY')) return 'daily';
        if (rule.contains('FREQ=WEEKLY')) return 'weekly';
        if (rule.contains('FREQ=MONTHLY')) return 'absoluteMonthly';
        if (rule.contains('FREQ=YEARLY')) return 'absoluteYearly';
      }
    }
  } on FormatException {
    return 'unsupported';
  }
  return 'unsupported';
}

String _priorityLabel(AppLocalizations l10n, int priority) => priority == 0
    ? l10n.priorityNone
    : priority <= 4
    ? l10n.priorityHighValue(priority)
    : priority == 5
    ? l10n.priorityMediumValue(priority)
    : l10n.priorityLowValue(priority);

List<String> _categories(String value) => value
    .split(',')
    .map((category) => category.trim())
    .where((category) => category.isNotEmpty)
    .toSet()
    .toList(growable: false);
