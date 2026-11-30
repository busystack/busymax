import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../dav/ical/ical_document.dart';
import '../../../dav/mutation/dav_mutation_patch.dart';
import '../../../dav/ical/ical_people.dart';
import '../../../dav/nextcloud/nextcloud_scheduling_policy.dart';
import '../../../journal/presentation/journal_controls.dart';
import '../../../journal/presentation/journal_person_picker.dart';
import '../../../l10n/l10n.dart';
import '../../people/dav_item_people_providers.dart';
import '../../people/presentation/dav_people_labels.dart';
import '../domain/dav_task_assignment_draft.dart';

/// Edits assignment properties in the task draft using the host's native rows.
class DavTaskAssignmentEditor extends ConsumerStatefulWidget {
  const DavTaskAssignmentEditor({
    super.key,
    required this.accountId,
    required this.listId,
    required this.taskId,
    required this.layout,
    required this.draft,
    required this.onChanged,
  });

  final String accountId;
  final String listId;
  final String? taskId;
  final JournalEditorLayout layout;
  final DavTaskAssignmentDraft? draft;
  final ValueChanged<DavTaskAssignmentDraft>? onChanged;

  @override
  ConsumerState<DavTaskAssignmentEditor> createState() =>
      _DavTaskAssignmentEditorState();
}

class _DavTaskAssignmentEditorState
    extends ConsumerState<DavTaskAssignmentEditor> {
  bool _picking = false;
  int? _selected;
  String _role = 'REQ-PARTICIPANT';

  String? _email(IcalProperty property) {
    final uri = Uri.tryParse(property.rawValue);
    return uri?.scheme == 'mailto' ? uri!.path : null;
  }

  @override
  Widget build(BuildContext context) {
    final stored = ref
        .watch(
          davTaskPeopleProvider((
            accountId: widget.accountId,
            taskListId: widget.listId,
            taskId: widget.taskId,
          )),
        )
        .asData
        ?.value;
    if (stored == null) return const SizedBox.shrink();
    final component = stored.component;
    final edit = stored.canInvite ? widget.onChanged : null;
    final rows =
        (edit == null ? null : widget.draft?.attendees)
            ?.map((value) => value.toProperty('ATTENDEE'))
            .toList() ??
        component?.propertiesNamed('ATTENDEE').toList() ??
        const <IcalProperty>[];
    if (rows.isEmpty && edit == null) return const SizedBox.shrink();
    final l10n = context.l10n;

    void change(List<IcalProperty> next) {
      edit?.call(
        DavTaskAssignmentDraft(
          attendees: next.map(DavRawPropertyValue.fromProperty).toList(),
          baseline:
              widget.draft?.baseline ??
              (component == null
                  ? null
                  : DavTaskAssignmentDraft.fingerprint(component)),
        ),
      );
    }

    void open([int? index]) => setState(() {
      _selected = index;
      _role =
          (index == null ? null : rows[index].parameterValue('ROLE')) ??
          'REQ-PARTICIPANT';
      _picking = true;
    });
    void select(String address, String? displayName) {
      final index = _selected;
      final existing = index == null ? null : rows[index];
      final uri = Uri(scheme: 'mailto', path: address).toString();
      final name = displayName?.trim();
      final sameAddress =
          existing != null &&
          normalizeCalendarAddress(existing.rawValue) ==
              normalizeCalendarAddress(uri);
      final priorRole = existing?.parameterValue('ROLE') ?? 'REQ-PARTICIPANT';
      final property = DavRawPropertyValue(
        value: sameAddress ? existing.rawValue : uri,
        group: existing?.group,
        parameters: [
          if (sameAddress)
            ...existing.parameters.where(
              (p) =>
                  !(p.name == 'CN' && name != null) &&
                  !(p.name == 'ROLE' && _role != priorRole),
            )
          else ...[
            const IcalParameter(
              name: 'PARTSTAT',
              values: ['NEEDS-ACTION'],
              wasQuoted: false,
            ),
            const IcalParameter(
              name: 'RSVP',
              values: ['TRUE'],
              wasQuoted: false,
            ),
          ],
          if (!sameAddress || _role != priorRole)
            IcalParameter(name: 'ROLE', values: [_role], wasQuoted: false),
          if (name != null && name.isNotEmpty)
            IcalParameter(name: 'CN', values: [name], wasQuoted: true),
        ],
      ).toProperty('ATTENDEE');
      final next = [...rows];
      if (index == null) {
        next.add(property);
      } else {
        next[index] = property;
      }
      setState(() => _picking = false);
      change(next);
    }

    Widget group(List<Widget> input) => widget.layout.actionGroup([
      for (final (index, property) in rows.indexed)
        widget.layout.actionRow(
          property.parameterValue('CN') ??
              _email(property) ??
              property.rawValue,
          edit != null &&
                  !property.isDerived &&
                  _email(property) != null &&
                  input.isEmpty
              ? () => open(index)
              : null,
          subtitle: davAttendeeRoleLabel(
            l10n,
            property.parameterValue('ROLE') ?? 'REQ-PARTICIPANT',
          ),
          icon: JournalActionIcon.person,
          edit:
              edit != null &&
                  !property.isDerived &&
                  _email(property) != null &&
                  input.isEmpty
              ? (label: l10n.journalEditParticipant, run: () => open(index))
              : null,
          remove: edit == null || property.isDerived || input.isNotEmpty
              ? null
              : (
                  label: l10n.removeAction,
                  run: () => change([...rows]..removeAt(index)),
                ),
        ),
      if (edit != null && input.isEmpty)
        widget.layout.actionRow(
          l10n.journalAddParticipant,
          open,
          icon: JournalActionIcon.add,
        ),
      ...input,
    ], title: l10n.assignment);

    if (!_picking || edit == null) return group(const []);
    final index = _selected;
    return JournalPersonPicker(
      accountId: widget.accountId,
      initialEmail: index == null ? null : _email(rows[index]),
      existingEmails: [
        for (final (position, property) in rows.indexed)
          if (position != index)
            if (_email(property) case final address?) address,
      ],
      onCancel: () => setState(() => _picking = false),
      layout: widget.layout,
      group: (input) => group([
        widget.layout.destination(l10n.attendeeRole, _role, [
          for (final role in {...icalParticipationRoles, _role})
            (id: role, label: davAttendeeRoleLabel(l10n, role)),
        ], (role) => setState(() => _role = role)),
        ...input,
      ]),
      onSelected: select,
    );
  }
}
