import 'package:busymax/src/ui/common/flutter_material.dart';

TextStyle settingsSectionHeaderStyle(BuildContext context) {
  final theme = Theme.of(context);
  return (theme.textTheme.titleSmall ?? const TextStyle()).copyWith(
    color: theme.colorScheme.onSurface,
    fontWeight: FontWeight.bold,
  );
}

class SettingsPageLayout extends StatelessWidget {
  const SettingsPageLayout({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

TextStyle? settingsAccountSubsectionStyle(BuildContext context) {
  final theme = Theme.of(context);
  return theme.textTheme.bodySmall?.copyWith(
    color: theme.colorScheme.onSurface,
    fontWeight: FontWeight.bold,
  );
}
