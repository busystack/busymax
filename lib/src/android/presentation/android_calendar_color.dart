import 'package:busymax/src/ui/common/flutter_material.dart';

import '../../calendar_providers/calendar_colors.dart';
import '../../l10n/l10n.dart';
import '../../providers/busy_provider.dart';

Color? androidCalendarSwatch(String? hex) {
  final rgb = calendarColorRgb(hex);
  return rgb == null ? null : Color(0xff000000 | rgb);
}

Future<CalendarColorChoice?> showAndroidCalendarColor(
  BuildContext context,
  BusyProvider provider,
  String title,
  String? currentColor,
) {
  final choices = calendarColorChoices(provider);
  return showModalBottomSheet<CalendarColorChoice>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(title: Text(title)),
          for (var index = 0; index < choices.length; index++)
            ListTile(
              leading: CircleAvatar(
                backgroundColor: androidCalendarSwatch(
                  choices[index].backgroundColor,
                ),
              ),
              title: Text(context.l10n.calendarColorOption(index + 1)),
              trailing:
                  calendarColorRgb(choices[index].backgroundColor) ==
                      calendarColorRgb(currentColor)
                  ? const Icon(Icons.check)
                  : null,
              onTap: () => Navigator.pop(sheetContext, choices[index]),
            ),
        ],
      ),
    ),
  );
}
