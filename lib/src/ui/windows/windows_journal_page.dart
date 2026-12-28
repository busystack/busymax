import '../../journal/presentation/journal_desktop_files.dart';

import 'package:fluent_ui/fluent_ui.dart';

import '../../schedule/schedule_item.dart';
import '../../app/busymax_window_close.dart';
import '../../journal/presentation/journal_pane.dart';
import 'windows_editor_fields.dart';
import '../common/busymax_glyph.dart';
import 'windows_busymax_glyphs.dart';
import 'windows_time_picker.dart';
import 'windows_time_zone_dialog.dart';
import 'windows_recurrence_dialog.dart';
import '../../features/recurrence/domain/event_recurrence_codec.dart';
import '../../features/recurrence/domain/recurrence_rule.dart';
import '../../providers/busy_provider.dart';
import '../../l10n/l10n.dart';
import '../common/schedule/schedule_item_style.dart';

final windowsJournalNavigation = BusyMaxWindowCloseCoordinator();

Future<void> showWindowsJournalDialog(
  BuildContext context,
  JournalPaneAction action, {
  JournalScheduleItem? item,
  String? sourceId,
  String? accountId,
  bool? initialOccurrenceScope,
  Future<void> Function(BuildContext, JournalScheduleItem)? openLinkedJournal,
}) {
  final editing =
      action == JournalPaneAction.open || action == JournalPaneAction.create;
  Widget frame(BuildContext context, Widget child) => ContentDialog(
    constraints: editing
        ? _journalEditorConstraints
        : const BoxConstraints(maxWidth: 680),
    title: Text(journalPaneTitle(context.l10n, action)),
    content: SizedBox(
      height: MediaQuery.sizeOf(context).height * .66,
      child: child,
    ),
  );
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => JournalPane(
      action: action,
      item: item,
      sourceId: sourceId,
      accountId: accountId,
      openLinkedJournal: openLinkedJournal,
      initialOccurrenceScope: initialOccurrenceScope,
      controls: const WindowsJournalControls(),
      navigationCoordinator: windowsJournalNavigation,
      files: journalDesktopFiles,
      onClose: () => Navigator.of(context, rootNavigator: true).pop(),
      frameNonEditor: (child) => frame(context, child),
    ),
  );
}

const _journalEditorConstraints = BoxConstraints(maxWidth: 560, maxHeight: 760);

final class WindowsJournalControls
    implements JournalControls, JournalEditorLayout {
  const WindowsJournalControls();

  @override
  Widget optionsMenu(String label, List<JournalSecondaryAction> actions) =>
      Tooltip(
        message: label,
        child: DropDownButton(
          title: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.more)),
          items: [
            for (final action in actions)
              MenuFlyoutItem(text: Text(action.label), onPressed: action.run),
          ],
        ),
      );

  @override
  Widget titleField(
    String label,
    TextEditingController controller, {
    required bool isNew,
  }) => windowsEditorTitleField(label, controller);

  @override
  Widget descriptionField(
    String label,
    TextEditingController controller,
    ValueChanged<String> onChanged, {
    required Key key,
  }) => windowsEditorDescriptionField(
    label,
    controller,
    key: key,
    onChanged: onChanged,
  );

  @override
  Widget destination(
    String label,
    String selected,
    List<JournalChoice> choices,
    ValueChanged<String>? change, {
    Map<String, String?>? journalColors,
  }) => Builder(
    builder: (context) => InfoLabel(
      label: label,
      child: ComboBox<String>(
        isExpanded: true,
        value: selected,
        items: [
          for (final choice in choices)
            ComboBoxItem(
              value: choice.id,
              child: Row(
                spacing: 8,
                children: [
                  Icon(
                    windowsBusyMaxGlyph(
                      journalColors == null
                          ? BusyMaxGlyph.account
                          : BusyMaxGlyph.journal,
                    ),
                    color: journalColors == null
                        ? null
                        : ScheduleItemStyle.sourceColor(
                            choice.id,
                            journalColors[choice.id],
                            FluentTheme.of(context).brightness,
                          ),
                  ),
                  Flexible(
                    child: Text(choice.label, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ),
        ],
        onChanged: change == null || choices.length < 2
            ? null
            : (value) {
                if (value != null) change(value);
              },
      ),
    ),
  );

  @override
  Widget group(List<Widget> children, {String? title}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      if (title != null)
        InfoLabel(
          label: title,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: children,
          ),
        )
      else
        ...children,
    ],
  );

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
  Widget actionGroup(List<Widget> children, {String? title}) => Card(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Semantics(header: true, child: Text(title)),
          ),
        for (final (index, child) in children.indexed) ...[
          if (index != 0) const Divider(),
          child,
        ],
      ],
    ),
  );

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
                style: FluentTheme.of(context).typography.bodyStrong?.copyWith(
                  color: FluentTheme.of(context)
                      .resources
                      .systemFillColorCritical,
                ),
              ),
            )
          : Text(label, overflow: wrapTitle ? null : TextOverflow.ellipsis),
      subtitle: subtitle == null ? null : Text(subtitle),
      leading: icon == null
          ? null
          : Icon(switch (icon) {
              JournalActionIcon.add => FluentIcons.add,
              JournalActionIcon.check => FluentIcons.check_mark,
              JournalActionIcon.file => FluentIcons.attach,
              JournalActionIcon.link => FluentIcons.link,
              JournalActionIcon.export => FluentIcons.download,
              JournalActionIcon.duplicate => FluentIcons.copy,
              JournalActionIcon.draft => FluentIcons.edit,
              JournalActionIcon.repeat => windowsBusyMaxGlyph(
                BusyMaxGlyph.recurrence,
              ),
              JournalActionIcon.open => FluentIcons.open_in_new_window,
              JournalActionIcon.move => FluentIcons.move_to_folder,
              JournalActionIcon.settings => FluentIcons.settings,
              JournalActionIcon.person => windowsBusyMaxGlyph(
                BusyMaxGlyph.account,
              ),
              JournalActionIcon.remove => FluentIcons.remove,
            }),
      trailing: edit == null && remove == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (edit != null)
                  Tooltip(
                    message: edit.label,
                    child: IconButton(
                      icon: const Icon(FluentIcons.edit),
                      onPressed: edit.run,
                    ),
                  ),
                if (remove != null)
                  Tooltip(
                    message: remove.label,
                    child: IconButton(
                      icon: const Icon(FluentIcons.delete),
                      onPressed: remove.run,
                    ),
                  ),
              ],
            ),

      onPressed: action,
    ),
  );

  @override
  Widget categoryEditor(
    List<String> values,
    ValueChanged<List<String>>? change,
  ) => Builder(
    builder: (context) => InfoLabel(
      label: context.l10n.categories,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final value in values)
            actionRow(
              value,
              null,
              remove: change == null
                  ? null
                  : (
                      label: context.l10n.removeAction,
                      run: () => change(
                        values.where((item) => item != value).toList(),
                      ),
                    ),
            ),
          if (change != null)
            TextBox(
              placeholder: context.l10n.addCategory,
              onSubmitted: (text) {
                final value = text.trim();
                if (value.isNotEmpty && !values.contains(value)) {
                  change([...values, value]);
                }
              },
            ),
        ],
      ),
    ),
  );

  @override
  Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String action,
    required bool destructive,
  }) async =>
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => ContentDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            Button(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Future<RecurrenceRule?> editRecurrence(
    BuildContext context,
    RecurrenceRule initial,
    DateTime baseDate, {
    required bool allDay,
    required bool floating,
    required String? timeZone,
  }) => showWindowsRecurrenceDialog(
    context,
    initial: initial,
    baseDate: baseDate,
    allDay: allDay,
    floating: floating,
    timeZone: timeZone ?? 'UTC',
    limits: RecurrenceRuleLimits.rfc5545,
    providerLabel: BusyProvider.caldav.displayName,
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
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        pickTime(label, value, change),
        if (onTimeZoneChanged != null)
          InfoLabel(
            label: context.l10n.selectTimeZone,
            child: Button(
              onPressed: () async {
                final zone = await showWindowsTimeZoneDialog(
                  context,
                  selectedTimeZone: timeZone ?? 'UTC',
                );
                if (zone != null && context.mounted) onTimeZoneChanged(zone);
              },
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(timeZone ?? ''),
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Widget details(
    String label,
    bool expanded,
    ValueChanged<bool> onChanged,
    List<Widget> children,
  ) => Expander(
    header: Text(label),
    initiallyExpanded: expanded,
    onStateChanged: onChanged,
    content: group(children),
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
    builder: (context) => FormRow(
      error: error == null ? null : Text(error),
      child: TextBox(
        placeholder: label,
        controller: controller,
        autofocus: true,
        onChanged: onChanged,
        onSubmitted: (_) => confirm(),
        suffix: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tooltip(
              message: context.l10n.save,
              child: IconButton(
                icon: const Icon(FluentIcons.accept),
                onPressed: confirm,
              ),
            ),
            Tooltip(
              message: context.l10n.cancel,
              child: IconButton(
                icon: const Icon(FluentIcons.cancel),
                onPressed: cancel,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Future<void> openDetails(
    BuildContext context,
    String title,
    WidgetBuilder content,
  ) => showDialog<void>(
    context: context,
    builder: (context) => ContentDialog(
      title: Text(title),
      constraints: _journalEditorConstraints,
      content: SingleChildScrollView(child: content(context)),
      actions: [
        Button(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.close),
        ),
      ],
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
  }) => ContentDialog(
    constraints: _journalEditorConstraints,
    title: Text(title),
    content: SingleChildScrollView(child: group(children)),
    actions: [
      Button(onPressed: locked ? null : close, child: Text(closeLabel)),
      FilledButton(onPressed: save, child: Text(saveLabel)),
    ],
  );

  @override
  Widget input(
    String label, {
    TextEditingController? controller,
    ValueChanged<String>? onChanged,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: InfoLabel(
      label: label,
      child: TextBox(
        controller: controller,
        onChanged: onChanged,
        minLines: lines,
        maxLines: lines == 1 ? 1 : 12,
      ),
    ),
  );

  @override
  Widget choose(
    String label,
    String selected,
    List<JournalChoice> choices,
    ValueChanged<String> change,
  ) => InfoLabel(
    label: label,
    child: ComboBox<String>(
      value: selected,
      items: [
        for (final choice in choices)
          ComboBoxItem<String>(value: choice.id, child: Text(choice.label)),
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
      : Button(onPressed: action, child: Text(label));

  @override
  Widget pickDate(
    String label,
    DateTime? current,
    ValueChanged<DateTime> change,
  ) => InfoLabel(
    label: label,
    child: DatePicker(
      selected: current ?? DateTime.now(),
      startDate: DateTime(1),
      endDate: DateTime(9999, 12, 31),
      onChanged: change,
    ),
  );

  @override
  Widget pickTime(
    String label,
    DateTime? current,
    ValueChanged<DateTime> change,
  ) {
    final basis = current ?? DateTime.now();
    return InfoLabel(
      label: label,
      child: WindowsTimePicker(
        selected: basis,
        onChanged: (time) => change(
          DateTime(
            basis.year,
            basis.month,
            basis.day,
            time.hour,
            time.minute,
            basis.second,
          ),
        ),
      ),
    );
  }
}
