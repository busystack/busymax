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
import 'resource_settings_page.dart';
import 'settings_navigation_row.dart';
import '../../calendar/presentation/ical_import_flow.dart';

class DavCollectionsCard extends ConsumerWidget {
  const DavCollectionsCard({
    super.key,
    required this.account,
    required this.collections,
  });
  final AccountEntity account;
  final List<DavCollectionSettingsEntity> collections;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(davCollectionsStreamProvider);
    final feedback = primaryAccountFeedback(context, ref, account);
    return BusyMaxGroupedList(
      title: context.l10n.collectionSettings,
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
          ),
      ],
    );
  }
}

class _DavCollectionItem extends StatelessWidget {
  const _DavCollectionItem({
    super.key,
    required this.collection,
    this.sharedFailure,
  });

  final DavCollectionSettingsEntity collection;
  final AccountSettingsFeedback? sharedFailure;

  @override
  Widget build(BuildContext context) {
    final error = collection.syncErrorCode == null
        ? null
        : AccountSettingsFeedback.fromDavCode(
            context.l10n,
            collection.syncErrorCode!,
          );
    return SettingsNavigationRow(
      title: collection.name,
      subtitle: [
        _davCollectionDetails(context, collection),
        if (error != null && error.kind != sharedFailure?.kind) error.message,
      ].join(' · '),
      leading: DavCollectionIndicator(color: collection.color),
      onOpen: () => openLinuxDavResourceSettings(context, collection),
    );
  }
}

Future<void> openLinuxDavResourceSettings(
  BuildContext context,
  DavCollectionSettingsEntity collection,
) => openResourceSettings(
  context,
  (context) => Consumer(
    builder: (context, ref, _) {
      final current = ref
          .watch(davCollectionsStreamProvider)
          .valueOrNull
          ?.where((entry) => entry.id == collection.id)
          .firstOrNull;
      final l10n = context.l10n;
      if (current == null) {
        return ResourceSettingsPage(
          title: collection.name,
          children: [Text(l10n.collectionsUnavailable)],
        );
      }
      final scope = davCollectionSyncScope(current.accountId, current.id);
      final caps = current.capabilities;
      return ResourceSettingsPage(
        title: current.name,
        children: [
          BusyMaxGroupedList(
            title: l10n.showInBusyMax,
            description: _davCollectionDetails(context, current),
            filled: true,
            children: [
              if (current.supportsEvents)
                BusyMaxSwitchRow(
                  key: ValueKey('dav-events-toggle-${current.id}'),
                  title: l10n.calendarContent,
                  value: current.eventsSelected,
                  onChanged: (value) => ref
                      .read(davSettingsRepositoryProvider)
                      .setEventsSelected(current.id, value),
                ),
              if (current.supportsTasks)
                BusyMaxSwitchRow(
                  key: ValueKey('dav-tasks-toggle-${current.id}'),
                  title: l10n.taskContent,
                  value: current.tasksSelected,
                  onChanged: (value) => ref
                      .read(davSettingsRepositoryProvider)
                      .setTasksSelected(current.id, value),
                ),
              if (current.supportsJournals)
                BusyMaxSwitchRow(
                  key: ValueKey('dav-journals-toggle-${current.id}'),
                  title: l10n.journals,
                  value: current.journalsSelected,
                  onChanged: (value) => ref
                      .read(davSettingsRepositoryProvider)
                      .setJournalsSelected(current.id, value),
                ),
            ],
          ),
          BusyMaxGroupedList(
            title: l10n.accountSyncDetails,
            filled: true,
            children: [
              BusyMaxActionRow(
                title: l10n.refreshCollection,
                leading: SyncActivityIcon(
                  scope: scope,
                  refresh: const Icon(YaruIcons.refresh),
                  warning: const Icon(YaruIcons.warning),
                  child: const Icon(YaruIcons.refresh),
                ),
                onTap: () => refreshFromLinux(context, ref, scope),
              ),
            ],
          ),
          if (current.provider == BusyProvider.nextcloud ||
              current.provider == BusyProvider.caldav &&
                  current.supportsJournals)
            BusyMaxGroupedList(
              filled: true,
              children: [
                SettingsNavigationRow(
                  key: ValueKey('dav-collection-settings-${current.id}'),
                  title: l10n.advancedSection,
                  leading: const Icon(YaruIcons.settings),
                  onOpen: () => current.provider == BusyProvider.caldav
                      ? showLinuxCalDavCollectionDialog(context, current.id)
                      : showLinuxNextcloudCollectionDialog(
                          context,
                          accountId: current.accountId,
                          collectionId: current.id,
                          onImportJournal: (context) => showLinuxJournalDialog(
                            context,
                            JournalPaneAction.import,
                            sourceId: current.id,
                          ),
                        ),
                ),
              ],
            ),
          if ((current.provider == BusyProvider.nextcloud ||
                  current.provider == BusyProvider.caldav) &&
              (caps.canAttemptCreateEvent ||
                  caps.canAttemptCreateTask ||
                  caps.canAttemptCreateJournal))
            BusyMaxGroupedList(
              filled: true,
              children: [
                BusyMaxActionRow(
                  title: '${l10n.importIcsFile}…',
                  leading: const Icon(YaruIcons.document_open),
                  onTap: () => showIcsImportFlow(
                    context,
                    ref,
                    destinationId: current.id,
                  ),
                ),
              ],
            ),
        ],
      );
    },
  ),
);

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
