import '../../../dav/ical/ical_attachments.dart';
import '../../../dav/mutation/dav_mutation_patch.dart';
import '../../../journal/presentation/journal_desktop_files.dart';
import '../../../journal/presentation/linux_journal_controls.dart';
import '../../attachments/dav_attachment_providers.dart';
import '../../attachments/presentation/dav_attachments_section.dart';

import 'package:busymax/src/core/auth/authorization_attempt.dart';

import 'task_recurrence.dart';

import 'dart:async';
import 'dart:convert';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:file_selector/file_selector.dart';
import 'package:yaru/yaru.dart';

import '../../../app/busymax_design.dart';
import '../../../app/app_bootstrap.dart';
import '../../../app/busymax_dialogs.dart';
import '../../../app/busymax_glyphs.dart';
import '../../../google_tasks/api/google_tasks_json.dart';
import '../../../l10n/l10n.dart';
import '../../../providers/busy_provider.dart';
import '../../../dav/dav_errors.dart';
import '../../maps/domain/location_result.dart';
import '../../maps/application/external_location_launcher.dart';

import 'package:busymax/src/features/tasks/domain/task_capabilities.dart';

import '../../task_lists/data/task_lists_repository.dart';
import '../data/tasks_repository.dart';
import '../domain/task_source_links.dart';
import '../../schedule/presentation/schedule_event_details_format.dart';
import '../../schedule/presentation/attachment_download.dart';
import '../../schedule/application/attachment_upload_coordinator.dart';
import '../../../microsoft_todo/api/microsoft_todo_api_client.dart';
import '../../../microsoft_todo/api/microsoft_todo_api_models.dart';
import '../../../microsoft_calendar/microsoft_calendar_models.dart';
import 'desktop_date_time_fields.dart';
import 'ical_task_fields_editor.dart';
import '../../people/presentation/dav_item_participants_editor.dart';
import '../../people/dav_item_people_providers.dart';
import '../../people/presentation/dav_item_people_details.dart';
import 'dav_task_assignment_editor.dart';
import 'task_details_draft.dart';

class TaskDetailsEditor extends ConsumerStatefulWidget {
  const TaskDetailsEditor({
    super.key,
    required this.task,
    this.provider,
    required this.taskLists,
    required this.capabilities,
    required this.localTimeZone,
    required this.accountLabel,
    required this.onRefresh,
    required this.onSave,
    required this.onCreateSubtask,
    required this.onMoveToTop,
    required this.onDelete,
    required this.onCancel,
    this.hierarchy = const TaskHierarchySnapshot(parent: null, subtasks: []),
    this.onHierarchyTaskSelected,
    this.onSubtaskCompletionChanged,
    this.onChecklistSubtaskRenamed,
    this.onChecklistSubtaskDeleted,
    this.onDuplicate,
    this.onExport,
    this.onSaved,
    this.onTaskSwitchCancelled,
    this.onDirtyChanged,
    this.onDraftChanged,
    this.categorySuggestions = const [],
    this.initialDraft,
    this.editorTitle,
    this.saveLabel,
    this.accountIds = const [],
    this.selectedAccountId,
    this.accountLabelFor,
    this.accountSecondaryLabelFor,
    this.onAccountSelected,
    this.allowTaskListSelection,
    this.showAdvancedActions = true,
    this.showDeleteAction = true,
    this.confirmTaskSwitch = true,
    this.useNativeDatePicker = false,
    this.dialogBarrierColor,
    this.canSaveDraft,
    this.isCreate = false,
    this.externalLocationLauncher = const ExternalLocationLauncher(),
  });

  final TaskEntity task;
  final BusyProvider? provider;
  final List<TaskListEntity> taskLists;
  final TaskCollectionCapabilities capabilities;
  final String localTimeZone;
  final String? accountLabel;
  final VoidCallback onRefresh;
  final Future<void> Function(
    TaskDetailsDraft draft,
    Map<String, Object?> patch,
  )
  onSave;
  final Future<void> Function(String title) onCreateSubtask;
  final VoidCallback onMoveToTop;
  final Future<void> Function() onDelete;
  final VoidCallback onCancel;
  final TaskHierarchySnapshot hierarchy;
  final Future<void> Function(TaskEntity task)? onHierarchyTaskSelected;
  final Future<void> Function(TaskSubtaskEntity subtask, bool completed)?
  onSubtaskCompletionChanged;
  final Future<void> Function(TaskSubtaskEntity subtask, String title)?
  onChecklistSubtaskRenamed;
  final Future<void> Function(TaskSubtaskEntity subtask)?
  onChecklistSubtaskDeleted;
  final Future<void> Function()? onDuplicate;
  final Future<void> Function()? onExport;
  final VoidCallback? onSaved;
  final ValueChanged<TaskEntity>? onTaskSwitchCancelled;
  final ValueChanged<bool>? onDirtyChanged;
  final ValueChanged<TaskDetailsDraft>? onDraftChanged;
  final List<String> categorySuggestions;
  final TaskDetailsDraft? initialDraft;
  final String? editorTitle;
  final String? saveLabel;
  final List<String> accountIds;
  final String? selectedAccountId;
  final String Function(String accountId)? accountLabelFor;
  final String? Function(String accountId)? accountSecondaryLabelFor;
  final ValueChanged<String>? onAccountSelected;
  final bool? allowTaskListSelection;
  final bool showAdvancedActions;
  final bool showDeleteAction;
  final bool confirmTaskSwitch;
  final bool useNativeDatePicker;
  final Color? dialogBarrierColor;
  final bool Function(TaskDetailsDraft draft)? canSaveDraft;
  final bool isCreate;
  final ExternalLocationLauncher externalLocationLauncher;

  @override
  ConsumerState<TaskDetailsEditor> createState() => _TaskDetailsEditorState();
}

class _TaskDetailsEditorState extends ConsumerState<TaskDetailsEditor> {
  AuthorizationCancellation? _consentCancellation;

  final _titleController = TextEditingController();
  final _notesController = TextEditingController();
  final _shortcutFocusNode = FocusNode(debugLabel: 'Task editor shortcuts');
  final _invalidTimeFields = <_TaskTimeField>{};

  TaskDetailsDraft? _draft;
  var _attachmentsKey = GlobalKey<CalDavAttachmentsSectionState>();
  DavPendingAttachmentLink? _pendingAttachmentLink;
  TaskDetailsDraft? _cleanDraftBaseline;
  String? _loadedTaskKey;
  late TaskEntity _editingTask;
  bool _davTaskReadOnly = false;
  var _saving = false;
  var _addingCategory = false;
  var _confirmingTaskSwitch = false;
  var _confirmingDelete = false;
  var _creatingSubtask = false;
  Future<List<TaskSourceLink>>? _linkedResourcesFuture;
  Future<List<MicrosoftTodoAttachmentDto>>? _attachmentsFuture;
  final _attachmentBusyTasks = <String>{};

  bool get _attachmentBusy =>
      _attachmentBusyTasks.contains(_taskKey(_editingTask));

  @override
  void initState() {
    super.initState();
    _editingTask = widget.task;
    _loadDraft(widget.task, force: true);
  }

  @override
  void didUpdateWidget(covariant TaskDetailsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextKey = _taskKey(widget.task);
    final sameKey = _loadedTaskKey == nextKey;
    final hasChanges = _hasEditorChanges(_draft);

    if (widget.isCreate &&
        widget.task.accountId == _editingTask.accountId &&
        widget.task.id == _editingTask.id) {
      _loadedTaskKey = nextKey;
      _editingTask = widget.task;
      if (_draft?.taskListId != widget.task.taskListId) {
        _draft = _draft?.copyWith(taskListId: widget.task.taskListId);
        if (!hasChanges) {
          _cleanDraftBaseline = _cleanDraftBaseline?.copyWith(
            taskListId: widget.task.taskListId,
          );
        }
      }
      return;
    }

    if (!sameKey &&
        widget.task.id != _editingTask.id &&
        widget.task.taskListId == _editingTask.taskListId &&
        widget.task.accountId == _editingTask.accountId &&
        widget.task.matchesIdentity(_editingTask.id)) {
      // Creation acknowledgment changes the provider ID, not draft ownership.
      _loadedTaskKey = nextKey;
      _draft = _draft?.copyWith(taskId: widget.task.id);
      _cleanDraftBaseline = _cleanDraftBaseline?.copyWith(
        taskId: widget.task.id,
      );
      return;
    }

    if (!sameKey) {
      if (hasChanges && widget.confirmTaskSwitch) {
        unawaited(_confirmTaskSelectionChange(widget.task));
      } else {
        _loadDraft(widget.task, force: true);
      }
      return;
    }

    if (!hasChanges && _taskChanged(_editingTask, widget.task)) {
      _loadDraft(widget.task, force: true);
    }
  }

  @override
  void dispose() {
    _consentCancellation?.cancel();
    _shortcutFocusNode.dispose();
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final draft =
        _draft ?? TaskDetailsDraft.fromTask(_editingTask, widget.localTimeZone);
    final native =
        widget.provider?.isDav == true && widget.capabilities.supportsUrl;
    _davTaskReadOnly =
        native &&
        !widget.isCreate &&
        _editingTask.davCollectionId != null &&
        ref
                .watch(
                  davTaskPeopleProvider((
                    accountId: _editingTask.accountId,
                    taskListId: _editingTask.taskListId,
                    taskId: _editingTask.id,
                  )),
                )
                .valueOrNull
                ?.canEditPeople ==
            false;
    final storedLinks =
        native && !widget.isCreate && _editingTask.davCollectionId != null
        ? ref.watch(
            davTaskItemLinksProvider((
              accountId: _editingTask.accountId,
              taskListId: _editingTask.taskListId,
              taskId: _editingTask.id,
            )),
          )
        : null;
    final links = storedLinks?.valueOrNull;
    final canEditLinks = _canWrite && (storedLinks == null || links != null);
    final l10n = context.l10n;
    final hasChanges = _hasEditorChanges(draft);
    final scheduledAllDay = _isScheduledAllDay(draft);
    final scheduleIssue = draft.scheduleIssueFor(widget.capabilities);
    final canSave =
        _canWrite &&
        draft.title.trim().isNotEmpty &&
        hasChanges &&
        !_saving &&
        scheduleIssue == TaskScheduleIssue.none &&
        draft.hasValidTaskUrlFor(widget.capabilities) &&
        _timeFieldsAreValid(draft, scheduledAllDay) &&
        (widget.canSaveDraft?.call(draft) ?? true);
    final currentList = _listTitle(draft.taskListId);
    final listValue = [
      currentList,
      widget.accountLabel,
    ].where((value) => value != null && value.isNotEmpty).join(' · ');

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _cancel,
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
          if (canSave) {
            unawaited(_save());
          }
        },
      },
      child: Focus(
        autofocus: !widget.isCreate,
        focusNode: _shortcutFocusNode,
        onKeyEvent: _handleEditorKeyEvent,
        child: Column(
          children: [
            _TaskDetailsHeader(
              title: widget.editorTitle ?? l10n.editTask,
              cancelLabel: l10n.cancel,
              saveLabel: widget.saveLabel ?? l10n.save,
              saving: _saving,
              canSave: canSave,
              onCancel: _cancel,
              onSave: _save,
            ),
            Expanded(
              child: BusyMaxEditorScrollBody(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    BusyMaxGroupedList(
                      filled: true,
                      children: [
                        busyMaxEditorTitleRow(
                          context,
                          label: l10n.title,
                          fieldKey: const Key('task-title-field'),
                          controller: _titleController,
                          autofocus: widget.isCreate,
                          enabled: _canWrite,
                          onChanged: (value) =>
                              _updateDraft(draft.copyWith(title: value)),
                        ),
                      ],
                    ),
                    if (native && !widget.isCreate)
                      if (_editingTask.recurrenceIdKey != null)
                        DavTaskPeopleDetails(
                          target: (
                            accountId: _editingTask.accountId,
                            taskListId: _editingTask.taskListId,
                            taskId: _editingTask.id,
                          ),
                          layout: const LinuxJournalControls(),
                          controls: const LinuxJournalControls(),
                        )
                      else
                        DavTaskReplyControls(
                          target: (
                            accountId: _editingTask.accountId,
                            taskListId: _editingTask.taskListId,
                            taskId: _editingTask.id,
                          ),
                          layout: const LinuxJournalControls(),
                        ),
                    if (native && _editingTask.recurrenceIdKey == null)
                      DavTaskAssignmentEditor(
                        key: ValueKey((
                          _editingTask.accountId,
                          draft.taskListId,
                          draft.taskId,
                        )),
                        accountId: _editingTask.accountId,
                        listId: draft.taskListId,
                        taskId: widget.isCreate ? null : _editingTask.id,
                        layout: const LinuxJournalControls(),
                        draft: draft.assignment,
                        onChanged: _canWrite
                            ? (assignment) => _updateDraft(
                                (_draft ?? draft).copyWith(
                                  assignment: assignment,
                                ),
                              )
                            : null,
                      ),
                    if (native && _editingTask.recurrenceIdKey == null)
                      DavTaskParticipantsEditor(
                        target: (
                          accountId: _editingTask.accountId,
                          taskListId: draft.taskListId,
                          taskId: widget.isCreate ? null : _editingTask.id,
                        ),
                        controls: const LinuxJournalControls(),
                        layout: const LinuxJournalControls(),
                        draft: draft.participants,
                        onChanged: _canWrite
                            ? (participants) => _updateDraft(
                                (_draft ?? draft).copyWith(
                                  participants: participants,
                                ),
                              )
                            : null,
                      ),
                    if (native && storedLinks?.hasError == true)
                      Text(l10n.attachmentsNotLoaded)
                    else if (native && (storedLinks == null || links != null))
                      DavItemAttachmentsEditor(
                        sectionKey: _attachmentsKey,
                        properties:
                            draft.attachments
                                ?.map((value) => value.toProperty('ATTACH'))
                                .toList() ??
                            editableAttachmentProperties(links),
                        layout: const LinuxJournalControls(),
                        controls: const LinuxJournalControls(),
                        files: journalDesktopFiles,
                        pendingLink: _pendingAttachmentLink,
                        onPendingLinkChanged: (pending) {
                          setState(() => _pendingAttachmentLink = pending);
                          widget.onDirtyChanged?.call(
                            _hasEditorChanges(_draft),
                          );
                        },
                        onChanged: canEditLinks
                            ? (properties) {
                                final current = _draft ?? draft;
                                _updateDraft(
                                  current.copyWith(
                                    attachments: properties
                                        .map(DavRawPropertyValue.fromProperty)
                                        .toList(),
                                    attachmentsBaseline:
                                        current.attachmentsBaseline ??
                                        icalAttachmentInventoryFingerprint(
                                          editableAttachmentProperties(links),
                                        ),
                                  ),
                                );
                              }
                            : null,
                      ),
                    if (_editingTask.googleSourceLinks.isNotEmpty)
                      BusyMaxGroupedList(
                        filled: true,
                        children: [
                          for (final link in _editingTask.googleSourceLinks)
                            BusyMaxActionRow(
                              title: link.label?.isNotEmpty == true
                                  ? link.label!
                                  : l10n.openInProvider,
                              subtitle: link.url,
                              leading: const Icon(Icons.open_in_new),
                              onTap: () =>
                                  unawaited(_openOriginalTask(link.url)),
                            ),
                        ],
                      ),
                    if (widget.provider == BusyProvider.microsoft &&
                        !widget.isCreate)
                      Consumer(
                        builder: (context, ref, _) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              BusyMaxPushButton.standard(
                                onPressed: () => setState(() {
                                  ref.invalidate(
                                    microsoftTaskLinkedResourcesProvider((
                                      accountId: _editingTask.accountId,
                                      taskListId: _editingTask.taskListId,
                                      taskId: _editingTask.id,
                                    )),
                                  );
                                  _linkedResourcesFuture = ref.read(
                                    microsoftTaskLinkedResourcesProvider((
                                      accountId: _editingTask.accountId,
                                      taskListId: _editingTask.taskListId,
                                      taskId: _editingTask.id,
                                    )).future,
                                  );
                                }),
                                child: Text(l10n.linkedResources),
                              ),
                              if (_linkedResourcesFuture case final future?)
                                FutureBuilder<List<TaskSourceLink>>(
                                  future: future,
                                  builder: (context, snapshot) {
                                    if (snapshot.hasError) {
                                      return Text(l10n.operationFailed);
                                    }
                                    if (!snapshot.hasData) {
                                      return const YaruCircularProgressIndicator();
                                    }
                                    if (snapshot.data!.isEmpty) {
                                      return Text(l10n.noLinkedResources);
                                    }
                                    return BusyMaxGroupedList(
                                      filled: true,
                                      children: [
                                        for (final link in snapshot.data!)
                                          BusyMaxActionRow(
                                            title:
                                                link.label?.isNotEmpty == true
                                                ? link.label!
                                                : l10n.openInProvider,
                                            subtitle: link.url,
                                            leading: const Icon(
                                              Icons.open_in_new,
                                            ),
                                            onTap: () => unawaited(
                                              _openOriginalTask(link.url),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                            ],
                          );
                        },
                      ),
                    if (widget.provider == BusyProvider.microsoft &&
                        !widget.isCreate)
                      Consumer(
                        builder: (context, ref, _) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            BusyMaxPushButton.standard(
                              key: const Key('task-attachments-load'),
                              onPressed: () => setState(() {
                                final key = (
                                  accountId: _editingTask.accountId,
                                  taskListId: _editingTask.taskListId,
                                  taskId: _editingTask.id,
                                );
                                ref.invalidate(
                                  microsoftTaskAttachmentsProvider(key),
                                );
                                _attachmentsFuture = ref.read(
                                  microsoftTaskAttachmentsProvider(key).future,
                                );
                              }),
                              child: Text(l10n.attachments),
                            ),
                            if (_canWrite &&
                                !_editingTask.pendingDelete &&
                                !_editingTask.id.startsWith('local-task-'))
                              BusyMaxPushButton.standard(
                                onPressed:
                                    _attachmentBusy ||
                                        !ref
                                            .watch(
                                              attachmentUploadCoordinatorProvider,
                                            )
                                            .canSubmit(
                                              AttachmentUploadCoordinator.taskKey(
                                                _editingTask.accountId,
                                                _editingTask.taskListId,
                                                _editingTask.id,
                                              ),
                                            )
                                    ? null
                                    : () =>
                                          unawaited(_uploadTaskAttachment(ref)),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.add, size: 18),
                                    Text(l10n.attachments),
                                  ],
                                ),
                              ),
                            if (ref
                                    .watch(attachmentUploadCoordinatorProvider)
                                    .retryAfter(
                                      AttachmentUploadCoordinator.taskKey(
                                        _editingTask.accountId,
                                        _editingTask.taskListId,
                                        _editingTask.id,
                                      ),
                                    ) !=
                                null)
                              Text(l10n.attachmentUploadRateLimited),
                            if (ref
                                .watch(attachmentUploadCoordinatorProvider)
                                .needsReconciliation(
                                  AttachmentUploadCoordinator.taskKey(
                                    _editingTask.accountId,
                                    _editingTask.taskListId,
                                    _editingTask.id,
                                  ),
                                )) ...[
                              Text(
                                ref
                                            .watch(
                                              attachmentUploadCoordinatorProvider,
                                            )
                                            .confirmedId(
                                              AttachmentUploadCoordinator.taskKey(
                                                _editingTask.accountId,
                                                _editingTask.taskListId,
                                                _editingTask.id,
                                              ),
                                            ) ==
                                        null
                                    ? l10n.attachmentUploadUnresolved
                                    : l10n.completed,
                              ),
                              BusyMaxPushButton.standard(
                                onPressed: _attachmentBusy
                                    ? null
                                    : () =>
                                          unawaited(_reconcileTaskUpload(ref)),
                                child: Text(l10n.refresh),
                              ),
                              if (ref
                                  .watch(attachmentUploadCoordinatorProvider)
                                  .hasResumableSession(
                                    AttachmentUploadCoordinator.taskKey(
                                      _editingTask.accountId,
                                      _editingTask.taskListId,
                                      _editingTask.id,
                                    ),
                                  ))
                                BusyMaxPushButton.standard(
                                  onPressed: _attachmentBusy
                                      ? null
                                      : () => unawaited(_cancelTaskUpload(ref)),
                                  child: Text(l10n.cancel),
                                ),
                              if (ref
                                  .watch(attachmentUploadCoordinatorProvider)
                                  .canResolveManually(
                                    AttachmentUploadCoordinator.taskKey(
                                      _editingTask.accountId,
                                      _editingTask.taskListId,
                                      _editingTask.id,
                                    ),
                                  )) ...[
                                BusyMaxPushButton.standard(
                                  onPressed: _attachmentBusy
                                      ? null
                                      : () => unawaited(
                                          _resolveTaskUpload(ref, exists: true),
                                        ),
                                  child: Text(l10n.completed),
                                ),
                                BusyMaxPushButton.standard(
                                  onPressed: _attachmentBusy
                                      ? null
                                      : () => unawaited(
                                          _resolveTaskUpload(
                                            ref,
                                            exists: false,
                                          ),
                                        ),
                                  child: Text(l10n.retry),
                                ),
                              ],
                            ],
                            if (_attachmentsFuture case final future?)
                              FutureBuilder<List<MicrosoftTodoAttachmentDto>>(
                                future: future,
                                builder: (context, snapshot) {
                                  if (snapshot.hasError) {
                                    return Text(l10n.attachmentsNotLoaded);
                                  }
                                  if (!snapshot.hasData) {
                                    return const YaruCircularProgressIndicator();
                                  }
                                  if (snapshot.data!.isEmpty) {
                                    return Text(l10n.noneValue);
                                  }
                                  return BusyMaxGroupedList(
                                    filled: true,
                                    children: [
                                      for (final attachment in snapshot.data!)
                                        BusyMaxActionRow(
                                          title: attachment.name,
                                          subtitle: attachment.size == null
                                              ? null
                                              : '${attachment.size} B',
                                          leading: const Icon(
                                            Icons.attach_file,
                                          ),
                                          onTap: attachment.isFile
                                              ? () => unawaited(
                                                  _downloadTaskAttachment(
                                                    ref,
                                                    attachment,
                                                  ),
                                                )
                                              : null,
                                          trailing:
                                              _canWrite &&
                                                  !_editingTask.pendingDelete &&
                                                  !_editingTask.id.startsWith(
                                                    'local-task-',
                                                  )
                                              ? YaruIconButton(
                                                  tooltip: l10n.delete,
                                                  onPressed: _attachmentBusy
                                                      ? null
                                                      : () => unawaited(
                                                          _deleteTaskAttachment(
                                                            ref,
                                                            attachment,
                                                          ),
                                                        ),
                                                  icon: const Icon(
                                                    Icons.delete_outline,
                                                  ),
                                                )
                                              : null,
                                        ),
                                    ],
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    if (_hasAccountSelector)
                      BusyMaxGroupedList(
                        filled: true,
                        children: [_accountRow()],
                      ),
                    BusyMaxGroupedList(
                      filled: true,
                      children: [_listRow(draft, listValue)],
                    ),
                    if (widget.capabilities.supportsDueDate)
                      BusyMaxGroupedList(
                        title: l10n.dueGroup,
                        filled: true,
                        children: [
                          if (_supportsScheduledTimeMode)
                            IgnorePointer(
                              ignoring: !_canWrite,
                              child: BusyMaxTimeModeRow(
                                allDay: scheduledAllDay,
                                onChanged: (value) =>
                                    _setScheduledAllDay(draft, value),
                              ),
                            ),
                          DesktopDateValueRow(
                            label: l10n.dueDate,
                            date: draft.dueDate,
                            enabled: _canWrite,
                            onChanged: (value) =>
                                _updateDraft(draft.copyWith(dueDate: value)),
                            onClear: () => unawaited(
                              _clearScheduledDate(draft, due: true),
                            ),
                          ),
                          if (widget.capabilities.supportsDueTime &&
                              !scheduledAllDay)
                            DesktopTimeValueRow(
                              label: l10n.dueTime,
                              time: draft.microsoftDueTime,
                              enabled: _canWrite,
                              onChanged: (value) => _updateDraft(
                                draft.copyWith(microsoftDueTime: value),
                              ),
                              timeZone: draft.microsoftDueTimeZone,
                              onTimeZoneChanged: (value) => _updateDraft(
                                draft.copyWith(microsoftDueTimeZone: value),
                              ),
                              onValidityChanged: (valid) =>
                                  _setTimeFieldValidity(
                                    _TaskTimeField.due,
                                    valid,
                                  ),
                              useNativePicker: widget.useNativeDatePicker,
                            ),
                        ],
                      ),
                    if (widget.capabilities.supportsStartDateTime)
                      BusyMaxGroupedList(
                        title: l10n.startGroup,
                        filled: true,
                        children: _startRows(draft, scheduledAllDay),
                      ),
                    if (scheduleIssue != TaskScheduleIssue.none)
                      _taskScheduleError(scheduleIssue),
                    BusyMaxGroupedList(
                      filled: true,
                      children: [
                        YaruListTile.square(
                          title: TextField(
                            controller: _notesController,
                            enabled:
                                _canWrite &&
                                !_editingTask.googleAssignment.isFromDocument,
                            minLines: 3,
                            maxLines: 5,
                            decoration: busyMaxGroupedTextFieldDecoration(
                              context,
                              labelText: l10n.notes,
                              alignLabelWithHint: true,
                            ),
                            onChanged: (value) =>
                                _updateDraft(draft.copyWith(notes: value)),
                          ),
                        ),
                      ],
                    ),
                    if (_supportsIcalFields)
                      IcalTaskFieldsEditor(
                        draft: draft,
                        canEditUrl:
                            canEditLinks && links?.url?.isDerived != true,
                        savedLocation: widget.isCreate
                            ? null
                            : _editingTask.taskLocation ?? '',
                        savedPoint: widget.isCreate
                            ? null
                            : _editingTask.locationPoint,
                        savedIdentity: widget.isCreate
                            ? null
                            : LocationItemIdentity(
                                kind: LocationItemKind.task,
                                accountId: _editingTask.accountId,
                                sourceId: _editingTask.taskListId,
                                itemId: _editingTask.id,
                              ),
                        externalLocationLauncher:
                            widget.externalLocationLauncher,
                        capabilities: widget.capabilities,
                        enabled: _canWrite,
                        useNativeDatePicker: widget.useNativeDatePicker,
                        dialogBarrierColor: widget.dialogBarrierColor,
                        onUrlChanged: (value) => _updateDraft(
                          (_draft ?? draft).copyWith(taskUrl: value),
                        ),
                        onChanged: _updateDraft,
                      ),
                    if (widget.capabilities.supportsReminderDateTime &&
                        !widget.capabilities.supportsMultipleReminders)
                      BusyMaxGroupedList(
                        title: l10n.reminderGroup,
                        filled: true,
                        children: _reminderRows(draft),
                      ),
                    if (widget.capabilities.supportsRecurrence &&
                        !widget.capabilities.supportsAdvancedRecurrence)
                      BusyMaxGroupedList(
                        filled: true,
                        children: [_repeatRow(draft)],
                      ),
                    if ((widget.capabilities.supportsImportance &&
                            !widget.capabilities.supportsIcalPriority) ||
                        widget.capabilities.supportsCategories)
                      YaruExpandable(
                        header: Text(l10n.organizationSection),
                        expandIconSemanticLabel: l10n.organizationSection,
                        isExpanded:
                            draft.importance != 'normal' ||
                            draft.categories.isNotEmpty,
                        child: BusyMaxGroupedList(
                          filled: true,
                          children: [
                            if (widget.capabilities.supportsImportance &&
                                !widget.capabilities.supportsIcalPriority)
                              _importanceRow(draft),
                            if (widget.capabilities.supportsCategories)
                              IgnorePointer(
                                ignoring: !_canWrite,
                                child: _categoriesRow(draft),
                              ),
                          ],
                        ),
                      ),
                    if (widget.showAdvancedActions &&
                        widget.capabilities.supportsTaskHierarchy)
                      _subtasksSection(),
                    if (widget.showAdvancedActions &&
                        (widget.capabilities.supportsTaskReparenting ||
                            widget.capabilities.supportsDuplicate ||
                            widget.capabilities.supportsNativeExport))
                      BusyMaxGroupedList(
                        title: l10n.advancedSection,
                        filled: true,
                        children: [
                          if (widget.capabilities.supportsTaskReparenting)
                            BusyMaxActionRow(
                              title: l10n.moveToTop,
                              leading: const Icon(Icons.vertical_align_top),
                              enabled: _canWrite,
                              onTap: _canWrite ? widget.onMoveToTop : null,
                            ),
                          if (widget.capabilities.supportsDuplicate)
                            BusyMaxActionRow(
                              title: l10n.duplicateTask,
                              leading: const Icon(Icons.copy_outlined),
                              enabled:
                                  _canWrite &&
                                  widget.capabilities.canCreateTasks &&
                                  widget.onDuplicate != null,
                              onTap:
                                  _canWrite &&
                                      widget.capabilities.canCreateTasks &&
                                      widget.onDuplicate != null
                                  ? () => unawaited(widget.onDuplicate!())
                                  : null,
                            ),
                          if (widget.capabilities.supportsNativeExport)
                            BusyMaxActionRow(
                              title: l10n.export,
                              leading: const Icon(Icons.file_download_outlined),
                              enabled: widget.onExport != null,
                              onTap: widget.onExport == null
                                  ? null
                                  : () => unawaited(widget.onExport!()),
                            ),
                        ],
                      ),
                    if (widget.showDeleteAction &&
                        widget.capabilities.canDeleteTasks) ...[
                      const SizedBox(height: BusyMaxSpacing.md),
                      BusyMaxGroupedList(
                        filled: true,
                        children: [
                          BusyMaxActionRow(
                            title: l10n.deleteTask,
                            titleWidget: Center(
                              child: Text(
                                l10n.deleteTask,
                                style: _taskEditorProminentActionStyle(
                                  context,
                                  color: Theme.of(context).colorScheme.error,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            destructive: true,
                            onTap: _deleteTask,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  KeyEventResult _handleEditorKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        !widget.showDeleteAction ||
        !widget.capabilities.canDeleteTasks ||
        _isEditableTextFocused()) {
      return KeyEventResult.ignored;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.backspace:
      case LogicalKeyboardKey.delete:
        unawaited(_deleteTask());
        return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  bool _isEditableTextFocused() {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null) {
      return false;
    }
    return focusContext.widget is EditableText ||
        focusContext.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool get _hasAccountSelector {
    return widget.selectedAccountId != null &&
        widget.accountIds.isNotEmpty &&
        widget.accountLabelFor != null &&
        widget.onAccountSelected != null;
  }

  bool get _canWrite =>
      !_davTaskReadOnly &&
      !_saving &&
      (widget.isCreate
          ? widget.capabilities.canCreateTasks
          : widget.capabilities.canUpdateTasks);

  bool get _supportsIcalFields =>
      widget.capabilities.supportsIcalPriority ||
      widget.capabilities.supportsPercentComplete ||
      widget.capabilities.supportsTaskStatus ||
      widget.capabilities.supportsCompletedDateTime ||
      widget.capabilities.supportsLocation ||
      widget.capabilities.supportsUrl ||
      widget.capabilities.supportsClassification ||
      widget.capabilities.supportsMultipleReminders ||
      widget.capabilities.supportsAdvancedRecurrence ||
      widget.capabilities.supportsPinning ||
      widget.capabilities.supportsSubtaskVisibility;

  Widget _accountRow() {
    final l10n = context.l10n;
    final labelFor = widget.accountLabelFor!;
    final secondaryLabelFor = widget.accountSecondaryLabelFor;
    return BusyMaxComboRow<String>(
      title: l10n.account,
      leading: const Icon(YaruIcons.user),
      subtitle: secondaryLabelFor?.call(widget.selectedAccountId!),
      values: widget.accountIds,
      selected: widget.selectedAccountId!,
      labelFor: labelFor,
      enabled: !_saving,
      onSelected: (value) {
        if (!_saving) widget.onAccountSelected!(value);
      },
    );
  }

  Widget _listRow(TaskDetailsDraft draft, String listValue) {
    final l10n = context.l10n;
    if (widget.taskLists.isEmpty) {
      return BusyMaxActionRow(
        title: l10n.list,
        leading: const Icon(YaruIcons.task_list),
        subtitle: listValue.isEmpty ? null : listValue,
        enabled: false,
      );
    }
    final canSelectList =
        widget.allowTaskListSelection ??
        widget.capabilities.supportsCrossListMove;
    if (!canSelectList) {
      return BusyMaxActionRow(
        title: l10n.list,
        leading: const Icon(YaruIcons.task_list),
        subtitle: listValue.isEmpty ? null : listValue,
        enabled: false,
        tooltip: widget.capabilities.supportsCrossListMove
            ? null
            : l10n.microsoftMoveUnsupported,
      );
    }
    return BusyMaxComboRow<String>(
      title: l10n.list,
      leading: const Icon(YaruIcons.task_list),
      subtitle: widget.accountLabel,
      values: [for (final list in widget.taskLists) list.id],
      selected: draft.taskListId,
      enabled: !_saving && (widget.isCreate || _canWrite),
      labelFor: (value) => _listTitle(value) ?? l10n.noneValue,
      onSelected: (value) => _updateDraft(draft.copyWith(taskListId: value)),
    );
  }

  List<Widget> _startRows(TaskDetailsDraft draft, bool scheduledAllDay) {
    final l10n = context.l10n;
    return [
      DesktopDateValueRow(
        label: l10n.startDate,
        date: draft.microsoftStartDate,
        enabled: _canWrite,
        onChanged: (value) =>
            _updateDraft(draft.copyWith(microsoftStartDate: value)),
        onClear: () => unawaited(_clearScheduledDate(draft, due: false)),
      ),
      if (!scheduledAllDay)
        DesktopTimeValueRow(
          label: l10n.startTime,
          time: draft.microsoftStartTime,
          enabled: _canWrite,
          onChanged: (value) =>
              _updateDraft(draft.copyWith(microsoftStartTime: value)),
          timeZone: draft.microsoftStartTimeZone,
          onTimeZoneChanged: (value) =>
              _updateDraft(draft.copyWith(microsoftStartTimeZone: value)),
          onValidityChanged: (valid) =>
              _setTimeFieldValidity(_TaskTimeField.start, valid),
          useNativePicker: widget.useNativeDatePicker,
        ),
    ];
  }

  Future<void> _clearScheduledDate(
    TaskDetailsDraft draft, {
    required bool due,
  }) async {
    final relatedIndexes = <int>[];
    for (var index = 0; index < draft.alarms.length; index += 1) {
      final alarm = draft.alarms[index];
      if (alarm.relativeOffset != null && alarm.isRelatedToDue == due) {
        relatedIndexes.add(index);
      }
    }

    var alarms = draft.alarms;
    if (relatedIndexes.isNotEmpty) {
      final reference = draft.reminderReferenceUtc(
        due: due,
        localTimeZone: widget.localTimeZone,
      );
      final choice = await showBusyMaxModalDialog<_RelatedReminderChoice>(
        context,
        barrierColor: widget.dialogBarrierColor,
        barrierDismissible: false,
        builder: (dialogContext) => BusyMaxDialogShell(
          title: dialogContext.l10n.relatedRemindersTitle,
          actions: [
            BusyMaxPushButton.standard(
              autofocus: true,
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(dialogContext.l10n.cancel),
            ),
            BusyMaxPushButton.destructive(
              context: dialogContext,
              onPressed: () =>
                  Navigator.pop(dialogContext, _RelatedReminderChoice.discard),
              child: Text(dialogContext.l10n.discardRelatedReminders),
            ),
            BusyMaxPushButton.suggested(
              onPressed: reference == null
                  ? null
                  : () => Navigator.pop(
                      dialogContext,
                      _RelatedReminderChoice.keepAbsolute,
                    ),
              child: Text(dialogContext.l10n.keepRelatedReminders),
            ),
          ],
          children: [
            Text(
              dialogContext.l10n.relatedRemindersDescription(
                relatedIndexes.length,
              ),
            ),
          ],
        ),
      );
      if (!mounted || choice == null) return;
      final related = relatedIndexes.toSet();
      alarms = switch (choice) {
        _RelatedReminderChoice.discard => [
          for (var index = 0; index < draft.alarms.length; index += 1)
            if (!related.contains(index)) draft.alarms[index],
        ],
        _RelatedReminderChoice.keepAbsolute => [
          for (var index = 0; index < draft.alarms.length; index += 1)
            if (related.contains(index))
              draft.alarms[index].withAbsoluteTrigger(
                reference!.add(draft.alarms[index].relativeOffset!),
              )
            else
              draft.alarms[index],
        ],
      };
    }

    final noOtherDate = due
        ? draft.microsoftStartDate == null
        : draft.dueDate == null;
    _updateDraft(
      due
          ? draft.copyWith(
              dueDate: null,
              microsoftDueTime: widget.capabilities.supportsDueTime
                  ? null
                  : draft.microsoftDueTime,
              recurrenceJson: noOtherDate ? null : draft.recurrenceJson,
              alarms: alarms,
            )
          : draft.copyWith(
              microsoftStartDate: null,
              microsoftStartTime: null,
              recurrenceJson: noOtherDate ? null : draft.recurrenceJson,
              alarms: alarms,
            ),
    );
  }

  Widget _taskScheduleError(TaskScheduleIssue issue) {
    final message = switch (issue) {
      TaskScheduleIssue.dueBeforeStart => context.l10n.taskDueBeforeStart,
      TaskScheduleIssue.mixedTimeModes =>
        context.l10n.taskStartDueTimeModeMismatch,
      TaskScheduleIssue.none => '',
    };
    final color = Theme.of(context).colorScheme.error;
    return Padding(
      key: const ValueKey('task-schedule-error'),
      padding: const EdgeInsets.fromLTRB(
        BusyMaxSpacing.lg,
        BusyMaxSpacing.xs,
        BusyMaxSpacing.lg,
        BusyMaxSpacing.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 16, color: color),
          const SizedBox(width: BusyMaxSpacing.xs),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }

  bool get _supportsScheduledTimeMode {
    return widget.capabilities.supportsDueTime ||
        widget.capabilities.supportsStartDateTime;
  }

  bool _isScheduledAllDay(TaskDetailsDraft draft) {
    final hasDueTime =
        widget.capabilities.supportsDueTime && draft.microsoftDueTime != null;
    final hasStartTime =
        widget.capabilities.supportsStartDateTime &&
        draft.microsoftStartTime != null;
    return !hasDueTime && !hasStartTime;
  }

  void _setScheduledAllDay(TaskDetailsDraft draft, bool allDay) {
    if (allDay) {
      _invalidTimeFields
        ..remove(_TaskTimeField.due)
        ..remove(_TaskTimeField.start);
      _updateDraft(
        draft.copyWith(
          microsoftDueTime: widget.capabilities.supportsDueTime
              ? null
              : draft.microsoftDueTime,
          microsoftStartTime: widget.capabilities.supportsStartDateTime
              ? null
              : draft.microsoftStartTime,
        ),
      );
      return;
    }
    final hasDueDate = draft.dueDate != null && draft.dueDate!.isNotEmpty;
    final hasStartDate =
        draft.microsoftStartDate != null &&
        draft.microsoftStartDate!.isNotEmpty;
    final shouldDefaultDueTime =
        widget.capabilities.supportsDueTime && (hasDueDate || !hasStartDate);
    _updateDraft(
      draft.copyWith(
        dueDate: shouldDefaultDueTime
            ? draft.dueDate ?? encodeGoogleDateOnly(DateTime.now())
            : draft.dueDate,
        microsoftDueTime: shouldDefaultDueTime
            ? draft.microsoftDueTime ?? '09:00'
            : draft.microsoftDueTime,
        microsoftStartTime:
            widget.capabilities.supportsStartDateTime && hasStartDate
            ? draft.microsoftStartTime ?? '09:00'
            : draft.microsoftStartTime,
      ),
    );
  }

  Widget _repeatRow(TaskDetailsDraft draft) {
    final l10n = context.l10n;
    final type = _recurrenceType(draft.recurrenceJson);
    final options = _repeatOptions(context);
    return BusyMaxComboRow<String>(
      title: l10n.repeat,
      leading: const Icon(YaruIcons.repeat),
      values: options.keys.toList(),
      selected: type,
      enabled: _canWrite,
      labelFor: (value) => options[value] ?? l10n.repeatNone,
      onSelected: (value) => _updateDraft(
        draft.copyWith(
          recurrenceJson: encodeSimpleTaskRecurrence(
            value,
            due: DateTime.tryParse(draft.dueDate ?? ''),
            start: DateTime.tryParse(draft.microsoftStartDate ?? ''),
            dav: _editingTask.davCollectionId != null,
          ),
        ),
      ),
    );
  }

  Widget _importanceRow(TaskDetailsDraft draft) {
    final l10n = context.l10n;
    final labels = {
      'low': l10n.importanceLow,
      'normal': l10n.importanceNormal,
      'high': l10n.importanceHigh,
    };
    return BusyMaxComboRow<String>(
      title: l10n.importance,
      leading: const Icon(YaruIcons.task_important),
      values: labels.keys.toList(),
      selected: draft.importance,
      enabled: _canWrite,
      labelFor: (value) => labels[value] ?? l10n.importanceNormal,
      onSelected: (value) => _updateDraft(draft.copyWith(importance: value)),
    );
  }

  Widget _categoriesRow(TaskDetailsDraft draft) {
    final l10n = context.l10n;
    final editor = BusyMaxCategoryEditorRow(
      title: l10n.categories,
      addLabel: l10n.addCategory,
      categories: draft.categories,
      suggestions: widget.categorySuggestions,
      adding: _addingCategory,
      inputKey: const Key('task-category-input'),
      onAddPressed: () {
        setState(() {
          _addingCategory = true;
        });
      },
      onSubmitted: (value) => _addCategory(draft, value),
      onCancelAdding: () {
        setState(() {
          _addingCategory = false;
        });
      },
      onDeleted: (category) => _removeCategory(draft, category),
    );
    if (widget.provider != BusyProvider.microsoft) return editor;
    try {
      ProviderScope.containerOf(context, listen: false);
    } on StateError {
      return editor;
    }
    return Column(
      children: [
        editor,
        Consumer(
          builder: (context, ref, _) {
            final lookup = ref.watch(
              microsoftMasterCategoriesProvider(_editingTask.accountId),
            );
            return lookup.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => BusyMaxPushButton.standard(
                onPressed: () async {
                  _consentCancellation?.cancel();
                  final consent = AuthorizationCancellation();
                  _consentCancellation = consent;
                  try {
                    try {
                      await ref
                          .read(microsoftCategoryAuthorizationProvider)
                          ?.authorizeCategoryAccess(
                            _editingTask.accountId,
                            cancellation: consent,
                          );
                      if (!mounted || consent.isCancelled) return;
                      ref.invalidate(
                        microsoftMasterCategoriesProvider(
                          _editingTask.accountId,
                        ),
                      );
                    } on Object {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(l10n.outlookCategoriesUnavailable),
                          ),
                        );
                      }
                    }
                  } finally {
                    consent.cancel();
                    if (identical(_consentCancellation, consent)) {
                      _consentCancellation = null;
                    }
                  }
                },
                child: Text(l10n.loadOutlookCategories),
              ),
              data: (catalog) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final category in catalog)
                    BusyMaxPushButton.standard(
                      onPressed: () =>
                          (_draft ?? draft).categories.contains(
                            category.displayName,
                          )
                          ? _removeCategory(draft, category.displayName)
                          : _addCategory(draft, category.displayName),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (microsoftCategorySwatchArgb(category.color)
                              case final swatch?) ...[
                            Container(
                              width: 12,
                              height: 12,
                              color: Color(swatch),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Text(category.displayName),
                        ],
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  void _addCategory(TaskDetailsDraft draft, String value) {
    final currentDraft = _draft ?? draft;
    final category = value.trim();
    if (category.isEmpty ||
        currentDraft.categories.any(
          (existing) => existing.toLowerCase() == category.toLowerCase(),
        )) {
      return;
    }
    setState(() {
      _addingCategory = false;
    });
    _updateDraft(
      currentDraft.copyWith(categories: [...currentDraft.categories, category]),
    );
  }

  void _removeCategory(TaskDetailsDraft draft, String category) {
    final currentDraft = _draft ?? draft;
    _updateDraft(
      currentDraft.copyWith(
        categories: [
          for (final value in currentDraft.categories)
            if (value != category) value,
        ],
      ),
    );
  }

  Future<void> _save() async {
    if (!_canWrite ||
        _saving ||
        _attachmentsKey.currentState?.finishLink() == false) {
      return;
    }
    final draft = _draft;
    if (draft == null ||
        _saving ||
        !_canWrite ||
        draft.scheduleIssueFor(widget.capabilities) != TaskScheduleIssue.none ||
        !draft.hasValidTaskUrlFor(widget.capabilities) ||
        !_timeFieldsAreValid(draft, _isScheduledAllDay(draft))) {
      return;
    }
    final patch = draft.toPatch(
      _editingTask,
      widget.capabilities,
      localTimeZone: widget.localTimeZone,
    );
    if (draft.hasNewPastReminder(
      original: widget.isCreate ? null : _editingTask,
      capabilities: widget.capabilities,
      localTimeZone: widget.localTimeZone,
      now: DateTime.now(),
    )) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.reminderTimeInPast)));
      return;
    }
    setState(() {
      _saving = true;
    });
    try {
      await widget.onSave(draft, patch);
      if (!mounted) {
        return;
      }
      _cleanDraftBaseline = draft;
      widget.onDirtyChanged?.call(false);
      widget.onSaved?.call();
    } on TaskSavePartialException catch (error) {
      if (!mounted) return;
      _editingTask = error.committedTask;
      _draft = TaskDetailsDraft.fromTask(
        error.committedTask,
        widget.localTimeZone,
      ).copyWith(taskListId: draft.taskListId);
      _titleController.text = _draft!.title;
      _notesController.text = _draft!.notes;
      _cleanDraftBaseline = TaskDetailsDraft.fromTask(
        error.committedTask,
        widget.localTimeZone,
      );
      widget.onDraftChanged?.call(_draft!);
      widget.onDirtyChanged?.call(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.taskMoveAfterSaveFailed)),
      );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is TaskDraftConflictException ||
                    error is TaskOccurrenceChangedException
                ? context.l10n.taskDraftConflict
                : error is DavException &&
                      error.code == 'DavTaskReminderRequiresAnchor'
                ? context.l10n.taskReminderRequiresAnchor
                : error is DavException &&
                      error.code == 'DavTaskDurationRequiresStart'
                ? context.l10n.taskDurationRequiresStart
                : error is DavException &&
                      error.kind == DavErrorKind.maximumResourceSize
                ? error.safeMessage
                : context.l10n.operationFailed,
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  Future<void> _cancel() async {
    if (_saving) return;
    final draft = _draft;
    final hasChanges = _hasEditorChanges(draft);
    if (hasChanges) {
      final discard = await showBusyMaxConfirm(
        context,
        title: context.l10n.discardChanges,
        message: context.l10n.discardChangesConfirmation,
        confirmLabel: context.l10n.discardChangesAction,
        destructive: true,
        barrierColor: widget.dialogBarrierColor,
      );
      if (!discard || !mounted) {
        return;
      }
    }
    _loadDraft(_editingTask, force: true);
    widget.onCancel();
  }

  Future<void> _confirmTaskSelectionChange(TaskEntity nextTask) async {
    if (_confirmingTaskSwitch) {
      return;
    }
    _confirmingTaskSwitch = true;
    final previousTask = _editingTask;
    final discard = await showBusyMaxConfirm(
      context,
      title: context.l10n.discardChanges,
      message: context.l10n.discardChangesConfirmation,
      confirmLabel: context.l10n.discardChangesAction,
      destructive: true,
      barrierColor: widget.dialogBarrierColor,
    );
    if (!mounted) {
      return;
    }
    _confirmingTaskSwitch = false;
    if (discard) {
      _loadDraft(nextTask, force: true);
    } else {
      widget.onTaskSwitchCancelled?.call(previousTask);
    }
  }

  Widget _subtasksSection() {
    final l10n = context.l10n;
    final hierarchy = widget.hierarchy;
    return BusyMaxGroupedList(
      title: l10n.subtasks,
      filled: true,
      children: [
        if (hierarchy.parent case final parent?)
          BusyMaxActionRow(
            key: ValueKey('task-parent-${parent.id}'),
            title: parent.title,
            subtitle: l10n.parent,
            leading: const Icon(Icons.account_tree_outlined),
            trailing: Icon(
              BusyMaxGlyphs.chevronForwardFor(Directionality.of(context)),
            ),
            enabled: !_saving && widget.onHierarchyTaskSelected != null,
            onTap: _saving || widget.onHierarchyTaskSelected == null
                ? null
                : () => unawaited(widget.onHierarchyTaskSelected!(parent)),
          ),
        for (final subtask in hierarchy.subtasks) _subtaskRow(subtask),
        BusyMaxActionRow(
          key: const ValueKey('create-subtask-action'),
          title: l10n.createSubtask,
          leading: Icon(
            BusyMaxGlyphs.subdirectoryFor(Directionality.of(context)),
          ),
          enabled:
              _canWrite &&
              widget.capabilities.canCreateTasks &&
              !_editingTask.googleAssignment.isAssigned &&
              !_creatingSubtask,
          onTap:
              _canWrite &&
                  widget.capabilities.canCreateTasks &&
                  !_editingTask.googleAssignment.isAssigned &&
                  !_creatingSubtask
              ? _createSubtask
              : null,
        ),
      ],
    );
  }

  Widget _subtaskRow(TaskSubtaskEntity subtask) {
    final task = subtask.task;
    final canToggle = _canWrite && widget.onSubtaskCompletionChanged != null;
    final title = Text(
      subtask.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        decoration: subtask.completed ? TextDecoration.lineThrough : null,
        color: subtask.completed
            ? Theme.of(context).colorScheme.onSurfaceVariant
            : Theme.of(context).colorScheme.onSurface,
      ),
    );
    return BusyMaxActionRow(
      key: ValueKey('subtask-${subtask.kind.name}-${subtask.id}'),
      title: subtask.title,
      titleWidget: title,
      leading: Icon(BusyMaxGlyphs.subdirectoryFor(Directionality.of(context))),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          BusyMaxYaruFocusBorder(
            builder: (context, focusNode) => YaruCheckbox(
              value: subtask.completed,
              focusNode: focusNode,
              hasFocusBorder: false,
              onChanged: !canToggle
                  ? null
                  : (value) => unawaited(
                      widget.onSubtaskCompletionChanged!(
                        subtask,
                        value ?? false,
                      ),
                    ),
            ),
          ),
          if (task != null)
            Icon(BusyMaxGlyphs.chevronForwardFor(Directionality.of(context)))
          else if (widget.onChecklistSubtaskRenamed != null ||
              widget.onChecklistSubtaskDeleted != null)
            BusyMaxMenuButton<_ChecklistSubtaskAction>(
              tooltip: MaterialLocalizations.of(context).moreButtonTooltip,
              onSelected: (action) =>
                  unawaited(_handleChecklistSubtaskAction(subtask, action)),
              entries: [
                if (widget.onChecklistSubtaskRenamed != null)
                  BusyMaxMenuEntry(
                    value: _ChecklistSubtaskAction.rename,
                    label: context.l10n.rename,
                    icon: Icons.edit_outlined,
                  ),
                if (widget.onChecklistSubtaskDeleted != null)
                  BusyMaxMenuEntry(
                    value: _ChecklistSubtaskAction.delete,
                    label: context.l10n.delete,
                    icon: YaruIcons.trash,
                    destructive: true,
                  ),
              ],
            ),
        ],
      ),
      enabled:
          !_saving && (task == null || widget.onHierarchyTaskSelected != null),
      onTap: _saving || task == null || widget.onHierarchyTaskSelected == null
          ? null
          : () => unawaited(widget.onHierarchyTaskSelected!(task)),
    );
  }

  Future<void> _handleChecklistSubtaskAction(
    TaskSubtaskEntity subtask,
    _ChecklistSubtaskAction action,
  ) async {
    switch (action) {
      case _ChecklistSubtaskAction.rename:
        final title = await showBusyMaxTextPrompt(
          context,
          title: context.l10n.rename,
          label: context.l10n.title,
          actionLabel: context.l10n.save,
          initialValue: subtask.title,
          barrierColor: widget.dialogBarrierColor,
        );
        final normalized = title?.trim();
        if (normalized == null ||
            normalized.isEmpty ||
            normalized == subtask.title) {
          return;
        }
        if (_saving || !mounted) return;
        await widget.onChecklistSubtaskRenamed?.call(subtask, normalized);
      case _ChecklistSubtaskAction.delete:
        final confirmed = await showBusyMaxConfirm(
          context,
          title: context.l10n.delete,
          message: context.l10n.deleteTaskConfirmation(subtask.title),
          confirmLabel: context.l10n.delete,
          destructive: true,
          barrierColor: widget.dialogBarrierColor,
        );
        if (confirmed && !_saving && mounted) {
          await widget.onChecklistSubtaskDeleted?.call(subtask);
        }
    }
  }

  Future<void> _createSubtask() async {
    if (_saving) return;
    if (!widget.capabilities.canCreateTasks ||
        _editingTask.googleAssignment.isAssigned ||
        _creatingSubtask) {
      return;
    }
    final title = await showBusyMaxTextPrompt(
      context,
      title: context.l10n.newSubtask,
      label: context.l10n.title,
      actionLabel: context.l10n.create,
      barrierColor: widget.dialogBarrierColor,
    );
    if (title == null || title.trim().isEmpty) {
      return;
    }
    setState(() => _creatingSubtask = true);
    try {
      if (_saving || !mounted) return;
      await widget.onCreateSubtask(title.trim());
    } finally {
      if (mounted) setState(() => _creatingSubtask = false);
    }
  }

  Future<void> _deleteTask() async {
    if (_saving || _confirmingDelete || !widget.capabilities.canDeleteTasks) {
      return;
    }
    _confirmingDelete = true;
    try {
      final confirmed = await showBusyMaxConfirm(
        context,
        title: context.l10n.deleteTask,
        message: _editingTask.googleAssignment.isAssigned
            ? '${context.l10n.deleteTaskConfirmation(_editingTask.title)}\n\n${context.l10n.deleteAssignedTaskWarning}'
            : context.l10n.deleteTaskConfirmation(_editingTask.title),
        confirmLabel: context.l10n.delete,
        destructive: true,
        barrierColor: widget.dialogBarrierColor,
      );
      if (confirmed) {
        if (_saving || !mounted) return;
        await widget.onDelete();
      }
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l10n.operationFailed)));
      }
    } finally {
      _confirmingDelete = false;
    }
  }

  Future<void> _openOriginalTask(String url) async {
    final opened = await openScheduleWebLink(url);
    if (!opened && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.eventLinkOpenFailed)));
    }
  }

  Future<void> _downloadTaskAttachment(
    WidgetRef ref,
    MicrosoftTodoAttachmentDto attachment,
  ) async {
    if (!attachment.isFile || safeAttachmentFileName(attachment.name) == null) {
      return;
    }
    final task = _editingTask;
    try {
      final client = ref.read(
        microsoftTodoApiClientForAccountProvider(task.accountId),
      );
      if (client is! MicrosoftTodoAttachmentsApiClient) {
        throw StateError('Microsoft task attachments are unavailable.');
      }
      final bytes = await (client as MicrosoftTodoAttachmentsApiClient)
          .downloadTaskAttachment(
            taskListId: task.taskListId,
            taskId: task.id,
            attachmentId: attachment.id,
          );
      if (!mounted) return;
      await saveAttachmentOnDesktop(name: attachment.name, bytes: bytes);
    } on Object catch (error) {
      _showAttachmentError(error, task);
    }
  }

  Future<void> _uploadTaskAttachment(WidgetRef ref) async {
    if (_attachmentBusy ||
        !_canWrite ||
        _editingTask.pendingDelete ||
        _editingTask.id.startsWith('local-task-')) {
      return;
    }
    final task = _editingTask;
    _setAttachmentBusy(task, true);
    try {
      final client = ref.read(
        microsoftTodoApiClientForAccountProvider(task.accountId),
      );
      final coordinator = ref.read(attachmentUploadCoordinatorProvider);
      if (client is! MicrosoftTodoAttachmentsApiClient) {
        throw StateError('Microsoft task attachments are unavailable.');
      }
      final file = await openFile();
      if (file == null || !mounted) return;
      final name = safeAttachmentFileName(file.name);
      if (name == null) {
        throw const FormatException('Invalid attachment name.');
      }
      final size = await file.length();
      if (size > 25 * 1024 * 1024) {
        throw StateError('Task file exceeds 25 MB.');
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      await coordinator.uploadTask(
        client: client as MicrosoftTodoAttachmentsApiClient,
        accountId: task.accountId,
        taskListId: task.taskListId,
        taskId: task.id,
        name: name,
        contentType: file.mimeType ?? 'application/octet-stream',
        bytes: bytes,
      );
      _reloadTaskAttachments(task);
    } on Object catch (error) {
      _reloadTaskAttachments(task);
      _showAttachmentError(error, task);
    } finally {
      _setAttachmentBusy(task, false);
    }
  }

  Future<void> _reconcileTaskUpload(WidgetRef ref) async {
    if (_attachmentBusy) return;
    final task = _editingTask;
    _setAttachmentBusy(task, true);
    try {
      final client = ref.read(
        microsoftTodoApiClientForAccountProvider(task.accountId),
      );
      if (client is! MicrosoftTodoAttachmentsApiClient) return;
      await ref
          .read(attachmentUploadCoordinatorProvider)
          .reconcileTask(
            client: client as MicrosoftTodoAttachmentsApiClient,
            accountId: task.accountId,
            taskListId: task.taskListId,
            taskId: task.id,
          );
      _reloadTaskAttachments(task);
    } on Object catch (error) {
      _showAttachmentError(error, task);
    } finally {
      _setAttachmentBusy(task, false);
    }
  }

  Future<void> _cancelTaskUpload(WidgetRef ref) async {
    if (_attachmentBusy) return;
    final task = _editingTask;
    _setAttachmentBusy(task, true);
    try {
      final client = ref.read(
        microsoftTodoApiClientForAccountProvider(task.accountId),
      );
      if (client is! MicrosoftTodoAttachmentsApiClient) return;
      await ref
          .read(attachmentUploadCoordinatorProvider)
          .cancelTask(
            client: client as MicrosoftTodoAttachmentsApiClient,
            accountId: task.accountId,
            taskListId: task.taskListId,
            taskId: task.id,
          );
      _reloadTaskAttachments(task);
    } on Object catch (error) {
      _showAttachmentError(error, task);
    } finally {
      _setAttachmentBusy(task, false);
    }
  }

  Future<void> _resolveTaskUpload(WidgetRef ref, {required bool exists}) async {
    final task = _editingTask;
    final coordinator = ref.read(attachmentUploadCoordinatorProvider);
    final l10n = context.l10n;
    final confirmed = await showBusyMaxConfirm(
      context,
      title: exists ? l10n.completed : l10n.retry,
      message: l10n.attachmentUploadUnresolved,
      confirmLabel: exists ? l10n.completed : l10n.retry,
    );
    if (confirmed != true || !mounted) return;
    coordinator.resolveUncertainManually(
      AttachmentUploadCoordinator.taskKey(
        task.accountId,
        task.taskListId,
        task.id,
      ),
      exists: exists,
    );
    _reloadTaskAttachments(task);
  }

  Future<void> _deleteTaskAttachment(
    WidgetRef ref,
    MicrosoftTodoAttachmentDto attachment,
  ) async {
    if (_attachmentBusy ||
        !_canWrite ||
        _editingTask.pendingDelete ||
        _editingTask.id.startsWith('local-task-')) {
      return;
    }
    final task = _editingTask;
    _setAttachmentBusy(task, true);
    try {
      final client = ref.read(
        microsoftTodoApiClientForAccountProvider(task.accountId),
      );
      final coordinator = ref.read(attachmentUploadCoordinatorProvider);
      if (client is! MicrosoftTodoAttachmentsApiClient) {
        throw StateError('Microsoft task attachments are unavailable.');
      }
      await (client as MicrosoftTodoAttachmentsApiClient).deleteTaskAttachment(
        taskListId: task.taskListId,
        taskId: task.id,
        attachmentId: attachment.id,
      );
      coordinator.attachmentRemoved(
        AttachmentUploadCoordinator.taskKey(
          task.accountId,
          task.taskListId,
          task.id,
        ),
        attachment.id,
      );
      _reloadTaskAttachments(task);
    } on Object catch (error) {
      _showAttachmentError(error, task);
    } finally {
      _setAttachmentBusy(task, false);
    }
  }

  void _reloadTaskAttachments(TaskEntity task) {
    if (!mounted) return;
    final key = (
      accountId: task.accountId,
      taskListId: task.taskListId,
      taskId: task.id,
    );
    final container = ProviderScope.containerOf(context, listen: false);
    container.invalidate(microsoftTaskAttachmentsProvider(key));
    if (_taskKey(task) != _taskKey(_editingTask)) return;
    final future = container.read(microsoftTaskAttachmentsProvider(key).future);
    setState(() {
      _attachmentsFuture = future;
    });
  }

  void _setAttachmentBusy(TaskEntity task, bool busy) {
    if (!mounted) return;
    setState(() {
      if (busy) {
        _attachmentBusyTasks.add(_taskKey(task));
      } else {
        _attachmentBusyTasks.remove(_taskKey(task));
      }
    });
  }

  void _showAttachmentError(Object error, TaskEntity task) {
    if (!mounted || _taskKey(task) != _taskKey(_editingTask)) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.exportFailed('$error'))),
    );
  }

  void _loadDraft(TaskEntity task, {required bool force}) {
    final taskKey = _taskKey(task);
    if (!force && _loadedTaskKey == taskKey) {
      return;
    }
    final draft =
        widget.initialDraft ??
        TaskDetailsDraft.fromTask(task, widget.localTimeZone);
    _editingTask = task;
    _linkedResourcesFuture = null;
    _attachmentsFuture = null;
    _loadedTaskKey = taskKey;
    _invalidTimeFields.clear();
    _attachmentsKey = GlobalKey<CalDavAttachmentsSectionState>();
    _pendingAttachmentLink = null;
    _draft = draft;
    _cleanDraftBaseline = widget.isCreate
        ? TaskDetailsDraft.fromTask(task, widget.localTimeZone)
        : draft;
    _titleController.text = draft.title;
    _notesController.text = draft.notes;
    widget.onDirtyChanged?.call(false);
  }

  void _updateDraft(TaskDetailsDraft draft) {
    if (!mounted || !_canWrite) return;
    setState(() {
      _draft = draft;
    });
    widget.onDraftChanged?.call(draft);
    widget.onDirtyChanged?.call(_hasEditorChanges(draft));
  }

  void _setTimeFieldValidity(_TaskTimeField field, bool valid) {
    final changed = valid
        ? _invalidTimeFields.remove(field)
        : _invalidTimeFields.add(field);
    if (changed) {
      setState(() {});
      widget.onDirtyChanged?.call(_hasEditorChanges(_draft));
    }
  }

  bool _hasEditorChanges(TaskDetailsDraft? draft) {
    if (draft == null) {
      return false;
    }
    return _hasDraftChanges(draft) ||
        (_pendingAttachmentLink?.text.isNotEmpty ?? false) ||
        !_timeFieldsAreValid(draft, _isScheduledAllDay(draft));
  }

  bool _timeFieldsAreValid(TaskDetailsDraft draft, bool scheduledAllDay) {
    if (!scheduledAllDay &&
        widget.capabilities.supportsDueTime &&
        _invalidTimeFields.contains(_TaskTimeField.due)) {
      return false;
    }
    if (!scheduledAllDay &&
        widget.capabilities.supportsStartDateTime &&
        _invalidTimeFields.contains(_TaskTimeField.start)) {
      return false;
    }
    if (widget.capabilities.supportsReminderDateTime &&
        draft.microsoftReminderEnabled &&
        _invalidTimeFields.contains(_TaskTimeField.reminder)) {
      return false;
    }
    return true;
  }

  bool _hasDraftChanges(TaskDetailsDraft? draft) {
    if (draft == null) {
      return false;
    }
    final baseline = _cleanDraftBaseline;
    if (baseline != null && baseline.taskId == draft.taskId) {
      return !draft.hasSameValues(baseline);
    }
    return draft.differsFrom(
      _editingTask,
      widget.capabilities,
      localTimeZone: widget.localTimeZone,
    );
  }

  String? _listTitle(String listId) {
    for (final list in widget.taskLists) {
      if (list.id == listId) {
        return list.title;
      }
    }
    return null;
  }

  List<Widget> _reminderRows(TaskDetailsDraft draft) {
    final l10n = context.l10n;
    if (!draft.microsoftReminderEnabled) {
      return [
        BusyMaxActionRow(
          title: l10n.addReminder,
          titleWidget: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(YaruIcons.plus, size: BusyMaxSizes.iconSm),
                const SizedBox(width: BusyMaxSpacing.xs),
                Text(
                  l10n.addReminder,
                  style: _taskEditorProminentActionStyle(context),
                ),
              ],
            ),
          ),
          enabled: _canWrite,
          onTap: _canWrite
              ? () {
                  final value = TaskDetailsDraft.newReminderDefault(
                    dueDate: draft.dueDate,
                    timeZone:
                        draft.microsoftReminderTimeZone ?? widget.localTimeZone,
                    now: DateTime.now(),
                  );
                  _updateDraft(
                    draft.copyWith(
                      microsoftReminderEnabled: true,
                      microsoftReminderDate: encodeGoogleDateOnly(value),
                      microsoftReminderTime:
                          '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}',
                    ),
                  );
                }
              : null,
        ),
      ];
    }

    return [
      DesktopDateValueRow(
        label: l10n.reminderDate,
        date: draft.microsoftReminderDate,
        enabled: _canWrite,
        onChanged: (value) =>
            _updateDraft(draft.copyWith(microsoftReminderDate: value)),
        onClear: () =>
            _updateDraft(draft.copyWith(microsoftReminderDate: null)),
      ),
      DesktopTimeValueRow(
        label: l10n.reminderTime,
        time: draft.microsoftReminderTime,
        enabled: _canWrite,
        onChanged: (value) =>
            _updateDraft(draft.copyWith(microsoftReminderTime: value)),
        timeZone: draft.microsoftReminderTimeZone,
        onTimeZoneChanged: (value) =>
            _updateDraft(draft.copyWith(microsoftReminderTimeZone: value)),
        onValidityChanged: (valid) =>
            _setTimeFieldValidity(_TaskTimeField.reminder, valid),
        useNativePicker: widget.useNativeDatePicker,
      ),
      BusyMaxActionRow(
        title: l10n.removeReminder,
        leading: const Icon(YaruIcons.window_close),
        enabled: _canWrite,
        onTap: _canWrite
            ? () {
                _invalidTimeFields.remove(_TaskTimeField.reminder);
                _updateDraft(
                  draft.copyWith(
                    microsoftReminderEnabled: false,
                    microsoftReminderDate: null,
                    microsoftReminderTime: null,
                  ),
                );
              }
            : null,
      ),
    ];
  }
}

enum _ChecklistSubtaskAction { rename, delete }

TextStyle? _taskEditorProminentActionStyle(
  BuildContext context, {
  Color? color,
  FontWeight fontWeight = FontWeight.w600,
}) {
  return Theme.of(context).textTheme.labelLarge
      ?.copyWith(color: color, fontWeight: fontWeight);
}

enum _TaskTimeField { due, start, reminder }

enum _RelatedReminderChoice { discard, keepAbsolute }

class _TaskDetailsHeader extends StatelessWidget {
  const _TaskDetailsHeader({
    required this.title,
    required this.cancelLabel,
    required this.saveLabel,
    required this.saving,
    required this.canSave,
    required this.onCancel,
    required this.onSave,
  });

  final String title;
  final String cancelLabel;
  final String saveLabel;
  final bool saving;
  final bool canSave;
  final VoidCallback onCancel;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return BusyMaxEditorHeader(
      title: title,
      cancelLabel: cancelLabel,
      saveLabel: saveLabel,
      onCancel: onCancel,
      onSave: canSave ? onSave : null,
      saving: saving,
    );
  }
}

String _taskKey(TaskEntity task) =>
    '${task.accountId}/${task.taskListId}/${task.id}';

bool _taskChanged(TaskEntity oldTask, TaskEntity newTask) {
  return oldTask.updatedLocalAtUtc != newTask.updatedLocalAtUtc ||
      oldTask.title != newTask.title ||
      oldTask.notes != newTask.notes ||
      oldTask.dueUtc != newTask.dueUtc ||
      oldTask.microsoftDueDateTime != newTask.microsoftDueDateTime ||
      oldTask.microsoftDueTimeZone != newTask.microsoftDueTimeZone ||
      oldTask.microsoftStartDateTime != newTask.microsoftStartDateTime ||
      oldTask.microsoftStartTimeZone != newTask.microsoftStartTimeZone ||
      oldTask.microsoftReminderDateTime != newTask.microsoftReminderDateTime ||
      oldTask.microsoftReminderTimeZone != newTask.microsoftReminderTimeZone ||
      oldTask.microsoftIsReminderOn != newTask.microsoftIsReminderOn ||
      oldTask.recurrenceJson != newTask.recurrenceJson ||
      oldTask.importance != newTask.importance ||
      oldTask.categoriesJson != newTask.categoriesJson ||
      oldTask.icalPriority != newTask.icalPriority ||
      oldTask.percentComplete != newTask.percentComplete ||
      oldTask.providerStatus != newTask.providerStatus ||
      oldTask.completedUtc != newTask.completedUtc ||
      oldTask.taskLocation != newTask.taskLocation ||
      oldTask.taskUrl != newTask.taskUrl ||
      oldTask.taskClassification != newTask.taskClassification ||
      oldTask.taskPinned != newTask.taskPinned ||
      oldTask.taskHideSubtasks != newTask.taskHideSubtasks ||
      oldTask.taskHideCompletedSubtasks != newTask.taskHideCompletedSubtasks ||
      oldTask.taskAlarmsJson != newTask.taskAlarmsJson;
}

Map<String, String> _repeatOptions(BuildContext context) {
  final l10n = context.l10n;
  return {
    'none': l10n.repeatNone,
    'daily': l10n.repeatDaily,
    'weekly': l10n.repeatWeekly,
    'absoluteMonthly': l10n.repeatMonthly,
    'absoluteYearly': l10n.repeatYearly,
  };
}

String _recurrenceType(String? recurrenceJson) {
  if (recurrenceJson == null || recurrenceJson.isEmpty) {
    return 'none';
  }
  try {
    final decoded = jsonDecode(recurrenceJson);
    if (decoded is Map) {
      final pattern = decoded['pattern'];
      if (pattern is Map) {
        return pattern['type']?.toString() ?? 'none';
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
    return 'none';
  }
  return 'none';
}
