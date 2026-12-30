part of 'android_settings_screen.dart';

extension _DeviceCalendarSettings on _AndroidSettingsScreenState {
  Future<void> _chooseDeviceCalendars() async {
    final service = ref.read(deviceCalendarsProvider);
    final platform = service.platform;
    final l10n = context.l10n;
    try {
      if (!await platform.hasCalendarPermission() &&
          !await platform.requestCalendarPermission()) {
        if (mounted) _calendarAccessHelp();
        return;
      }
      final choices = await service.discover();
      final selected = await service.selected();
      final writable = await platform.hasCalendarPermission(write: true);
      if (!mounted) return;
      var requestWrite = false;
      final save = await showDialog<bool>(
        context: context,
        builder: (dialog) => StatefulBuilder(
          builder: (context, change) => AlertDialog(
            title: Text(l10n.deviceCalendars),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.deviceCalendarGuide),
                  if (choices.isEmpty) Text(l10n.noCalendarsSynced),
                  if (!writable &&
                      choices.any((c) => c.row['writable'] == true))
                    SwitchListTile(
                      title: Text(l10n.deviceCalendarWrite),
                      value: requestWrite,
                      onChanged: (value) => change(() => requestWrite = value),
                    ),
                  for (final group
                      in choices.map((c) => c.accountId).toSet()) ...[
                    const Divider(),
                    for (final first
                        in choices.where((c) => c.accountId == group).take(1))
                      Text(
                        '${first.account} · ${first.type}',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    for (final calendar in choices.where(
                      (c) => c.accountId == group,
                    ))
                      CheckboxListTile(
                        key: ValueKey(calendar.id),
                        title: Text(calendar.title),
                        subtitle: Text(
                          [
                            calendar.localId,
                            if (!calendar.active)
                              l10n.collectionsUnavailable
                            else if (calendar.row['writable'] != true ||
                                !writable && !requestWrite)
                              l10n.readOnlyCalendar,
                          ].join(' · '),
                        ),
                        value: selected.contains(calendar.id),
                        onChanged:
                            !calendar.active && !selected.contains(calendar.id)
                            ? null
                            : (v) => change(() {
                                if (v == true) {
                                  selected.add(calendar.id);
                                } else {
                                  selected.remove(calendar.id);
                                }
                              }),
                      ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: choices.isEmpty
                    ? null
                    : () => Navigator.pop(dialog, true),
                child: Text(l10n.save),
              ),
            ],
          ),
        ),
      );
      if (save != true || !mounted) return;
      if (requestWrite &&
          !await platform.requestCalendarPermission(write: true) &&
          mounted) {
        _calendarAccessHelp();
      }
      await service.select(choices, selected);
    } on Object {
      if (mounted) _calendarAccessHelp();
    }
  }

  void _calendarAccessHelp() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.deviceCalendarUnavailable),
        action: SnackBarAction(
          label: context.l10n.settingsSystem,
          onPressed: BusyMaxAndroidPlatform.instance.openAppSettings,
        ),
      ),
    );
  }

  Future<void> _exportRetired(AccountEntity account) async {
    final db = ref.read(databaseProvider);
    try {
      final data = await db.transaction(() async {
        Future<List<Map<String, Object?>>> rows(String table) async => [
          for (final row
              in await db
                  .customSelect(
                    'SELECT * FROM $table WHERE account_id = ?',
                    variables: [Variable(account.id)],
                  )
                  .get())
            row.data,
        ];
        return {
          'format': 'busymax-google-cache-v1',
          'account': account.displayLabel,
          for (final table in [
            'calendar_sources',
            'calendar_events',
            'task_lists',
            'tasks',
            'pending_ops',
          ])
            table: await rows(table),
        };
      });
      await BusyMaxAndroidPlatform.instance.createDocument(
        suggestedName: 'busymax-google-cache.json',
        mimeType: 'application/json',
        bytes: utf8.encode(const JsonEncoder.withIndent('  ').convert(data)),
      );
    } on Object {
      if (mounted) _message(context.l10n.operationFailed);
    }
  }
}
