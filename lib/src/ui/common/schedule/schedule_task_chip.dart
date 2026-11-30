import 'package:busymax/src/ui/common/flutter_material.dart';

import 'schedule_presentation.dart';

import '../../../app/busymax_surface_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../schedule/schedule_item.dart';
import '../../../schedule/schedule_projection.dart';
import 'schedule_event_block.dart';
import '../../../features/schedule/presentation/schedule_item_selection.dart';

class ScheduleTaskChip extends StatelessWidget {
  const ScheduleTaskChip({
    super.key,
    this.presentation,
    required this.item,
    required this.height,
    this.width,
    this.compact = false,
    this.onTap,
    this.onCompletionChanged,
  });

  final SchedulePresentation? presentation;

  final TaskScheduleItem item;
  final double height;
  final double? width;
  final bool compact;
  final ScheduleItemTapCallback? onTap;
  final ValueChanged<bool>? onCompletionChanged;

  @override
  Widget build(BuildContext context) => SchedulePresentationScope(
    presentation: presentation,
    child: Builder(builder: _build),
  );

  Widget _build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final surfaceColors = BusyMaxSurfaceColors.of(context);
    final titleStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: item.completed
          ? colorScheme.onSurfaceVariant
          : colorScheme.onSurface,
      fontWeight: FontWeight.w600,
      decoration: item.completed ? TextDecoration.lineThrough : null,
    );
    final details = [
      scheduleTimeRange(context, item),
      ScheduleProjection.sourceLabelForScheduleItem(item),
    ].join(' · ');
    final hierarchyDetails = item.parentTitle == null
        ? null
        : '${context.l10n.parent}: ${item.parentTitle}';
    final blockWidth = scheduleSafeBlockWidth(width);
    final blockHeight = scheduleSafeBlockHeight(height);
    final horizontalPadding = compact
        ? ScheduleSpacing.xxs
        : ScheduleSpacing.sm;
    Offset? pointerDownPosition;
    return Tooltip(
      message: [
        item.title,
        if (hierarchyDetails != null) hierarchyDetails,
        details,
      ].join('\n'),
      waitDuration: const Duration(milliseconds: 600),
      child: SizedBox(
        width: blockWidth,
        height: blockHeight,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(ScheduleRadius.sm),
            mouseCursor: onTap == null
                ? MouseCursor.defer
                : SystemMouseCursors.click,
            onTapDown: onTap == null
                ? null
                : (details) => pointerDownPosition = details.globalPosition,
            onTap: onTap == null
                ? null
                : () => onTap!(context, pointerDownPosition),
            onSecondaryTapDown: onTap == null
                ? null
                : (details) => pointerDownPosition = details.globalPosition,
            onSecondaryTap: onTap == null
                ? null
                : () => onTap!(context, pointerDownPosition),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: compact ? 1 : 5,
              ),
              decoration: BoxDecoration(
                color: surfaceColors.control,
                borderRadius: BorderRadius.circular(ScheduleRadius.sm),
                border: Border(
                  left: BorderSide(color: surfaceColors.divider, width: 3),
                ),
              ),
              child: ScheduleCompactItemContent(
                item: item,
                titleStyle: titleStyle,
                onCompleted: onCompletionChanged,
                maxLines: compact ? 1 : 2,
                indicator: item.parentId != null || item.hasSubtasks
                    ? Icon(
                        item.parentId != null
                            ? SchedulePresentation.of(context)
                                  .subdirectoryIcon(Directionality.of(context))
                            : Icons.account_tree_outlined,
                        size: ScheduleSizes.iconSm,
                        color: surfaceColors.mutedForeground,
                      )
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
