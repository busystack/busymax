import 'package:busymax/src/ui/common/flutter_material.dart';

import '../../journal/presentation/journal_controls.dart';
import '../../journal/presentation/material_journal_controls.dart';
import '../../l10n/l10n.dart';
import '../../providers/busy_provider.dart';
import '../../ui/common/schedule/schedule_item_style.dart';
import 'android_editor_group.dart';
import 'android_event_description_editor.dart';
import 'android_time_zone_picker.dart';
import 'android_recurrence_dialog.dart';
import '../../features/recurrence/domain/event_recurrence_codec.dart';
import '../../features/recurrence/domain/recurrence_rule.dart';

final class AndroidJournalControls extends MaterialJournalControls
    implements JournalEditorLayout {
  const AndroidJournalControls();

  @override
  Widget optionsMenu(String label, List<JournalSecondaryAction> actions) =>
      PopupMenuButton<int>(
        tooltip: label,
        itemBuilder: (_) => [
          for (final (index, action) in actions.indexed)
            PopupMenuItem(value: index, child: Text(action.label)),
        ],
        onSelected: (index) => actions[index].run(),
      );

  @override
  Widget input(
    String label, {
    TextEditingController? controller,
    ValueChanged<String>? onChanged,
    int lines = 1,
  }) => TextField(
    controller: controller,
    onChanged: onChanged,
    minLines: lines,
    maxLines: lines == 1 ? 1 : 8,
    decoration: InputDecoration(labelText: label),
  );

  @override
  Widget choose(
    String label,
    String selected,
    List<JournalChoice> choices,
    ValueChanged<String> change,
  ) => _selection(label, selected, choices, change);

  @override
  Widget titleField(
    String label,
    TextEditingController controller, {
    required bool isNew,
  }) => androidEditorTitleField(label, controller, autofocus: isNew);

  @override
  Widget descriptionField(
    String label,
    TextEditingController controller,
    ValueChanged<String> onChanged, {
    required Key key,
  }) => AndroidEventDescriptionEditor(
    key: key,
    provider: BusyProvider.caldav,
    text: controller.text,
    contentType: null,
    html: null,
    onChanged: (value) => onChanged(value.text),
  );

  @override
  Widget destination(
    String label,
    String selected,
    List<JournalChoice> choices,
    ValueChanged<String>? change, {
    Map<String, String?>? journalColors,
  }) => _selection(
    label,
    selected,
    choices,
    choices.length > 1 ? change : null,
    journalColors: journalColors,
    account: journalColors == null,
  );

  Widget _selection(
    String label,
    String selected,
    List<JournalChoice> choices,
    ValueChanged<String>? change, {
    Map<String, String?>? journalColors,
    bool account = false,
  }) => Builder(
    builder: (context) => DropdownButtonFormField<String>(
      key: ValueKey((label, selected)),
      initialValue: selected,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: account ? const Icon(Icons.person_outline) : null,
      ),
      items: [
        for (final choice in choices)
          DropdownMenuItem(
            value: choice.id,
            child: Row(
              spacing: 8,
              children: [
                if (journalColors != null)
                  Icon(
                    Icons.book_outlined,
                    size: 18,
                    color: ScheduleItemStyle.sourceColor(
                      choice.id,
                      journalColors[choice.id],
                      Theme.of(context).brightness,
                    ),
                  ),
                Expanded(
                  child: Text(choice.label, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ),
      ],
      onChanged: change == null
          ? null
          : (value) {
              if (value != null) change(value);
            },
    ),
  );

  @override
  Widget group(List<Widget> children, {String? title}) =>
      AndroidEditorGroup(title: title, children: children);

  @override
  Widget timeMode(bool? allDay, ValueChanged<bool?> change) => Builder(
    builder: (context) => choose(
      context.l10n.journalDate,
      switch (allDay) {
        null => '',
        true => 'date',
        false => 'time',
      },
      [
        (id: '', label: context.l10n.noDate),
        (id: 'date', label: context.l10n.allDay),
        (id: 'time', label: context.l10n.timeSlot),
      ],
      (value) => change(value == '' ? null : value == 'date'),
    ),
  );

  @override
  Widget actionGroup(List<Widget> children, {String? title}) =>
      AndroidEditorGroup(title: title, actionRows: true, children: children);

  @override
  Widget actionRow(
    String label,
    VoidCallback? action, {
    String? subtitle,
    JournalActionIcon? icon,
    JournalSecondaryAction? remove,
    JournalSecondaryAction? edit,
    bool destructive = false,
    bool wrapTitle = false,
  }) => Builder(
    builder: (context) => ListTile(
      title: destructive
          ? Center(
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          : Text(label),
      subtitle: subtitle == null ? null : Text(subtitle),
      leading: icon == null ? null : Icon(journalActionIcon(icon)),
      trailing: edit == null && remove == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (edit != null)
                  IconButton(
                    tooltip: edit.label,
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: edit.run,
                  ),
                if (remove != null)
                  IconButton(
                    tooltip: remove.label,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: remove.run,
                  ),
              ],
            ),

      onTap: action,
    ),
  );

  @override
  Widget categoryEditor(
    List<String> values,
    ValueChanged<List<String>>? change,
  ) => AndroidCategoryEditor(values: values, onChanged: change);

  @override
  Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String action,
    required bool destructive,
  }) => showMaterialJournalConfirmation(
    context,
    title: title,
    message: message,
    action: action,
    destructive: destructive,
  );

  @override
  Future<RecurrenceRule?> editRecurrence(
    BuildContext context,
    RecurrenceRule initial,
    DateTime baseDate, {
    required bool allDay,
    required bool floating,
    required String? timeZone,
  }) => showAndroidRecurrenceDialog(
    context,
    initial: initial,
    baseDate: baseDate,
    allDay: allDay,
    floating: floating,
    timeZone: timeZone,
    limits: RecurrenceRuleLimits.rfc5545,
    providerLabel: BusyProvider.caldav.displayName,
  );

  @override
  Widget pickDate(
    String label,
    DateTime? current,
    ValueChanged<DateTime> change,
  ) => AndroidEditorDateRow(
    label: label,
    value: current ?? DateTime.now(),
    firstDate: DateTime(1),
    lastDate: DateTime(9999, 12, 31),
    onChanged: change,
  );

  @override
  Widget timeField(
    String label,
    DateTime? value,
    ValueChanged<DateTime> change, {
    String? timeZone,
    ValueChanged<String>? onTimeZoneChanged,
    ValueChanged<bool>? onValidityChanged,
  }) => Builder(
    builder: (context) {
      final base = value ?? DateTime.now();
      return Column(
        children: [
          AndroidEditorTimeRow(
            label: label,
            value: TimeOfDay.fromDateTime(base),
            onChanged: (time) => change(
              DateTime.utc(
                base.year,
                base.month,
                base.day,
                time.hour,
                time.minute,
                base.second,
              ),
            ),
          ),
          if (onTimeZoneChanged != null)
            ListTile(
              title: Text(context.l10n.selectTimeZone),
              subtitle: Text(timeZone ?? ''),
              leading: const Icon(Icons.public),
              onTap: () async {
                final zone = await showAndroidTimeZonePicker(context, timeZone);
                if (context.mounted && zone != null) onTimeZoneChanged(zone);
              },
            ),
        ],
      );
    },
  );

  @override
  Widget details(
    String label,
    bool expanded,
    ValueChanged<bool> onChanged,
    List<Widget> children,
  ) => AndroidEditorGroup(
    title: label,
    expanded: expanded,
    onExpansionChanged: onChanged,
    children: children,
  );

  @override
  Widget inlineInput(
    String label,
    TextEditingController controller,
    String? error,
    VoidCallback confirm,
    VoidCallback cancel, {
    ValueChanged<String>? onChanged,
  }) => Builder(
    builder: (context) => ListTile(
      title: TextField(
        controller: controller,
        autofocus: true,
        onChanged: onChanged,
        onSubmitted: (_) => confirm(),
        decoration: InputDecoration(
          labelText: label,
          errorText: error,
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: MaterialLocalizations.of(context).okButtonLabel,
                icon: const Icon(Icons.check),
                onPressed: confirm,
              ),
              IconButton(
                tooltip: context.l10n.cancel,
                icon: const Icon(Icons.close),
                onPressed: cancel,
              ),
            ],
          ),
        ),
        textInputAction: TextInputAction.done,
      ),
    ),
  );

  @override
  Future<void> openDetails(
    BuildContext context,
    String title,
    WidgetBuilder content,
  ) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: _editorScrollBody(content(context)),
      ),
    ),
  );

  @override
  Widget informationRow(String label, String value) =>
      ListTile(title: Text(label), subtitle: SelectableText(value));

  @override
  Widget editor({
    required String title,
    required String closeLabel,
    required String saveLabel,
    required VoidCallback close,
    required VoidCallback? save,
    required bool locked,
    required List<Widget> children,
  }) => Builder(
    builder: (context) => Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          onPressed: locked ? null : close,
          icon: const Icon(Icons.close),
        ),
        title: Text(title),
        actions: [TextButton(onPressed: save, child: Text(saveLabel))],
      ),
      body: _editorScrollBody(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );

  Widget _editorScrollBody(Widget content) =>
      SingleChildScrollView(padding: const EdgeInsets.all(16), child: content);
}
