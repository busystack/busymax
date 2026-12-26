import 'dart:async';
import 'dart:convert';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaru/yaru.dart';

import '../../../app/busymax_design.dart';
import '../../../app/busymax_dialogs.dart';
import '../../../app/providers/repository_providers.dart';
import '../../../app/providers/schedule_providers.dart';
import '../../../app/providers/sync_providers.dart';
import '../../../calendar_providers/calendar_mutation.dart';
import '../../../db/app_database.dart' show PendingOp;
import '../../../l10n/l10n.dart';
import '../../../microsoft_calendar/microsoft_shared_calendar_address.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../calendar/data/calendar_repository.dart';
import '../../sync/linux_sync_feedback.dart';
import '../../sync/sync_activity_icon.dart';
import '../../sync/sync_request.dart';
import 'account_settings_feedback.dart';
import 'collection_settings_status.dart';
import 'settings_layout.dart';

class CalendarSettingsCard extends ConsumerWidget {
  const CalendarSettingsCard({
    super.key,
    required this.sources,
    required this.account,
    required this.onSelected,
    required this.onProviderVisibilityChanged,
  });

  final List<CalendarSourceEntity> sources;
  final AccountEntity account;
  final void Function(CalendarSourceEntity source, bool selected) onSelected;
  final void Function(CalendarSourceEntity source, bool visible)
  onProviderVisibilityChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(calendarSourcesStreamProvider);
    final showsProviderVisibility = sources.any(
      (source) => source.provider == BusyProvider.google,
    );
    return BusyMaxGroupedList(
      title: l10n.calendars,
      titleStyle: settingsAccountSubsectionStyle(context),
      filled: true,
      description: showsProviderVisibility ? l10n.googleVisibilityHelp : null,
      children: sources.isEmpty
          ? [
              BusyMaxActionRow(
                title: collectionEmptyMessage(
                  context,
                  ref,
                  account: account,
                  loading: ref.watch(calendarSourcesStreamProvider).isLoading,
                  failed: ref.watch(calendarSourcesStreamProvider).hasError,
                ),
                leading: const Icon(YaruIcons.calendar),
              ),
            ]
          : [
              if (state.hasError)
                BusyMaxActionRow(
                  title: l10n.collectionsLoadFailed,
                  titleWidget: Text(l10n.collectionsLoadFailed),
                  leading: const Icon(YaruIcons.warning),
                ),
              if (state.isLoading)
                BusyMaxActionRow(
                  title: l10n.collectionsLoading,
                  leading: const YaruCircularProgressIndicator(),
                ),
              for (final source in sources)
                _CalendarSettingsRow(
                  key: ValueKey('settings-calendar-row-${source.id}'),
                  source: source,
                  onSelected: onSelected,
                  onProviderVisibilityChanged: onProviderVisibilityChanged,
                ),
            ],
    );
  }
}

class _CalendarSettingsRow extends ConsumerStatefulWidget {
  const _CalendarSettingsRow({
    super.key,
    required this.source,
    required this.onSelected,
    required this.onProviderVisibilityChanged,
  });
  final CalendarSourceEntity source;
  final void Function(CalendarSourceEntity, bool) onSelected;
  final void Function(CalendarSourceEntity, bool) onProviderVisibilityChanged;
  @override
  ConsumerState<_CalendarSettingsRow> createState() =>
      _CalendarSettingsRowState();
}

class _CalendarSettingsRowState extends ConsumerState<_CalendarSettingsRow> {
  bool _expanded = false;
  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    final l10n = context.l10n;
    final google = source.provider == BusyProvider.google;
    final operationState = google
        ? ref.watch(calendarVisibilityOperationProvider(source.id))
        : null;
    final pending = operationState?.valueOrNull;
    final failed =
        pending != null &&
        (pending.lastErrorCode != null ||
            !const ['pending', 'in_progress'].contains(pending.state));
    var confirmedHidden = source.hidden;
    if (failed) {
      final request = jsonDecode(pending.requestJson) as Map;
      final previous = request[calendarPatchPreviousValuesKey];
      final baseline = jsonDecode(pending.baselineRawJson ?? '{}') as Map;
      confirmedHidden = previous is Map && previous['hidden'] is bool
          ? previous['hidden'] as bool
          : baseline['hidden'] == true;
    }
    final shared =
        MicrosoftSharedPrimaryCalendarAddress.parse(
              source.providerCalendarId,
            ) !=
            null ||
        source.dataOwner != null &&
            source.authenticatedAccountEmail != null &&
            source.dataOwner!.toLowerCase() !=
                source.authenticatedAccountEmail!.toLowerCase();
    final details = [
      if (shared) l10n.sharedCollection,
      if (source.readOnly) l10n.readOnlySharedCollection,
      if (source.accessRole == 'unavailable') l10n.sharedCalendarUnavailable,
    ].join(' · ');
    final localValue = source.selected && !source.hidden;
    void selectLocal(bool value) => widget.onSelected(source, value);
    Widget localVisibilityControl() => Semantics(
      label: '${l10n.showInBusyMax} · ${source.summary}',
      child: BusyMaxYaruFocusBorder(
        builder: (context, focusNode) => YaruSwitch(
          key: ValueKey('settings-calendar-schedule-${source.id}'),
          value: localValue,
          focusNode: focusNode,
          hasFocusBorder: false,
          onChanged: source.hidden ? null : selectLocal,
        ),
      ),
    );
    final refresh = YaruIconButton(
      tooltip: l10n.refreshCalendar,
      icon: SyncActivityIcon(
        scope: calendarSyncScope(source.accountId, source.id),
        refresh: const Icon(YaruIcons.refresh),
        warning: const Icon(YaruIcons.warning),
        child: const Icon(YaruIcons.refresh),
      ),
      onPressed: () => refreshFromLinux(
        context,
        ref,
        calendarSyncScope(source.accountId, source.id),
      ),
    );
    final localRow = BusyMaxActionRow(
      title: google ? l10n.showInBusyMax : source.summary,
      titleWidget: Text(google ? l10n.showInBusyMax : source.summary),
      subtitle: google || details.isEmpty ? null : details,
      subtitleWidget: google || details.isEmpty ? null : Text(details),
      leading: google
          ? null
          : DavCollectionIndicator(
              color: source.backgroundColor,
              scope: calendarSyncScope(source.accountId, source.id),
            ),
      onTap: source.hidden ? null : () => selectLocal(!localValue),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          localVisibilityControl(),
          refresh,
          if (source.provider == BusyProvider.microsoft &&
              source.capabilities.removalMode ==
                  CalendarRemovalMode.removeFromList)
            YaruIconButton(
              key: ValueKey('settings-calendar-remove-${source.id}'),
              tooltip: '${l10n.removeFromMyCalendars} · ${source.summary}',
              icon: const Icon(YaruIcons.trash),
              onPressed: () => _removeSharedCalendar(context),
            ),
        ],
      ),
    );
    if (!google) return localRow;
    final busyVisibility =
        operationState!.isLoading && !operationState.hasValue;
    final visibilityLoadFailed = operationState.hasError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: _expanded,
          child: YaruExpandable(
            key: ValueKey('settings-calendar-expander-${source.id}'),
            isExpanded: _expanded,
            onChange: (value) => setState(() => _expanded = value),
            expandIconSemanticLabel: source.summary,
            header: BusyMaxActionRow(
              title: source.summary,
              titleWidget: Text(source.summary),
              subtitle: details.isEmpty ? null : details,
              subtitleWidget: details.isEmpty ? null : Text(details),
              leading: DavCollectionIndicator(
                color: source.backgroundColor,
                scope: calendarSyncScope(source.accountId, source.id),
              ),
            ),
            child: Column(
              children: [
                localRow,
                BusyMaxActionRow(
                  title: l10n.showInGoogleCalendarList,
                  titleWidget: Text(l10n.showInGoogleCalendarList),
                  subtitle: source.primaryCalendar
                      ? l10n.primaryCalendarVisibilityExplanation
                      : null,
                  subtitleWidget: source.primaryCalendar
                      ? Text(l10n.primaryCalendarVisibilityExplanation)
                      : null,
                  trailing: Semantics(
                    label:
                        '${l10n.showInGoogleCalendarList} · ${source.summary}',
                    child: BusyMaxYaruFocusBorder(
                      builder: (context, focusNode) => YaruSwitch(
                        key: ValueKey(
                          'settings-calendar-provider-${source.id}',
                        ),
                        value: !confirmedHidden,
                        focusNode: focusNode,
                        hasFocusBorder: false,
                        onChanged:
                            source.capabilities.canChangeProviderVisibility &&
                                !failed &&
                                !busyVisibility &&
                                !visibilityLoadFailed
                            ? (visible) => widget.onProviderVisibilityChanged(
                                source,
                                visible,
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (busyVisibility)
          BusyMaxActionRow(
            title: l10n.collectionsLoading,
            leading: const YaruCircularProgressIndicator(),
          ),
        if (visibilityLoadFailed)
          BusyMaxActionRow(
            title: l10n.accountSyncProblem,
            trailing: BusyMaxPushButton.standard(
              onPressed: () => ref.invalidate(
                calendarVisibilityOperationProvider(source.id),
              ),
              child: Text(l10n.retry),
            ),
          ),
        if (pending != null)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              BusyMaxSpacing.md,
              BusyMaxSpacing.xs,
              BusyMaxSpacing.md,
              BusyMaxSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  failed
                      ? l10n.calendarRemoteFailed
                      : l10n.calendarRemotePending,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (failed)
                  _CalendarVisibilityRecoveryActions(
                    key: ValueKey('visibility-recovery-${pending.id}'),
                    source: source,
                    operation: pending,
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _removeSharedCalendar(BuildContext context) async {
    final source = widget.source;
    final l10n = context.l10n;
    final confirmed = await showBusyMaxConfirm(
      context,
      title: l10n.removeFromMyCalendars,
      message: l10n.removeOpenedSharedCalendarConfirmation(source.summary),
      confirmLabel: l10n.removeAction,
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref.read(calendarRepositoryProvider).deleteLocalSource(source.id);
    } on Object catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AccountSettingsFeedback.fromError(l10n, error).message,
            ),
          ),
        );
      }
    }
  }
}

class _CalendarVisibilityRecoveryActions extends ConsumerStatefulWidget {
  const _CalendarVisibilityRecoveryActions({
    super.key,
    required this.source,
    required this.operation,
  });
  final CalendarSourceEntity source;
  final PendingOp operation;

  @override
  ConsumerState<_CalendarVisibilityRecoveryActions> createState() =>
      _CalendarVisibilityRecoveryActionsState();
}

class _CalendarVisibilityRecoveryActionsState
    extends ConsumerState<_CalendarVisibilityRecoveryActions> {
  bool _busy = false;

  Future<void> _resolve({required bool discard}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final l10n = context.l10n;
    try {
      // Discard restores the entire merged patch. List every affected setting,
      // including personal settings queued alongside visibility.
      final request = jsonDecode(widget.operation.requestJson) as Map;
      final settings = [
        if (request.containsKey('summary')) l10n.title,
        if (request.containsKey('backgroundColor') ||
            request.containsKey('foregroundColor') ||
            request.containsKey('colorId'))
          l10n.calendarColor,
        if (request.containsKey('hidden')) l10n.showInGoogleCalendarList,
      ];
      if (discard &&
          !await showBusyMaxConfirm(
            context,
            title: l10n.discardPendingOperation,
            message: l10n.discardCalendarSettingsConfirmation(
              widget.source.summary,
              settings.map((setting) => '• $setting').join('\n'),
            ),
            confirmLabel: l10n.discard,
          )) {
        return;
      }
      if (!mounted) return;
      final service = ref.read(
        pendingOpResolutionServiceForAccountProvider(widget.source.accountId),
      );
      if (discard) {
        await service.discard(widget.operation.id);
      } else {
        await service.retryNow(widget.operation.id);
      }
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AccountSettingsFeedback.fromError(l10n, error).message,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: BusyMaxSpacing.sm),
      child: Wrap(
        spacing: BusyMaxSpacing.sm,
        runSpacing: BusyMaxSpacing.sm,
        children: [
          BusyMaxPushButton.standard(
            key: ValueKey(
              'settings-calendar-visibility-retry-${widget.source.id}',
            ),
            onPressed: _busy ? null : () => _resolve(discard: false),
            child: Text(
              l10n.retry,
              semanticsLabel: '${l10n.retry} · ${widget.source.summary}',
            ),
          ),
          BusyMaxPushButton.standard(
            key: ValueKey(
              'settings-calendar-visibility-discard-${widget.source.id}',
            ),
            onPressed: _busy ? null : () => _resolve(discard: true),
            child: Text(
              l10n.discard,
              semanticsLabel: '${l10n.discard} · ${widget.source.summary}',
            ),
          ),
        ],
      ),
    );
  }
}
