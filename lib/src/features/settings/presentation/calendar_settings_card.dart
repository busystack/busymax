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
import 'resource_settings_page.dart';
import 'settings_navigation_row.dart';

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
    return BusyMaxGroupedList(
      title: l10n.calendars,
      filled: true,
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
                SettingsNavigationRow(
                  key: ValueKey('settings-calendar-row-${source.id}'),
                  title: source.summary,
                  subtitle: source.readOnly
                      ? l10n.readOnlySharedCollection
                      : null,
                  leading: DavCollectionIndicator(
                    color: source.backgroundColor,
                  ),
                  onOpen: () => openResourceSettings(
                    context,
                    (_) => _CalendarSettingsRow(
                      source: source,
                      onSelected: onSelected,
                      onProviderVisibilityChanged: onProviderVisibilityChanged,
                    ),
                  ),
                ),
            ],
    );
  }
}

class _CalendarSettingsRow extends ConsumerStatefulWidget {
  const _CalendarSettingsRow({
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
  @override
  Widget build(BuildContext context) {
    final sources = ref.watch(calendarSourcesStreamProvider);
    final source = sources.valueOrNull
        ?.where((entry) => entry.id == widget.source.id)
        .firstOrNull;
    if (source == null && sources.hasValue) {
      return ResourceSettingsPage(
        title: widget.source.summary,
        children: [Text(context.l10n.collectionsUnavailable)],
      );
    }
    final current = source ?? widget.source;
    final l10n = context.l10n;
    final google = current.provider == BusyProvider.google;
    final operationState = google
        ? ref.watch(calendarVisibilityOperationProvider(current.id))
        : null;
    final pending = operationState?.valueOrNull;
    final failed =
        pending != null &&
        (pending.lastErrorCode != null ||
            !const ['pending', 'in_progress'].contains(pending.state));
    var confirmedHidden = current.hidden;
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
              current.providerCalendarId,
            ) !=
            null ||
        current.dataOwner != null &&
            current.authenticatedAccountEmail != null &&
            current.dataOwner!.toLowerCase() !=
                current.authenticatedAccountEmail!.toLowerCase();
    final details = [
      if (shared) l10n.sharedCollection,
      if (current.readOnly) l10n.readOnlySharedCollection,
      if (current.accessRole == 'unavailable') l10n.sharedCalendarUnavailable,
    ].join(' · ');
    final localValue = current.selected && !current.hidden;
    void selectLocal(bool value) => widget.onSelected(current, value);
    Widget localVisibilityControl() => Semantics(
      label: '${l10n.showInBusyMax} · ${current.summary}',
      child: BusyMaxYaruFocusBorder(
        builder: (context, focusNode) => YaruSwitch(
          key: ValueKey('settings-calendar-schedule-${current.id}'),
          value: localValue,
          focusNode: focusNode,
          hasFocusBorder: false,
          onChanged: current.hidden ? null : selectLocal,
        ),
      ),
    );
    final busyVisibility =
        operationState?.isLoading == true && operationState?.hasValue != true;
    final visibilityLoadFailed = operationState?.hasError == true;
    final scope = calendarSyncScope(current.accountId, current.id);
    return ResourceSettingsPage(
      title: current.summary,
      children: [
        BusyMaxGroupedList(
          filled: true,
          description: details.isEmpty ? null : details,
          children: [
            BusyMaxActionRow(
              title: l10n.showInBusyMax,
              onTap: current.hidden ? null : () => selectLocal(!localValue),
              trailing: localVisibilityControl(),
            ),
            if (google)
              BusyMaxActionRow(
                title: l10n.showInGoogleCalendarList,
                titleWidget: Text(l10n.showInGoogleCalendarList),
                subtitle: current.primaryCalendar
                    ? l10n.primaryCalendarVisibilityExplanation
                    : null,
                subtitleWidget: current.primaryCalendar
                    ? Text(l10n.primaryCalendarVisibilityExplanation)
                    : null,
                trailing: Semantics(
                  label:
                      '${l10n.showInGoogleCalendarList} · ${current.summary}',
                  child: BusyMaxYaruFocusBorder(
                    builder: (context, focusNode) => YaruSwitch(
                      key: ValueKey('settings-calendar-provider-${current.id}'),
                      value: !confirmedHidden,
                      focusNode: focusNode,
                      hasFocusBorder: false,
                      onChanged:
                          current.capabilities.canChangeProviderVisibility &&
                              !failed &&
                              !busyVisibility &&
                              !visibilityLoadFailed
                          ? (visible) => widget.onProviderVisibilityChanged(
                              current,
                              visible,
                            )
                          : null,
                    ),
                  ),
                ),
              ),
          ],
        ),
        BusyMaxGroupedList(
          title: l10n.accountSyncDetails,
          filled: true,
          children: [
            BusyMaxActionRow(
              title: l10n.refreshCalendar,
              leading: SyncActivityIcon(
                scope: scope,
                refresh: const Icon(YaruIcons.refresh),
                warning: const Icon(YaruIcons.warning),
                child: const Icon(YaruIcons.refresh),
              ),
              onTap: ref.watch(accountSyncActivityProvider).busy(scope)
                  ? null
                  : () => refreshFromLinux(context, ref, scope),
            ),
          ],
        ),
        if (current.capabilities.removalMode ==
            CalendarRemovalMode.removeFromList)
          BusyMaxGroupedList(
            filled: true,
            children: [
              BusyMaxActionRow(
                key: ValueKey('settings-calendar-remove-${current.id}'),
                title: l10n.removeFromMyCalendars,
                leading: const Icon(YaruIcons.trash),
                onTap: () => _removeSharedCalendar(context),
              ),
            ],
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
                calendarVisibilityOperationProvider(current.id),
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
                    source: current,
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
