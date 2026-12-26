import 'dart:async';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaru/yaru.dart';

import '../../../app/busymax_design.dart';
import '../../../app/busymax_dialogs.dart';
import '../../../app/providers/webcal_providers.dart';
import '../../../l10n/l10n.dart';
import '../../../webcal/webcal_subscription_service.dart';
import '../../../webcal/webcal_uri.dart';
import '../../sync/sync_request.dart';
import 'collection_settings_status.dart';
import 'settings_layout.dart';

class CalendarImportCard extends StatelessWidget {
  const CalendarImportCard({super.key, required this.onImport});

  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    return BusyMaxGroupedList(
      title: context.l10n.calendarImport,
      titleStyle: settingsSectionHeaderStyle(context),
      description: context.l10n.calendarImportDescription,
      filled: true,
      children: [
        BusyMaxActionRow(
          key: const ValueKey('import-ics-file'),
          title: context.l10n.importIcsFile,
          leading: const Icon(YaruIcons.document_open),
          onTap: onImport,
        ),
      ],
    );
  }
}

class CalendarSubscriptionsCard extends StatelessWidget {
  const CalendarSubscriptionsCard({
    super.key,
    required this.subscriptions,
    required this.busySubscriptionIds,
    required this.onAdd,
    required this.onRefresh,
    required this.onRename,
    required this.onChangeColor,
    required this.onUnsubscribe,
  });

  final List<WebCalSubscriptionEntity> subscriptions;
  final Set<String> busySubscriptionIds;
  final VoidCallback onAdd;
  final void Function(WebCalSubscriptionEntity) onRefresh;
  final void Function(WebCalSubscriptionEntity) onRename;
  final void Function(WebCalSubscriptionEntity) onChangeColor;
  final void Function(WebCalSubscriptionEntity) onUnsubscribe;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BusyMaxGroupedList(
          title: l10n.calendarSubscriptions,
          titleStyle: settingsSectionHeaderStyle(context),
          description: l10n.calendarSubscriptionsDescription,
          filled: true,
          children: [
            BusyMaxActionRow(
              key: const ValueKey('add-calendar-subscription'),
              title: l10n.addCalendarSubscription,
              leading: const Icon(YaruIcons.plus),
              onTap: onAdd,
            ),
          ],
        ),
        for (final subscription in subscriptions)
          BusyMaxGroupedList(
            key: ValueKey('calendar-subscription-${subscription.id}'),
            filled: true,
            children: [
              BusyMaxActionRow(
                title: subscription.name,
                subtitle: subscription.safeOrigin,
                leading: DavCollectionIndicator(
                  color: subscription.color,
                  scope: calendarSyncScope(
                    subscription.accountId,
                    subscription.calendarSourceId,
                  ),
                ),
              ),
              BusyMaxActionRow(
                title: l10n.subscriptionReadOnly,
                subtitle: _subscriptionTiming(context, subscription),
                leading: const Icon(YaruIcons.lock),
              ),
              BusyMaxActionRow(
                title: subscription.lastFailureCode == null
                    ? l10n.subscriptionStatusHealthy
                    : l10n.subscriptionStatusIssue(
                        subscription.lastFailureCode!,
                      ),
                subtitle: l10n.subscriptionNextRefresh(
                  formatDavDateTime(context, subscription.nextRefreshAtUtc),
                ),
                leading: Icon(
                  subscription.lastFailureCode == null
                      ? YaruIcons.checkmark
                      : YaruIcons.warning,
                ),
              ),
              BusyMaxActionRow(
                title: l10n.refreshCalendar,
                leading: const Icon(YaruIcons.sync),
                onTap: busySubscriptionIds.contains(subscription.id)
                    ? null
                    : () => onRefresh(subscription),
              ),
              BusyMaxActionRow(
                title: l10n.rename,
                leading: const Icon(YaruIcons.pen),
                onTap: busySubscriptionIds.contains(subscription.id)
                    ? null
                    : () => onRename(subscription),
              ),
              BusyMaxActionRow(
                title: l10n.calendarColor,
                leading: const Icon(YaruIcons.color_select),
                onTap: busySubscriptionIds.contains(subscription.id)
                    ? null
                    : () => onChangeColor(subscription),
              ),
              BusyMaxActionRow(
                title: l10n.unsubscribe,
                leading: Icon(
                  YaruIcons.trash,
                  color: Theme.of(context).colorScheme.error,
                ),
                destructive: true,
                onTap: busySubscriptionIds.contains(subscription.id)
                    ? null
                    : () => onUnsubscribe(subscription),
              ),
            ],
          ),
      ],
    );
  }
}

String _subscriptionTiming(
  BuildContext context,
  WebCalSubscriptionEntity subscription,
) {
  final last = subscription.lastSuccessfulSyncAtUtc;
  return last == null
      ? context.l10n.subscriptionNeverRefreshed
      : context.l10n.subscriptionLastRefresh(formatDavDateTime(context, last));
}

final class _WebCalAddInput {
  const _WebCalAddInput({
    required this.url,
    required this.name,
    required this.color,
    required this.refreshMode,
  });

  final String url;
  final String? name;
  final String? color;
  final WebCalRefreshMode refreshMode;
}

class _WebCalAddDialog extends StatefulWidget {
  const _WebCalAddDialog({this.initialUrl});

  final String? initialUrl;

  @override
  State<_WebCalAddDialog> createState() => _WebCalAddDialogState();
}

class _WebCalAddDialogState extends State<_WebCalAddDialog> {
  late final TextEditingController _urlController;
  late final TextEditingController _nameController;
  late final TextEditingController _colorController;
  var _refreshMode = WebCalRefreshMode.automatic;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.initialUrl)
      ..addListener(_changed);
    _nameController = TextEditingController();
    _colorController = TextEditingController()..addListener(_changed);
  }

  @override
  void dispose() {
    _urlController
      ..removeListener(_changed)
      ..dispose();
    _nameController.dispose();
    _colorController
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  NormalizedWebCalUri? get _normalized {
    try {
      return normalizeWebCalUri(_urlController.text);
    } on FormatException {
      return null;
    }
  }

  bool get _colorValid {
    final value = _colorController.text.trim();
    return value.isEmpty || RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final normalized = _normalized;
    return BusyMaxDialogShell(
      title: l10n.addCalendarSubscription,
      maxWidth: BusyMaxSizes.compactDetailsWidth,
      actions: [
        BusyMaxPushButton.standard(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        BusyMaxPushButton.suggested(
          key: const ValueKey('confirm-add-subscription'),
          onPressed: normalized == null || !_colorValid
              ? null
              : () => Navigator.of(context).pop(
                  _WebCalAddInput(
                    url: _urlController.text,
                    name: _nameController.text.trim().isEmpty
                        ? null
                        : _nameController.text.trim(),
                    color: _colorController.text.trim().isEmpty
                        ? null
                        : _colorController.text.trim(),
                    refreshMode: _refreshMode,
                  ),
                ),
          child: Text(l10n.addSubscriptionAction),
        ),
      ],
      children: [
        BusyMaxGroupedList(
          filled: true,
          children: [
            YaruListTile.square(
              title: TextField(
                key: const ValueKey('subscription-url'),
                controller: _urlController,
                autofocus: true,
                decoration: busyMaxGroupedTextFieldDecoration(
                  context,
                  labelText: l10n.subscriptionUrl,
                  errorText:
                      _urlController.text.trim().isNotEmpty &&
                          normalized == null
                      ? l10n.subscriptionUrlInvalid
                      : null,
                ).copyWith(helperText: l10n.subscriptionUrlHelp),
              ),
            ),
            YaruListTile.square(
              title: TextField(
                controller: _nameController,
                decoration: busyMaxGroupedTextFieldDecoration(
                  context,
                  labelText: l10n.subscriptionName,
                ),
              ),
            ),
            YaruListTile.square(
              title: TextField(
                controller: _colorController,
                decoration: busyMaxGroupedTextFieldDecoration(
                  context,
                  labelText: l10n.subscriptionColor,
                  errorText: _colorValid ? null : l10n.subscriptionColorInvalid,
                ).copyWith(helperText: l10n.subscriptionColorHelp),
              ),
            ),
            BusyMaxComboRow<WebCalRefreshMode>(
              title: l10n.subscriptionRefreshMode,
              values: WebCalRefreshMode.values,
              selected: _refreshMode,
              labelFor: (mode) => _refreshModeLabel(context, mode),
              onSelected: (value) => setState(() => _refreshMode = value),
            ),
          ],
        ),
        const SizedBox(height: BusyMaxSpacing.md),
        Text(
          normalized == null
              ? l10n.subscriptionSafeOriginUnavailable
              : l10n.subscriptionSafeOrigin(normalized.safeOrigin.toString()),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

String _refreshModeLabel(BuildContext context, WebCalRefreshMode mode) =>
    switch (mode) {
      WebCalRefreshMode.automatic => context.l10n.subscriptionAutomatic,
      WebCalRefreshMode.hourly => context.l10n.subscriptionHourly,
      WebCalRefreshMode.sixHours => context.l10n.subscriptionSixHours,
      WebCalRefreshMode.daily => context.l10n.subscriptionDaily,
    };

Future<void> showAddCalendarSubscriptionFlow(
  BuildContext context,
  WidgetRef ref, {
  String? initialUrl,
}) async {
  final input = await showBusyMaxModalDialog<_WebCalAddInput>(
    context,
    barrierDismissible: false,
    builder: (dialogContext) => _WebCalAddDialog(initialUrl: initialUrl),
  );
  if (input == null || !context.mounted) return;
  try {
    await ref
        .read(webCalSubscriptionServiceProvider)
        .addSubscription(
          subscriptionUrl: input.url,
          localName: input.name,
          color: input.color,
          refreshMode: input.refreshMode,
        );
  } on Object catch (error) {
    if (!context.mounted) return;
    final code = switch (error) {
      WebCalSubscriptionException(:final code) => code,
      WebCalUriException(:final code) => code,
      _ => 'WebCalOperationFailed',
    };
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.subscriptionOperationFailed(code))),
    );
  }
}
