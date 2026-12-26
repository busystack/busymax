import 'package:fluent_ui/fluent_ui.dart';
import 'package:intl/intl.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../dav/ical/ical_task_alarm.dart';
import '../../l10n/time_format_scope.dart';
import '../common/busymax_glyph.dart';
import 'windows_busymax_glyphs.dart';
import 'windows_time_picker.dart';

class WindowsTaskDateTimeField extends StatelessWidget {
  const WindowsTaskDateTimeField({
    super.key,
    required this.label,
    required this.value,
    required this.showTime,
    this.timeZone,
    required this.enabled,
    required this.onChanged,
    this.onChooseTimeZone,
  });

  final String label;
  final DateTime? value;
  final bool showTime;
  final String? timeZone;
  final bool enabled;
  final ValueChanged<DateTime?> onChanged;
  final VoidCallback? onChooseTimeZone;

  @override
  Widget build(BuildContext context) => InfoLabel(
    label: label,
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        DatePicker(
          selected: value,
          onChanged: enabled
              ? (date) => onChanged(
                  DateTime(
                    date.year,
                    date.month,
                    date.day,
                    value?.hour ?? 9,
                    value?.minute ?? 0,
                  ),
                )
              : null,
        ),
        if (showTime && value != null) ...[
          WindowsTimePicker(
            selected: value,
            onChanged: enabled
                ? (time) => onChanged(
                    DateTime(
                      value!.year,
                      value!.month,
                      value!.day,
                      time.hour,
                      time.minute,
                    ),
                  )
                : null,
          ),
          if (timeZone != null)
            Button(
              onPressed: enabled ? onChooseTimeZone : null,
              child: Text(timeZone!),
            ),
        ],
        if (value != null)
          IconButton(
            icon: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.close)),
            onPressed: enabled ? () => onChanged(null) : null,
          ),
      ],
    ),
  );
}

class WindowsTaskChoiceField extends StatelessWidget {
  const WindowsTaskChoiceField({
    super.key,
    required this.label,
    required this.value,
    required this.values,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final String value;
  final Map<String, String> values;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => InfoLabel(
    label: label,
    child: ComboBox<String>(
      isExpanded: true,
      value: value,
      items: [
        for (final entry in values.entries)
          ComboBoxItem(value: entry.key, child: Text(entry.value)),
      ],
      onChanged: enabled
          ? (value) {
              if (value != null) onChanged(value);
            }
          : null,
    ),
  );
}

String windowsTaskAlarmLabel(BuildContext context, IcalTaskAlarm alarm) {
  final l10n = AppLocalizations.of(context);
  final locale = Localizations.localeOf(context).toLanguageTag();
  final absolute = alarm.absoluteUtc;
  if (absolute != null) {
    final local = absolute.toLocal();
    return l10n.dateTimeDisplay(
      DateFormat.yMMMd(locale).format(local),
      BusyMaxTimeFormatScope.of(context).format(local),
    );
  }
  final offset = alarm.relativeOffset;
  if (offset == Duration.zero) {
    return alarm.isRelatedToDue
        ? l10n.reminderAtTaskDue
        : l10n.reminderAtTaskStart;
  }
  if (offset != null && offset.isNegative) {
    final minutes = offset.inMinutes.abs();
    const minutesPerDay = Duration.minutesPerHour * Duration.hoursPerDay;
    if (minutes % minutesPerDay == 0) {
      return l10n.reminderDaysBefore(minutes ~/ minutesPerDay);
    }
    if (minutes % Duration.minutesPerHour == 0) {
      return l10n.reminderHoursBefore(minutes ~/ Duration.minutesPerHour);
    }
    return l10n.reminderMinutesBefore(minutes);
  }
  return l10n.unsupportedReminder;
}

Future<DateTime?> showWindowsTaskReminderDialog(
  BuildContext context, {
  required DateTime initial,
  DateTime Function() now = DateTime.now,
}) {
  var value = initial;
  String? error;
  return showDialog<DateTime>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => ContentDialog(
        title: Text(AppLocalizations.of(context).reminderTime),
        content: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            DatePicker(
              selected: value,
              onChanged: (date) => setState(() {
                value = DateTime(
                  date.year,
                  date.month,
                  date.day,
                  value.hour,
                  value.minute,
                );
              }),
            ),
            WindowsTimePicker(
              selected: value,
              onChanged: (time) => setState(() {
                value = DateTime(
                  value.year,
                  value.month,
                  value.day,
                  time.hour,
                  time.minute,
                );
              }),
            ),
            if (error != null)
              InfoBar(title: Text(error!), severity: InfoBarSeverity.error),
          ],
        ),
        actions: [
          Button(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () {
              final instant = now().toUtc();
              final minute = instant.subtract(
                Duration(
                  seconds: instant.second,
                  milliseconds: instant.millisecond,
                  microseconds: instant.microsecond,
                ),
              );
              if (value.toUtc().isBefore(minute) && value != initial) {
                setState(
                  () => error = AppLocalizations.of(context).reminderTimeInPast,
                );
                return;
              }
              Navigator.pop(dialogContext, value);
            },
            child: Text(AppLocalizations.of(context).save),
          ),
        ],
      ),
    ),
  );
}

Future<bool> confirmDiscardWindowsTaskChanges(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => ContentDialog(
          title: Text(l10n.discardChanges),
          content: Text(l10n.discardChangesConfirmation),
          actions: [
            Button(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(l10n.discardChangesAction),
            ),
          ],
        ),
      ) ??
      false;
}
