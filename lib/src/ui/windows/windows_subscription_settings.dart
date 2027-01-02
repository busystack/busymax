import '../../app/app_settings.dart';
import '../../schedule/schedule_sidebar_sources.dart';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../app/providers/sync_providers.dart';
import '../../app/providers/webcal_providers.dart';
import '../../features/sync/sync_request.dart';
import '../../features/schedule/presentation/schedule_item_exporter.dart';
import '../../providers/busy_provider.dart';
import '../../webcal/webcal_subscription_service.dart';
import 'windows_calendar_color.dart';
import 'windows_sync_feedback.dart';

Future<void> showWindowsSubscriptionSettings(BuildContext context, String id) =>
    Navigator.of(context).push<void>(
      PageRouteBuilder(pageBuilder: (_, _, _) => _SubscriptionSettings(id)),
    );

Future<void> exportWindowsSubscription(
  BuildContext context,
  WidgetRef ref,
  String id,
) async {
  try {
    final snapshot = await ref
        .read(webCalSubscriptionServiceProvider)
        .exportSnapshot(id);
    if (!context.mounted) return;
    await exportICalendarWithSaveDialog(
      suggestedName: 'calendar.ics',
      calendarData: snapshot,
    );
  } on Object {
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context);
    await displayInfoBar(
      context,
      builder: (_, close) => InfoBar(
        title: Text(l10n.operationFailed),
        severity: InfoBarSeverity.error,
        onClose: close,
      ),
    );
  }
}

class _SubscriptionSettings extends ConsumerStatefulWidget {
  const _SubscriptionSettings(this.id);
  final String id;

  @override
  ConsumerState<_SubscriptionSettings> createState() =>
      _SubscriptionSettingsState();
}

class _SubscriptionSettingsState extends ConsumerState<_SubscriptionSettings> {
  var _busy = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final source = ref
        .watch(webCalSubscriptionsProvider)
        .valueOrNull
        ?.where((entry) => entry.id == widget.id)
        .firstOrNull;
    return ScaffoldPage.scrollable(
      header: PageHeader(
        leading: IconButton(
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(source?.name ?? l10n.subscribedCalendars),
      ),
      children: [if (source != null) ..._controls(source, l10n)],
    );
  }

  List<Widget> _controls(
    WebCalSubscriptionEntity source,
    AppLocalizations l10n,
  ) {
    final scope = calendarSyncScope(source.accountId, source.calendarSourceId);
    final refreshBusy = ref.watch(accountSyncActivityProvider).busy(scope);
    final format = DateFormat.yMMMd(l10n.localeName).add_jm();
    final host = Uri.tryParse(source.safeOrigin)?.host ?? '';
    return [
      Card(
        child: Column(
          children: [
            ListTile(
              title: Text(l10n.subscriptionName),
              subtitle: Text(source.name),
              onPressed: _busy ? null : () => _rename(source),
            ),
            ListTile(
              title: Text(l10n.calendarColor),
              leading: Icon(
                FluentIcons.circle_fill,
                color: _parseColor(source.color),
              ),
              onPressed: _busy ? null : () => _color(source),
            ),
            if (source.description case final description?)
              ListTile(
                title: Text(l10n.description),
                subtitle: Text(description),
              ),
            ListTile(
              title: Text(l10n.showInBusyMax),
              trailing: ToggleSwitch(
                checked:
                    source.selected &&
                    ref
                        .watch(appSettingsControllerProvider)
                        .isAccountVisibleInSchedule(source.accountId),
                onChanged: (value) => _operate(
                  () => ref.read(setSubscriptionVisibilityProvider)([
                    (
                      sourceId: source.calendarSourceId,
                      accountId: source.accountId,
                    ),
                  ], visible: value),
                ),
              ),
            ),
            ListTile(
              title: Text(l10n.subscriptionReadOnly),
              subtitle: Text(host),
            ),
            ListTile(
              title: Text(l10n.calendarLink),
              onPressed: _busy ? null : () => _showLink(l10n),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: ListTile(
          title: Text(l10n.exportIcsFile),
          leading: const Icon(FluentIcons.save_as),
          onPressed: _busy
              ? null
              : () => _operate(
                  () => exportWindowsSubscription(context, ref, widget.id),
                ),
        ),
      ),
      Card(
        child: Column(
          children: [
            ListTile(
              title: Text(l10n.accountSyncDetails),
              subtitle: Text(
                [
                  if (source.lastSuccessfulSyncAtUtc case final last?)
                    l10n.subscriptionLastRefresh(format.format(last.toLocal()))
                  else
                    l10n.subscriptionNeverRefreshed,
                  l10n.subscriptionNextRefresh(
                    format.format(source.nextRefreshAtUtc.toLocal()),
                  ),
                  if (source.lastFailureCode case final code?)
                    l10n.subscriptionStatusIssue(code),
                ].join('\n'),
              ),
            ),
            ListTile(
              title: Text(l10n.refreshCalendar),
              leading: const Icon(FluentIcons.refresh),
              onPressed: refreshBusy || _busy
                  ? null
                  : () => refreshWindowsScope(context, ref, scope),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: ListTile(
          title: Text(l10n.unsubscribe),
          leading: const Icon(FluentIcons.delete),
          onPressed: _busy ? null : () => _unsubscribe(source),
        ),
      ),
    ];
  }

  Future<void> _rename(WebCalSubscriptionEntity source) async {
    final l10n = AppLocalizations.of(context);
    final controller = TextEditingController(text: source.name);
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) => ContentDialog(
        title: Text(l10n.rename),
        content: InfoLabel(
          label: l10n.subscriptionName,
          child: TextBox(controller: controller, autofocus: true),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.pop(dialog),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, controller.text.trim()),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || result == null || result.isEmpty || result == source.name) {
      return;
    }
    await _operate(
      () => ref
          .read(webCalSubscriptionServiceProvider)
          .renameSubscription(widget.id, result),
    );
  }

  Future<void> _color(WebCalSubscriptionEntity source) async {
    final result = await showWindowsCalendarColor(
      context,
      BusyProvider.webCal,
      AppLocalizations.of(context).calendarColor,
      (choice) =>
          choice.backgroundColor.toLowerCase() == source.color?.toLowerCase(),
      currentColor: source.color,
    );
    if (!mounted || result == null) return;
    await _operate(
      () => ref
          .read(webCalSubscriptionServiceProvider)
          .changeSubscriptionColor(widget.id, result.backgroundColor),
    );
  }

  Future<void> _showLink(AppLocalizations l10n) async {
    await _operate(() async {
      final link = await ref
          .read(webCalSubscriptionServiceProvider)
          .subscriptionLink(widget.id);
      if (!mounted || link == null) return;
      await showDialog<void>(
        context: context,
        builder: (dialog) => ContentDialog(
          title: Text(l10n.calendarLink),
          content: SelectableText(link),
          actions: [
            Button(
              onPressed: () => Navigator.pop(dialog),
              child: Text(l10n.close),
            ),
          ],
        ),
      );
    });
  }

  Future<void> _unsubscribe(WebCalSubscriptionEntity source) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => ContentDialog(
        title: Text(l10n.unsubscribeCalendarTitle(source.name)),
        content: Text(l10n.unsubscribeCalendarConfirmation),
        actions: [
          Button(
            onPressed: () => Navigator.pop(dialog),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(l10n.unsubscribe),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final removed = await _operate(
      () => ref.read(webCalSubscriptionServiceProvider).unsubscribe(widget.id),
    );
    if (mounted && removed) Navigator.of(context).pop();
  }

  Future<bool> _operate(Future<void> Function() operation) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await operation();
      return true;
    } on Object {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        await showDialog<void>(
          context: context,
          builder: (dialog) => ContentDialog(
            title: Text(l10n.subscriptionOperationFailed(l10n.operationFailed)),
            actions: [
              Button(
                onPressed: () => Navigator.pop(dialog),
                child: Text(l10n.close),
              ),
            ],
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

Color? _parseColor(String? hex) =>
    hex == null ? null : Color(int.parse('ff${hex.substring(1)}', radix: 16));
