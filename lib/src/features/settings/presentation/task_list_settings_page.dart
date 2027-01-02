import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaru/yaru.dart';

import '../../../app/app_bootstrap.dart';
import '../../../app/busymax_design.dart';
import '../../../l10n/l10n.dart';
import '../../sync/linux_sync_feedback.dart';
import '../../sync/sync_request.dart';
import '../../task_lists/data/task_lists_repository.dart';
import 'resource_settings_page.dart';

Future<void> openLinuxTaskListSettings(
  BuildContext context,
  TaskListEntity list,
) => openResourceSettings(
  context,
  (_) => _TaskListSettings(
    accountId: list.accountId,
    listId: list.id,
    title: list.title,
  ),
);

class _TaskListSettings extends ConsumerWidget {
  const _TaskListSettings({
    required this.accountId,
    required this.listId,
    required this.title,
  });
  final String accountId, listId, title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final list = ref
        .watch(scheduleTaskListsForAccountProvider(accountId))
        .valueOrNull
        ?.where((entry) => entry.id == listId && !entry.pendingDelete)
        .firstOrNull;
    final settings = ref.watch(appSettingsControllerProvider);
    final scope = taskListSyncScope(accountId, listId);
    final refreshing = ref.watch(accountSyncActivityProvider).busy(scope);
    return ResourceSettingsPage(
      title: list?.title ?? title,
      children: [
        if (list == null)
          Text(l10n.collectionsUnavailable)
        else ...[
          BusyMaxGroupedList(
            filled: true,
            children: [
              BusyMaxSwitchRow(
                title: l10n.showInBusyMax,
                value: settings.isTaskListVisibleInSchedule(accountId, listId),
                onChanged: (visible) => ref
                    .read(appSettingsControllerProvider.notifier)
                    .setTaskListVisibleInSchedule(
                      accountId: accountId,
                      taskListId: listId,
                      visible: visible,
                    ),
              ),
              BusyMaxSwitchRow(
                title: l10n.taskReminders,
                value: list.remindersEnabled,
                onChanged: (enabled) => ref
                    .read(taskListsRepositoryForAccountProvider(accountId))
                    .setRemindersEnabled(listId, enabled),
              ),
            ],
          ),
          BusyMaxGroupedList(
            title: l10n.accountSyncDetails,
            filled: true,
            children: [
              BusyMaxActionRow(
                title: l10n.refreshList,
                leading: const Icon(YaruIcons.refresh),
                onTap: refreshing
                    ? null
                    : () => refreshFromLinux(context, ref, scope),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
