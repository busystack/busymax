import 'dart:async';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaru/yaru.dart';

import '../../../app/busymax_design.dart';
import '../../../app/providers/dav_providers.dart';
import '../../../dav/mutation/dav_conflict_repository.dart';
import '../../../dav/presentation/dav_collection_dialog.dart';
import '../../../dav/presentation/nextcloud_collection_dialog.dart';
import '../../../dav/storage/dav_settings_repository.dart';
import '../../../journal/presentation/journal_pane.dart';
import '../../../journal/presentation/linux_journal_dialog.dart';
import '../../../l10n/l10n.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../sync/linux_sync_feedback.dart';
import '../../sync/sync_activity_icon.dart';
import '../../sync/sync_request.dart';
import 'account_settings_feedback.dart';
import 'account_settings_labels.dart';
import 'collection_settings_status.dart';
import 'settings_layout.dart';

class DavCollectionsCard extends ConsumerWidget {
  const DavCollectionsCard({
    super.key,
    required this.account,
    required this.collections,
    required this.onEventsSelected,
    required this.onTasksSelected,
  });
  final AccountEntity account;
  final List<DavCollectionSettingsEntity> collections;
  final void Function(DavCollectionSettingsEntity, bool) onEventsSelected,
      onTasksSelected;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(davCollectionsStreamProvider);
    final feedback = primaryAccountFeedback(context, ref, account);
    return BusyMaxGroupedList(
      title: context.l10n.collectionSettings,
      titleStyle: settingsAccountSubsectionStyle(context),
      filled: true,
      children: [
        if (account.provider == BusyProvider.caldav ||
            account.provider == BusyProvider.nextcloud)
          BusyMaxSwitchRow(
            key: ValueKey('dav-account-journals-${account.id}'),
            title: context.l10n.journals,
            value: account.journalsEnabled,
            onChanged: (enabled) => unawaited(
              ref
                  .read(davSettingsRepositoryProvider)
                  .setJournalsEnabled(account.id, enabled),
            ),
          ),
        if (collections.isEmpty)
          BusyMaxActionRow(
            title: feedback != null
                ? context.l10n.collectionsUnavailable
                : collectionEmptyMessage(
                    context,
                    ref,
                    account: account,
                    loading: state.isLoading,
                    failed: state.hasError,
                  ),
            leading: const Icon(YaruIcons.calendar),
          ),
        if (collections.isNotEmpty && state.hasError)
          BusyMaxActionRow(title: context.l10n.collectionsLoadFailed),
        if (collections.isNotEmpty && state.isLoading)
          BusyMaxActionRow(title: context.l10n.collectionsLoading),
        for (final collection in collections)
          _DavCollectionItem(
            key: ValueKey('dav-collection-${collection.id}'),
            collection: collection,
            sharedFailure: feedback,
            onEventsSelected: onEventsSelected,
            onTasksSelected: onTasksSelected,
          ),
      ],
    );
  }
}

class _DavCollectionItem extends ConsumerStatefulWidget {
  const _DavCollectionItem({
    super.key,
    required this.collection,
    required this.onEventsSelected,
    required this.onTasksSelected,
    this.sharedFailure,
  });
  final DavCollectionSettingsEntity collection;
  final AccountSettingsFeedback? sharedFailure;
  final void Function(DavCollectionSettingsEntity, bool) onEventsSelected,
      onTasksSelected;
  @override
  ConsumerState<_DavCollectionItem> createState() => _DavCollectionItemState();
}

class _DavCollectionItemState extends ConsumerState<_DavCollectionItem> {
  bool _expanded = false;
  @override
  Widget build(BuildContext context) {
    final collection = widget.collection;
    final l10n = context.l10n;
    final error = collection.syncErrorCode == null
        ? null
        : AccountSettingsFeedback.fromDavCode(l10n, collection.syncErrorCode!);
    final subtitle = [
      _davCollectionDetails(context, collection),
      if (error != null && error.kind != widget.sharedFailure?.kind)
        error.message,
    ].join(' · ');
    final scope = davCollectionSyncScope(collection.accountId, collection.id);
    final refresh = YaruIconButton(
      tooltip: l10n.refreshCollection,
      icon: SyncActivityIcon(
        scope: scope,
        refresh: const Icon(YaruIcons.refresh),
        warning: const Icon(YaruIcons.warning),
        child: const Icon(YaruIcons.refresh),
      ),
      onPressed: () => refreshFromLinux(context, ref, scope),
    );
    final settings =
        collection.provider != BusyProvider.nextcloud &&
            !(collection.provider == BusyProvider.caldav &&
                collection.supportsJournals)
        ? null
        : YaruIconButton(
            key: ValueKey('dav-collection-settings-${collection.id}'),
            tooltip: '${l10n.nextcloudCollectionSettings} · ${collection.name}',
            icon: const Icon(YaruIcons.settings),
            onPressed: () => collection.provider == BusyProvider.caldav
                ? showLinuxCalDavCollectionDialog(context, collection.id)
                : showLinuxNextcloudCollectionDialog(
                    context,
                    accountId: collection.accountId,
                    collectionId: collection.id,
                    onImportJournal: (context) => showLinuxJournalDialog(
                      context,
                      JournalPaneAction.import,
                      sourceId: collection.id,
                    ),
                  ),
          );
    if (!collection.supportsJournals &&
        !(collection.supportsEvents && collection.supportsTasks)) {
      return Row(
        children: [
          Expanded(
            child: BusyMaxSwitchRow(
              key: ValueKey(
                '${collection.supportsEvents ? 'dav-events-toggle' : 'dav-tasks-toggle'}-${collection.id}',
              ),
              title: collection.name,
              subtitle: subtitle,
              leading: DavCollectionIndicator(
                color: collection.color,
                scope: scope,
              ),
              value: collection.supportsEvents
                  ? collection.eventsSelected
                  : collection.tasksSelected,
              onChanged: (selected) => collection.supportsEvents
                  ? widget.onEventsSelected(collection, selected)
                  : widget.onTasksSelected(collection, selected),
            ),
          ),
          refresh,
          if (settings != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: BusyMaxSpacing.md),
              child: settings,
            ),
        ],
      );
    }
    return Semantics(
      expanded: _expanded,
      child: YaruExpandable(
        key: ValueKey('dav-collection-expander-${collection.id}'),
        isExpanded: _expanded,
        onChange: (expanded) => setState(() => _expanded = expanded),
        expandIconSemanticLabel: collection.name,
        header: BusyMaxActionRow(
          title: collection.name,
          titleWidget: Text(collection.name),
          subtitle: subtitle,
          subtitleWidget: Text(subtitle),
          leading: DavCollectionIndicator(
            color: collection.color,
            scope: scope,
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [refresh, ?settings],
          ),
        ),
        child: Column(
          children: [
            if (collection.supportsEvents)
              BusyMaxSwitchRow(
                key: ValueKey('dav-events-toggle-${collection.id}'),
                title: l10n.calendarContent,
                value: collection.eventsSelected,
                onChanged: (selected) =>
                    widget.onEventsSelected(collection, selected),
                leading: const Icon(YaruIcons.calendar),
              ),
            if (collection.supportsTasks)
              BusyMaxSwitchRow(
                key: ValueKey('dav-tasks-toggle-${collection.id}'),
                title: l10n.taskContent,
                value: collection.tasksSelected,
                onChanged: (selected) =>
                    widget.onTasksSelected(collection, selected),
                leading: const Icon(YaruIcons.checkmark),
              ),
            if (collection.supportsJournals)
              BusyMaxSwitchRow(
                key: ValueKey('dav-journals-toggle-${collection.id}'),
                title: l10n.journals,
                value: collection.journalsSelected,
                onChanged: (selected) => unawaited(
                  ref
                      .read(davSettingsRepositoryProvider)
                      .setJournalsSelected(collection.id, selected),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class DavConflictsCard extends StatelessWidget {
  const DavConflictsCard({
    super.key,
    required this.conflicts,
    required this.onResolve,
  });

  final List<DavConflictEntity> conflicts;
  final void Function(
    DavConflictEntity conflict,
    DavConflictResolution resolution,
  )
  onResolve;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BusyMaxGroupedList(
      title: l10n.syncConflicts,
      titleStyle: settingsAccountSubsectionStyle(context),
      filled: true,
      children: [
        for (final conflict in conflicts) ...[
          BusyMaxActionRow(
            key: ValueKey('dav-conflict-${conflict.id}'),
            title: conflict.itemTitle,
            subtitle: [
              '${conflict.collectionName} · ${conflict.accountLabel}',
              if (conflict.remoteChangedAtUtc != null)
                l10n.remoteChangedAt(
                  formatDavDateTime(context, conflict.remoteChangedAtUtc!),
                ),
              l10n.localPendingEdit(conflict.localEditSummary),
            ].join('\n'),
            leading: Icon(
              YaruIcons.warning,
              color: Theme.of(context).colorScheme.error,
            ),
          ),
          if (conflict.canKeepServer)
            BusyMaxActionRow(
              title: l10n.keepServerVersion,
              leading: const Icon(YaruIcons.download),
              onTap: () =>
                  onResolve(conflict, DavConflictResolution.keepServer),
            ),
          if (conflict.canReapplyLocal)
            BusyMaxActionRow(
              title: l10n.reapplyLocalChange,
              leading: const Icon(YaruIcons.sync),
              onTap: () =>
                  onResolve(conflict, DavConflictResolution.reapplyLocal),
            ),
          if (conflict.canDuplicate)
            BusyMaxActionRow(
              title: l10n.duplicateLocalItem,
              leading: const Icon(YaruIcons.copy),
              onTap: () =>
                  onResolve(conflict, DavConflictResolution.duplicateLocal),
            ),
        ],
      ],
    );
  }
}

String _davCollectionDetails(
  BuildContext context,
  DavCollectionSettingsEntity collection,
) {
  final l10n = context.l10n;
  final support = switch ((
    collection.supportsEvents,
    collection.supportsTasks,
  )) {
    (true, true) => l10n.collectionSupportsEventsAndTasks,
    (true, false) => l10n.collectionSupportsEvents,
    (false, true) => l10n.collectionSupportsTasks,
    _ => l10n.collectionSettings,
  };
  final details = <String>[support];
  if (!collection.capabilities.permissionsKnown) {
    details.add(l10n.davPermissionsUnknown);
  }
  if (collection.readOnly) {
    details.add(l10n.readOnlySharedCollection);
  }
  if (collection.shared) {
    details.add(l10n.sharedCollection);
  }
  return details.join(' · ');
}
