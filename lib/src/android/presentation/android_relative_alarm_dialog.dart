import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter/services.dart';

import '../../dav/ical/ical_task_alarm.dart';
import '../../l10n/l10n.dart';

class AndroidRelativeAlarmDialog extends StatefulWidget {
  const AndroidRelativeAlarmDialog({
    super.key,
    required this.allDay,
    this.initialOffset,
  });

  final bool allDay;
  final Duration? initialOffset;

  @override
  State<AndroidRelativeAlarmDialog> createState() =>
      _AndroidRelativeAlarmDialogState();
}

class _AndroidRelativeAlarmDialogState
    extends State<AndroidRelativeAlarmDialog> {
  final _amount = TextEditingController(text: '10');
  late String _unit = widget.allDay ? 'days' : 'minutes';
  TimeOfDay _time = const TimeOfDay(hour: 9, minute: 0);
  bool _edited = false;

  @override
  void initState() {
    super.initState();
    final offset = widget.initialOffset;
    if (offset == null) {
      return;
    }
    if (widget.allDay) {
      final value = IcalAllDayAlarmOffset.fromDuration(offset);
      _amount.text = '${value.amount}';
      _unit = value.unit == IcalAllDayAlarmUnit.weeks ? 'weeks' : 'days';
      _time = TimeOfDay(hour: value.hour, minute: value.minute);
    } else {
      final minutes = offset.inMinutes.abs();
      if (offset.inMicroseconds.abs() % Duration.microsecondsPerMinute != 0) {
        _unit = 'seconds';
        _amount.text = '${offset.inSeconds.abs()}';
      } else if (minutes % (7 * 1440) == 0 && minutes > 0) {
        _unit = 'weeks';
        _amount.text = '${minutes ~/ (7 * 1440)}';
      } else if (minutes % 1440 == 0 && minutes > 0) {
        _unit = 'days';
        _amount.text = '${minutes ~/ 1440}';
      } else if (minutes % 60 == 0 && minutes > 0) {
        _unit = 'hours';
        _amount.text = '${minutes ~/ 60}';
      } else {
        _unit = 'minutes';
        _amount.text = '$minutes';
      }
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final units = widget.allDay
        ? const ['days', 'weeks']
        : const ['seconds', 'minutes', 'hours', 'days', 'weeks'];
    return AlertDialog(
      title: Text(context.l10n.addReminder),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: context.l10n.reminderAmount),
            onChanged: (_) => setState(() => _edited = true),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _unit,
            decoration: InputDecoration(labelText: context.l10n.reminderUnit),
            items: [
              for (final unit in units)
                DropdownMenuItem(
                  value: unit,
                  child: Text(switch (unit) {
                    'weeks' => context.l10n.reminderUnitWeeks,
                    'days' => context.l10n.reminderUnitDays,
                    'hours' => context.l10n.reminderUnitHours,
                    'seconds' => context.l10n.reminderUnitSeconds,
                    _ => context.l10n.reminderUnitMinutes,
                  }),
                ),
            ],
            onChanged: (value) => setState(() {
              _unit = value ?? _unit;
              _edited = true;
            }),
          ),
          if (widget.allDay)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule),
              title: Text(context.l10n.reminderTimeOfDay),
              subtitle: Text(_time.format(context)),
              onTap: () async {
                final value = await showTimePicker(
                  context: context,
                  initialTime: _time,
                );
                if (value != null) {
                  setState(() {
                    _time = value;
                    _edited = true;
                  });
                }
              },
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: switch (int.tryParse(_amount.text)) {
            final value? when value >= 0 && value <= 3600 =>
              () => Navigator.pop(context, (
                amount: value,
                unit: _unit,
                time: widget.allDay ? _time : null,
                original: _edited ? null : widget.initialOffset,
              )),
            _ => null,
          },
          child: Text(context.l10n.save),
        ),
      ],
    );
  }
}
