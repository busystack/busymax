import 'package:busymax/src/ui/common/flutter_material.dart';

import '../../../app/busymax_design.dart';
import '../../../app/busymax_glyphs.dart';
import '../../../providers/busy_provider.dart';
import '../../../schedule/schedule_sidebar_visibility_icon.dart';

class SettingsNavigationRow extends StatelessWidget {
  const SettingsNavigationRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.focusNode,
    this.onOpen,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final FocusNode? focusNode;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) => BusyMaxActionRow(
    title: title,
    subtitle: subtitle,
    leading: leading,
    focusNode: focusNode,
    trailing: Icon(BusyMaxGlyphs.collapsedFor(Directionality.of(context))),
    onTap: onOpen,
  );
}

class AccountProviderIndicator extends StatelessWidget {
  const AccountProviderIndicator({super.key, required this.provider});

  final BusyProvider provider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox.square(
      dimension: BusyMaxSizes.iconSm,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: theme.colorScheme.surfaceContainerHighest,
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Center(
          child: Text(
            scheduleAccountProviderLetter(provider),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
