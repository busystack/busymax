import 'package:fluent_ui/fluent_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../calendar_providers/calendar_colors.dart';
import '../../providers/busy_provider.dart';

Color? windowsCalendarSwatch(String? hex) {
  final rgb = calendarColorRgb(hex);
  return rgb == null ? null : Color(0xff000000 | rgb);
}

Future<CalendarColorChoice?> showWindowsCalendarColor(
  BuildContext context,
  BusyProvider provider,
  String title,
  bool Function(CalendarColorChoice) selected, {
  String? currentColor,
}) async {
  final choices = calendarColorChoices(provider);
  final l10n = AppLocalizations.of(context);
  final result = await showDialog<(bool, CalendarColorChoice?)>(
    context: context,
    builder: (dialogContext) => ContentDialog(
      title: Text(title),
      constraints: const BoxConstraints(maxWidth: 420, maxHeight: 600),
      content: ListView(
        shrinkWrap: true,
        children: [
          for (var index = 0; index < choices.length; index += 1)
            ListTile(
              leading: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: windowsCalendarSwatch(choices[index].backgroundColor),
                  shape: BoxShape.circle,
                ),
              ),
              title: Text(l10n.calendarColorOption(index + 1)),
              trailing: selected(choices[index])
                  ? const Icon(FluentIcons.check_mark)
                  : null,
              onPressed: () =>
                  Navigator.pop(dialogContext, (false, choices[index])),
            ),
          if (supportsCustomCalendarColor(provider))
            ListTile(
              leading: const Icon(FluentIcons.color),
              title: Text(l10n.calendarColorCustom),
              onPressed: () => Navigator.pop(dialogContext, (true, null)),
            ),
        ],
      ),
      actions: [
        Button(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(l10n.cancel),
        ),
      ],
    ),
  );
  if (result == null || !context.mounted) return null;
  if (!result.$1) return result.$2;

  var color =
      windowsCalendarSwatch(currentColor) ??
      windowsCalendarSwatch(
        choices.where(selected).firstOrNull?.backgroundColor,
      ) ??
      FluentTheme.of(context).accentColor;
  return showDialog<CalendarColorChoice>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => ContentDialog(
        title: Text(l10n.calendarColorCustom),
        content: SingleChildScrollView(
          child: ColorPicker(
            color: color,
            isAlphaEnabled: false,
            isHexInputVisible: false,
            onChanged: (value) => setState(() => color = value),
          ),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () {
              final rgb = color.toARGB32() & 0xffffff;
              final hex = '#${rgb.toRadixString(16).padLeft(6, '0')}';
              Navigator.pop(
                dialogContext,
                CalendarColorChoice(providerValue: hex, backgroundColor: hex),
              );
            },
            child: Text(l10n.save),
          ),
        ],
      ),
    ),
  );
}
