import 'dart:convert';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_bootstrap.dart';
import '../../calendar_providers/calendar_mutation.dart';
import '../../features/calendar/data/calendar_repository.dart';
import '../../features/sync/sync_request.dart';
import '../../l10n/l10n.dart';
import '../../providers/busy_provider.dart';
import 'windows_calendar_activation_flows.dart';
import 'windows_sync_feedback.dart';

Future<void> showWindowsCalendarSettings(
  BuildContext context,
  CalendarSourceEntity source,
) => Navigator.of(context).push<void>(
  PageRouteBuilder(pageBuilder: (_, _, _) => _WindowsCalendarSettings(source)),
);

class _WindowsCalendarSettings extends ConsumerWidget {
  const _WindowsCalendarSettings(this.source);
  final CalendarSourceEntity source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final inventory = ref.watch(calendarSourcesStreamProvider);
    final current = inventory.valueOrNull
        ?.where((calendar) => calendar.id == source.id)
        .firstOrNull;
    final calendar = current ?? source;
    final scope = calendarSyncScope(calendar.accountId, calendar.id);
    final refreshing = ref.watch(accountSyncActivityProvider).busy(scope);
    final providerVisibility = calendar.provider == BusyProvider.google
        ? ref.watch(calendarVisibilityOperationProvider(calendar.id))
        : null;
    final pending = providerVisibility?.valueOrNull;
    final remoteHidden = pending == null
        ? calendar.hidden
        : _confirmedHidden(pending.requestJson, pending.baselineRawJson);
    return ScaffoldPage.scrollable(
      header: PageHeader(
        leading: IconButton(
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(calendar.summary),
      ),
      children: [
        if (current == null && inventory.hasValue)
          Text(l10n.collectionsUnavailable)
        else ...[
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (calendar.readOnly)
                  ListTile(
                    title: Text(l10n.readOnlySharedCollection),
                    leading: const Icon(FluentIcons.lock),
                  ),
                ListTile(
                  title: Text(l10n.showInBusyMax),
                  trailing: ToggleSwitch(
                    key: ValueKey('settings-calendar-schedule-${calendar.id}'),
                    semanticLabel: l10n.showInBusyMax,
                    checked: calendar.selected && !calendar.hidden,
                    onChanged: calendar.hidden
                        ? null
                        : (value) => ref
                              .read(calendarRepositoryProvider)
                              .setSourceSelected(calendar.id, value),
                  ),
                ),
                if (providerVisibility != null)
                  ListTile(
                    title: Text(l10n.showInGoogleCalendarList),
                    subtitle: calendar.primaryCalendar
                        ? Text(l10n.primaryCalendarVisibilityExplanation)
                        : null,
                    trailing: ToggleSwitch(
                      key: ValueKey(
                        'settings-calendar-provider-${calendar.id}',
                      ),
                      semanticLabel: l10n.showInGoogleCalendarList,
                      checked: !remoteHidden,
                      onChanged:
                          !calendar.capabilities.canChangeProviderVisibility ||
                              !providerVisibility.hasValue ||
                              pending != null
                          ? null
                          : (value) => _setRemoteVisibility(
                              context,
                              ref,
                              calendar,
                              value,
                            ),
                    ),
                  ),
                if (pending != null)
                  InfoBar(
                    title: Text(
                      pending.lastErrorCode == null
                          ? l10n.calendarRemotePending
                          : l10n.accountSyncProblem,
                    ),
                    severity: pending.lastErrorCode == null
                        ? InfoBarSeverity.info
                        : InfoBarSeverity.warning,
                    action: pending.lastErrorCode == null
                        ? null
                        : Button(
                            onPressed: refreshing
                                ? null
                                : () async {
                                    try {
                                      await ref
                                          .read(
                                            pendingOpResolutionServiceForAccountProvider(
                                              calendar.accountId,
                                            ),
                                          )
                                          .retryNow(pending.id);
                                    } on Object {
                                      if (context.mounted) {
                                        await _showFailure(context);
                                      }
                                    }
                                  },
                            child: Text(l10n.retry),
                          ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(FluentIcons.refresh),
              title: Text(l10n.refreshCalendar),
              onPressed: refreshing
                  ? null
                  : () => refreshWindowsScope(context, ref, scope),
            ),
          ),
          if (calendar.capabilities.canCreateEvents)
            Card(
              child: ListTile(
                title: Text('${l10n.importIcsFile}…'),
                leading: const Icon(FluentIcons.open_file),
                onPressed: () => showWindowsIcsImportFlow(
                  context,
                  ref,
                  destinationId: calendar.id,
                ),
              ),
            ),
          if (calendar.capabilities.removalMode ==
              CalendarRemovalMode.removeFromList)
            Card(
              child: ListTile(
                key: ValueKey('settings-calendar-remove-${calendar.id}'),
                title: Text(l10n.removeFromMyCalendars),
                leading: const Icon(FluentIcons.delete),
                onPressed: () => _removeSharedCalendar(context, ref, calendar),
              ),
            ),
        ],
      ],
    );
  }

  bool _confirmedHidden(String request, String? baseline) {
    final previous =
        (jsonDecode(request) as Map)[calendarPatchPreviousValuesKey];
    if (previous is Map && previous['hidden'] is bool) {
      return previous['hidden'] as bool;
    }
    return (jsonDecode(baseline ?? '{}') as Map)['hidden'] == true;
  }

  Future<void> _setRemoteVisibility(
    BuildContext context,
    WidgetRef ref,
    CalendarSourceEntity calendar,
    bool visible,
  ) async {
    try {
      await ref
          .read(calendarRepositoryProvider)
          .setSourceProviderHidden(calendar.id, !visible);
      if (!context.mounted) return;
      ref
          .read(
            pendingCalendarMutationSyncRequesterForAccountProvider(
              calendar.accountId,
            ),
          )
          .request();
    } on Object {
      if (context.mounted) await _showFailure(context);
    }
  }

  Future<void> _removeSharedCalendar(
    BuildContext context,
    WidgetRef ref,
    CalendarSourceEntity calendar,
  ) async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => ContentDialog(
        title: Text(l10n.removeFromMyCalendars),
        content: Text(
          l10n.removeOpenedSharedCalendarConfirmation(calendar.summary),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(l10n.removeAction),
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true) return;
    try {
      await ref.read(calendarRepositoryProvider).deleteLocalSource(calendar.id);
      if (context.mounted) Navigator.of(context).pop();
    } on Object {
      if (context.mounted) await _showFailure(context);
    }
  }

  Future<void> _showFailure(BuildContext context) => displayInfoBar(
    context,
    builder: (_, close) => InfoBar(
      title: Text(context.l10n.operationFailed),
      severity: InfoBarSeverity.error,
      onClose: close,
    ),
  );
}
