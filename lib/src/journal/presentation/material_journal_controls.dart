import '../../ui/common/flutter_material.dart';
import '../../l10n/l10n.dart';
import 'journal_controls.dart';
import 'journal_material_pickers.dart';

class MaterialJournalControls implements JournalControls {
  const MaterialJournalControls();

  @override
  Widget input(
    String label, {
    TextEditingController? controller,
    ValueChanged<String>? onChanged,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: TextField(
      controller: controller,
      onChanged: onChanged,
      minLines: lines,
      maxLines: lines == 1 ? 1 : 12,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  @override
  Widget choose(
    String label,
    String selected,
    List<JournalChoice> choices,
    ValueChanged<String> change,
  ) => SizedBox(
    width: 232,
    child: DropdownButtonFormField<String>(
      key: ValueKey((label, selected)),
      initialValue: selected,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final choice in choices)
          DropdownMenuItem<String>(
            value: choice.id,
            child: Text(choice.label, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (value) {
        if (value != null) change(value);
      },
    ),
  );

  @override
  Widget button(String label, VoidCallback? action, {bool primary = false}) =>
      primary
      ? FilledButton(onPressed: action, child: Text(label))
      : OutlinedButton(onPressed: action, child: Text(label));

  @override
  Widget pickDate(
    String label,
    DateTime? current,
    ValueChanged<DateTime> change,
  ) => journalDatePicker(this, label, current, change);

  @override
  Widget pickTime(
    String label,
    DateTime? current,
    ValueChanged<DateTime> change,
  ) => journalTimePicker(this, label, current, change);
}

IconData journalActionIcon(JournalActionIcon icon) => switch (icon) {
  JournalActionIcon.add => Icons.add,
  JournalActionIcon.check => Icons.check,
  JournalActionIcon.file => Icons.attach_file,
  JournalActionIcon.link => Icons.link,
  JournalActionIcon.export => Icons.file_download_outlined,
  JournalActionIcon.duplicate => Icons.copy_outlined,
  JournalActionIcon.draft => Icons.edit_outlined,
  JournalActionIcon.repeat => Icons.repeat,
  JournalActionIcon.open => Icons.open_in_new,
  JournalActionIcon.move => Icons.drive_file_move_outlined,
  JournalActionIcon.settings => Icons.settings_outlined,
  JournalActionIcon.person => Icons.person_outline,
  JournalActionIcon.remove => Icons.remove_circle_outline,
};

Future<bool> showMaterialJournalConfirmation(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  required bool destructive,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
