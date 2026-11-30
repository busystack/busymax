import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../dav/ical/ical_document.dart';
import '../../../dav/ical/ical_people.dart';
import '../../../journal/presentation/journal_controls.dart';
import '../dav_item_people_providers.dart';
import 'dav_participants_editor.dart';

class DavEventParticipantsEditor extends ConsumerWidget {
  const DavEventParticipantsEditor({
    super.key,
    required this.target,
    required this.controls,
    required this.layout,
    required this.draft,
    required this.onChanged,
  });

  final DavEventPeopleTarget? target;
  final JournalControls controls;
  final JournalEditorLayout layout;
  final DavParticipantsDraft? draft;
  final ValueChanged<DavParticipantsDraft>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = target;
    final people = id == null
        ? const IcalPeople()
        : ref.watch(davEventPeopleProvider(id)).asData?.value;
    return _editor(people?.participants, controls, layout, draft, onChanged);
  }
}

class DavTaskParticipantsEditor extends ConsumerWidget {
  const DavTaskParticipantsEditor({
    super.key,
    required this.target,
    required this.controls,
    required this.layout,
    required this.draft,
    required this.onChanged,
  });

  final DavTaskPeopleTarget target;
  final JournalControls controls;
  final JournalEditorLayout layout;
  final DavParticipantsDraft? draft;
  final ValueChanged<DavParticipantsDraft>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final task = ref.watch(davTaskPeopleProvider(target)).asData?.value;
    return _editor(
      task?.people.participants,
      controls,
      layout,
      draft,
      task?.canEditPeople == true ? onChanged : null,
    );
  }
}

Widget _editor(
  List<IcalComponent>? saved,
  JournalControls controls,
  JournalEditorLayout layout,
  DavParticipantsDraft? draft,
  ValueChanged<DavParticipantsDraft>? onChanged,
) {
  if (saved == null) return const SizedBox.shrink();
  return DavParticipantsEditor(
    participants: onChanged == null ? saved : draft?.participants ?? saved,
    controls: controls,
    layout: layout,
    onChanged: onChanged == null
        ? null
        : (participants) => onChanged(
            DavParticipantsDraft(
              baseline:
                  draft?.baseline ?? DavParticipantsDraft.fingerprint(saved),
              participants: participants,
            ),
          ),
  );
}
