import 'package:busymax/src/features/auth/presentation/desktop_registration_state.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../app/app_bootstrap.dart';
import '../../app/busymax_shortcuts.dart';
import '../../app/common/desktop_registration_wizard.dart';
import '../../core/auth/oauth_registration.dart';
import '../../core/auth/registration_setup_controller.dart';
import '../../l10n/registration_setup_content.dart';
import '../../providers/busy_provider.dart';

Future<RegistrationHandle?> showWindowsRegistrationSetup(
  BuildContext context,
  WidgetRef ref,
  BusyProvider provider, {
  String? accountLabel,
  GoogleServiceSelection? initialGoogleServices,
}) {
  final controller = RegistrationSetupController(
    ref.read(registrationStagingProvider),
    provider,
    platform: AuthenticationPlatform.desktop,
  );
  if (initialGoogleServices != null) {
    controller.calendar = initialGoogleServices.calendar;
    controller.tasks = initialGoogleServices.tasks;
  }
  return showDialog<RegistrationHandle>(
    context: context,
    builder: (_) => _RegistrationDialog(
      provider: provider,
      controller: controller,
      accountLabel: accountLabel,
    ),
  );
}

Future<GoogleServiceSelection?> showWindowsGoogleServices(
  BuildContext context,
  String accountLabel,
  GoogleServiceSelection current,
) {
  final l10n = AppLocalizations.of(context);
  var (:calendar, :tasks) = current;
  return showDialog<GoogleServiceSelection>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => ContentDialog(
        title: Text(l10n.reconnectSelectedAccount(accountLabel)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              checked: calendar,
              content: Text(l10n.calendar),
              key: const ValueKey('registration-calendar'),
              onChanged: (value) => setState(() => calendar = value == true),
            ),
            Checkbox(
              checked: tasks,
              content: Text(l10n.tasks),
              key: const ValueKey('registration-tasks'),
              onChanged: (value) => setState(() => tasks = value == true),
            ),
          ],
        ),
        actions: [
          Button(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const ValueKey('google-services-authorize'),
            onPressed: calendar || tasks
                ? () =>
                      Navigator.pop(context, (calendar: calendar, tasks: tasks))
                : null,
            child: Text(l10n.registrationConnect),
          ),
        ],
      ),
    ),
  );
}

class _RegistrationDialog extends DesktopRegistrationDialog {
  const _RegistrationDialog({
    required super.provider,
    required super.controller,
    super.accountLabel,
  });
  @override
  State<_RegistrationDialog> createState() => _RegistrationDialogState();
}

class _RegistrationDialogState
    extends DesktopRegistrationState<_RegistrationDialog> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final google = widget.provider == BusyProvider.google;
    final error = l10n.registrationSetupError(setup);
    final title = wizard.page == RegistrationWizardPage.methods
        ? l10n.registrationSetupTitle(widget.provider.displayName)
        : wizard.page == RegistrationWizardPage.instructions
        ? l10n.registrationInstructionsTitle(widget.provider, wizard.method)
        : l10n.registrationConfigurationTitle(widget.provider, wizard.method);
    final dialog = ContentDialog(
      key: ValueKey('registration-${wizard.page.name}-dialog'),
      title: Row(
        children: [
          SizedBox(
            width: 40,
            child: !canGoBack
                ? null
                : Tooltip(
                    message: l10n.registrationBack,
                    child: IconButton(
                      key: const ValueKey('registration-back'),
                      focusNode: backFocus,
                      autofocus:
                          wizard.page == RegistrationWizardPage.instructions,
                      icon: const Icon(FluentIcons.back),
                      onPressed: back,
                    ),
                  ),
          ),
          Expanded(child: Text(title, textAlign: TextAlign.center)),
          Tooltip(
            message: l10n.close,
            child: IconButton(
              key: const ValueKey('registration-close'),
              icon: const Icon(FluentIcons.chrome_close),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
      constraints: BoxConstraints(
        maxWidth: google && wizard.page == RegistrationWizardPage.instructions
            ? 960
            : 560,
        maxHeight: google && wizard.page == RegistrationWizardPage.instructions
            ? 720
            : 640,
      ),
      actions: wizard.page == RegistrationWizardPage.instructions
          ? null
          : [
              Button(
                autofocus:
                    wizard.page == RegistrationWizardPage.methods &&
                    !sharedAvailable,
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.cancel),
              ),
              if (wizard.page == RegistrationWizardPage.configuration)
                FilledButton(
                  key: const ValueKey('registration-authorize'),
                  onPressed: setup.canConnect ? connect : null,
                  child: Text(l10n.registrationConnect),
                ),
            ],
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: wizard.page == RegistrationWizardPage.instructions
              ? _guide(l10n)
              : wizard.page == RegistrationWizardPage.methods
              ? _methods(l10n)
              : [
                  Text(
                    google
                        ? l10n.registrationGoogleIntroduction
                        : l10n.registrationMicrosoftIntroduction,
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: google ? _googleForm(l10n) : _microsoftForm(l10n),
                  ),
                  if (google && widget.accountLabel != null)
                    Text(
                      l10n.reconnectSelectedAccount(widget.accountLabel!),
                      key: const ValueKey('registration-reconnect-account'),
                    ),
                  if (google) ...[
                    Checkbox(
                      checked: setup.calendar,
                      content: Text(l10n.calendar),
                      key: const ValueKey('registration-calendar'),
                      onChanged: (v) =>
                          setState(() => setup.calendar = v == true),
                    ),
                    Checkbox(
                      checked: setup.tasks,
                      content: Text(l10n.tasks),
                      key: const ValueKey('registration-tasks'),
                      onChanged: (v) => setState(() => setup.tasks = v == true),
                    ),
                  ],
                  if (error != null)
                    _error(error, key: const ValueKey('registration-error')),
                  const SizedBox(height: 12),
                  ListTile(
                    key: const ValueKey('registration-guide'),
                    autofocus: wizard.returningFromInstructions,
                    title: Text(l10n.registrationSetupInstructions),
                    subtitle: Text(l10n.registrationInstructionsDescription),
                    trailing: const Icon(FluentIcons.chevron_right),
                    onPressed: showGuide,
                  ),
                ],
        ),
      ),
    );
    return CallbackShortcuts(
      bindings: {BusyMaxShortcutActivators.back: back},
      child: dialog,
    );
  }

  List<Widget> _methods(AppLocalizations l10n) => [
    if (widget.accountLabel case final label?) ...[
      Text(
        l10n.reconnectSelectedAccount(label),
        key: const ValueKey('registration-reconnect-account'),
      ),
      const SizedBox(height: 12),
    ],
    Text(l10n.registrationMethodsIntroduction),
    const SizedBox(height: 12),
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: FilledButton(
        key: const ValueKey('registration-busymax'),
        autofocus: true,
        onPressed: sharedAvailable ? connectWithBusyMax : null,
        child: Text(l10n.registrationConnectBusyMax),
      ),
    ),
    const SizedBox(height: 8),

    if (!sharedAvailable)
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          l10n.registrationSharedUnavailable,
          key: const ValueKey('registration-shared-unavailable'),
        ),
      ),
    const SizedBox(height: 20),
    InfoLabel(
      label: l10n.registrationOtherMethods,
      child: Card(
        child: Column(
          children: [
            ListTile(
              key: const ValueKey('registration-custom'),
              title: Text(l10n.registrationMicrosoftCustom),
              subtitle: Text(l10n.registrationCustomDescription),
              trailing: const Icon(FluentIcons.chevron_right),
              onPressed: () => chooseMethod(DesktopConnectionMethod.custom),
            ),
          ],
        ),
      ),
    ),
  ];

  Widget _googleForm(AppLocalizations l10n) {
    final selected = setup.handle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.registrationDesktopConfiguration,
                    style: FluentTheme.of(context).typography.bodyStrong,
                  ),
                  const SizedBox(height: 4),
                  if (selected == null)
                    Text(l10n.registrationNoFileSelected)
                  else
                    SelectableText(
                      '${l10n.registrationGoogleProject}: ${selected.summary.projectId}',
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Button(
              key: const ValueKey('registration-import'),
              autofocus: !wizard.returningFromInstructions,
              onPressed: setup.busy ? null : setup.validate,
              child: Text(
                selected == null
                    ? l10n.registrationChooseFile
                    : l10n.registrationReplaceFile,
              ),
            ),
          ],
        ),
        if (selected != null) ...[
          const SizedBox(height: 12),
          InfoLabel(
            key: const ValueKey('registration-summary'),
            label: l10n.registrationClientId,
            child: SelectableText(selected.summary.clientId),
          ),
        ],
        if (setup.busy) ...[const SizedBox(height: 8), const ProgressBar()],
      ],
    );
  }

  Widget _microsoftForm(AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      InfoLabel(
        label: l10n.registrationClientId,
        child: TextBox(
          key: const ValueKey('registration-client-id'),
          controller: client,
          autofocus: !wizard.returningFromInstructions,
          textInputAction: TextInputAction.next,
          onChanged: setup.updateClientId,
        ),
      ),
      if (setup.invalidClientId) _error(l10n.registrationInvalidId),
      const SizedBox(height: 12),
      InfoLabel(
        label: l10n.registrationAudience,
        child: ComboBox<MicrosoftAudience>(
          key: const ValueKey('registration-audience'),
          isExpanded: true,
          value: setup.audience,
          items: [
            for (final value in MicrosoftAudience.values)
              ComboBoxItem(
                value: value,
                child: Text(l10n.registrationAudienceLabel(value)),
              ),
          ],
          onChanged: (value) {
            if (value == null || value == setup.audience) return;
            tenant.clear();
            setup.updateAudience(value);
          },
        ),
      ),
      if (setup.audience == MicrosoftAudience.tenant) ...[
        const SizedBox(height: 12),
        InfoLabel(
          label: l10n.registrationDirectoryId,
          child: TextBox(
            key: const ValueKey('registration-tenant-id'),
            controller: tenant,
            textInputAction: TextInputAction.done,
            onChanged: setup.updateTenantId,
            onSubmitted: (_) {
              if (setup.canConnect) connect();
            },
          ),
        ),
        if (setup.invalidTenantId) _error(l10n.registrationInvalidId),
      ],
    ],
  );

  Widget _error(String message, {Key? key}) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: InfoBar(
      key: key,
      severity: InfoBarSeverity.error,
      title: Text(message),
    ),
  );

  List<Widget> _guide(AppLocalizations l10n) {
    final steps = l10n.registrationDesktopSteps(
      widget.provider,
      method: wizard.method,
    );
    return [
      for (var i = 0; i < steps.length; i++) ...[
        if (i > 0) const SizedBox(height: 20),
        if (steps[i].alternative && (i == 0 || !steps[i - 1].alternative)) ...[
          Semantics(
            header: true,
            child: Text(
              l10n.registrationGoogleAlternativeConfigurations,
              style: FluentTheme.of(context).typography.title,
            ),
          ),
          const SizedBox(height: 12),
        ],
        Semantics(
          header: true,
          child: Text(
            steps[i].alternative
                ? steps[i].heading
                : '${i + 1}. ${steps[i].heading}',
            style: FluentTheme.of(context).typography.subtitle,
          ),
        ),
        const SizedBox(height: 8),
        Text(steps[i].body),
        if (steps[i].values case final values?) ...[
          const SizedBox(height: 12),
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (steps[i].copyAll)
                  Row(
                    children: [
                      Expanded(child: Text(steps[i].valuesLabel!)),
                      Button(
                        key: const ValueKey('registration-copy-all'),
                        onPressed: () =>
                            Clipboard.setData(ClipboardData(text: values)),
                        child: Text(l10n.registrationCopyAll),
                      ),
                    ],
                  ),
                for (final value in values.split('\n'))
                  ListTile(
                    title: steps[i].copyAll
                        ? SelectableText(value)
                        : Text(steps[i].valuesLabel!),
                    subtitle: steps[i].copyAll ? null : SelectableText(value),
                    trailing: Tooltip(
                      message: l10n.registrationCopy,
                      child: IconButton(
                        icon: const Icon(FluentIcons.copy),
                        onPressed: () =>
                            Clipboard.setData(ClipboardData(text: value)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (wizard.failedStep == i)
          KeyedSubtree(
            key: linkErrorAnchor,
            child: _error(
              l10n.registrationLinkFailed,
              key: const ValueKey('registration-link-error'),
            ),
          ),
        if (steps[i].link case final url?)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: HyperlinkButton(
              onPressed: wizard.launching ? null : () => openLink(url, i),
              child: Text(steps[i].linkLabel!),
            ),
          ),
        if (wizard.failedStep == i && steps[i].link != null)
          ListTile(
            title: SelectableText(steps[i].link!),
            trailing: Tooltip(
              message: l10n.registrationCopy,
              child: IconButton(
                icon: const Icon(FluentIcons.copy),
                onPressed: () =>
                    Clipboard.setData(ClipboardData(text: steps[i].link!)),
              ),
            ),
          ),
        for (final screenshot in steps[i].images) ...[
          const SizedBox(height: 12),
          Image.asset(
            screenshot.asset,
            width: double.infinity,
            fit: BoxFit.fitWidth,
            semanticLabel: screenshot.caption,
          ),
          const SizedBox(height: 4),
          ExcludeSemantics(child: Text(screenshot.caption)),
        ],
      ],
    ];
  }
}
