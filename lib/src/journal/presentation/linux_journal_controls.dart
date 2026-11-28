import '../../app/busymax_design.dart';
import '../../app/busymax_dialogs.dart';
import '../../features/calendar/presentation/event_description_editor.dart';
import '../../features/tasks/presentation/desktop_date_time_fields.dart';
import '../../l10n/l10n.dart';
import '../../providers/busy_provider.dart';
import '../../schedule/schedule_projection.dart';
import '../../ui/common/flutter_material.dart';

import 'package:intl/intl.dart';
import 'package:yaru/yaru.dart';

import 'journal_controls.dart';

final class LinuxJournalControls
    implements JournalControls, JournalEditorLayout {
  const LinuxJournalControls();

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
            color: ScheduleProjection.sourceColor(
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
  Widget attachmentSection(String label, Widget content) =>
      group([YaruListTile.square(title: content)], title: label);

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
  Future<String?> promptAttachmentLink(BuildContext context) =>
      showBusyMaxTextPrompt(
        context,
        title: context.l10n.attachments,
        label: context.l10n.webLink,
        actionLabel: context.l10n.save,
      );
}
