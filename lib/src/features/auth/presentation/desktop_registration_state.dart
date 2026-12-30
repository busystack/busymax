import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/common/desktop_registration_wizard.dart';
import '../../../core/auth/oauth_registration.dart';
import '../../../core/auth/registration_setup_controller.dart';
import '../../../providers/busy_provider.dart';

abstract class DesktopRegistrationDialog extends StatefulWidget {
  const DesktopRegistrationDialog({
    super.key,
    required this.provider,
    required this.controller,
    this.accountLabel,
  });

  final BusyProvider provider;
  final RegistrationSetupController controller;
  final String? accountLabel;
}

abstract class DesktopRegistrationState<T extends DesktopRegistrationDialog>
    extends State<T> {
  late final RegistrationSetupController setup = widget.controller;
  late final TextEditingController client = TextEditingController(
    text: setup.clientId,
  );
  late final TextEditingController tenant = TextEditingController(
    text: setup.tenantId,
  );
  final wizard = DesktopRegistrationWizard();
  final linkErrorAnchor = GlobalKey();
  final backFocus = FocusNode(debugLabel: 'Registration Back');

  @override
  void initState() {
    super.initState();
    if (widget.provider == BusyProvider.google) {
      wizard.page = RegistrationWizardPage.configuration;
    }
    setup.addListener(changed);
  }

  void changed() {
    if (mounted) setState(() {});
  }

  void navigate(RegistrationWizardPage target) {
    setState(() => wizard.navigate(target));
    if (target == RegistrationWizardPage.instructions) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && wizard.page == target) backFocus.requestFocus();
      });
    }
  }

  void chooseMethod(DesktopConnectionMethod value) {
    wizard.method = value;
    navigate(RegistrationWizardPage.configuration);
  }

  void showGuide() => navigate(RegistrationWizardPage.instructions);

  void back() {
    final target = wizard.previousPage;
    if (target != null && canGoBack) navigate(target);
  }

  bool get canGoBack =>
      wizard.page == RegistrationWizardPage.instructions ||
      widget.provider == BusyProvider.microsoft &&
          wizard.page == RegistrationWizardPage.configuration;
  bool get sharedAvailable =>
      widget.provider == BusyProvider.microsoft &&
      setup.staging.config.hasMicrosoftDesktopConnection;

  void connectWithBusyMax() {
    final selected = setup.connectWithBusyMax();
    if (selected != null) Navigator.pop(context, selected);
  }

  void connect() {
    final selected = setup.accept();
    if (selected != null) Navigator.pop(context, selected);
  }

  @override
  void dispose() {
    setup.removeListener(changed);
    setup.dispose();
    client.dispose();
    tenant.dispose();
    backFocus.dispose();
    super.dispose();
  }

  Future<void> openLink(String url, int step) async {
    if (wizard.launching) return;
    late final int revision;
    setState(() => revision = wizard.beginLinkLaunch());
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } on Object {
      opened = false;
    }
    if (!mounted || !wizard.isCurrentLink(revision)) {
      return;
    }
    setState(() => wizard.finishLinkLaunch(opened: opened, step: step));
    if (!opened) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !wizard.isCurrentLink(revision)) {
          return;
        }
        final errorContext = linkErrorAnchor.currentContext;
        if (errorContext != null) {
          Scrollable.ensureVisible(errorContext, alignment: 0.5);
        }
      });
    }
  }
}
