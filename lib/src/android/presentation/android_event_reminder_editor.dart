import 'package:busymax/src/ui/common/flutter_material.dart';

import '../../l10n/l10n.dart';
import '../../providers/busy_provider.dart';
import '../android_event_form.dart';
import 'android_editor_group.dart';

class AndroidEventReminderEditor extends StatelessWidget {
  const AndroidEventReminderEditor({
    super.key,
    required this.provider,
    required this.form,
    required this.enabled,
    required this.onMinutesChanged,
    required this.onDavChanged,
  });

  final BusyProvider provider;
  final AndroidEventForm form;
  final bool enabled;
  final ValueChanged<int?> onMinutesChanged;
  final ValueChanged<List<AndroidNextcloudReminderRow>> onDavChanged;

  @override
  Widget build(BuildContext context) => AndroidEditorGroup(
    title: context.l10n.reminder,
    children: switch (provider) {
      BusyProvider.google => const <Widget>[],
      _ when provider.isDav => _davReminderRows(context),
      _ => _singleReminderRows(context),
    },
  );

  List<Widget> _singleReminderRows(BuildContext context) {
    final selection =
        form.reminderMinutes ??
        androidEventReminderSelection(provider, form.draft.reminders);
    final existing = androidEventReminderMinutes(
      provider,
      form.draft.reminders,
    );
    return [
      DropdownButtonFormField<int>(
        isExpanded: true,
        key: ValueKey('android-event-reminder-${form.draft.sourceId}'),
        initialValue: selection,
        decoration: InputDecoration(labelText: context.l10n.reminder),
        items: [
          DropdownMenuItem(value: -2, child: Text(context.l10n.noReminders)),
          DropdownMenuItem(value: 0, child: Text(context.l10n.reminderAtStart)),
          for (final value in <int>{
            5,
            10,
            30,
            60,
            1440,
            if (selection case final int selected when selected > 0) selected,
          })
            DropdownMenuItem(
              value: value,
              child: Text(context.l10n.reminderMinutesBefore(value)),
            ),
        ],
        onChanged: !enabled ? null : onMinutesChanged,
      ),
      if (form.reminderMinutes == null)
        if (existing case final List<int> minutes)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              minutes.isEmpty
                  ? context.l10n.noReminders
                  : minutes
                        .map(
                          (minute) => minute == 0
                              ? context.l10n.reminderAtStart
                              : context.l10n.reminderMinutesBefore(minute),
                        )
                        .join(', '),
            ),
          ),
      if (form.reminderMinutes == null && selection == null && existing == null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(context.l10n.unsupportedReminder),
        ),
    ];
  }

  List<Widget> _davReminderRows(BuildContext context) {
    final rows =
        form.davReminders ??
        androidNextcloudEditableReminderRows(form.draft.reminders);
    if (rows == null) {
      return [Text(context.l10n.unsupportedReminder)];
    }
    return [
      Text(context.l10n.reminders),
      if (rows.isEmpty) Text(context.l10n.noReminders),
      for (var index = 0; index < rows.length; index++)
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                isExpanded: true,
                key: ValueKey('android-event-dav-reminder-$index'),
                initialValue: rows[index].minutes,
                decoration: InputDecoration(labelText: context.l10n.reminder),
                items: [
                  for (final minute in <int>{
                    0,
                    5,
                    10,
                    30,
                    60,
                    1440,
                    rows[index].minutes,
                  })
                    DropdownMenuItem(
                      value: minute,
                      child: Text(
                        minute == 0
                            ? context.l10n.reminderAtStart
                            : context.l10n.reminderMinutesBefore(minute),
                      ),
                    ),
                ],
                onChanged: !enabled
                    ? null
                    : (minute) {
                        if (minute == null) {
                          return;
                        }
                        final edited = [...rows];
                        edited[index] = edited[index].copyWith(minutes: minute);
                        onDavChanged(edited);
                      },
              ),
            ),
            IconButton(
              tooltip: context.l10n.removeReminder,
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: !enabled
                  ? null
                  : () => onDavChanged([...rows]..removeAt(index)),
            ),
          ],
        ),
      TextButton.icon(
        onPressed: !enabled
            ? null
            : () => onDavChanged([
                ...rows,
                const AndroidNextcloudReminderRow(minutes: 10),
              ]),
        icon: const Icon(Icons.add),
        label: Text(context.l10n.addReminder),
      ),
      if (androidNextcloudHasUnsupportedAlarms(form.draft.reminders))
        Text(context.l10n.unsupportedReminder),
    ];
  }
}
