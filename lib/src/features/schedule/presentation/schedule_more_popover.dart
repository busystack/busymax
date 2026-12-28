import 'package:busymax/src/ui/common/flutter_material.dart';

import '../../../app/busymax_design.dart';
import '../../../app/busymax_yaru_theme.dart';
import '../../../l10n/localized_formatters.dart';
import '../../../schedule/schedule_item.dart';
import '../../../ui/common/schedule/schedule_item_chip.dart';
import '../../../ui/common/schedule/schedule_live_item.dart';
import '../../../ui/common/schedule/schedule_presentation.dart';
import 'schedule_anchored_popover.dart';

class ScheduleMorePopoverSelection {
  const ScheduleMorePopoverSelection({
    required this.item,
    required this.anchorPoint,
  });

  final ScheduleItem item;
  final Offset? anchorPoint;
}

Future<ScheduleMorePopoverSelection?> showScheduleMorePopover({
  required SchedulePresentation presentation,
  required BuildContext context,
  required BuildContext anchorContext,
  required DateTime day,
  required List<ScheduleItem> items,
  required void Function(TaskScheduleItem item, bool completed)
  onTaskCompletionChanged,
}) async {
  final locale = Localizations.localeOf(context).toLanguageTag();
  final dayLabel = localizedDayHeading(locale, day);
  final fallbackAnchorPoint = scheduleGlobalRectFor(anchorContext)?.center;
  return showScheduleAnchoredPopover<ScheduleMorePopoverSelection>(
    context: context,
    anchorContext: anchorContext,
    semanticLabel: dayLabel,
    preferredMinimumHeight: 200,
    builder: (context, arrowSide, arrowAlignment) {
      return BusyMaxPopoverSurface(
        color: BusyMaxSurfaceColors.of(context).popover,
        arrowSide: arrowSide,
        arrowAlignment: arrowAlignment,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(BusyMaxSpacing.lg),
              child: Text(
                dayLabel,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.all(BusyMaxSpacing.md),
                itemCount: items.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: BusyMaxSpacing.sm),
                itemBuilder: (context, index) => ScheduleLiveItem(
                  item: items[index],
                  builder: (context, item) => ScheduleItemChip(
                    presentation: presentation,
                    item: item,
                    height:
                        presentation.compactLeadingExtent +
                        2 * ScheduleSpacing.xs,
                    compact: false,
                    onTap: (itemAnchorContext, [globalPosition]) {
                      Navigator.of(context).pop(
                        ScheduleMorePopoverSelection(
                          item: item,
                          anchorPoint:
                              globalPosition ??
                              scheduleGlobalRectFor(itemAnchorContext)
                                  ?.center ??
                              fallbackAnchorPoint,
                        ),
                      );
                    },
                    onTaskCompletionChanged: item is TaskScheduleItem
                        ? (completed) =>
                              onTaskCompletionChanged(item, completed)
                        : null,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
