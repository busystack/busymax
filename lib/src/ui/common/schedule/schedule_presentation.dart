import 'package:busymax/src/ui/common/flutter_material.dart';

import '../../../schedule/schedule_item.dart';
import '../../../schedule/schedule_projection.dart';
import '../../../l10n/l10n.dart';

import '../../../app/busymax_surface_colors.dart';
import '../../../app/common/busymax_design_values.dart' show BusyMaxMotion;
import '../../../features/schedule/presentation/schedule_item_selection.dart';

export '../../../app/common/busymax_design_values.dart' show BusyMaxMotion;

// Presentation roles shared by the planner, month overview and mini-calendars.
// Platform renderers supply controls; date grouping and interaction stay here.
abstract final class ScheduleSpacing {
  static const xxs = 2.0,
      xs = 4.0,
      headerInset = 6.0,
      sm = 8.0,
      md = 12.0,
      lg = 20.0,
      xl = 30.0;
}

abstract final class ScheduleRadius {
  static const sm = 8.0;
}

abstract final class ScheduleSizes {
  static const iconSm = 16.0;
}

abstract final class ScheduleCalendarHeaderLayout {
  static const monthControlFlex = 3, yearControlFlex = 2;
}

class SchedulePresentationScope extends StatelessWidget {
  const SchedulePresentationScope({
    super.key,
    this.presentation,
    required this.child,
  });
  final SchedulePresentation? presentation;
  final Widget child;
  @override
  Widget build(BuildContext context) => presentation == null
      ? child
      : _SchedulePresentationScope(presentation: presentation!, child: child);
}

class _SchedulePresentationScope extends InheritedWidget {
  const _SchedulePresentationScope({
    required this.presentation,
    required super.child,
  });
  final SchedulePresentation presentation;
  @override
  bool updateShouldNotify(_SchedulePresentationScope oldWidget) =>
      presentation != oldWidget.presentation;
}

/// Native control renderer. Linux supplies its existing Yaru implementations.
class SchedulePresentation {
  const SchedulePresentation();
  static SchedulePresentation of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_SchedulePresentationScope>()
          ?.presentation ??
      const SchedulePresentation();
  Future<void> showMore(
    BuildContext context,
    DateTime day,
    List<ScheduleItem> items,
    ScheduleItemSelectionCallback onSelected,
    void Function(TaskScheduleItem, bool) onCompletion,
  ) async {
    final selected = await showModalBottomSheet<ScheduleItem>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(
                MaterialLocalizations.of(context).formatFullDate(day),
              ),
            ),
            for (final item in items)
              ListTile(
                title: Text(item.title),
                onTap: () => Navigator.pop(context, item),
                leading: ScheduleItemLeading(
                  item: item,
                  onCompleted: item is TaskScheduleItem
                      ? (completed) => onCompletion(item, completed)
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
    if (selected != null && context.mounted) {
      onSelected(context, selected);
    }
  }

  bool get touch => true;
  IconData get calendarIcon => Icons.calendar_today_outlined;
  IconData get journalIcon => Icons.book_outlined;
  IconData get recurrenceIcon => Icons.repeat;
  IconData itemIcon(ScheduleItem item) =>
      item is JournalScheduleItem ? journalIcon : calendarIcon;
  // Native glyphs reserve space around their outline. A standard 24-pixel
  // icon box keeps that outline close to the size of the checkbox indicator.
  double get itemIconSize => 24;
  double get leadingExtent => 40;
  double get compactLeadingExtent => 32;
  double get compactIndicatorGap => ScheduleSpacing.xs;
  double itemHorizontalInset({required bool dense}) =>
      dense ? ScheduleSpacing.xxs : ScheduleSpacing.sm;
  double get monthEntryGap => ScheduleSpacing.xs;
  double get compactItemHeight =>
      compactLeadingExtent + 2 * ScheduleSpacing.xxs;
  Brightness brightness(BuildContext context) => Theme.of(context).brightness;
  IconData get createIcon => Icons.add;
  IconData previousIcon(TextDirection direction) => Icons.chevron_left;
  IconData nextIcon(TextDirection direction) => Icons.chevron_right;
  IconData subdirectoryIcon(TextDirection direction) =>
      direction == TextDirection.rtl
      ? Icons.subdirectory_arrow_left
      : Icons.subdirectory_arrow_right;
  Widget checkbox(
    BuildContext context,
    bool value,
    ValueChanged<bool?>? onChanged,
  ) => Checkbox(
    value: value,
    onChanged: onChanged,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );
  Widget groupedSurface(BuildContext context, Widget child) => Material(
    color: Color.alphaBlend(
      BusyMaxSurfaceColors.of(context).groupedSurface,
      BusyMaxSurfaceColors.of(context).window,
    ),
    borderRadius: BorderRadius.circular(12),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
  Widget groupedList(
    BuildContext context,
    String? title,
    List<Widget> children,
  ) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleSmall),
          ),
          const SizedBox(height: 8),
        ],
        groupedSurface(
          context,
          Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i != 0)
                  Divider(
                    height: 1,
                    color: BusyMaxSurfaceColors.of(context).cardShade,
                  ),
                children[i],
              ],
            ],
          ),
        ),
      ],
    ),
  );
  Widget actionRow(BuildContext context, ScheduleActionRow row) => ListTile(
    title: row.titleWidget ?? Text(row.title),
    subtitle:
        row.subtitleWidget ??
        (row.subtitle == null ? null : Text(row.subtitle!)),
    leading: row.leading,
    trailing: row.trailing,
    onTap:
        row.onTap ??
        (row.onActivated == null ? null : () => row.onActivated!(context)),
  );
  Widget headerButton(BuildContext context, ScheduleHeaderIconButton button) =>
      IconButton(
        tooltip: button.tooltip,
        icon: button.icon,
        iconSize: button.iconSize,
        onPressed: button.onPressed,
        style:
            IconButton.styleFrom(
              foregroundColor: button.foregroundColor,
              padding: EdgeInsets.zero,
              fixedSize: button.fixedSize,
              minimumSize: button.fixedSize,
              maximumSize: button.fixedSize,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: button.shape,
            ).copyWith(
              backgroundColor: button.backgroundColor,
              overlayColor: button.overlayColor,
            ),
      );
  Widget createButton(BuildContext context, ScheduleCreateButton button) =>
      IconButton(
        tooltip: button.tooltip,
        icon: button.icon,
        onPressed: button.onPressed,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(),
      );
  ButtonStyle headerIconStyle(
    BuildContext context, {
    Color? foregroundColor,
    WidgetStateProperty<Color?>? backgroundColor,
    WidgetStateProperty<Color?>? overlayColor,
  }) => ButtonStyle(
    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    foregroundColor: WidgetStatePropertyAll(foregroundColor),
    backgroundColor: backgroundColor,
    overlayColor: overlayColor,
  );
  ButtonStyle headerTextStyle(
    BuildContext context, {
    Color? foregroundColor,
    WidgetStateProperty<Color?>? backgroundColor,
    WidgetStateProperty<Color?>? overlayColor,
  }) => headerIconStyle(
    context,
    foregroundColor: foregroundColor,
    backgroundColor: backgroundColor,
    overlayColor: overlayColor,
  );
}

class ScheduleCheckbox extends StatelessWidget {
  const ScheduleCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final bool value;
  final ValueChanged<bool?>? onChanged;
  @override
  Widget build(BuildContext context) =>
      SchedulePresentation.of(context).checkbox(context, value, onChanged);
}

/// A uniform leading area for item rows. The task keeps its native checkbox,
/// including its keyboard behavior, active states, and check animation.
class ScheduleItemLeading extends StatelessWidget {
  const ScheduleItemLeading({
    super.key,
    required this.item,
    this.onCompleted,
    this.completed,
    this.compact = false,
    this.presentation,
  });

  final ScheduleItem item;
  final ValueChanged<bool>? onCompleted;
  final bool? completed;
  final bool compact;
  final SchedulePresentation? presentation;

  @override
  Widget build(BuildContext context) => SchedulePresentationScope(
    presentation: presentation,
    child: Builder(builder: _build),
  );

  Widget _build(BuildContext context) {
    final renderer = SchedulePresentation.of(context);
    final extent = compact
        ? renderer.compactLeadingExtent
        : renderer.leadingExtent;
    if (item case final TaskScheduleItem task) {
      return ScheduleTaskLeading(
        value: completed ?? task.completed,
        label: task.title,
        onCompleted: task.capabilities.canEdit ? onCompleted : null,
        compact: compact,
      );
    }
    final icon = Icon(
      renderer.itemIcon(item),
      size: renderer.itemIconSize,
      color: ScheduleProjection.colorForItem(
        item,
        renderer.brightness(context),
      ),
    );
    final hasDraft =
        item is JournalScheduleItem &&
        (item as JournalScheduleItem).hasEditorDraft;
    return SizedBox.square(
      dimension: extent,
      child: Center(
        child: hasDraft
            ? Tooltip(
                message: context.l10n.journalDraftSaved,
                child: Stack(
                  children: [
                    icon,
                    PositionedDirectional(
                      end: 0,
                      bottom: 0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Theme.of(context).colorScheme.surface,
                          ),
                        ),
                        child: const SizedBox.square(dimension: 7),
                      ),
                    ),
                  ],
                ),
              )
            : icon,
      ),
    );
  }
}

class ScheduleTaskLeading extends StatelessWidget {
  const ScheduleTaskLeading({
    super.key,
    required this.value,
    required this.onCompleted,
    required this.label,
    this.compact = false,
  });

  final bool value;
  final ValueChanged<bool>? onCompleted;
  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final renderer = SchedulePresentation.of(context);
    return SizedBox.square(
      dimension: compact
          ? renderer.compactLeadingExtent
          : renderer.leadingExtent,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        // The native checkbox handles presses on its own surface. The rest of
        // the leading area belongs to that control, even when it is disabled.
        onTap: () => onCompleted?.call(!value),
        onSecondaryTap: () {},
        onLongPress: () {},
        child: Center(
          child: Semantics(
            label: label,
            child: ScheduleCheckbox(
              value: value,
              onChanged: onCompleted == null
                  ? null
                  : (checked) => onCompleted!(checked ?? false),
            ),
          ),
        ),
      ),
    );
  }
}

/// The layout used inside timed blocks and Month cells. Narrow cells with
/// enough height put the title below the leading control for every item type.
class ScheduleCompactItemContent extends StatelessWidget {
  const ScheduleCompactItemContent({
    super.key,
    required this.item,
    required this.titleStyle,
    required this.onCompleted,
    this.subtitle,
    this.subtitleStyle,
    this.indicator,
    this.maxLines = 1,
    this.presentation,
  });

  final ScheduleItem item;
  final TextStyle? titleStyle;
  final ValueChanged<bool>? onCompleted;
  final String? subtitle;
  final TextStyle? subtitleStyle;
  final Widget? indicator;
  final int maxLines;
  final SchedulePresentation? presentation;

  static bool needsStack(SchedulePresentation renderer, double width) =>
      width <
      renderer.compactLeadingExtent +
          renderer.compactIndicatorGap +
          renderer.itemIconSize;

  static double heightForWidth(
    SchedulePresentation renderer,
    double width,
    double lineHeight,
  ) => needsStack(renderer, width)
      ? renderer.compactItemHeight + lineHeight + ScheduleSpacing.xs
      : (renderer.compactItemHeight < lineHeight + 2 * ScheduleSpacing.xxs
            ? lineHeight + 2 * ScheduleSpacing.xxs
            : renderer.compactItemHeight);

  @override
  Widget build(BuildContext context) {
    final renderer = presentation ?? SchedulePresentation.of(context);
    return LayoutBuilder(
      builder: (context, bounds) {
        final leading = ScheduleItemLeading(
          item: item,
          onCompleted: onCompleted,
          compact: true,
          presentation: renderer,
        );
        final label = item is JournalScheduleItem && item.title.isEmpty
            ? context.l10n.untitledJournal
            : item.title;
        final completed =
            item is TaskScheduleItem && (item as TaskScheduleItem).completed;
        final textStyle = (titleStyle ?? DefaultTextStyle.of(context).style)
            .copyWith(
              decoration: completed ? TextDecoration.lineThrough : null,
            );
        final title = AnimatedDefaultTextStyle(
          duration:
              item is TaskScheduleItem &&
                  !MediaQuery.disableAnimationsOf(context)
              ? BusyMaxMotion.taskCompletion
              : Duration.zero,
          curve: BusyMaxMotion.presentationCurve,
          style: textStyle,
          child: Text(
            label,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
          ),
        );
        if (bounds.hasBoundedHeight &&
            needsStack(renderer, bounds.maxWidth) &&
            bounds.maxHeight >=
                renderer.compactLeadingExtent +
                    MediaQuery.textScalerOf(context)
                        .scale(textStyle.fontSize ?? 12) +
                    ScheduleSpacing.xs) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: leading,
              ),
              Expanded(child: title),
            ],
          );
        }
        return Row(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: bounds.maxWidth),
              child: leading,
            ),
            if (bounds.maxWidth >
                renderer.compactLeadingExtent + renderer.compactIndicatorGap)
              SizedBox(width: renderer.compactIndicatorGap),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(child: title),
                  if (subtitle case final text?
                      when text.isNotEmpty &&
                          !needsStack(renderer, bounds.maxWidth))
                    Flexible(
                      child: Text(
                        text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: subtitleStyle,
                      ),
                    ),
                ],
              ),
            ),
            if (indicator != null && bounds.maxWidth >= 64) indicator!,
          ],
        );
      },
    );
  }
}

class ScheduleGroupedSurface extends StatelessWidget {
  const ScheduleGroupedSurface({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      SchedulePresentation.of(context).groupedSurface(context, child);
}

class ScheduleGroupedList extends StatelessWidget {
  const ScheduleGroupedList({
    super.key,
    this.title,
    required this.children,
    this.filled = true,
  });
  final String? title;
  final List<Widget> children;
  final bool filled;
  @override
  Widget build(BuildContext context) =>
      SchedulePresentation.of(context).groupedList(context, title, children);
}

class ScheduleActionRow extends StatelessWidget {
  const ScheduleActionRow({
    super.key,
    required this.title,
    this.titleWidget,
    this.subtitle,
    this.subtitleWidget,
    this.leading,
    this.trailing,
    this.onTap,
    this.onActivated,
  });
  final String title;
  final String? subtitle;
  final Widget? titleWidget, subtitleWidget, leading, trailing;
  final VoidCallback? onTap;
  final ScheduleItemTapCallback? onActivated;
  @override
  Widget build(BuildContext context) =>
      SchedulePresentation.of(context).actionRow(context, this);
}

class ScheduleHeaderIconButton extends StatelessWidget {
  const ScheduleHeaderIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.iconSize = 16,
    this.foregroundColor,
    this.backgroundColor,
    this.overlayColor,
    this.fixedSize,
    this.shape,
  });
  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double iconSize;
  final Color? foregroundColor;
  final WidgetStateProperty<Color?>? backgroundColor, overlayColor;
  final Size? fixedSize;
  final OutlinedBorder? shape;
  @override
  Widget build(BuildContext context) =>
      SchedulePresentation.of(context).headerButton(context, this);
}

class ScheduleCreateButton extends StatelessWidget {
  const ScheduleCreateButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
  });
  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  @override
  Widget build(BuildContext context) =>
      SchedulePresentation.of(context).createButton(context, this);
}

Color schedulePanelBorder(BuildContext context) =>
    Theme.of(context).colorScheme.outlineVariant;
Color scheduleGridColor(BuildContext context) => Theme.of(context)
    .colorScheme
    .onSurface
    .withValues(
      alpha: Theme.of(context).brightness == Brightness.dark ? .06 : .10,
    );
ButtonStyle scheduleHeaderIconButtonStyle(
  BuildContext context, {
  Color? foregroundColor,
  WidgetStateProperty<Color?>? backgroundColor,
  WidgetStateProperty<Color?>? overlayColor,
}) => SchedulePresentation.of(context).headerIconStyle(
  context,
  foregroundColor: foregroundColor,
  backgroundColor: backgroundColor,
  overlayColor: overlayColor,
);
ButtonStyle scheduleHeaderTextButtonStyle(
  BuildContext context, {
  Color? foregroundColor,
  WidgetStateProperty<Color?>? backgroundColor,
  WidgetStateProperty<Color?>? overlayColor,
}) => SchedulePresentation.of(context).headerTextStyle(
  context,
  foregroundColor: foregroundColor,
  backgroundColor: backgroundColor,
  overlayColor: overlayColor,
);
WidgetStateProperty<Color?> scheduleSubtleButtonBackground(
  BuildContext context,
) => WidgetStateProperty.resolveWith(
  (states) => states.contains(WidgetState.pressed)
      ? Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: .12)
      : states.contains(WidgetState.hovered)
      ? Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: .08)
      : null,
);
