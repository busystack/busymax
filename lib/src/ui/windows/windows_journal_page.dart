import '../../journal/presentation/journal_desktop_files.dart';

import 'package:fluent_ui/fluent_ui.dart';

import '../../schedule/schedule_item.dart';
import '../../app/busymax_window_close.dart';
import '../../journal/presentation/journal_pane.dart';
import 'windows_event_attachments_dialog.dart';
import 'windows_editor_fields.dart';
import '../common/busymax_glyph.dart';
import 'windows_busymax_glyphs.dart';
import 'windows_time_picker.dart';
import 'windows_time_zone_dialog.dart';
import '../../l10n/l10n.dart';
import '../../schedule/schedule_projection.dart';

final windowsJournalNavigation = BusyMaxWindowCloseCoordinator();

Future<void> showWindowsJournalDialog(
  BuildContext context,
  JournalPaneAction action, {
  JournalScheduleItem? item,
  String? sourceId,
  String? accountId,
}) async {
  Widget pane(BuildContext context, {bool edit = false, bool? scope}) =>
      JournalPane(
        action: action,
        item: item,
        sourceId: sourceId,
        accountId: accountId,
        editOnOpen: edit,
        initialOccurrenceScope: scope,
        onEditRequested: edit || action != JournalPaneAction.open
            ? null
            : (future) {
                if (ModalRoute.of(context)?.isCurrent == true) {
                  Navigator.of(
                    context,
                    rootNavigator: true,
                  ).pop((future: future));
                }
              },
        controls: const _WindowsJournalControls(),
        navigationCoordinator: windowsJournalNavigation,
        files: journalDesktopFiles,
        onClose: () => Navigator.of(context, rootNavigator: true).pop(),
        frameNonEditor: edit
            ? (child) => ContentDialog(
                constraints: _journalEditorConstraints,
                title: Text(
                  action == JournalPaneAction.create
                      ? context.l10n.newJournalEntry
                      : context.l10n.editJournalEntry,
                ),
                content: SizedBox(
                  height: MediaQuery.sizeOf(context).height * .66,
                  child: child,
                ),
              )
            : null,
        detailActions: (actions) => Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final action in actions)
              windowsScheduleDetailButton(action.label, switch (action.icon) {
                JournalDetailAction.share => FluentIcons.share,
                JournalDetailAction.edit => FluentIcons.edit,
                JournalDetailAction.delete => FluentIcons.delete,
                JournalDetailAction.close => FluentIcons.chrome_close,
              }, action.run),
          ],
        ),
      );
  Future<void> edit({bool? scope}) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => pane(context, edit: true, scope: scope),
  );
  if (action == JournalPaneAction.create) {
    await edit();
    return;
  }
  final intent = await showDialog<({bool? future})>(
    context: context,
    barrierDismissible: false,
    builder: (context) => ContentDialog(
      constraints: const BoxConstraints(maxWidth: 680),
      title: Text(journalPaneTitle(context.l10n, action)),
      content: SizedBox(
        height: MediaQuery.sizeOf(context).height * .66,
        child: pane(context),
      ),
    ),
  );
  if (context.mounted && intent != null) await edit(scope: intent.future);
}

Widget windowsScheduleDetailButton(
  String label,
  IconData glyph,
  VoidCallback? onPressed,
) => Tooltip(
  message: label,
  child: Semantics(
    label: label,
    child: SizedBox.square(
      dimension: 32,
      child: IconButton(
        icon: Icon(glyph, size: 16),
        style: const ButtonStyle(
          padding: WidgetStatePropertyAll(EdgeInsets.zero),
        ),
        onPressed: onPressed,
      ),
    ),
  ),
);

const _journalEditorConstraints = BoxConstraints(maxWidth: 560, maxHeight: 760);

final class _WindowsJournalControls
    implements JournalControls, JournalEditorLayout {
  const _WindowsJournalControls();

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
                        : ScheduleProjection.sourceColor(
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
  Widget attachmentSection(String label, Widget content) =>
      group([content], title: label);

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
  Future<String?> promptAttachmentLink(BuildContext context) =>
      showWindowsAttachmentLinkPrompt(context);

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
