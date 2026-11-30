import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_bootstrap.dart';
import '../../../dav/ical/ical_attachments.dart';
import '../../../dav/ical/ical_document.dart';
import '../../../dav/ical/ical_people.dart';
import '../../../dav/nextcloud/nextcloud_scheduling_policy.dart';
import '../../../journal/presentation/journal_controls.dart';
import '../../../l10n/l10n.dart';
import '../../../l10n/nextcloud_collection_error_description.dart';
import '../../../l10n/time_format.dart' show normalizeTimeDigits;
import '../../../schedule/schedule_item.dart';
import '../../schedule/presentation/schedule_event_details_format.dart';
import '../../tasks/data/tasks_repository.dart';
import '../../tasks/domain/dav_task_assignment_draft.dart';
import '../../tasks/presentation/dav_task_assignment_editor.dart';
import '../dav_item_people_providers.dart';
import 'dav_item_participants_editor.dart';
import 'dav_participants_editor.dart';
import 'dav_people_labels.dart';

class DavSchedulePeopleDetails extends ConsumerWidget {
  const DavSchedulePeopleDetails({
    super.key,
    required this.item,
    required this.layout,
    required this.controls,
    this.journal,
  });

  final ScheduleItem item;
  final JournalEditorLayout layout;
  final JournalControls controls;
  final IcalPeople? journal;

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (item) {
    CalendarScheduleItem(:final id, hasDavResource: true) => IcalPeopleDetails(
      layout: layout,
      people: ref
          .watch(davEventPeopleProvider((id: id, master: false)))
          .asData
          ?.value,
    ),
    TaskScheduleItem(
      :final id,
      :final sourceId,
      :final accountId,
      hasDavResource: true,
    ) =>
      DavTaskPeopleDetails(
        target: (accountId: accountId, taskListId: sourceId, taskId: id),
        layout: layout,
        controls: controls,
      ),
    JournalScheduleItem() => IcalPeopleDetails(layout: layout, people: journal),
    _ => const SizedBox.shrink(),
  };
}

class IcalPeopleDetails extends StatefulWidget {
  const IcalPeopleDetails({
    super.key,
    required this.layout,
    required this.people,
  });

  final JournalEditorLayout layout;
  final IcalPeople? people;

  @override
  State<IcalPeopleDetails> createState() => _IcalPeopleDetailsState();
}

class _IcalPeopleDetailsState extends State<IcalPeopleDetails> {
  bool _linkFailed = false;

  @override
  Widget build(BuildContext context) {
    final people = widget.people;
    if (people == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final layout = widget.layout;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (people.organizer case final person?)
          layout.actionGroup([
            layout.actionRow(
              person.displayName,
              null,
              icon: JournalActionIcon.person,
              subtitle: person.name == null
                  ? null
                  : displayCalendarAddress(person.address),
              wrapTitle: true,
            ),
          ], title: l10n.organizer),
        if (people.attendees.isNotEmpty)
          layout.actionGroup([
            for (final person in people.attendees)
              layout.actionRow(
                person.displayName,
                null,
                icon: JournalActionIcon.person,
                subtitle: [
                  if (person.name != null)
                    displayCalendarAddress(person.address),
                  [
                    davAttendeeRoleLabel(
                      l10n,
                      person.role ?? 'REQ-PARTICIPANT',
                    ),
                    davAttendeeStatusLabel(
                      l10n,
                      person.status ?? 'NEEDS-ACTION',
                    ),
                  ].join(' · '),
                  if (person.scheduleStatus case final delivery?)
                    '${l10n.nextcloudSchedulingStatus} · $delivery',
                ].join('\n'),
                wrapTitle: true,
              ),
          ], title: l10n.guests),
        if (people.participants.isNotEmpty)
          layout.actionGroup([
            for (final participant in people.participants) ...[
              layout.actionRow(
                participantDisplayName(participant),
                null,
                icon: JournalActionIcon.person,
                subtitle: [
                  if (participant.firstProperty('PARTICIPANT-TYPE')?.rawValue
                      case final type?)
                    participantTypeLabel(type),
                  if (participant.firstProperty('CALENDAR-ADDRESS')?.rawValue
                      case final address?)
                    if (participant.firstProperty('SUMMARY') != null)
                      displayCalendarAddress(address),
                  if (participant.firstProperty('DESCRIPTION')?.decodedTextValue
                      case final description?)
                    description,
                  if (int.tryParse(
                        participant
                                .firstProperty('PERCENT-COMPLETE')
                                ?.rawValue ??
                            '',
                      )
                      case final percent? when percent >= 0 && percent <= 100)
                    l10n.completionPercent(percent),
                ].join('\n'),
                wrapTitle: true,
              ),
              if (participant.firstProperty('URL')?.rawValue case final link?)
                layout.actionRow(
                  link,
                  safeIcalWebUri(link) == null
                      ? null
                      : () async {
                          final opened = await openScheduleWebLink(link);
                          if (mounted) setState(() => _linkFailed = !opened);
                        },
                  icon: JournalActionIcon.link,
                  wrapTitle: true,
                ),
            ],
          ], title: l10n.journalParticipants),
        if (_linkFailed) Text(l10n.eventLinkOpenFailed),
      ],
    );
  }
}

class DavTaskPeopleDetails extends ConsumerStatefulWidget {
  const DavTaskPeopleDetails({
    super.key,
    required this.target,
    required this.layout,
    required this.controls,
  });

  final DavTaskPeopleTarget target;
  final JournalEditorLayout layout;
  final JournalControls controls;

  @override
  ConsumerState<DavTaskPeopleDetails> createState() =>
      _DavTaskPeopleDetailsState();
}

class _DavTaskPeopleDetailsState extends ConsumerState<DavTaskPeopleDetails> {
  bool _editing = false;
  bool _saving = false;
  String? _error;
  DavTaskAssignmentDraft? _assignment;
  DavParticipantsDraft? _participants;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final target = widget.target;
      await ref
          .read(tasksRepositoryForAccountProvider(target.accountId))
          .patchTask(
            target.taskListId,
            target.taskId!,
            TaskPatchInput({
              if (_assignment case final change?)
                'taskAssignment': change.toJson(),
              if (_participants case final change?)
                'taskParticipants': change.toJson(),
            }),
          );
      if (mounted) setState(_close);
    } on Object catch (error) {
      if (mounted) {
        setState(
          () => _error = localizedNextcloudCollectionError(context.l10n, error),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _close() {
    _editing = false;
    _error = null;
    _assignment = null;
    _participants = null;
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.target;
    final stored = ref.watch(davTaskPeopleProvider(target)).asData?.value;
    if (stored == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final layout = widget.layout;
    final editableOccurrence =
        stored.recurrenceIdKey != null && stored.canEditPeople;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_editing || !editableOccurrence) ...[
          IcalPeopleDetails(layout: layout, people: stored.people),
          DavTaskReplyControls(target: target, layout: layout),
        ],
        if (editableOccurrence)
          if (!_editing)
            layout.actionGroup([
              layout.actionRow(
                l10n.editTask,
                () => setState(() => _editing = true),
                subtitle: '${l10n.assignment} · ${l10n.journalParticipants}',
                icon: JournalActionIcon.person,
              ),
            ])
          else ...[
            DavTaskAssignmentEditor(
              accountId: target.accountId,
              listId: target.taskListId,
              taskId: target.taskId,
              layout: layout,
              draft: _assignment,
              onChanged: _saving
                  ? null
                  : (draft) => setState(() => _assignment = draft),
            ),
            DavTaskParticipantsEditor(
              target: target,
              layout: layout,
              controls: widget.controls,
              draft: _participants,
              onChanged: _saving
                  ? null
                  : (draft) => setState(() => _participants = draft),
            ),
            if (_error case final error?) Text(error),
            layout.actionGroup([
              layout.actionRow(
                l10n.save,
                _saving || (_assignment == null && _participants == null)
                    ? null
                    : _save,
                icon: JournalActionIcon.check,
              ),
              layout.actionRow(
                l10n.cancel,
                _saving ? null : () => setState(_close),
              ),
            ]),
          ],
      ],
    );
  }
}

class DavTaskReplyControls extends ConsumerStatefulWidget {
  const DavTaskReplyControls({
    super.key,
    required this.target,
    required this.layout,
  });

  final DavTaskPeopleTarget target;
  final JournalEditorLayout layout;

  @override
  ConsumerState<DavTaskReplyControls> createState() =>
      _DavTaskReplyControlsState();
}

class _DavTaskReplyControlsState extends ConsumerState<DavTaskReplyControls> {
  final _progress = TextEditingController();
  bool _saving = false;
  String? _progressFor;
  String? _error;

  Future<void> _respond(
    String address,
    DavTaskAssignmentResponse response,
    String? recurrenceIdKey, {
    int? progress,
  }) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final target = widget.target;
      await ref
          .read(tasksRepositoryForAccountProvider(target.accountId))
          .respondToDavTask(
            target.taskListId,
            target.taskId!,
            attendeeAddress: address,
            response: response,
            observedRecurrenceIdKey: recurrenceIdKey,
            progress: progress,
          );
      if (mounted && progress != null) setState(() => _progressFor = null);
    } on Object catch (error) {
      if (mounted) {
        setState(
          () => _error = context.l10n.invitationResponseFailed(
            localizedNextcloudCollectionError(context.l10n, error),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.target.taskId == null) return const SizedBox.shrink();
    final state = ref.watch(davTaskPeopleProvider(widget.target)).asData?.value;
    final component = state?.component;
    if (component == null || state?.canReply != true) {
      return const SizedBox.shrink();
    }
    final rows = {
      for (final row
          in state!.policy?.replyAttendees(component) ?? const <IcalProperty>[])
        normalizeCalendarAddress(row.rawValue): row,
    };
    if (rows.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    String label(DavTaskAssignmentResponse response) => switch (response) {
      DavTaskAssignmentResponse.accept => l10n.acceptInvitation,
      DavTaskAssignmentResponse.tentative => l10n.tentativeInvitation,
      DavTaskAssignmentResponse.decline => l10n.declineInvitation,
      _ => davAttendeeStatusLabel(l10n, response.status),
    };
    return widget.layout.actionGroup([
      for (final row in rows.values) ...[
        widget.layout.destination(
          rows.length == 1
              ? l10n.yourResponse
              : '${l10n.yourResponse} · ${displayCalendarAddress(row.rawValue)}',
          row.parameterValue('PARTSTAT') ?? 'NEEDS-ACTION',
          [
            if (!davTaskResponseStatuses.contains(
              row.parameterValue('PARTSTAT'),
            ))
              (
                id: row.parameterValue('PARTSTAT') ?? 'NEEDS-ACTION',
                label: davAttendeeStatusLabel(
                  l10n,
                  row.parameterValue('PARTSTAT') ?? 'NEEDS-ACTION',
                ),
              ),
            for (final response in DavTaskAssignmentResponse.values)
              (
                id: response.status,
                label: row.parameterValue('PARTSTAT') == response.status
                    ? davAttendeeStatusLabel(l10n, response.status)
                    : label(response),
              ),
          ],
          _saving
              ? null
              : (status) {
                  final response = DavTaskAssignmentResponse.values
                      .where((value) => value.status == status)
                      .firstOrNull;
                  if (response != null) {
                    _respond(row.rawValue, response, state.recurrenceIdKey);
                  }
                },
        ),
        if (component.firstProperty('PERCENT-COMPLETE')?.isDerived != true &&
            component.firstProperty('COMPLETED')?.isDerived != true)
          if (_progressFor == row.rawValue)
            widget.layout.inlineInput(
              l10n.assignmentProgressPercent,
              _progress,
              null,
              () {
                if (_saving) return;
                final percent = int.tryParse(
                  normalizeTimeDigits(_progress.text.trim()),
                );
                if (percent == null || percent < 0 || percent > 100) {
                  setState(() => _error = l10n.invalidCollectionValue);
                  return;
                }
                _respond(
                  row.rawValue,
                  percent == 100
                      ? DavTaskAssignmentResponse.complete
                      : DavTaskAssignmentResponse.inProgress,
                  state.recurrenceIdKey,
                  progress: percent,
                );
              },
              () => setState(() {
                _progressFor = null;
                _error = null;
              }),
            )
          else
            widget.layout.actionRow(
              rows.length == 1
                  ? l10n.reportAssignmentProgress
                  : '${l10n.reportAssignmentProgress} · ${displayCalendarAddress(row.rawValue)}',
              _saving
                  ? null
                  : () => setState(() {
                      _progressFor = row.rawValue;
                      _error = null;
                      _progress.text = switch (row.parameterValue('PARTSTAT')) {
                        'IN-PROCESS' || 'COMPLETED' =>
                          component
                                  .firstProperty('PERCENT-COMPLETE')
                                  ?.rawValue ??
                              '',
                        _ => '',
                      };
                    }),
              icon: JournalActionIcon.check,
              subtitle: switch ((
                row.parameterValue('PARTSTAT'),
                int.tryParse(
                  component.firstProperty('PERCENT-COMPLETE')?.rawValue ?? '',
                ),
              )) {
                ('IN-PROCESS' || 'COMPLETED', final percent?)
                    when percent >= 0 && percent <= 100 =>
                  l10n.completionPercent(percent),
                _ => null,
              },
            ),
      ],
      if (_error case final error?) Text(error),
    ]);
  }
}
