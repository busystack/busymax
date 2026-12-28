import 'package:busymax/src/ui/common/flutter_material.dart';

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
