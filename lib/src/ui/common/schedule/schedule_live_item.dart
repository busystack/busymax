import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_bootstrap.dart';
import '../../../schedule/schedule_item.dart';

final _overflowTask = FutureProvider.autoDispose
    .family<
      TaskScheduleItem?,
      ({String accountId, String sourceId, String id})
    >((ref, key) {
      ref.watch(scheduleDataRevisionProvider);
      return ref
          .watch(scheduleRepositoryProvider)
          .findReminderTask(
            accountId: key.accountId,
            taskListId: key.sourceId,
            taskId: key.id,
          );
    });

/// Overflow menus outlive the Month snapshot that opened them. Refresh the
/// same task in place, and never retarget a button to a newer recurrence.
class ScheduleLiveItem extends StatelessWidget {
  const ScheduleLiveItem({
    super.key,
    required this.item,
    required this.builder,
  });

  final ScheduleItem item;
  final Widget Function(BuildContext, ScheduleItem) builder;

  @override
  Widget build(BuildContext context) {
    final original = item;
    if (original is! TaskScheduleItem ||
        context.getInheritedWidgetOfExactType<UncontrolledProviderScope>() ==
            null) {
      return builder(context, original);
    }
    return Consumer(
      builder: (context, ref, _) {
        final result = ref.watch(
          _overflowTask((
            accountId: original.accountId,
            sourceId: original.sourceId,
            id: original.id,
          )),
        );
        // Preserve the opening snapshot while the first local read is in flight.
        if (!result.hasValue) {
          return result.hasError
              ? const SizedBox.shrink()
              : builder(context, original);
        }
        final current = result.valueOrNull;
        return current == null ||
                current.occurrenceKey != original.occurrenceKey
            ? const SizedBox.shrink()
            : builder(context, current);
      },
    );
  }
}
