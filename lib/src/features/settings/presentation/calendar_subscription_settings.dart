import '../../../app/app_settings.dart';
import '../../../schedule/schedule_sidebar_sources.dart';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaru/yaru.dart';

import '../../../app/busymax_design.dart';
import '../../../app/busymax_dialogs.dart';
import '../../../app/providers/sync_providers.dart';
import '../../../app/providers/webcal_providers.dart';
import '../../../l10n/l10n.dart';
import '../../../providers/busy_provider.dart';
import '../../../webcal/webcal_subscription_service.dart';
import '../../../webcal/webcal_uri.dart';
import '../../calendar/presentation/calendar_color_dialog.dart';
import '../../sync/sync_request.dart';
import '../../schedule/presentation/schedule_item_exporter.dart';
import 'collection_settings_status.dart';
import 'settings_navigation_row.dart';

class CalendarSubscriptionsCard extends StatelessWidget {
  const CalendarSubscriptionsCard({
    super.key,
    required this.subscriptions,
    required this.onAdd,
    required this.onOpen,
  });

  final List<WebCalSubscriptionEntity> subscriptions;
  final VoidCallback onAdd;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => BusyMaxGroupedList(
    title: context.l10n.subscribedCalendars,
    filled: true,
    children: [
      for (final subscription in subscriptions)
        SettingsNavigationRow(
          key: ValueKey('calendar-subscription-${subscription.id}'),
          title: subscription.name,
          subtitle: [
            Uri.tryParse(subscription.safeOrigin)?.host ?? '',
            if (subscription.lastFailureCode != null)
              context.l10n.accountSyncProblem,
          ].join(' · '),
          leading: DavCollectionIndicator(
            color: subscription.color,
            scope: calendarSyncScope(
              subscription.accountId,
              subscription.calendarSourceId,
            ),
          ),
          onOpen: () => onOpen(subscription.id),
        ),
      BusyMaxActionRow(
        key: const ValueKey('add-calendar-subscription'),
        title: '${context.l10n.subscribeToCalendar}…',
        leading: const Icon(YaruIcons.plus),
        onTap: onAdd,
      ),
    ],
  );
}

class CalendarSubscriptionDetails extends ConsumerWidget {
  const CalendarSubscriptionDetails({
    super.key,
    required this.subscription,
    required this.busy,
    required this.onRefresh,
    required this.onRename,
    required this.onChangeColor,
    required this.onUnsubscribe,
  });

  final WebCalSubscriptionEntity subscription;
  final bool busy;
  final VoidCallback onRefresh, onRename, onChangeColor, onUnsubscribe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final scope = calendarSyncScope(
      subscription.accountId,
      subscription.calendarSourceId,
    );
    final refreshing = ref.watch(accountSyncActivityProvider).busy(scope);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BusyMaxGroupedList(
          title: l10n.generalSection,
          filled: true,
          children: [
            BusyMaxActionRow(
              title: l10n.subscriptionName,
              subtitle: subscription.name,
              leading: const Icon(YaruIcons.pen),
              onTap: busy ? null : onRename,
            ),
            BusyMaxActionRow(
              title: l10n.calendarColor,
              leading: DavCollectionIndicator(
                color: subscription.color,
                scope: scope,
              ),
              onTap: busy ? null : onChangeColor,
            ),
            if (subscription.description case final description?)
              BusyMaxActionRow(title: l10n.description, subtitle: description),
            BusyMaxSwitchRow(
              title: l10n.showInBusyMax,
              value:
                  subscription.selected &&
                  ref
                      .watch(appSettingsControllerProvider)
                      .isAccountVisibleInSchedule(subscription.accountId),
              onChanged: (selected) =>
                  ref.read(setSubscriptionVisibilityProvider)([
                    (
                      sourceId: subscription.calendarSourceId,
                      accountId: subscription.accountId,
                    ),
                  ], visible: selected),
            ),
            BusyMaxActionRow(
              title: l10n.subscriptionReadOnly,
              subtitle: Uri.tryParse(subscription.safeOrigin)?.host,
              leading: const Icon(YaruIcons.lock),
            ),
            BusyMaxActionRow(
              title: l10n.calendarLink,
              leading: const Icon(Icons.link),
              onTap: () => _showLink(context, ref),
            ),
          ],
        ),
        BusyMaxGroupedList(
          title: l10n.accountSyncDetails,
          filled: true,
          children: [
            if (subscription.lastFailureCode case final error?)
              BusyMaxActionRow(
                title: l10n.subscriptionStatusIssue(error),
                leading: const Icon(YaruIcons.warning),
              ),
            BusyMaxActionRow(
              title: switch (subscription.lastSuccessfulSyncAtUtc) {
                final last? => l10n.subscriptionLastRefresh(
                  formatDavDateTime(context, last),
                ),
                null => l10n.subscriptionNeverRefreshed,
              },
              subtitle: l10n.subscriptionNextRefresh(
                formatDavDateTime(context, subscription.nextRefreshAtUtc),
              ),
            ),
            BusyMaxActionRow(
              title: l10n.refreshCalendar,
              leading: const Icon(YaruIcons.refresh),
              onTap: busy || refreshing ? null : onRefresh,
            ),
          ],
        ),
        BusyMaxGroupedList(
          filled: true,
          children: [
            BusyMaxActionRow(
              title: l10n.exportIcsFile,
              leading: const Icon(Icons.file_download_outlined),
              onTap: busy
                  ? null
                  : () => exportCalendarSubscription(
                      context,
                      ref,
                      subscription.id,
                    ),
            ),
            BusyMaxActionRow(
              title: l10n.unsubscribe,
              leading: const Icon(YaruIcons.trash),
              destructive: true,
              onTap: busy ? null : onUnsubscribe,
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _showLink(BuildContext context, WidgetRef ref) async {
    final link = await ref
        .read(webCalSubscriptionServiceProvider)
        .subscriptionLink(subscription.id);
    if (link == null || !context.mounted) return;
    await showBusyMaxModalDialog<void>(
      context,
      builder: (dialog) => BusyMaxDialogShell(
        title: dialog.l10n.calendarLink,
        actions: [
          BusyMaxPushButton.standard(
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(dialog.l10n.close),
          ),
        ],
        children: [SelectableText(link)],
      ),
    );
  }
}

Future<void> exportCalendarSubscription(
  BuildContext context,
  WidgetRef ref,
  String id,
) async {
  try {
    final snapshot = await ref
        .read(webCalSubscriptionServiceProvider)
        .exportSnapshot(id);
    if (!context.mounted) return;
    final file = await exportICalendarWithSaveDialog(
      suggestedName: 'calendar.ics',
      calendarData: snapshot,
    );
    if (file != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.exportedFile(file.path))),
      );
    }
  } on Object {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.operationFailed)));
  }
}

Future<void> showAddCalendarSubscriptionFlow(
  BuildContext context,
  WidgetRef ref, {
  String? initialUrl,
}) => showBusyMaxModalDialog<void>(
  context,
  barrierDismissible: false,
  builder: (_) => _SubscriptionDialog(
    service: ref.read(webCalSubscriptionServiceProvider),
    initialUrl: initialUrl,
  ),
);

class _SubscriptionDialog extends StatefulWidget {
  const _SubscriptionDialog({required this.service, this.initialUrl});

  final WebCalSubscriptionService service;
  final String? initialUrl;

  @override
  State<_SubscriptionDialog> createState() => _SubscriptionDialogState();
}

class _SubscriptionDialogState extends State<_SubscriptionDialog> {
  late final _url = TextEditingController(text: widget.initialUrl);
  final _name = TextEditingController();
  WebCalSubscriptionPreview? _preview;
  String? _color;
  String? _error;
  var _busy = false;
  var _saving = false;

  @override
  void dispose() {
    _url.dispose();
    _name.dispose();
    super.dispose();
  }

  bool get _hasValidUrl {
    try {
      normalizeWebCalUri(_url.text);
      return true;
    } on FormatException {
      return false;
    }
  }

  Future<void> _submit() async {
    final preview = _preview;
    setState(() {
      _busy = true;
      _saving = preview != null;
      _error = null;
    });
    try {
      if (preview == null) {
        final loaded = await widget.service.previewSubscription(
          _url.text,
          languageTag: Localizations.localeOf(context).toLanguageTag(),
        );
        if (mounted) setState(() => _preview = loaded);
      } else {
        await widget.service.confirmSubscription(
          preview,
          localName: _name.text,
          color: _color,
        );
        if (mounted) Navigator.of(context).pop();
      }
    } on Object catch (error) {
      if (!mounted) return;
      final code = switch (error) {
        WebCalSubscriptionException(:final code) => code,
        WebCalUriException(:final code) => code,
        _ => 'WebCalOperationFailed',
      };
      setState(() => _error = code);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final metadata = _preview?.metadata;
    final color = _color ?? metadata?.color;
    return PopScope(
      canPop: !_saving,
      child: BusyMaxDialogShell(
        title: l10n.subscribeToCalendar,
        maxWidth: 520,
        actions: [
          BusyMaxPushButton.standard(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          BusyMaxPushButton.suggested(
            key: ValueKey(
              metadata == null
                  ? 'validate-calendar-subscription'
                  : 'confirm-add-subscription',
            ),
            onPressed: _busy || !_hasValidUrl ? null : _submit,
            child: _busy
                ? const YaruCircularProgressIndicator()
                : Text(
                    metadata == null
                        ? l10n.checkCalendarLink
                        : l10n.addSubscriptionAction,
                  ),
          ),
        ],
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: BusyMaxSpacing.sm),
            child: Text(l10n.subscriptionAutomaticReadOnly),
          ),
          BusyMaxGroupedList(
            filled: true,
            children: [
              YaruListTile.square(
                title: TextField(
                  key: const ValueKey('subscription-url'),
                  controller: _url,
                  autofocus: true,
                  enabled: !_busy,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: busyMaxGroupedTextFieldDecoration(
                    context,
                    labelText: l10n.calendarLink,
                    errorText: _url.text.isNotEmpty && !_hasValidUrl
                        ? l10n.subscriptionUrlInvalid
                        : null,
                  ),
                  onChanged: (_) => setState(() {
                    _preview = null;
                    _error = null;
                  }),
                ),
              ),
              YaruListTile.square(
                title: TextField(
                  controller: _name,
                  enabled: !_saving,
                  decoration:
                      busyMaxGroupedTextFieldDecoration(
                        context,
                        labelText: l10n.subscriptionName,
                      ).copyWith(
                        hintText: metadata?.name,
                        helperText: metadata?.name,
                      ),
                ),
              ),
              BusyMaxActionRow(
                title: l10n.calendarColor,
                leading: color == null
                    ? const Icon(YaruIcons.color_select)
                    : DavCollectionIndicator(color: color),
                onTap: _saving
                    ? null
                    : () async {
                        final result = await showCalendarColorDialog(
                          context,
                          provider: BusyProvider.webCal,
                          currentBackgroundColor: color,
                          currentColorId: null,
                        );
                        if (mounted && result != null) {
                          setState(() => _color = result.backgroundColor);
                        }
                      },
              ),
            ],
          ),
          if (_error case final error?)
            Semantics(
              liveRegion: true,
              child: Text(
                l10n.subscriptionOperationFailed(error),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }
}
