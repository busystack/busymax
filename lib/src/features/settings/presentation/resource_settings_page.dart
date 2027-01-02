import 'package:busymax/src/ui/common/flutter_material.dart';

import '../../../app/busymax_design.dart';
import '../../../l10n/l10n.dart';

Future<void> openResourceSettings(
  BuildContext context,
  WidgetBuilder builder,
) => Navigator.of(context).push<void>(MaterialPageRoute(builder: builder));

class ResourceSettingsPage extends StatelessWidget {
  const ResourceSettingsPage({
    super.key,
    required this.title,
    required this.children,
    this.header,
  });

  final String title;
  final List<Widget> children;
  final Widget? header;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          header ??
              BusyMaxEditorHeader(
                title: title,
                cancelLabel: MaterialLocalizations.of(context)
                    .backButtonTooltip,
                saveLabel: context.l10n.save,
                onCancel: () => Navigator.of(context).maybePop(),
                onSave: null,
                showSave: false,
              ),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(BusyMaxSpacing.lg),
              child: Align(
                alignment: AlignmentDirectional.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
