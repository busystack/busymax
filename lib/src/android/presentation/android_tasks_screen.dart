import 'dart:async';
import 'dart:convert';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busymax_android_platform/busymax_android_platform.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_bootstrap.dart';
import '../../dav/dav_errors.dart';
import '../../dav/ical/ical_attachments.dart';
import '../../dav/ical/ical_task_alarm.dart';
import '../../dav/mutation/dav_mutation_patch.dart';
import '../../db/creation_receipt_store.dart';
import '../../features/accounts/data/accounts_repository.dart';
import '../../features/attachments/dav_attachment_providers.dart';
import '../../features/attachments/presentation/dav_attachments_section.dart';
import '../../features/maps/application/external_location_launcher.dart';
import '../../features/maps/application/location_destination_resolver.dart';
import '../../features/maps/domain/location_result.dart';
import '../../features/people/dav_item_people_providers.dart';
import '../../features/people/presentation/dav_item_participants_editor.dart';
import '../../features/people/presentation/dav_item_people_details.dart';
import '../../features/recurrence/domain/event_recurrence_codec.dart';
import '../../features/recurrence/domain/recurrence_rule.dart';
import '../../features/recurrence/presentation/recurrence_summary.dart';
import '../../features/schedule/application/schedule_icalendar.dart';
import '../../features/schedule/presentation/schedule_event_details_format.dart';
import '../../features/task_lists/data/task_lists_repository.dart';
import '../../features/tasks/application/save_task_draft.dart';
import '../../features/tasks/application/task_editor_providers.dart';
import '../../features/tasks/data/tasks_repository.dart';
import '../../features/tasks/domain/task_capabilities.dart';
import '../../features/tasks/presentation/dav_task_assignment_editor.dart';
import '../../features/tasks/presentation/task_alarm_label.dart';
import '../../features/tasks/presentation/task_details_draft.dart';
import '../../features/tasks/presentation/task_recurrence.dart';
import '../../l10n/l10n.dart';
import '../../providers/busy_provider.dart';
import '../../schedule/schedule_filters.dart';
import '../../schedule/schedule_item.dart';
import '../android_creation_recovery.dart';
import '../android_draft_recovery.dart';
import '../android_notifications.dart';
import 'android_date_picker.dart';
import 'android_draft_editor.dart';
import 'android_microsoft_categories.dart';
import 'android_editor_group.dart';
import 'android_journal_controls.dart';
import 'android_journal_dialog.dart';
import 'android_microsoft_task_resources.dart';
import 'android_recurrence_dialog.dart';
import 'android_relative_alarm_dialog.dart';
import 'android_task_hierarchy.dart';
import 'android_task_recovery.dart';
import 'android_time_zone_picker.dart';

part 'android_task_editor_navigation.dart';

enum AndroidTaskEditorAction { created, updated, deleted, moved }

class AndroidTaskEditorResult {
  const AndroidTaskEditorResult({
    required this.action,
    required this.accountId,
    required this.taskListId,
    required this.taskId,
    this.previousTaskListId,
    this.completed,
    this.occurrenceKey,
  });

  final AndroidTaskEditorAction action;
  final String accountId;
  final String taskListId;
  final String taskId;
  final String? previousTaskListId;
  final bool? completed;
  final String? occurrenceKey;
}

Future<TaskListEntity?> selectAndroidTaskList(
  BuildContext context,
  List<TaskListEntity> lists, {
  required String title,
  Map<String, String> accountLabels = const {},
  bool alwaysPrompt = false,
}) {
  if (lists.length == 1 && !alwaysPrompt) {
    return Future.value(lists.single);
  }
  return showModalBottomSheet<TaskListEntity>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(title: Text(title)),
          for (final list in lists)
            ListTile(
              leading: const Icon(Icons.checklist_outlined),
              title: Text(list.title),
              subtitle: Text(accountLabels[list.accountId] ?? list.accountId),
              onTap: () => Navigator.pop(sheetContext, list),
            ),
        ],
      ),
    ),
  );
}

class AndroidTaskEditor extends ConsumerStatefulWidget {
  const AndroidTaskEditor({
    super.key,
    required this.accountId,
    required this.provider,
    this.task,
    this.creationList,
    this.initialDue,
    this.accountLabel,
    this.listLabel,
    this.onMutationStarted,
    this.onMutationCommitted,
    this.onMutationFailed,
  });
  final String accountId;
  final BusyProvider provider;
  final TaskEntity? task;
  final TaskListEntity? creationList;
  final DateTime? initialDue;
  final String? accountLabel;
  final String? listLabel;
  final ValueChanged<AndroidTaskEditorResult>? onMutationStarted;
  final ValueChanged<AndroidTaskEditorResult>? onMutationCommitted;
  final VoidCallback? onMutationFailed;
  @override
  ConsumerState<AndroidTaskEditor> createState() => _AndroidTaskEditorState();
}

class _AndroidTaskEditorState
    extends AndroidDraftEditorState<AndroidTaskEditor> {
  Future<ExternalLocationDestination?>? _savedLocation;
  final _attachmentsKey = GlobalKey<CalDavAttachmentsSectionState>();
  DavPendingAttachmentLink? _pendingAttachmentLink;
  late String _creationAccountId = widget.accountId;
  late BusyProvider _creationProvider = widget.provider;
  String get _accountId =>
      widget.task == null ? _creationAccountId : widget.accountId;
  BusyProvider get _provider =>
      widget.task == null ? _creationProvider : widget.provider;

  late TaskDetailsDraft _draft = widget.task == null
      ? TaskDetailsDraft.forCreation(
          taskListId: widget.creationList!.id,
          provider: _provider,
          timeZone: ref.read(localTimeZoneProvider),
          due: widget.initialDue,
          scheduledAllDay:
              widget.initialDue == null ||
              (widget.initialDue!.hour == 0 && widget.initialDue!.minute == 0),
        )
      : TaskDetailsDraft.fromTask(
          widget.task!,
          ref.read(localTimeZoneProvider),
        );
  late final TextEditingController _title = TextEditingController(
    text: _draft.title,
  );
  late final TextEditingController _notes = TextEditingController(
    text: _draft.notes,
  );
  late final TextEditingController _location = TextEditingController(
    text: _draft.location,
  );
  late final TextEditingController _url = TextEditingController(
    text: _draft.taskUrl,
  );
  bool _undatedAllDay = true;
  bool get _hasScheduledDate =>
      _draft.dueDate != null || _draft.microsoftStartDate != null;
  bool get _scheduledAllDay => _hasScheduledDate
      ? _draft.microsoftDueTime == null && _draft.microsoftStartTime == null
      : _undatedAllDay;
  bool _showValidation = false;
  final _titleFocus = FocusNode();
  final _formScroll = ScrollController();
  final _titleFieldKey = GlobalKey();
  final _urlFieldKey = GlobalKey();
  var _validationGeneration = 0;
  final _urlFocus = FocusNode();
  final _timingFeedbackKey = GlobalKey();
  late TaskEntity? _observedTask = widget.task;
  TaskEntity? _recoveryComparisonTask;
  bool _recoveryBaselineUnavailable = false;
  String? _recoveryOriginalBaseTitle;
  String? _creationId;
  String? _pendingMoveDestinationId;
  List<_AndroidTaskEditorState> _hierarchyAncestors = const [];
  _TaskEditorNavigator? _editorNavigator;
  bool _hierarchyNavigationPending = false;
  late TaskDetailsDraft _initialDraft = _draft;
  late RecurrenceFrequency _recurrenceFrequency = _taskRecurrence().frequency;

  TaskCollectionCapabilities get _capabilities => switch (_provider) {
    BusyProvider.appleICloud || BusyProvider.nextcloud || BusyProvider.caldav =>
      ref
              .read(
                davTaskCollectionCapabilitiesProvider((
                  accountId: _accountId,
                  taskListId: _draft.taskListId,
                )),
              )
              .valueOrNull ??
          noTaskCollectionCapabilities,
    BusyProvider.microsoft => adapterDefaultTaskCapabilities(_provider),
    BusyProvider.google => noTaskCollectionCapabilities,
    BusyProvider.deviceCalendars ||
    BusyProvider.webCal => noTaskCollectionCapabilities,
  };

  bool _davTaskReadOnly = false;

  bool get _canWrite =>
      !_davTaskReadOnly &&
      widget.task?.recurrenceIdKey == null &&
      !saving &&
      !_hierarchyNavigationPending &&
      recovery.ready &&
      (widget.task == null
          ? _capabilities.canCreateTasks
          : _capabilities.canUpdateTasks);

  bool get _canNavigateHierarchy =>
      !saving &&
      !_hierarchyNavigationPending &&
      recovery.ready &&
      ModalRoute.of(context)?.isCurrent != false;

  bool get _hasDraftEdits => !_draft.hasSameValues(_initialDraft);

  @override
  bool get hasPendingEdits =>
      (_pendingAttachmentLink?.text.isNotEmpty ?? false) ||
      _hasDraftEdits ||
      _pendingMoveDestinationId != null;

  @override
  String get recoveryKey => widget.task == null
      ? 'busymax.android.task-draft.v2.new.'
            '${base64Url.encode(utf8.encode(_creationIntentKey))}'
      : androidTaskRecoveryKey(
          _accountId,
          _initialDraft.taskListId,
          widget.task!.id,
        );

  String get _creationIntentKey => _taskCreationIntentKey(
    widget.accountId,
    widget.creationList?.id ?? _initialDraft.taskListId,
    widget.provider,
    widget.initialDue,
  );

  @override
  void initState() {
    super.initState();
    if (widget.task == null) _creationId = newAndroidCreationId();
    _resolveSavedLocation();
  }

  void _resolveSavedLocation() {
    final task = _observedTask ?? widget.task;
    if (task == null || !_provider.isDav) {
      return;
    }
    _savedLocation =
        LocationDestinationResolver(
          ref.read(locationResolutionRepositoryProvider),
        ).resolveSaved(
          location: task.taskLocation ?? '',
          nativePoint: task.locationPoint,
          identity: LocationItemIdentity(
            kind: LocationItemKind.task,
            accountId: task.accountId,
            sourceId: task.taskListId,
            itemId: task.id,
          ),
        );
  }

  Widget _savedLocationAction() {
    final task = _observedTask ?? widget.task;
    if (task == null || _draft.location != (task.taskLocation ?? '')) {
      return const SizedBox.shrink();
    }
    return FutureBuilder<ExternalLocationDestination?>(
      future: _savedLocation,
      builder: (context, snapshot) {
        final destination = snapshot.data;
        if (destination == null) {
          return const SizedBox.shrink();
        }
        return TextButton.icon(
          icon: const Icon(Icons.map_outlined),
          label: Text(
            destination.kind == ExternalLocationDestinationKind.link
                ? context.l10n.openLink
                : context.l10n.mapsShow,
          ),
          onPressed: () async {
            final result = await const ExternalLocationLauncher(
              platform: _taskLocationPlatform,
            ).open(destination);
            if (result != ExternalLocationLaunchResult.opened &&
                context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(context.l10n.externalLocationOpenFailed),
                ),
              );
            }
          },
        );
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final sessions = _TaskEditorNavigator.of(context);
    if (!identical(_editorNavigator, sessions)) {
      _editorNavigator?.detach(this);
      _editorNavigator = sessions;
      sessions.attach(this);
    }
    _hierarchyAncestors =
        context
            .dependOnInheritedWidgetOfExactType<_TaskHierarchyEditors>()
            ?.editors ??
        const [];
  }

  @override
  void disposeEditor() {
    _editorNavigator?.detach(this);
    _formScroll.dispose();
    _titleFocus.dispose();
    _urlFocus.dispose();
    _title.dispose();
    _notes.dispose();
    _location.dispose();
    _url.dispose();
  }

  List<Widget> _taskDestinationRows() {
    final accounts = ref.watch(accountsStreamProvider).valueOrNull ?? [];
    final account = accounts.where((a) => a.id == _accountId).firstOrNull;
    final canSelect =
        !saving &&
        recovery.ready &&
        (widget.task == null ||
            (_canWrite && _capabilities.supportsCrossListMove));
    return [
      if (widget.task == null)
        ListTile(
          title: Text(context.l10n.account),
          subtitle: Text(
            account?.selectorLabel ?? widget.accountLabel ?? _accountId,
          ),
          leading: const Icon(Icons.account_circle_outlined),
          enabled: canSelect,
          onTap: canSelect ? _selectCreationAccount : null,
          trailing: const Icon(Icons.expand_more),
        ),
      ListTile(
        title: Text(context.l10n.list),
        subtitle: Text(
          _taskListLabel(_pendingMoveDestinationId ?? _draft.taskListId),
        ),
        leading: const Icon(Icons.checklist_outlined),
        enabled: canSelect,
        onTap: canSelect
            ? (widget.task == null
                  ? _selectCreationDestination
                  : _selectMoveDestination)
            : null,
        trailing: canSelect ? const Icon(Icons.expand_more) : null,
      ),
      if (widget.task != null && !_capabilities.supportsCrossListMove)
        Text(context.l10n.microsoftMoveUnsupported),
    ];
  }

  Future<void> _selectMoveDestination() async {
    if (!_canWrite || !_capabilities.supportsCrossListMove) {
      return;
    }
    try {
      final candidates = await ref
          .read(taskListsRepositoryForAccountProvider(_accountId))
          .listTaskLists();
      final lists = <TaskListEntity>[];
      for (final list in candidates) {
        if (list.pendingDelete) {
          continue;
        }
        final capabilities = _provider.isDav
            ? await ref.read(
                davTaskCollectionCapabilitiesProvider((
                  accountId: _accountId,
                  taskListId: list.id,
                )).future,
              )
            : adapterDefaultTaskCapabilities(_provider);
        if (list.id == _draft.taskListId ||
            capabilities?.canCreateTasks == true) {
          lists.add(list);
        }
      }
      if (!mounted) {
        return;
      }
      final destination = await selectAndroidTaskList(
        context,
        lists,
        title: context.l10n.list,
        alwaysPrompt: true,
        accountLabels: {_accountId: widget.accountLabel ?? _accountId},
      );
      if (destination == null || !mounted || !_canWrite) {
        return;
      }
      setState(
        () => _pendingMoveDestinationId = destination.id == _draft.taskListId
            ? null
            : destination.id,
      );
      await recovery.flush();
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_taskMutationError(error))));
      }
    }
  }

  @override
  String get editorTitle =>
      widget.task == null ? context.l10n.newTask : context.l10n.editTask;

  @override
  Widget buildEditor(BuildContext context) {
    if (_provider.isDav) {
      ref.watch(
        davTaskCollectionCapabilitiesProvider((
          accountId: _accountId,
          taskListId: _draft.taskListId,
        )),
      );
    }
    final capabilities = _capabilities;
    final native = _provider.isDav && capabilities.supportsUrl;
    final observed = _observedTask ?? widget.task;
    _davTaskReadOnly =
        native &&
        observed?.davCollectionId != null &&
        ref
                .watch(
                  davTaskPeopleProvider((
                    accountId: observed!.accountId,
                    taskListId: observed.taskListId,
                    taskId: observed.id,
                  )),
                )
                .valueOrNull
                ?.canEditPeople ==
            false;
    final canWrite = _canWrite;
    final storedLinks = native && observed?.davCollectionId != null
        ? ref.watch(
            davTaskItemLinksProvider((
              accountId: observed!.accountId,
              taskListId: observed.taskListId,
              taskId: observed.id,
            )),
          )
        : null;
    final links = storedLinks?.valueOrNull;
    ref.watch(scheduleTaskListsProvider);
    return editorScaffold(
      onSave: canWrite ? _save : null,
      body: SingleChildScrollView(
        controller: _formScroll,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AndroidEditorGroup(
              children: [
                TextField(
                  key: _titleFieldKey,
                  controller: _title,
                  focusNode: _titleFocus,
                  enabled: canWrite,
                  autofocus: widget.task == null,
                  decoration: InputDecoration(
                    labelText: context.l10n.title,
                    errorText: _showValidation && _draft.title.trim().isEmpty
                        ? context.l10n.invalidCollectionValue
                        : null,
                  ),
                  onChanged: (v) =>
                      setState(() => _draft = _draft.copyWith(title: v)),
                ),
              ],
            ),
            AndroidEditorGroup(
              children: [
                if (_provider == BusyProvider.google && widget.task != null)
                  for (final link in widget.task!.googleSourceLinks)
                    ListTile(
                      leading: const Icon(Icons.open_in_new),
                      title: Text(
                        link.label?.isNotEmpty == true
                            ? link.label!
                            : context.l10n.openInProvider,
                      ),
                      subtitle: Text(link.url),
                      onTap: () async {
                        if (!await openScheduleWebLink(link.url) &&
                            context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(context.l10n.eventLinkOpenFailed),
                            ),
                          );
                        }
                      },
                    ),
                if (native && recovery.ready && widget.task != null)
                  if (widget.task?.recurrenceIdKey != null)
                    DavTaskPeopleDetails(
                      target: (
                        accountId: _accountId,
                        taskListId: widget.task!.taskListId,
                        taskId: widget.task!.id,
                      ),
                      layout: const AndroidJournalControls(),
                      controls: const AndroidJournalControls(),
                    )
                  else
                    DavTaskReplyControls(
                      target: (
                        accountId: _accountId,
                        taskListId: widget.task!.taskListId,
                        taskId: widget.task!.id,
                      ),
                      layout: const AndroidJournalControls(),
                    ),
                if (native &&
                    recovery.ready &&
                    widget.task?.recurrenceIdKey == null)
                  DavTaskAssignmentEditor(
                    key: ValueKey((
                      _accountId,
                      _draft.taskListId,
                      _draft.taskId,
                    )),
                    accountId: _accountId,
                    listId: _draft.taskListId,
                    taskId: widget.task?.id,
                    layout: const AndroidJournalControls(),
                    draft: _draft.assignment,
                    onChanged: canWrite
                        ? (assignment) => setState(
                            () => _draft = _draft.copyWith(
                              assignment: assignment,
                            ),
                          )
                        : null,
                  ),
                if (native &&
                    recovery.ready &&
                    widget.task?.recurrenceIdKey == null)
                  DavTaskParticipantsEditor(
                    target: (
                      accountId: _accountId,
                      taskListId: _draft.taskListId,
                      taskId: widget.task?.id,
                    ),
                    controls: const AndroidJournalControls(),
                    layout: const AndroidJournalControls(),
                    draft: _draft.participants,
                    onChanged: canWrite
                        ? (participants) => setState(
                            () => _draft = _draft.copyWith(
                              participants: participants,
                            ),
                          )
                        : null,
                  ),
                if (native && storedLinks?.hasError == true)
                  Text(context.l10n.attachmentsNotLoaded)
                else if (recovery.ready &&
                    native &&
                    (storedLinks == null || links != null))
                  DavItemAttachmentsEditor(
                    sectionKey: _attachmentsKey,
                    properties:
                        _draft.attachments
                            ?.map((value) => value.toProperty('ATTACH'))
                            .toList() ??
                        editableAttachmentProperties(links),
                    layout: const AndroidJournalControls(),
                    controls: const AndroidJournalControls(),
                    files: androidJournalFiles,
                    pendingLink: _pendingAttachmentLink,
                    onPendingLinkChanged: (pending) =>
                        setState(() => _pendingAttachmentLink = pending),
                    onChanged: canWrite
                        ? (properties) => setState(() {
                            _draft = _draft.copyWith(
                              attachments: properties
                                  .map(DavRawPropertyValue.fromProperty)
                                  .toList(),
                              attachmentsBaseline:
                                  _draft.attachmentsBaseline ??
                                  icalAttachmentInventoryFingerprint(
                                    editableAttachmentProperties(links),
                                  ),
                            );
                          })
                        : null,
                  ),
                if (_provider == BusyProvider.microsoft && observed != null)
                  AndroidMicrosoftTaskResources(
                    key: ValueKey((
                      observed.accountId,
                      observed.taskListId,
                      observed.id,
                    )),
                    task: observed,
                    canWrite: canWrite,
                  ),
              ],
            ),
            AndroidEditorGroup(children: [..._taskDestinationRows()]),
            if (_showValidation &&
                _draft.scheduleIssueFor(capabilities) != TaskScheduleIssue.none)
              Padding(
                key: _timingFeedbackKey,
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _draft.scheduleIssueFor(capabilities) ==
                          TaskScheduleIssue.dueBeforeStart
                      ? context.l10n.taskDueBeforeStart
                      : context.l10n.taskStartDueTimeModeMismatch,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            AndroidEditorGroup(
              title: context.l10n.dueGroup,
              children: [
                if (capabilities.supportsDueTime ||
                    capabilities.supportsStartDateTime)
                  SwitchListTile(
                    title: Text(context.l10n.allDay),
                    value: _scheduledAllDay,
                    onChanged: !canWrite
                        ? null
                        : (allDay) => setState(() {
                            _undatedAllDay = allDay;
                            _draft = _draft.copyWith(
                              microsoftDueTime: allDay
                                  ? null
                                  : _draft.dueDate == null
                                  ? null
                                  : _draft.microsoftDueTime ?? '09:00',
                              microsoftStartTime: allDay
                                  ? null
                                  : _draft.microsoftStartDate == null
                                  ? null
                                  : _draft.microsoftStartTime ?? '09:00',
                            );
                          }),
                  ),
                if (capabilities.supportsDueDate)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event),
                    title: Text(context.l10n.dueDate),
                    subtitle: Text(_draft.dueDate ?? context.l10n.noDate),
                    trailing: _draft.dueDate == null
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: !canWrite
                                ? null
                                : () => _clearScheduledDate(due: true),
                          ),
                    enabled: canWrite,
                    onTap: canWrite ? _pickDue : null,
                  ),
                if (capabilities.supportsDueTime &&
                    _draft.dueDate != null &&
                    !_scheduledAllDay)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.schedule),
                    title: Text(context.l10n.dueTime),
                    subtitle: Text(
                      _draft.microsoftDueTime ?? context.l10n.allDay,
                    ),
                    enabled: canWrite,
                    onTap: canWrite ? _pickDueTime : null,
                  ),
                if (_draft.dueDate != null && _draft.microsoftDueTime != null)
                  ListTile(
                    leading: const Icon(Icons.public),
                    title: Text(context.l10n.selectTimeZone),
                    subtitle: Text(
                      _draft.microsoftDueTimeZone ??
                          ref.read(localTimeZoneProvider),
                    ),
                    onTap: !canWrite
                        ? null
                        : () async {
                            final zone = await showAndroidTimeZonePicker(
                              context,
                              _draft.microsoftDueTimeZone,
                            );
                            if (zone != null && mounted) {
                              setState(
                                () => _draft = _draft.copyWith(
                                  microsoftDueTimeZone: zone,
                                ),
                              );
                            }
                          },
                  ),
              ],
            ),
            AndroidEditorGroup(
              title: context.l10n.startGroup,
              children: [
                if (capabilities.supportsStartDateTime)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.play_arrow_outlined),
                    title: Text(context.l10n.startDate),
                    subtitle: Text(
                      _draft.microsoftStartDate ?? context.l10n.noDate,
                    ),
                    trailing: _draft.microsoftStartDate == null
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: !canWrite
                                ? null
                                : () => _clearScheduledDate(due: false),
                          ),
                    enabled: canWrite,
                    onTap: canWrite ? _pickStartDate : null,
                  ),
                if (capabilities.supportsStartDateTime &&
                    _draft.microsoftStartDate != null &&
                    !_scheduledAllDay)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.schedule),
                    title: Text(context.l10n.startTime),
                    subtitle: Text(
                      _draft.microsoftStartTime ?? context.l10n.allDay,
                    ),
                    enabled: canWrite,
                    onTap: canWrite ? _pickStartTime : null,
                  ),
                if (_draft.microsoftStartDate != null &&
                    _draft.microsoftStartTime != null)
                  ListTile(
                    leading: const Icon(Icons.public),
                    title: Text(context.l10n.selectTimeZone),
                    subtitle: Text(
                      _draft.microsoftStartTimeZone ??
                          ref.read(localTimeZoneProvider),
                    ),
                    onTap: !canWrite
                        ? null
                        : () async {
                            final zone = await showAndroidTimeZonePicker(
                              context,
                              _draft.microsoftStartTimeZone,
                            );
                            if (zone != null && mounted) {
                              setState(
                                () => _draft = _draft.copyWith(
                                  microsoftStartTimeZone: zone,
                                ),
                              );
                            }
                          },
                  ),
              ],
            ),
            AndroidEditorGroup(
              children: [
                TextField(
                  controller: _notes,
                  enabled:
                      canWrite &&
                      !(widget.task?.googleAssignment.isFromDocument ?? false),
                  minLines: 3,
                  maxLines: 8,
                  decoration: InputDecoration(labelText: context.l10n.notes),
                  onChanged: (v) =>
                      setState(() => _draft = _draft.copyWith(notes: v)),
                ),
              ],
            ),
            if (capabilities.supportsTaskStatus ||
                capabilities.supportsPercentComplete ||
                capabilities.supportsCompletedDateTime)
              AndroidEditorGroup(
                title: context.l10n.statusSection,
                expanded: _draft.hasDetailedProgress,
                key: const ValueKey('android-task-status'),
                children: [
                  if (capabilities.supportsTaskStatus)
                    DropdownButtonFormField<String?>(
                      isExpanded: true,
                      initialValue: _draft.taskStatus,
                      decoration: InputDecoration(
                        labelText: context.l10n.taskStatus,
                      ),
                      items: [
                        DropdownMenuItem(
                          value: null,
                          child: Text(context.l10n.repeatNone),
                        ),
                        DropdownMenuItem(
                          value: 'NEEDS-ACTION',
                          child: Text(context.l10n.taskStatusNeedsAction),
                        ),
                        DropdownMenuItem(
                          value: 'IN-PROCESS',
                          child: Text(context.l10n.taskStatusInProcess),
                        ),
                        DropdownMenuItem(
                          value: 'COMPLETED',
                          child: Text(context.l10n.taskStatusCompleted),
                        ),
                        DropdownMenuItem(
                          value: 'CANCELLED',
                          child: Text(context.l10n.taskStatusCancelled),
                        ),
                      ],
                      onChanged: !canWrite
                          ? null
                          : (value) => _setTaskStatus(value),
                    ),
                  if (capabilities.supportsPercentComplete)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.l10n.completionPercent(
                            _draft.percentComplete,
                          ),
                        ),
                        Slider(
                          value: _draft.percentComplete.toDouble(),
                          max: 100,
                          divisions: 100,
                          onChanged: !canWrite
                              ? null
                              : (v) => _setTaskProgress(v.round()),
                        ),
                      ],
                    ),
                  if (capabilities.supportsCompletedDateTime &&
                      (_draft.taskStatus == 'COMPLETED' ||
                          _draft.percentComplete == 100 ||
                          _draft.completedDate != null)) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_available_outlined),
                      title: Text(context.l10n.completionDate),
                      subtitle: Text(
                        _draft.completedDate ?? context.l10n.noDate,
                      ),
                      trailing: _draft.completedDate == null
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: canWrite ? _clearCompletionDate : null,
                            ),
                      enabled: canWrite,
                      onTap: canWrite ? _pickCompletionDate : null,
                    ),
                    if (_draft.completedDate != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.schedule),
                        title: Text(context.l10n.completed),
                        subtitle: Text(
                          _draft.completedTime ?? context.l10n.noDate,
                        ),
                        enabled: canWrite,
                        onTap: canWrite ? _pickCompletionTime : null,
                      ),
                  ],
                ],
              ),
            if (capabilities.supportsIcalPriority)
              AndroidEditorGroup(
                title: context.l10n.priority,
                expanded: _draft.icalPriority != 0,
                key: const ValueKey('android-task-priority'),
                children: [
                  if (capabilities.supportsIcalPriority)
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      key: ValueKey(
                        'android-task-priority-band-${_draft.icalPriority}',
                      ),
                      initialValue: _draft.icalPriority == 0
                          ? 0
                          : _draft.icalPriority <= 4
                          ? 1
                          : _draft.icalPriority == 5
                          ? 5
                          : 9,
                      decoration: InputDecoration(
                        labelText: context.l10n.priority,
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 0,
                          child: Text(context.l10n.priorityNone),
                        ),
                        DropdownMenuItem(
                          value: 1,
                          child: Text(context.l10n.priorityHighValue(1)),
                        ),
                        DropdownMenuItem(
                          value: 5,
                          child: Text(context.l10n.priorityMediumValue(5)),
                        ),
                        DropdownMenuItem(
                          value: 9,
                          child: Text(context.l10n.priorityLowValue(9)),
                        ),
                      ],
                      onChanged: canWrite
                          ? (value) => setState(
                              () =>
                                  _draft = _draft.copyWith(icalPriority: value),
                            )
                          : null,
                    ),
                  if (capabilities.supportsIcalPriority)
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: _draft.icalPriority,
                      decoration: InputDecoration(
                        labelText: context.l10n.priority,
                      ),
                      items: [
                        for (var value = 0; value <= 9; value++)
                          DropdownMenuItem(
                            value: value,
                            child: Text(value == 0 ? '0 · —' : '$value'),
                          ),
                      ],
                      onChanged: !canWrite
                          ? null
                          : (value) => setState(
                              () =>
                                  _draft = _draft.copyWith(icalPriority: value),
                            ),
                    ),
                ],
              ),
            AndroidEditorGroup(
              children: [
                if (capabilities.supportsLocation) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _location,
                    enabled: canWrite,
                    decoration: InputDecoration(
                      labelText: context.l10n.location,
                    ),
                    onChanged: (v) =>
                        setState(() => _draft = _draft.copyWith(location: v)),
                  ),
                ],
                if (capabilities.supportsLocation) _savedLocationAction(),
                if (capabilities.supportsUrl) ...[
                  const SizedBox(height: 12),
                  TextField(
                    key: _urlFieldKey,
                    controller: _url,
                    focusNode: _urlFocus,
                    readOnly:
                        !canWrite ||
                        (storedLinks != null && links == null) ||
                        links?.url?.isDerived == true,
                    keyboardType: TextInputType.url,
                    decoration: InputDecoration(
                      labelText: context.l10n.taskUrl,
                      errorText:
                          _showValidation &&
                              !_draft.hasValidTaskUrlFor(capabilities)
                          ? context.l10n.invalidTaskUrl
                          : null,
                    ),
                    onChanged: (value) => setState(
                      () => _draft = _draft.copyWith(taskUrl: value),
                    ),
                  ),
                ],
              ],
            ),
            if (capabilities.supportsClassification ||
                capabilities.supportsPinning ||
                capabilities.supportsSubtaskVisibility)
              AndroidEditorGroup(
                title: context.l10n.organizationSection,
                expanded:
                    _draft.classification != 'PUBLIC' ||
                    _draft.pinned ||
                    _draft.hideSubtasks ||
                    _draft.hideCompletedSubtasks,
                key: const ValueKey('android-task-ical-organization'),
                children: [
                  if (capabilities.supportsClassification)
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _draft.classification,
                      decoration: InputDecoration(
                        labelText: context.l10n.classification,
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'PUBLIC',
                          child: Text(context.l10n.classificationPublic),
                        ),
                        DropdownMenuItem(
                          value: 'CONFIDENTIAL',
                          child: Text(context.l10n.classificationConfidential),
                        ),
                        DropdownMenuItem(
                          value: 'PRIVATE',
                          child: Text(context.l10n.classificationPrivate),
                        ),
                      ],
                      onChanged:
                          !canWrite || !capabilities.canUpdateClassification
                          ? null
                          : (value) => setState(
                              () => _draft = _draft.copyWith(
                                classification: value,
                              ),
                            ),
                    ),
                  if (capabilities.supportsPinning)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.l10n.pinTask),
                      value: _draft.pinned,
                      onChanged: !canWrite
                          ? null
                          : (value) => setState(
                              () => _draft = _draft.copyWith(pinned: value),
                            ),
                    ),
                  if (capabilities.supportsSubtaskVisibility) ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.l10n.hideSubtasks),
                      value: _draft.hideSubtasks,
                      onChanged: !canWrite
                          ? null
                          : (value) => setState(
                              () =>
                                  _draft = _draft.copyWith(hideSubtasks: value),
                            ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.l10n.hideClosedSubtasks),
                      value: _draft.hideCompletedSubtasks,
                      onChanged: !canWrite
                          ? null
                          : (value) => setState(
                              () => _draft = _draft.copyWith(
                                hideCompletedSubtasks: value,
                              ),
                            ),
                    ),
                  ],
                ],
              ),
            if (capabilities.supportsMultipleReminders)
              AndroidEditorGroup(
                title: context.l10n.reminderGroup,
                expanded: _draft.alarms.isNotEmpty,
                key: const ValueKey('android-task-reminders'),
                children: [
                  if (capabilities.supportsMultipleReminders) ...[
                    const Divider(height: 32),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.notifications_outlined),
                      title: Text(context.l10n.reminderGroup),
                      trailing: IconButton(
                        tooltip: context.l10n.addReminder,
                        onPressed: canWrite ? _addAlarm : null,
                        icon: const Icon(Icons.add),
                      ),
                    ),
                    if (_draft.alarms.isEmpty) Text(context.l10n.noReminders),
                    for (var index = 0; index < _draft.alarms.length; index++)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(_alarmLabel(_draft.alarms[index])),
                        subtitle: !_canEditAlarm(_draft.alarms[index])
                            ? Text(context.l10n.unsupportedReminder)
                            : _draft.alarms[index].action.isEmpty ||
                                  _draft.alarms[index].action == 'DISPLAY'
                            ? null
                            : Text(_draft.alarms[index].action),
                        onTap: canWrite && _canEditAlarm(_draft.alarms[index])
                            ? () => _addAlarm(index: index)
                            : null,
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: !canWrite
                              ? null
                              : () => setState(
                                  () => _draft = _draft.copyWith(
                                    alarms: [
                                      for (
                                        var i = 0;
                                        i < _draft.alarms.length;
                                        i++
                                      )
                                        if (i != index) _draft.alarms[i],
                                    ],
                                  ),
                                ),
                        ),
                      ),
                  ],
                ],
              ),
            if (capabilities.supportsAdvancedRecurrence &&
                (_draft.dueDate != null || _draft.microsoftStartDate != null))
              AndroidEditorGroup(
                children: [
                  if (capabilities.supportsRecurrence &&
                      (!capabilities.supportsAdvancedRecurrence ||
                          _draft.dueDate != null ||
                          _draft.microsoftStartDate != null)) ...[
                    const SizedBox(height: 12),
                    if (capabilities.supportsAdvancedRecurrence)
                      ListTile(
                        key: const ValueKey('android-task-advanced-recurrence'),
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.repeat),
                        title: Text(context.l10n.repeat),
                        subtitle: Text(
                          _taskRecurrence().isSupported
                              ? recurrenceRuleSummary(
                                  context,
                                  _taskRecurrence(),
                                  timeZone: _recurrenceReference?.timeZone,
                                )
                              : context.l10n.unsupportedRecurrencePreserved,
                        ),
                        trailing: Icon(
                          _taskRecurrence().isSupported
                              ? Icons.chevron_right
                              : Icons.lock_outline,
                        ),
                        enabled: canWrite && _taskRecurrence().isSupported,
                        onTap: canWrite && _taskRecurrence().isSupported
                            ? _editAdvancedRecurrence
                            : null,
                      )
                    else
                      DropdownButtonFormField<RecurrenceFrequency>(
                        isExpanded: true,
                        initialValue: _recurrenceFrequency,
                        decoration: InputDecoration(
                          labelText: context.l10n.repeat,
                        ),
                        items: [
                          for (final frequency in RecurrenceFrequency.values)
                            DropdownMenuItem(
                              value: frequency,
                              child: Text(_recurrenceLabel(context, frequency)),
                            ),
                        ],
                        onChanged: canWrite ? _setRecurrence : null,
                      ),
                  ],
                ],
              ),
            if (capabilities.supportsReminderDateTime &&
                !capabilities.supportsMultipleReminders)
              AndroidEditorGroup(
                title: context.l10n.reminderGroup,
                children: [
                  if (!_draft.microsoftReminderEnabled)
                    ListTile(
                      leading: const Icon(Icons.add_alarm_outlined),
                      title: Text(context.l10n.addReminder),
                      onTap: canWrite ? () => _setReminderEnabled(true) : null,
                    ),
                  if (capabilities.supportsReminderDateTime &&
                      !capabilities.supportsMultipleReminders &&
                      _draft.microsoftReminderEnabled) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_outlined),
                      title: Text(context.l10n.reminderDate),
                      subtitle: Text(
                        _draft.microsoftReminderDate ?? context.l10n.noDate,
                      ),
                      enabled: canWrite,
                      onTap: canWrite ? _pickReminderDate : null,
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.alarm_outlined),
                      title: Text(context.l10n.reminderTime),
                      subtitle: Text(
                        _draft.microsoftReminderTime ?? context.l10n.noDate,
                      ),
                      enabled: canWrite,
                      onTap: canWrite ? _pickReminderTime : null,
                    ),
                  ],
                  if (capabilities.supportsReminderDateTime &&
                      !capabilities.supportsMultipleReminders &&
                      _draft.microsoftReminderEnabled)
                    ListTile(
                      leading: const Icon(Icons.public),
                      title: Text(context.l10n.selectTimeZone),
                      subtitle: Text(
                        _draft.microsoftReminderTimeZone ??
                            ref.read(localTimeZoneProvider),
                      ),
                      onTap: !canWrite
                          ? null
                          : () async {
                              final zone = await showAndroidTimeZonePicker(
                                context,
                                _draft.microsoftReminderTimeZone,
                              );
                              if (zone != null && mounted) {
                                setState(
                                  () => _draft = _draft.copyWith(
                                    microsoftReminderTimeZone: zone,
                                  ),
                                );
                              }
                            },
                    ),
                  if (_draft.microsoftReminderEnabled)
                    TextButton.icon(
                      onPressed: canWrite
                          ? () => _setReminderEnabled(false)
                          : null,
                      icon: const Icon(Icons.remove_circle_outline),
                      label: Text(context.l10n.removeReminder),
                    ),
                ],
              ),
            if (capabilities.supportsRecurrence &&
                !capabilities.supportsAdvancedRecurrence)
              AndroidEditorGroup(
                children: [
                  if (capabilities.supportsRecurrence &&
                      (!capabilities.supportsAdvancedRecurrence ||
                          _draft.dueDate != null ||
                          _draft.microsoftStartDate != null)) ...[
                    const SizedBox(height: 12),
                    if (capabilities.supportsAdvancedRecurrence)
                      ListTile(
                        key: const ValueKey('android-task-advanced-recurrence'),
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.repeat),
                        title: Text(context.l10n.repeat),
                        subtitle: Text(
                          _taskRecurrence().isSupported
                              ? recurrenceRuleSummary(
                                  context,
                                  _taskRecurrence(),
                                  timeZone: _recurrenceReference?.timeZone,
                                )
                              : context.l10n.unsupportedRecurrencePreserved,
                        ),
                        trailing: Icon(
                          _taskRecurrence().isSupported
                              ? Icons.chevron_right
                              : Icons.lock_outline,
                        ),
                        enabled: canWrite && _taskRecurrence().isSupported,
                        onTap: canWrite && _taskRecurrence().isSupported
                            ? _editAdvancedRecurrence
                            : null,
                      )
                    else
                      DropdownButtonFormField<RecurrenceFrequency>(
                        isExpanded: true,
                        initialValue: _recurrenceFrequency,
                        decoration: InputDecoration(
                          labelText: context.l10n.repeat,
                        ),
                        items: [
                          for (final frequency in RecurrenceFrequency.values)
                            DropdownMenuItem(
                              value: frequency,
                              child: Text(_recurrenceLabel(context, frequency)),
                            ),
                        ],
                        onChanged: canWrite ? _setRecurrence : null,
                      ),
                  ],
                ],
              ),
            if ((capabilities.supportsImportance &&
                    !capabilities.supportsIcalPriority) ||
                capabilities.supportsCategories)
              AndroidEditorGroup(
                title: context.l10n.organizationSection,
                expanded:
                    _draft.importance != 'normal' ||
                    _draft.categories.isNotEmpty,
                key: const ValueKey('android-task-provider-organization'),
                children: [
                  if (capabilities.supportsImportance &&
                      !capabilities.supportsIcalPriority)
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _draft.importance,
                      decoration: InputDecoration(
                        labelText: context.l10n.importance,
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'low',
                          child: Text(context.l10n.importanceLow),
                        ),
                        DropdownMenuItem(
                          value: 'normal',
                          child: Text(context.l10n.importanceNormal),
                        ),
                        DropdownMenuItem(
                          value: 'high',
                          child: Text(context.l10n.importanceHigh),
                        ),
                      ],
                      onChanged: !canWrite
                          ? null
                          : (v) => setState(
                              () => _draft = _draft.copyWith(importance: v),
                            ),
                    ),
                  if (capabilities.supportsCategories)
                    AndroidCategoryEditor(
                      suggestions:
                          ref
                              .watch(
                                taskCategorySuggestionsProvider(_accountId),
                              )
                              .valueOrNull ??
                          const [],
                      values: _draft.categories,
                      onChanged: canWrite
                          ? (values) => setState(() {
                              _draft = _draft.copyWith(categories: values);
                            })
                          : null,
                    ),
                  if (_provider == BusyProvider.microsoft &&
                      capabilities.supportsCategories)
                    AndroidMicrosoftCategories(
                      accountId: _accountId,
                      values: _draft.categories,
                      onChanged: canWrite
                          ? (values) => setState(() {
                              _draft = _draft.copyWith(categories: values);
                            })
                          : null,
                    ),
                ],
              ),
            AndroidEditorGroup(
              children: [
                if (widget.task != null &&
                    capabilities.supportsTaskHierarchy) ...[
                  const Divider(height: 32),
                  AndroidTaskHierarchy(
                    task: observed!,
                    capabilities: capabilities,
                    canWrite: canWrite,
                    onOpen: _canNavigateHierarchy ? _openHierarchyTask : null,
                    runWrite: _runHierarchyWrite,
                  ),
                ],
              ],
            ),
            AndroidEditorGroup(
              title: context.l10n.advancedSection,
              children: [
                if (widget.task != null && capabilities.supportsTaskReparenting)
                  OutlinedButton.icon(
                    onPressed: saving || !capabilities.canUpdateTasks
                        ? null
                        : _moveToTop,
                    icon: const Icon(Icons.vertical_align_top),
                    label: Text(context.l10n.moveToTop),
                  ),
                if (widget.task != null && capabilities.supportsDuplicate)
                  OutlinedButton.icon(
                    onPressed: saving || !capabilities.canCreateTasks
                        ? null
                        : _duplicate,
                    icon: const Icon(Icons.copy_outlined),
                    label: Text(context.l10n.duplicateTask),
                  ),
                if (widget.task != null)
                  OutlinedButton.icon(
                    onPressed: saving ? null : _export,
                    icon: const Icon(Icons.file_download_outlined),
                    label: Text(context.l10n.export),
                  ),
              ],
            ),
            AndroidEditorGroup(
              children: [
                if (widget.task != null && capabilities.canDeleteTasks) ...[
                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    onPressed: saving ? null : _delete,
                    icon: const Icon(Icons.delete_outline),
                    label: Text(context.l10n.deleteTask),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Future<List<TaskListEntity>> _writableCreationLists() async {
    final lists = await ref.read(scheduleTaskListsProvider.future);
    final accounts = await ref.read(accountsStreamProvider.future);
    final allowed = <TaskListEntity>[];
    for (final list in lists) {
      if (list.pendingDelete) {
        continue;
      }
      final account = accounts.where((a) => a.id == list.accountId).firstOrNull;
      if (account == null ||
          account.provider == BusyProvider.google ||
          !account.isTaskCapable) {
        continue;
      }
      final capabilities = account.provider.isDav
          ? await ref.read(
              davTaskCollectionCapabilitiesProvider((
                accountId: account.id,
                taskListId: list.id,
              )).future,
            )
          : adapterDefaultTaskCapabilities(account.provider);
      if (capabilities?.canCreateTasks == true) {
        allowed.add(list);
      }
    }
    return allowed;
  }

  Future<void> _selectCreationAccount() async {
    final lists = await _writableCreationLists();
    final accounts = (await ref.read(accountsStreamProvider.future))
        .where((a) => lists.any((l) => l.accountId == a.id))
        .toList();
    if (!mounted) {
      return;
    }
    final account = await showModalBottomSheet<AccountEntity>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(title: Text(context.l10n.account)),
            for (final account in accounts)
              ListTile(
                title: Text(account.selectorLabel),
                subtitle: Text(account.provider.displayName),
                selected: account.id == _accountId,
                onTap: () => Navigator.pop(context, account),
              ),
          ],
        ),
      ),
    );
    if (account == null || !mounted || account.id == _accountId) {
      return;
    }
    final choices = lists.where((l) => l.accountId == account.id).toList()
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    await _setCreationDestination(choices.first, account.provider);
  }

  Future<void> _selectCreationDestination() async {
    final lists = (await _writableCreationLists())
        .where((l) => l.accountId == _accountId)
        .toList();
    if (!mounted) {
      return;
    }
    final selected = await selectAndroidTaskList(
      context,
      lists,
      title: context.l10n.list,
      alwaysPrompt: true,
    );
    if (selected == null || !mounted) {
      return;
    }
    await _setCreationDestination(selected, _provider);
  }

  Future<void> _setCreationDestination(
    TaskListEntity selected,
    BusyProvider provider,
  ) async {
    setState(() {
      _creationAccountId = selected.accountId;
      _creationProvider = provider;
      _draft = _draft.copyWith(
        taskListId: selected.id,
        creationRecurrence: (provider: provider, rule: _taskRecurrence()),
      );
    });
    await recovery.flush();
  }

  Future<void> _clearScheduledDate({required bool due}) async {
    final indexes = <int>{
      for (var i = 0; i < _draft.alarms.length; i++)
        if (_draft.alarms[i].relativeOffset != null &&
            _draft.alarms[i].isRelatedToDue == due)
          i,
    };
    var alarms = _draft.alarms;
    if (indexes.isNotEmpty) {
      final reference = _draft.reminderReferenceUtc(
        due: due,
        localTimeZone: ref.read(localTimeZoneProvider),
      );
      final keep = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: Text(context.l10n.relatedRemindersTitle),
          content: Text(
            context.l10n.relatedRemindersDescription(indexes.length),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.discardRelatedReminders),
            ),
            FilledButton(
              onPressed: reference == null
                  ? null
                  : () => Navigator.pop(context, true),
              child: Text(context.l10n.keepRelatedReminders),
            ),
          ],
        ),
      );
      if (keep == null || !mounted) {
        return;
      }
      alarms = [
        for (var i = 0; i < alarms.length; i++)
          if (!indexes.contains(i))
            alarms[i]
          else if (keep)
            alarms[i].withAbsoluteTrigger(
              reference!.add(alarms[i].relativeOffset!),
            ),
      ];
    }
    final noOtherDate = due
        ? _draft.microsoftStartDate == null
        : _draft.dueDate == null;
    setState(() {
      _undatedAllDay = _scheduledAllDay;
      _draft = due
          ? _draft.copyWith(
              dueDate: null,
              microsoftDueTime: null,
              recurrenceJson: noOtherDate ? null : _draft.recurrenceJson,
              creationRecurrence: noOtherDate
                  ? (provider: _provider, rule: const RecurrenceRule.none())
                  : _draft.creationRecurrence,
              alarms: alarms,
            )
          : _draft.copyWith(
              microsoftStartDate: null,
              microsoftStartTime: null,
              recurrenceJson: noOtherDate ? null : _draft.recurrenceJson,
              creationRecurrence: noOtherDate
                  ? (provider: _provider, rule: const RecurrenceRule.none())
                  : _draft.creationRecurrence,
              alarms: alarms,
            );
    });
  }

  Future<void> _pickDue() async {
    if (!_canWrite) {
      return;
    }
    final current = DateTime.tryParse(_draft.dueDate ?? '') ?? DateTime.now();
    final value = await showBusyMaxDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(1970),
      lastDate: DateTime(2200),
    );
    if (value != null && mounted && _canWrite) {
      setState(
        () => _draft = _draft.copyWith(
          dueDate: _date(value),
          microsoftDueTime:
              _draft.dueDate == null &&
                  !_scheduledAllDay &&
                  _capabilities.supportsDueTime
              ? '09:00'
              : _draft.microsoftDueTime,
        ),
      );
    }
  }

  bool _matchesTask(TaskEntity task) {
    final existing = _observedTask ?? widget.task;
    return mounted &&
        existing != null &&
        _accountId == task.accountId &&
        _draft.taskListId == task.taskListId &&
        (existing.matchesIdentity(task.id) ||
            task.matchesIdentity(existing.id));
  }

  String _taskListLabel(String taskListId) {
    final current = ref
        .read(scheduleTaskListsProvider)
        .valueOrNull
        ?.where((list) => list.accountId == _accountId && list.id == taskListId)
        .firstOrNull;
    if (current != null) {
      return current.title;
    }
    final originalListId = widget.task?.taskListId ?? widget.creationList?.id;
    return (taskListId == originalListId ? widget.listLabel : null) ??
        taskListId;
  }

  void _rebindMovedTask(TaskEntity task) {
    final observed = _observedTask ?? widget.task!;
    final observedMetadata = observed.providerMetadataJson == null
        ? <String, Object?>{}
        : (jsonDecode(observed.providerMetadataJson!) as Map)
              .cast<String, Object?>();
    // Movement verifies identity and location, not a newer recurrence baseline.
    // Keep the dates/opaque metadata the user observed for their pending edit.
    final reboundMetadata = {
      ...observedMetadata,
      '_busymaxTaskIdAliases': {
        ...observed.identityIds,
        ...task.identityIds,
      }.where((id) => id != task.id).toList(),
      '_busymaxTaskPreviousListIds': {
        ...observed.previousTaskListIds,
        ...task.previousTaskListIds,
      }.toList(),
    };
    final rebound = TaskEntity.fromDraftBaselineJson({
      ...observed.toDraftBaselineJson(),
      'taskListId': task.taskListId,
      'id': task.id,
      'providerMetadataJson': jsonEncode(reboundMetadata),
    });
    setState(() {
      _observedTask = rebound;
      _draft = _draft.copyWith(
        taskListId: task.taskListId,
        taskId: task.id,
        observedTask: rebound,
      );
      _initialDraft = _initialDraft.copyWith(
        taskListId: task.taskListId,
        taskId: task.id,
      );
    });
    unawaited(recovery.flush());
  }

  void _setNavigationPending(bool value) =>
      setState(() => _hierarchyNavigationPending = value);

  Future<void> _runHierarchyWrite(
    Future<void> Function(TasksRepository repository) write,
  ) async {
    if (!mounted || !_canWrite) return;
    setState(() => saving = true);
    try {
      await write(ref.read(tasksRepositoryForAccountProvider(_accountId)));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void _openHierarchyTask(TaskEntity task) {
    unawaited(_editorNavigator!.openChild(this, task));
  }

  Future<void> _pickDueTime() async {
    if (!_canWrite) {
      return;
    }
    final parts = (_draft.microsoftDueTime ?? '09:00').split(':');
    final value = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.parse(parts[0]),
        minute: int.parse(parts[1]),
      ),
    );
    if (value != null && mounted && _canWrite) {
      setState(
        () => _draft = _draft.copyWith(
          microsoftDueTime:
              '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}',
        ),
      );
    }
  }

  Future<void> _pickStartDate() async {
    if (!_canWrite) {
      return;
    }
    final current =
        DateTime.tryParse(_draft.microsoftStartDate ?? '') ?? DateTime.now();
    final value = await showBusyMaxDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(1970),
      lastDate: DateTime(2200),
    );
    if (value != null && mounted && _canWrite) {
      setState(
        () => _draft = _draft.copyWith(
          microsoftStartDate: _date(value),
          microsoftStartTime:
              _draft.microsoftStartDate == null && !_scheduledAllDay
              ? '09:00'
              : _draft.microsoftStartTime,
        ),
      );
    }
  }

  Future<void> _pickStartTime() async {
    if (!_canWrite) {
      return;
    }
    final value = await _pickTime(_draft.microsoftStartTime);
    if (value != null && mounted && _canWrite) {
      setState(() => _draft = _draft.copyWith(microsoftStartTime: value));
    }
  }

  void _setReminderEnabled(bool enabled) {
    final String zone =
        _draft.microsoftReminderTimeZone ?? ref.read(localTimeZoneProvider);
    final value = TaskDetailsDraft.newReminderDefault(
      dueDate: _draft.dueDate,
      timeZone: zone,
      now: DateTime.now(),
    );
    setState(
      () => _draft = _draft.copyWith(
        microsoftReminderEnabled: enabled,
        microsoftReminderDate: enabled ? _date(value) : null,
        microsoftReminderTime: enabled ? _clock(value) : null,
        microsoftReminderTimeZone: zone,
      ),
    );
  }

  Future<void> _pickReminderDate() async {
    if (!_canWrite) {
      return;
    }
    final current =
        DateTime.tryParse(_draft.microsoftReminderDate ?? '') ?? DateTime.now();
    final value = await showBusyMaxDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(1970),
      lastDate: DateTime(2200),
    );
    if (value != null && mounted && _canWrite) {
      setState(
        () => _draft = _draft.copyWith(microsoftReminderDate: _date(value)),
      );
    }
  }

  Future<void> _pickReminderTime() async {
    if (!_canWrite) {
      return;
    }
    final value = await _pickTime(_draft.microsoftReminderTime);
    if (value != null && mounted && _canWrite) {
      setState(() => _draft = _draft.copyWith(microsoftReminderTime: value));
    }
  }

  Future<String?> _pickTime(String? current) async {
    final parts = (current ?? '09:00').split(':');
    final value = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts.first) ?? 9,
        minute: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
      ),
    );
    return value == null
        ? null
        : '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
  }

  void _setTaskStatus(String? status) {
    final now = DateTime.now();
    setState(() {
      _draft = switch (status) {
        'COMPLETED' => _draft.copyWith(
          taskStatus: status,
          percentComplete: 100,
          completedDate: _draft.completedDate ?? _date(now),
          completedTime: _draft.completedTime ?? _clock(now),
        ),
        'IN-PROCESS' => _draft.copyWith(
          taskStatus: status,
          percentComplete: _draft.percentComplete == 0
              ? 1
              : _draft.percentComplete == 100
              ? 99
              : _draft.percentComplete,
          completedDate: null,
          completedTime: null,
        ),
        'NEEDS-ACTION' || null => _draft.copyWith(
          taskStatus: status,
          percentComplete: _draft.percentComplete == 100
              ? 99
              : _draft.percentComplete,
          completedDate: null,
          completedTime: null,
        ),
        'CANCELLED' => _draft.copyWith(taskStatus: status),
        _ => _draft,
      };
    });
  }

  void _setTaskProgress(int percent) {
    final now = DateTime.now();
    setState(() {
      _draft = switch (percent.clamp(0, 100)) {
        100 => _draft.copyWith(
          percentComplete: 100,
          taskStatus: 'COMPLETED',
          completedDate: _draft.completedDate ?? _date(now),
          completedTime: _draft.completedTime ?? _clock(now),
        ),
        0 => _draft.copyWith(
          percentComplete: 0,
          taskStatus: 'NEEDS-ACTION',
          completedDate: null,
          completedTime: null,
        ),
        final value => _draft.copyWith(
          percentComplete: value,
          taskStatus: 'IN-PROCESS',
          completedDate: null,
          completedTime: null,
        ),
      };
    });
  }

  Future<void> _pickCompletionDate() async {
    if (!_canWrite) {
      return;
    }
    final current =
        DateTime.tryParse(_draft.completedDate ?? '') ?? DateTime.now();
    final value = await showBusyMaxDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(1970),
      lastDate: DateTime(2200),
    );
    if (value == null || !mounted || !_canWrite) {
      return;
    }
    setState(
      () => _draft = _draft.copyWith(
        completedDate: _date(value),
        completedTime: _draft.completedTime ?? _clock(DateTime.now()),
        percentComplete: 100,
        taskStatus: 'COMPLETED',
      ),
    );
  }

  Future<void> _pickCompletionTime() async {
    if (!_canWrite) {
      return;
    }
    final value = await _pickTime(_draft.completedTime);
    if (value != null && mounted && _canWrite) {
      setState(() => _draft = _draft.copyWith(completedTime: value));
    }
  }

  void _clearCompletionDate() => setState(
    () => _draft = _draft.copyWith(
      completedDate: null,
      completedTime: null,
      percentComplete: _draft.percentComplete == 100
          ? 99
          : _draft.percentComplete,
      taskStatus: _draft.percentComplete == 100
          ? 'IN-PROCESS'
          : _draft.taskStatus,
    ),
  );

  Future<void> _addAlarm({int? index}) async {
    if (!_canWrite) {
      return;
    }
    final initialAlarm = index == null ? null : _draft.alarms[index];
    if (initialAlarm != null && !_canEditAlarm(initialAlarm)) {
      return;
    }
    final mode = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.event_outlined),
              title: Text(context.l10n.absoluteReminder),
              onTap: () => Navigator.pop(sheetContext, 'absolute'),
            ),
            if (_draft.microsoftStartDate != null)
              ListTile(
                leading: const Icon(Icons.play_arrow_outlined),
                title: Text(context.l10n.beforeTaskStarts),
                onTap: () => Navigator.pop(sheetContext, 'start'),
              ),
            if (_draft.dueDate != null)
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: Text(context.l10n.beforeTaskDue),
                onTap: () => Navigator.pop(sheetContext, 'due'),
              ),
          ],
        ),
      ),
    );
    if (mode == null || !mounted || !_canWrite) {
      return;
    }
    IcalTaskAlarm? alarm;
    if (mode == 'absolute') {
      final initial =
          initialAlarm?.absoluteUtc?.toLocal() ??
          DateTime.now().add(const Duration(minutes: 10));
      final date = await showBusyMaxDatePicker(
        context: context,
        initialDate: initial,
        firstDate: DateTime(1970),
        lastDate: DateTime(2200),
      );
      if (date == null || !mounted || !_canWrite) {
        return;
      }
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(initial),
      );
      if (time == null || !mounted || !_canWrite) {
        return;
      }
      final unchanged =
          initialAlarm?.absoluteUtc != null &&
          DateUtils.isSameDay(initial, date) &&
          initial.hour == time.hour &&
          initial.minute == time.minute;
      alarm = IcalTaskAlarm.displayAbsolute(
        unchanged
            ? initialAlarm!.absoluteUtc!
            : DateTime(
                date.year,
                date.month,
                date.day,
                time.hour,
                time.minute,
              ).toUtc(),
      );
    } else {
      final allDay =
          _draft.microsoftDueTime == null && _draft.microsoftStartTime == null;
      final selection =
          await showDialog<
            ({int amount, String unit, TimeOfDay? time, Duration? original})
          >(
            context: context,
            builder: (_) => AndroidRelativeAlarmDialog(
              allDay: allDay,
              initialOffset: initialAlarm?.relativeOffset,
            ),
          );
      if (selection == null || !mounted || !_canWrite) {
        return;
      }
      final duration =
          selection.original ??
          (allDay
              ? IcalAllDayAlarmOffset(
                  amount: selection.amount,
                  unit: selection.unit == 'weeks'
                      ? IcalAllDayAlarmUnit.weeks
                      : IcalAllDayAlarmUnit.days,
                  hour: selection.time?.hour ?? 9,
                  minute: selection.time?.minute ?? 0,
                ).toDuration()
              : -switch (selection.unit) {
                  'weeks' => Duration(days: selection.amount * 7),
                  'days' => Duration(days: selection.amount),
                  'hours' => Duration(hours: selection.amount),
                  'seconds' => Duration(seconds: selection.amount),
                  _ => Duration(minutes: selection.amount),
                });
      alarm = IcalTaskAlarm.displayRelative(
        duration,
        relatedToDue: mode == 'due',
      );
    }
    setState(
      () => _draft = _draft.copyWith(
        alarms: index == null
            ? [..._draft.alarms, alarm!]
            : [
                for (var i = 0; i < _draft.alarms.length; i++)
                  i == index
                      ? (alarm!.absoluteUtc != null
                            ? _draft.alarms[i].withAbsoluteTrigger(
                                alarm.absoluteUtc!,
                              )
                            : _draft.alarms[i].withRelativeTrigger(
                                alarm.relativeOffset!,
                                relatedToDue: alarm.isRelatedToDue,
                              ))
                      : _draft.alarms[i],
              ],
      ),
    );
  }

  bool _canEditAlarm(IcalTaskAlarm alarm) =>
      alarm.canEditTriggerFor(allDay: _scheduledAllDay);

  String _alarmLabel(IcalTaskAlarm alarm) => taskAlarmLabel(context, alarm);

  Future<void> _save() async {
    if (!_canWrite || _attachmentsKey.currentState?.finishLink() == false) {
      return;
    }
    if (_draft.hasNewPastReminder(
      original: widget.task,
      capabilities: _capabilities,
      localTimeZone: ref.read(localTimeZoneProvider),
      now: DateTime.now(),
    )) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.reminderTimeInPast)));
      return;
    }
    setState(_syncDraftFromControllers);
    if (!_validateDraft()) {
      return;
    }
    if (_recoveryBaselineUnavailable && _hasDraftEdits) {
      _showRecoveryBaselineReview();
      return;
    }
    if (_pendingMoveDestinationId != null) {
      await _commitDraftMovement();
      return;
    }
    setState(() => saving = true);
    final existing = widget.task;
    final pendingResult = existing == null
        ? null
        : AndroidTaskEditorResult(
            action: AndroidTaskEditorAction.updated,
            accountId: _accountId,
            taskListId: _draft.taskListId,
            taskId: existing.id,
            completed: _draftCompletion,
            occurrenceKey: _observedTask?.occurrenceKey,
          );
    if (pendingResult != null) {
      widget.onMutationStarted?.call(pendingResult);
    }
    var mutationPersisted = false;
    try {
      final taskId = await _persistTaskDraft();
      mutationPersisted = true;
      final result = AndroidTaskEditorResult(
        action: pendingResult?.action ?? AndroidTaskEditorAction.created,
        accountId: _accountId,
        taskListId: _draft.taskListId,
        taskId: taskId,
        completed: pendingResult?.completed,
        occurrenceKey: pendingResult?.occurrenceKey,
      );
      widget.onMutationCommitted?.call(result);
      await finishMutation(result);
    } on Object catch (error) {
      if (pendingResult != null && !mutationPersisted) {
        widget.onMutationFailed?.call();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_taskMutationError(error)),
            action:
                error is TaskDraftConflictException && !error.current.localDirty
                ? SnackBarAction(
                    label: context.l10n.keepServerVersion,
                    onPressed: () => unawaited(_useLatestTask()),
                  )
                : null,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  void _showRecoveryBaselineReview() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.taskDraftConflict),
        action: SnackBarAction(
          label: context.l10n.keepServerVersion,
          onPressed: () => unawaited(_useLatestTask()),
        ),
      ),
    );
  }

  Future<void> _useLatestTask() async {
    if (!_canWrite || !await confirmDiscard() || !mounted || !_canWrite) {
      return;
    }
    setState(() => saving = true);
    try {
      final latest = await ref
          .read(tasksRepositoryForAccountProvider(_accountId))
          .readTask(_draft.taskListId, _draft.taskId);
      if (!mounted) {
        return;
      }
      if (latest == null || latest.localDirty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              latest == null
                  ? context.l10n.taskUnavailableDraftRetained
                  : context.l10n.taskDraftConflict,
            ),
          ),
        );
        return;
      }
      if (!await discardDraft(close: false) || !mounted) return;
      setState(() {
        _observedTask = latest;
        _recoveryComparisonTask = null;
        _recoveryBaselineUnavailable = false;
        _recoveryOriginalBaseTitle = null;
        _draft = TaskDetailsDraft.fromTask(
          latest,
          ref.read(localTimeZoneProvider),
        );
        _undatedAllDay = true;
        _initialDraft = _draft;
        _pendingMoveDestinationId = null;
        _showValidation = false;
        _recurrenceFrequency = _taskRecurrence().frequency;
        _syncControllersFromDraft();
      });
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_taskMutationError(error))));
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  String _taskMutationError(Object error) => switch (error) {
    TaskDraftConflictException() ||
    TaskOccurrenceChangedException() => context.l10n.taskDraftConflict,
    DavException(code: 'DavTaskDurationRequiresStart') =>
      context.l10n.taskDurationRequiresStart,
    DavException(:final safeMessage) => safeMessage,
    _ => '$error',
  };

  bool? get _draftCompletion {
    final original = widget.task;
    if (original == null) {
      return null;
    }
    final originalCompleted =
        original.status?.toLowerCase() == 'completed' ||
        original.status?.toUpperCase() == 'COMPLETED' ||
        original.percentComplete == 100;
    final completed =
        _draft.taskStatus?.toUpperCase() == 'COMPLETED' ||
        _draft.percentComplete == 100;
    return completed == originalCompleted ? null : completed;
  }

  void _syncControllersFromDraft() {
    _title.text = _draft.title;
    _notes.text = _draft.notes;
    _location.text = _draft.location;
    _url.text = _draft.taskUrl;
  }

  void _syncDraftFromControllers() {
    _draft = _draft.copyWith(
      title: _title.text,
      notes: _notes.text,
      location: _location.text,
      taskUrl: _url.text,
    );
  }

  bool get _draftIsValid =>
      _draft.title.trim().isNotEmpty &&
      _draft.hasValidTaskUrlFor(_capabilities) &&
      _draft.scheduleIssueFor(_capabilities) == TaskScheduleIssue.none;

  bool _validateDraft() {
    if (_draftIsValid) {
      return true;
    }
    setState(() => _showValidation = true);
    if (_draft.title.trim().isEmpty) {
      unawaited(_revealInvalidField(_titleFieldKey, _titleFocus));
    } else if (!_draft.hasValidTaskUrlFor(_capabilities)) {
      unawaited(_revealInvalidField(_urlFieldKey, _urlFocus));
    } else {
      unawaited(_revealInvalidField(_timingFeedbackKey, null));
    }
    return false;
  }

  Future<void> _revealInvalidField(GlobalKey key, FocusNode? focus) async {
    final generation = ++_validationGeneration;
    bool active() => mounted && !saving && generation == _validationGeneration;
    await WidgetsBinding.instance.endOfFrame;
    if (!active() || !_formScroll.hasClients) {
      return;
    }
    if (key.currentContext == null) {
      _formScroll.jumpTo(0);
      await WidgetsBinding.instance.endOfFrame;
    }
    // The form lazily builds its fields. Walk the bounded editor until the
    // invalid field is mounted, then use its real geometry to reveal it.
    for (
      var attempt = 0;
      attempt < 40 && active() && key.currentContext == null;
      attempt++
    ) {
      final position = _formScroll.position;
      final next = (position.pixels + 400)
          .clamp(0, position.maxScrollExtent)
          .toDouble();
      if (next <= position.pixels) {
        break;
      }
      _formScroll.jumpTo(next);
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!active()) {
      return;
    }
    final field = key.currentContext;
    if (field != null && field.mounted) {
      await Scrollable.ensureVisible(
        field,
        alignment: 0.1,
        duration: const Duration(milliseconds: 150),
      );
      if (active()) {
        focus?.requestFocus();
      }
    }
  }

  Future<String> _persistTaskDraft() async {
    final changed = widget.task == null
        ? null
        : _draft.toPatch(
            _observedTask!,
            _capabilities,
            localTimeZone: ref.read(localTimeZoneProvider),
          );
    if ((_draft.microsoftReminderEnabled || _draft.alarms.isNotEmpty) &&
        (changed == null ||
            changed.containsKey('microsoftReminderDateTime') ||
            changed.containsKey('taskAlarmsJson'))) {
      final notifications = ref.read(androidNotificationServiceProvider);
      final granted = await notifications.requestNotificationPermission();
      final readiness = notifications.readiness.value;
      if ((!granted || !readiness.remindersReady) && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              !granted ||
                      readiness.notificationsAllowed == false ||
                      readiness.remindersAllowed == false
                  ? context.l10n.notificationsBlocked
                  : context.l10n.notificationsUnknown,
            ),
            action: SnackBarAction(
              label: context.l10n.settingsSystem,
              onPressed: () =>
                  BusyMaxAndroidPlatform.instance.openNotificationSettings(),
            ),
          ),
        );
      }
    }
    final repository = ref.read(tasksRepositoryForAccountProvider(_accountId));
    if (widget.task == null) {
      final id = await repository.createTask(
        _draft.taskListId,
        _draft.toCreateInput(
          _capabilities,
          localTimeZone: ref.read(localTimeZoneProvider),
          creationId: _creationId,
        ),
      );
      unawaited(
        ref
            .read(appSettingsControllerProvider.notifier)
            .rememberTaskList(
              CreationDestination(accountId: _accountId, id: _draft.taskListId),
            ),
      );
      return id;
    }
    await saveTaskDraftChanges(
      repository: repository,
      sourceListId: _draft.taskListId,
      taskId: _draft.taskId,
      destinationListId: _draft.taskListId,
      patch: taskDraftPatch(
        changed!,
        observedTask: _observedTask,
        locationChange: _draft.locationChange,
      ),
    );
    final committed = await repository.readTask(
      _draft.taskListId,
      _draft.taskId,
    );
    if (committed != null && mounted) {
      _observedTask = committed;
      _draft = TaskDetailsDraft.fromTask(
        committed,
        ref.read(localTimeZoneProvider),
      );
      _undatedAllDay = true;
      _recurrenceFrequency = _taskRecurrence().frequency;
      _syncControllersFromDraft();
      _recoveryComparisonTask = null;
      _recoveryBaselineUnavailable = false;
      _recoveryOriginalBaseTitle = null;
      _initialDraft = _draft;
    }
    return committed?.id ?? (_observedTask?.id ?? widget.task!.id);
  }

  RecurrenceRule _taskRecurrence() {
    final creation = _draft.creationRecurrence;
    if (creation != null) {
      return creation.rule;
    }
    final raw = _draft.recurrenceJson;
    if (raw == null) {
      return const RecurrenceRule.none();
    }
    try {
      return EventRecurrenceCodec.decode(
        _provider,
        jsonDecode(raw),
        baseDate: _provider.isDav
            ? _recurrenceReference?.dateTime
            : DateTime.tryParse(_draft.dueDate ?? ''),
      );
    } on Object {
      return const RecurrenceRule.none();
    }
  }

  void _setRecurrence(RecurrenceFrequency? frequency) {
    if (frequency == null) {
      return;
    }
    final base = DateTime.tryParse(_draft.dueDate ?? '') ?? DateTime.now();
    final rule = _simpleTaskRecurrenceRule(frequency, base);
    _applyRecurrence(rule, base);
  }

  TaskRecurrenceReference? get _recurrenceReference =>
      taskDraftRecurrenceReference(
        _draft,
        localTimeZone: ref.read(localTimeZoneProvider),
      );

  Future<void> _editAdvancedRecurrence() async {
    if (!_canWrite) {
      return;
    }
    final initial = _taskRecurrence();
    if (!initial.isSupported) {
      return;
    }
    final reference = _recurrenceReference;
    final base = reference?.dateTime ?? DateTime.now();
    final result = await showAndroidRecurrenceDialog(
      context,
      initial: initial,
      baseDate: base,
      allDay: reference?.allDay ?? true,
      floating: reference?.floating ?? false,
      timeZone: reference?.timeZone,
      limits: EventRecurrenceCodec.limitsFor(_provider),
      providerLabel: _provider.displayName,
    );
    if (result != null &&
        mounted &&
        _canWrite &&
        result.toJsonString() != initial.toJsonString()) {
      _applyRecurrence(result, base);
    }
  }

  void _applyRecurrence(RecurrenceRule rule, DateTime base) {
    setState(() {
      _recurrenceFrequency = rule.frequency;
      if (widget.task == null) {
        _draft = _draft.copyWith(
          creationRecurrence: (provider: _provider, rule: rule),
        );
      } else {
        final encoded = rule.repeats
            ? EventRecurrenceCodec.encode(
                _provider,
                rule,
                baseDate: base,
                allDay: _recurrenceReference?.allDay ?? true,
                timeZone: _recurrenceReference?.timeZone,
                original: _draft.recurrenceJson == null
                    ? null
                    : jsonDecode(_draft.recurrenceJson!),
              )
            : null;
        _draft = _draft.copyWith(
          recurrenceJson: encoded == null ? null : jsonEncode(encoded),
        );
      }
    });
  }

  Future<void> _delete() async {
    if (!_canWrite) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.deleteTask),
        content: Text(
          widget.task!.googleAssignment.isAssigned
              ? '${context.l10n.deleteTaskConfirmation(widget.task!.title)}\n\n${context.l10n.deleteAssignedTaskWarning}'
              : context.l10n.deleteTaskConfirmation(widget.task!.title),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !_canWrite) {
      return;
    }
    setState(() => saving = true);
    final result = AndroidTaskEditorResult(
      action: AndroidTaskEditorAction.deleted,
      accountId: _accountId,
      taskListId: _draft.taskListId,
      taskId: (_observedTask?.id ?? widget.task!.id),
    );
    widget.onMutationStarted?.call(result);
    var mutationPersisted = false;
    try {
      await ref
          .read(tasksRepositoryForAccountProvider(_accountId))
          .deleteTask(
            _draft.taskListId,
            (_observedTask?.id ?? widget.task!.id),
            confirmedAssignedSourceDeletion:
                widget.task!.googleAssignment.isAssigned,
          );
      mutationPersisted = true;
      widget.onMutationCommitted?.call(result);
      await finishMutation(result);
    } on Object catch (error) {
      if (!mutationPersisted) {
        widget.onMutationFailed?.call();
      }
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  Future<void> _duplicate() async {
    if (!_canWrite) {
      return;
    }
    setState(() => saving = true);
    try {
      final repository = ref.read(
        tasksRepositoryForAccountProvider(_accountId),
      );
      final taskId = _observedTask?.id ?? widget.task!.id;
      final needsConsent = await repository
          .taskDuplicationRequiresSchedulingConsent(_draft.taskListId, taskId);
      if (!mounted) {
        return;
      }
      final allowed =
          !needsConsent ||
          await showDialog<bool>(
                context: context,
                builder: (dialog) => AlertDialog(
                  title: Text(context.l10n.duplicateTask),
                  content: Text(
                    context.l10n.caldavTaskDuplicationSchedulingWarning,
                  ),
                  actions: [
                    TextButton(
                      autofocus: true,
                      onPressed: () => Navigator.pop(dialog, false),
                      child: Text(context.l10n.cancel),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: Text(context.l10n.duplicateTask),
                    ),
                  ],
                ),
              ) ==
              true;
      if (!allowed ||
          !mounted ||
          !_capabilities.canCreateTasks ||
          !recovery.ready ||
          _hierarchyNavigationPending ||
          taskId != (_observedTask?.id ?? widget.task!.id)) {
        return;
      }
      final duplicateId = await ref
          .read(tasksRepositoryForAccountProvider(_accountId))
          .duplicateTask(
            _draft.taskListId,
            (_observedTask?.id ?? widget.task!.id),
            allowScheduling: needsConsent && allowed,
          );
      widget.onMutationCommitted?.call(
        AndroidTaskEditorResult(
          action: AndroidTaskEditorAction.created,
          accountId: _accountId,
          taskListId: _draft.taskListId,
          taskId: duplicateId,
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.l10n.duplicateTask)));
      }
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  Future<void> _commitDraftMovement() async {
    final destinationId = _pendingMoveDestinationId;
    if (!_canWrite || destinationId == null) {
      return;
    }
    final saveEdits = _hasDraftEdits;
    setState(() => saving = true);
    final result = AndroidTaskEditorResult(
      action: AndroidTaskEditorAction.moved,
      accountId: _accountId,
      taskListId: destinationId,
      taskId: (_observedTask?.id ?? widget.task!.id),
      previousTaskListId: _draft.taskListId,
    );
    widget.onMutationStarted?.call(result);
    var mutationPersisted = false;
    var patchPersisted = false;
    try {
      final repository = ref.read(
        tasksRepositoryForAccountProvider(_accountId),
      );
      if (saveEdits) {
        await _persistTaskDraft();
        patchPersisted = true;
        await recovery.flush();
      }
      await repository.moveTask(
        TaskMoveInput(
          sourceTaskListId: _draft.taskListId,
          destinationTaskListId: destinationId,
          taskId: (_observedTask?.id ?? widget.task!.id),
        ),
      );
      mutationPersisted = true;
      final committedResult = AndroidTaskEditorResult(
        action: result.action,
        accountId: result.accountId,
        taskListId: result.taskListId,
        taskId: _observedTask?.id ?? result.taskId,
        previousTaskListId: result.previousTaskListId,
      );
      widget.onMutationCommitted?.call(committedResult);
      await finishMutation(committedResult);
    } on Object catch (error) {
      if (!mutationPersisted) {
        widget.onMutationFailed?.call();
      }
      await recovery.flush();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              patchPersisted
                  ? context.l10n.taskMoveAfterSaveFailed
                  : _taskMutationError(error),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  Future<void> _moveToTop() async {
    if (!_canWrite) {
      return;
    }
    setState(() => saving = true);
    try {
      await ref
          .read(tasksRepositoryForAccountProvider(_accountId))
          .moveTask(
            TaskMoveInput(
              sourceTaskListId: _draft.taskListId,
              taskId: (_observedTask?.id ?? widget.task!.id),
            ),
          );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.l10n.moveToTop)));
      }
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  Future<void> _export() async {
    try {
      var raw = await ref
          .read(tasksRepositoryForAccountProvider(_accountId))
          .nativeTaskExport(
            _draft.taskListId,
            (_observedTask?.id ?? widget.task!.id),
          );
      if (raw == null) {
        final tasks = await ref
            .read(scheduleRepositoryProvider)
            .listAllTasks(
              filters: ScheduleFilters(
                accountIds: {_accountId},
                includeCalendarEvents: false,
                taskCompletion: ScheduleTaskCompletion.all,
              ),
            );
        final item = tasks
            .where(
              (t) =>
                  t.id == (_observedTask?.id ?? widget.task!.id) &&
                  t.sourceId == _draft.taskListId,
            )
            .firstOrNull;
        if (item == null) {
          return;
        }
        raw = scheduleItemToICalendar(item, nowUtc: DateTime.now().toUtc());
      }
      await BusyMaxAndroidPlatform.instance.createDocument(
        suggestedName: 'task.ics',
        mimeType: 'text/calendar',
        bytes: Uint8List.fromList(utf8.encode(raw)),
      );
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.exportFailed('$error'))),
        );
      }
    }
  }

  @override
  String get discardMessage => context.l10n.discardChangesConfirmation;

  @override
  Future<AndroidDraftCandidate?> loadDraft(AndroidDraftReader read) async {
    final task = widget.task;
    final accountId = _accountId;
    final draft = await findAndroidTaskDraft(
      read: read,
      currentKey: recoveryKey,
      accountId: accountId,
      initialListId: _initialDraft.taskListId,
      task: task,
      allowLegacyCreation: widget.initialDue == null,
      readTask: (listId, taskId) async {
        if (!mounted) return null;
        return ref
            .read(tasksRepositoryForAccountProvider(accountId))
            .readTask(listId, taskId);
      },
    );
    if (draft == null || !mounted || accountId != _accountId) return null;
    final receipts = CreationReceiptStore(ref.read(databaseProvider));
    return decodeAndroidDraft(() async {
      final form = await readAndroidTaskRecovery(
        key: draft.key,
        raw: draft.raw,
        map: draft.data,
        task: task,
        initial: _draft,
        accountId: accountId,
        provider: _provider,
        localTimeZone: ref.read(localTimeZoneProvider),
        hasCommitted: (id) => receipts.hasCommitted(CreationKind.task, id),
        now: DateTime.now(),
      );
      final record = (key: draft.key, raw: draft.raw);
      if (form == null) return ObsoleteDraft(record);
      return DraftToRestore(
        record,
        () => _restoreForm(form),
        conflict: form.conflict,
      );
    });
  }

  void _restoreForm(RecoveredAndroidTask form) {
    _creationId = form.creationId;
    _creationAccountId = form.accountId;
    _creationProvider = form.provider;
    _recoveryBaselineUnavailable = form.baselineUnavailable;
    _recoveryOriginalBaseTitle = form.baseTitle;
    _recoveryComparisonTask = form.comparison;
    _observedTask = form.draft.observedTask ?? _observedTask;
    _pendingAttachmentLink = form.pendingLink;
    _pendingMoveDestinationId = form.moveDestination;
    _draft = form.draft;
    _undatedAllDay = form.allDay;
    _recurrenceFrequency =
        _draft.creationRecurrence?.rule.frequency ??
        _taskRecurrence().frequency;
    _syncControllersFromDraft();
  }

  @override
  Map<String, Object?> draftSnapshot() {
    final creationRecurrence = _draft.creationRecurrence;
    return <String, Object?>{
      'v': 2,
      if (_creationId != null) 'creationId': _creationId,
      'scheduledAllDay': _scheduledAllDay,
      'baseTitle': _recoveryBaselineUnavailable
          ? _recoveryOriginalBaseTitle ?? _initialDraft.title
          : _observedTask?.title ?? _initialDraft.title,
      'accountId': widget.task == null ? widget.accountId : _accountId,
      'taskListId': widget.task == null
          ? _initialDraft.taskListId
          : _draft.taskListId,
      if (widget.task == null) ...{
        'destinationAccountId': _accountId,
        'destinationProvider': _provider.name,
        'destinationTaskListId': _draft.taskListId,
      },
      if (_pendingMoveDestinationId != null)
        'pendingMoveDestinationId': _pendingMoveDestinationId,
      ...androidTaskDraftValues(_draft, pendingLink: _pendingAttachmentLink),
      if (creationRecurrence != null)
        'creationRecurrence': {
          'provider': creationRecurrence.provider.name,
          'rule': creationRecurrence.rule.toJsonString(),
        },
      if (_observedTask != null && !_recoveryBaselineUnavailable)
        'observedTask': _observedTask!.toDraftBaselineJson(),
      if (_recoveryComparisonTask != null)
        'originalObservedTask': _recoveryComparisonTask!.toDraftBaselineJson(),
      if (widget.task != null) 'taskId': _observedTask?.id ?? widget.task!.id,
    };
  }
}

RecurrenceRule _simpleTaskRecurrenceRule(
  RecurrenceFrequency frequency,
  DateTime base,
) {
  final weekday = const [
    'MO',
    'TU',
    'WE',
    'TH',
    'FR',
    'SA',
    'SU',
  ][base.weekday - 1];
  return const RecurrenceRule.none().copyWith(
    frequency: frequency,
    byDay: frequency == RecurrenceFrequency.weekly ? [weekday] : const [],
    byMonthDay:
        frequency == RecurrenceFrequency.monthly ||
            frequency == RecurrenceFrequency.yearly
        ? [base.day]
        : const [],
    byMonth: frequency == RecurrenceFrequency.yearly ? [base.month] : const [],
  );
}

String _date(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
String _clock(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

String _recurrenceLabel(BuildContext context, RecurrenceFrequency frequency) =>
    switch (frequency) {
      RecurrenceFrequency.none => context.l10n.repeatNone,
      RecurrenceFrequency.daily => context.l10n.repeatDaily,
      RecurrenceFrequency.weekly => context.l10n.repeatWeekly,
      RecurrenceFrequency.monthly => context.l10n.repeatMonthly,
      RecurrenceFrequency.yearly => context.l10n.repeatYearly,
    };

ExternalLocationPlatform _taskLocationPlatform() =>
    ExternalLocationPlatform.android;
