import '../../app/busymax_design.dart';
import '../../app/busymax_dialogs.dart';
import '../../features/calendar/presentation/event_description_editor.dart';
import '../../features/tasks/presentation/desktop_date_time_fields.dart';
import '../../l10n/l10n.dart';
import '../../providers/busy_provider.dart';
import '../../ui/common/schedule/schedule_item_style.dart';
import '../../ui/common/flutter_material.dart';

import 'package:intl/intl.dart';
import 'package:yaru/yaru.dart';

import '../../features/recurrence/domain/event_recurrence_codec.dart';
import '../../features/recurrence/domain/recurrence_rule.dart';
import '../../features/recurrence/presentation/recurrence_editor.dart';
import 'journal_controls.dart';
import 'material_journal_controls.dart' show journalActionIcon;

final class LinuxJournalControls
    implements JournalControls, JournalEditorLayout {
  const LinuxJournalControls();

  @override
  Widget optionsMenu(String label, List<JournalSecondaryAction> actions) =>
      BusyMaxMenuButton<int>(
        tooltip: label,
        entries: [
          for (final (index, action) in actions.indexed)
            BusyMaxMenuEntry(value: index, label: action.label),
        ],
        onSelected: (index) => actions[index].run(),
      );

  @override
  Widget titleField(
    String label,
    TextEditingController controller, {
    required bool isNew,
  }) => Builder(
    builder: (context) => busyMaxEditorTitleRow(
      context,
      label: label,
      controller: controller,
      autofocus: true,
    ),
  );

  @override
  Widget descriptionField(
    String label,
    TextEditingController controller,
    ValueChanged<String> onChanged, {
    required Key key,
  }) => YaruListTile.square(
    key: key,
    title: EventDescriptionEditor(
      provider: BusyProvider.caldav,
      text: controller.text,
      contentType: null,
      html: null,
      onChanged: (value) => onChanged(value.text),
    ),
  );

  @override
  Widget destination(
    String label,
    String selected,
    List<JournalChoice> choices,
    ValueChanged<String>? change, {
    Map<String, String?>? journalColors,
  }) => BusyMaxComboRow<String>(
    title: label,
    leading: Icon(journalColors == null ? YaruIcons.user : YaruIcons.book),
    values: [for (final choice in choices) choice.id],
    selected: selected,
    labelFor: (id) => choices.firstWhere((choice) => choice.id == id).label,
    onSelected: change ?? (_) {},
    enabled: change != null && choices.length > 1,
    selectorLeadingBuilder: journalColors == null
        ? null
        : (context, id) => BusyMaxSourceColorDot(
            color: ScheduleItemStyle.sourceColor(
              id,
              journalColors[id],
              Theme.of(context).brightness,
            ),
          ),
  );

  @override
  Widget input(
    String label, {
    TextEditingController? controller,
    ValueChanged<String>? onChanged,
    int lines = 1,
  }) => YaruListTile.square(
    title: Builder(
      builder: (context) => TextField(
        controller: controller,
        onChanged: onChanged,
        minLines: lines,
        maxLines: lines == 1 ? 1 : 12,
        decoration: busyMaxGroupedTextFieldDecoration(
          context,
          labelText: label,
        ),
      ),
    ),
  );

  @override
  Widget choose(
    String label,
    String selected,
    List<JournalChoice> choices,
    ValueChanged<String> change,
  ) => BusyMaxComboRow<String>(
    title: label,
    values: choices.map((choice) => choice.id).toList(),
    selected: selected,
    labelFor: (id) => choices.firstWhere((choice) => choice.id == id).label,
    onSelected: change,
    wrapSelectedValue: true,
  );

  @override
  Widget button(String label, VoidCallback? action, {bool primary = false}) =>
      primary
      ? BusyMaxPushButton.suggested(onPressed: action, child: Text(label))
      : BusyMaxPushButton.standard(onPressed: action, child: Text(label));

  @override
  Widget pickDate(
    String label,
    DateTime? current,
    ValueChanged<DateTime> change,
  ) => DesktopDateValueRow(
    label: label,
    date: current == null ? null : DateFormat('yyyy-MM-dd').format(current),
    onChanged: (value) => change(DateTime.parse(value)),
  );

  @override
  Widget pickTime(
    String label,
    DateTime? current,
    ValueChanged<DateTime> change,
  ) => timeField(label, current, change);

  @override
  Widget timeField(
    String label,
    DateTime? current,
    ValueChanged<DateTime> change, {
    String? timeZone,
    ValueChanged<String>? onTimeZoneChanged,
    ValueChanged<bool>? onValidityChanged,
  }) => DesktopTimeValueRow(
    label: label,
    time: DateFormat('HH:mm').format(current ?? DateTime.now()),
    allowEmpty: false,
    useNativePicker: true,
    timeZone: timeZone,
    onTimeZoneChanged: onTimeZoneChanged,
    onValidityChanged: onValidityChanged,
    onChanged: (value) {
      if (value == null) return;
      final base = current ?? DateTime.now();
      final clock = value.split(':');
      change(
        DateTime.utc(
          base.year,
          base.month,
          base.day,
          int.parse(clock[0]),
          int.parse(clock[1]),
          base.second,
        ),
      );
    },
  );

  @override
  Widget editor({
    required String title,
    required String closeLabel,
    required String saveLabel,
    required VoidCallback close,
    required VoidCallback? save,
    required bool locked,
    required List<Widget> children,
  }) => BusyMaxModalEditorScaffold(
    title: title,
    cancelLabel: closeLabel,
    saveLabel: saveLabel,
    onCancel: close,
    onSave: save,
    cancelEnabled: !locked,
    children: children,
  );

  @override
  Widget group(List<Widget> children, {String? title}) =>
      BusyMaxGroupedList(title: title, filled: true, children: children);

  @override
  Widget timeMode(bool? allDay, ValueChanged<bool?> change) =>
      BusyMaxTimeModeRow.optional(allDay: allDay, onOptionalChanged: change);

  @override
  Widget actionGroup(List<Widget> children, {String? title}) =>
      group(children, title: title);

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
    builder: (context) => BusyMaxActionRow(
      title: label,
      subtitle: subtitle,
      leading: icon == null ? null : Icon(journalActionIcon(icon)),
      trailing: edit == null && remove == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (edit != null)
                  YaruIconButton(
                    tooltip: edit.label,
                    icon: const Icon(YaruIcons.pen),
                    onPressed: edit.run,
                  ),
                if (remove != null)
                  YaruIconButton(
                    tooltip: remove.label,
                    icon: const Icon(YaruIcons.trash),
                    onPressed: remove.run,
                  ),
              ],
            ),

      titleWidget: destructive
          ? Center(
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          : wrapTitle
          ? Text(label)
          : null,
      destructive: destructive,
      onTap: action,
    ),
  );

  @override
  Widget categoryEditor(
    List<String> values,
    ValueChanged<List<String>>? change,
  ) => _JournalCategories(values: values, change: change);

  @override
  Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String action,
    required bool destructive,
  }) => showBusyMaxConfirm(
    context,
    title: title,
    message: message,
    confirmLabel: action,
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
  }) => showRecurrenceEditorDialog(
    context,
    initial: initial,
    baseDate: baseDate,
    minimumDate: baseDate,
    allDay: allDay,
    floating: floating,
    timeZone: timeZone,
    limits: RecurrenceRuleLimits.rfc5545,
    useNativeDatePicker: false,
  );

  @override
  Widget details(
    String label,
    bool expanded,
    ValueChanged<bool> onChanged,
    List<Widget> children,
  ) => YaruExpandable(
    header: Text(label),
    expandIconSemanticLabel: label,
    isExpanded: expanded,
    onChange: onChanged,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );

  @override
  Widget inlineInput(
    String label,
    TextEditingController controller,
    String? error,
    VoidCallback confirm,
    VoidCallback cancel, {
    ValueChanged<String>? onChanged,
  }) => YaruListTile.square(
    title: Builder(
      builder: (context) => TextField(
        controller: controller,
        autofocus: true,
        onChanged: onChanged,
        onSubmitted: (_) => confirm(),
        decoration:
            busyMaxGroupedTextFieldDecoration(
              context,
              labelText: label,
              errorText: error,
            ).copyWith(
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  YaruIconButton(
                    tooltip: MaterialLocalizations.of(context).okButtonLabel,
                    icon: const Icon(YaruIcons.checkmark),
                    onPressed: confirm,
                  ),
                  YaruIconButton(
                    tooltip: context.l10n.cancel,
                    icon: const Icon(YaruIcons.window_close),
                    onPressed: cancel,
                  ),
                ],
              ),
            ),
      ),
    ),
  );

  @override
  Future<void> openDetails(
    BuildContext context,
    String title,
    WidgetBuilder content,
  ) => showBusyMaxModalEditorDialog<void>(
    context,
    builder: (context) => BusyMaxModalEditorScaffold(
      title: title,
      cancelLabel: context.l10n.close,
      saveLabel: context.l10n.save,
      onCancel: () => Navigator.of(context).pop(),
      onSave: null,
      showSave: false,
      children: [content(context)],
    ),
  );

  @override
  Widget informationRow(String label, String value) =>
      BusyMaxActionRow(title: label, subtitleWidget: SelectableText(value));
}

class _JournalCategories extends StatefulWidget {
  const _JournalCategories({required this.values, required this.change});

  final List<String> values;
  final ValueChanged<List<String>>? change;

  @override
  State<_JournalCategories> createState() => _JournalCategoriesState();
}

class _JournalCategoriesState extends State<_JournalCategories> {
  bool _adding = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final change = widget.change;
    if (change == null) return Text(widget.values.join(', '));
    return BusyMaxCategoryEditorRow(
      title: l10n.categories,
      addLabel: l10n.addCategory,
      categories: widget.values,
      suggestions: const [],
      adding: _adding,
      onAddPressed: () => setState(() => _adding = true),
      onCancelAdding: () => setState(() => _adding = false),
      onSubmitted: (text) {
        final value = text.trim();
        if (value.isEmpty || widget.values.contains(value)) return;
        change([...widget.values, value]);
        setState(() => _adding = false);
      },
      onDeleted: (value) =>
          change(widget.values.where((item) => item != value).toList()),
    );
  }
}
