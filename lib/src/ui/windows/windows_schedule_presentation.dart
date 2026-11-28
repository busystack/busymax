import 'package:fluent_ui/fluent_ui.dart';

import '../common/busymax_glyph.dart';
import '../common/schedule/schedule_presentation.dart';
import 'windows_busymax_glyphs.dart';

class WindowsSchedulePresentation extends SchedulePresentation {
  const WindowsSchedulePresentation();

  @override
  bool get touch => false;
  @override
  IconData get calendarIcon => windowsBusyMaxGlyph(BusyMaxGlyph.calendar);
  @override
  IconData get journalIcon => windowsBusyMaxGlyph(BusyMaxGlyph.journal);
  @override
  double get itemIconSize => 20;
  @override
  double get leadingExtent => 24;
  @override
  double get compactLeadingExtent => leadingExtent;
  @override
  Brightness brightness(BuildContext context) =>
      FluentTheme.of(context).brightness;
  @override
  Widget checkbox(
    BuildContext context,
    bool value,
    ValueChanged<bool?>? onChanged,
  ) => Checkbox(checked: value, onChanged: onChanged);
}
