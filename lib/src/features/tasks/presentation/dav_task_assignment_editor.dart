import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_bootstrap.dart';
import '../../../dav/ical/ical_document.dart';
import '../../../dav/mutation/dav_mutation_patch.dart';
import '../../../dav/nextcloud/nextcloud_scheduling_policy.dart';
import '../../../journal/presentation/journal_controls.dart';
import '../../../journal/presentation/journal_person_picker.dart';
import '../../../l10n/l10n.dart';
import '../../../providers/busy_provider.dart';
import '../domain/dav_task_assignment_draft.dart';

typedef _Target = ({String accountId, String listId, String? taskId});

final _assignmentSource = FutureProvider.autoDispose
    .family<({IcalComponent? component, bool canInvite})?, _Target>((
      ref,
      target,
    ) async {
      final database = ref.watch(databaseProvider);
      final list =
          await (database.select(database.taskLists)..where(
                (row) =>
                    row.accountId.equals(target.accountId) &
                    row.id.equals(target.listId),
              ))
              .getSingleOrNull();
      final id = list?.davCollectionId;
      if (id == null) return null;
      final collection =
          await (database.select(database.davCollections)..where(
                (row) =>
                    row.accountId.equals(target.accountId) & row.id.equals(id),
              ))
              .getSingleOrNull();
      final account = await (database.select(
        database.accounts,
      )..where((row) => row.id.equals(target.accountId))).getSingleOrNull();
      if (collection == null || account == null) return null;
      final provider = BusyProviderCodec.requireStorageValue(account.provider);
      final policy = await NextcloudSchedulingPolicy.loadForProvider(
        database,
        collection,
        provider,
      );
      final taskId = target.taskId;
      if (taskId == null) {
        return (
          component: null,
          canInvite:
              policy?.canInvite == true && policy?.organizerAddress != null,
        );
      }
      final task =
          await (database.select(database.tasks)..where(
                (row) =>
                    row.accountId.equals(target.accountId) &
                    row.taskListId.equals(target.listId) &
                    row.id.equals(taskId),
              ))
              .getSingleOrNull();
      if (task?.icalUid == null) return null;
      final repository = ref.read(
        tasksRepositoryForAccountProvider(target.accountId),
      );
      final raw = await repository.nativeTaskExport(
        target.listId,
        taskId,
        forDisplay: true,
      );
      if (raw == null) return null;
      final component = IcalDocumentPatcher(IcalDocument.parse(raw))
          .requireComponent(
            IcalComponentKey(
              componentType: 'VTODO',
              uid: task!.icalUid!,
              recurrenceIdKey: task.recurrenceIdKey,
            ),
          );
      final organizer = component.firstProperty('ORGANIZER');
      return (
        component: component,
        canInvite:
            task.recurrenceIdKey == null &&
            policy?.canInvite == true &&
            policy?.organizerAddress != null &&
            (organizer == null || policy!.ownsAddress(organizer.rawValue)),
      );
    });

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

  String? _email(IcalProperty property) {
    final uri = Uri.tryParse(property.rawValue);
    return uri?.scheme == 'mailto' ? uri!.path : null;
  }

  @override
  Widget build(BuildContext context) {
    final stored = ref
        .watch(
          _assignmentSource((
            accountId: widget.accountId,
            listId: widget.listId,
            taskId: widget.taskId,
          )),
        )
        .valueOrNull;
    if (stored == null) return const SizedBox.shrink();
    final component = stored.component;
    final rows =
        widget.draft?.attendees
            .map((value) => value.toProperty('ATTENDEE'))
            .toList() ??
        component?.propertiesNamed('ATTENDEE').toList() ??
        const <IcalProperty>[];
    final edit = stored.canInvite ? widget.onChanged : null;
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
      _picking = true;
    });
    void select(String address, String? displayName) {
      final index = _selected;
      final existing = index == null ? null : rows[index];
      final uri = Uri(scheme: 'mailto', path: address).toString();
      final name = displayName?.trim();
      final property = DavRawPropertyValue(
        value: uri,
        group: existing?.group,
        parameters: [
          if (existing != null && existing.rawValue == uri)
            ...existing.parameters.where((p) => name == null || p.name != 'CN')
          else ...[
            const IcalParameter(
              name: 'ROLE',
              values: ['REQ-PARTICIPANT'],
              wasQuoted: false,
            ),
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
      group: group,
      onSelected: select,
    );
  }
}
