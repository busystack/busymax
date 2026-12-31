import 'package:busymax/src/features/auth/presentation/desktop_registration_state.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaru/yaru.dart';

import '../../../../l10n/generated/app_localizations.dart';
import '../../../app/app_bootstrap.dart';
import '../../../app/busymax_design.dart';
import '../../../app/busymax_dialogs.dart';
import '../../../app/busymax_shortcuts.dart';
import '../../../app/common/desktop_registration_wizard.dart';
import '../../../core/auth/oauth_registration.dart';
import '../../../core/auth/registration_setup_controller.dart';
import '../../../l10n/registration_setup_content.dart';
import '../../../providers/busy_provider.dart';

Future<RegistrationHandle?> showRegistrationSetup(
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
  return showBusyMaxModalDialog<RegistrationHandle>(
    context,
    builder: (_) => _RegistrationDialog(
      provider: provider,
      controller: controller,
      accountLabel: accountLabel,
    ),
  );
}

Future<GoogleServiceSelection?> showGoogleServices(
  BuildContext context,
  String accountLabel,
  GoogleServiceSelection current,
) {
  final l10n = AppLocalizations.of(context);
  var (:calendar, :tasks) = current;
  return showBusyMaxModalDialog<GoogleServiceSelection>(
    context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => BusyMaxDialogShell(
        title: l10n.reconnectSelectedAccount(accountLabel),
        actions: [
          BusyMaxPushButton.standard(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          BusyMaxPushButton.suggested(
            key: const ValueKey('google-services-authorize'),
            onPressed: calendar || tasks
                ? () =>
                      Navigator.pop(context, (calendar: calendar, tasks: tasks))
                : null,
            child: Text(l10n.registrationConnect),
          ),
        ],
        children: [
          CheckboxListTile(
            value: calendar,
            title: Text(l10n.calendar),
            key: const ValueKey('registration-calendar'),
            onChanged: (value) => setState(() => calendar = value == true),
          ),
          CheckboxListTile(
            value: tasks,
            title: Text(l10n.tasks),
            key: const ValueKey('registration-tasks'),
            onChanged: (value) => setState(() => tasks = value == true),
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
    final dialog = BusyMaxDialogShell(
      key: ValueKey('registration-${wizard.page.name}-dialog'),
      title: title,
      maxWidth: google && wizard.page == RegistrationWizardPage.instructions
          ? 960
          : 560,
      header: Padding(
        padding: const EdgeInsets.all(BusyMaxSpacing.headerInset),
        child: Row(
          children: [
            SizedBox(
              width: BusyMaxSizes.headerIconButton,
              child: !canGoBack
                  ? null
                  : BusyMaxHeaderIconButton(
                      key: const ValueKey('registration-back'),
                      focusNode: backFocus,
                      tooltip: l10n.registrationBack,
                      icon: const Icon(YaruIcons.go_previous),
                      onPressed: back,
                    ),
            ),
            Expanded(
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            SizedBox(
              width: BusyMaxSizes.headerIconButton,
              child: Center(
                child: YaruWindowControl(
                  key: const ValueKey('registration-close'),
                  type: YaruWindowControlType.close,
                  semanticLabel: l10n.close,
                  onTap: () => Navigator.pop(context),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: wizard.page == RegistrationWizardPage.instructions
          ? const []
          : [
              BusyMaxPushButton.standard(
                autofocus:
                    wizard.page == RegistrationWizardPage.methods &&
                    !sharedAvailable,
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.cancel),
              ),
              if (wizard.page == RegistrationWizardPage.configuration)
                BusyMaxPushButton.suggested(
                  key: const ValueKey('registration-authorize'),
                  onPressed: setup.canConnect ? connect : null,
                  child: Text(l10n.registrationConnect),
                ),
            ],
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
              if (google) _googleForm(l10n) else _microsoftForm(l10n),
              if (google && widget.accountLabel != null)
                Text(
                  l10n.reconnectSelectedAccount(widget.accountLabel!),
                  key: const ValueKey('registration-reconnect-account'),
                ),
              if (google) ...[
                CheckboxListTile(
                  value: setup.calendar,
                  title: Text(l10n.calendar),
                  key: const ValueKey('registration-calendar'),
                  onChanged: (v) => setState(() => setup.calendar = v == true),
                ),
                CheckboxListTile(
                  value: setup.tasks,
                  title: Text(l10n.tasks),
                  key: const ValueKey('registration-tasks'),
                  onChanged: (v) => setState(() => setup.tasks = v == true),
                ),
              ],
              if (error != null)
                _error(error, const ValueKey('registration-error')),
              BusyMaxGroupedList(
                filled: true,
                children: [
                  BusyMaxActionRow(
                    key: const ValueKey('registration-guide'),
                    autofocus: wizard.returningFromInstructions,
                    title: l10n.registrationSetupInstructions,
                    subtitleWidget: Text(
                      l10n.registrationInstructionsDescription,
                    ),
                    trailing: const Icon(YaruIcons.go_next),
                    onTap: showGuide,
                  ),
                ],
              ),
            ],
    );
    return CallbackShortcuts(
      bindings: {BusyMaxShortcutActivators.back: back},
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 640),
          child: dialog,
        ),
      ),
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
    const SizedBox(height: BusyMaxSpacing.md),
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: BusyMaxPushButton.suggested(
        key: const ValueKey('registration-busymax'),
        autofocus: true,
        onPressed: sharedAvailable ? connectWithBusyMax : null,
        child: Text(l10n.registrationConnectBusyMax),
      ),
    ),
    const SizedBox(height: BusyMaxSpacing.sm),

    if (!sharedAvailable)
      Padding(
        padding: const EdgeInsets.only(top: BusyMaxSpacing.sm),
        child: Text(
          l10n.registrationSharedUnavailable,
          key: const ValueKey('registration-shared-unavailable'),
        ),
      ),
    BusyMaxGroupedList(
      title: l10n.registrationOtherMethods,
      filled: true,
      children: [
        BusyMaxActionRow(
          key: const ValueKey('registration-custom'),
          title: l10n.registrationMicrosoftCustom,
          subtitleWidget: Text(l10n.registrationCustomDescription),
          trailing: const Icon(YaruIcons.go_next),
          onTap: () => chooseMethod(DesktopConnectionMethod.custom),
        ),
      ],
    ),
  ];

  Widget _googleForm(AppLocalizations l10n) {
    final selected = setup.handle;
    return BusyMaxGroupedList(
      filled: true,
      children: [
        YaruListTile.square(
          title: Text(l10n.registrationDesktopConfiguration),
          subtitle: selected == null
              ? Text(l10n.registrationNoFileSelected)
              : SelectableText(
                  '${l10n.registrationGoogleProject}: ${selected.summary.projectId}',
                ),
          trailing: BusyMaxPushButton.standard(
            key: const ValueKey('registration-import'),
            autofocus: !wizard.returningFromInstructions,
            onPressed: setup.busy ? null : setup.validate,
            child: Text(
              selected == null
                  ? l10n.registrationChooseFile
                  : l10n.registrationReplaceFile,
            ),
          ),
        ),
        if (selected != null)
          YaruListTile.square(
            key: const ValueKey('registration-summary'),
            title: Text(l10n.registrationClientId),
            subtitle: SelectableText(selected.summary.clientId),
          ),
        if (setup.busy) const LinearProgressIndicator(),
      ],
    );
  }

  Widget _microsoftForm(AppLocalizations l10n) => BusyMaxGroupedList(
    filled: true,
    children: [
      YaruListTile.square(
        title: TextField(
          key: const ValueKey('registration-client-id'),
          controller: client,
          autofocus: !wizard.returningFromInstructions,
          textInputAction: TextInputAction.next,
          decoration: busyMaxGroupedTextFieldDecoration(
            context,
            labelText: l10n.registrationClientId,
            errorText: setup.invalidClientId
                ? l10n.registrationInvalidId
                : null,
          ),
          onChanged: setup.updateClientId,
        ),
      ),
      BusyMaxComboRow<MicrosoftAudience>(
        key: const ValueKey('registration-audience'),
        title: l10n.registrationAudience,
        values: MicrosoftAudience.values,
        selected: setup.audience,
        labelFor: l10n.registrationAudienceLabel,
        wrapSelectedValue: true,
        onSelected: (value) {
          if (value == setup.audience) return;
          tenant.clear();
          setup.updateAudience(value);
        },
      ),
      if (setup.audience == MicrosoftAudience.tenant)
        YaruListTile.square(
          title: TextField(
            key: const ValueKey('registration-tenant-id'),
            controller: tenant,
            textInputAction: TextInputAction.done,
            decoration: busyMaxGroupedTextFieldDecoration(
              context,
              labelText: l10n.registrationDirectoryId,
              errorText: setup.invalidTenantId
                  ? l10n.registrationInvalidId
                  : null,
            ),
            onChanged: setup.updateTenantId,
            onSubmitted: (_) {
              if (setup.canConnect) connect();
            },
          ),
        ),
    ],
  );

  Widget _error(String message, Key key) => Text(
    message,
    key: key,
    style: Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.error),
  );

  List<Widget> _guide(AppLocalizations l10n) {
    final steps = l10n.registrationDesktopSteps(
      widget.provider,
      method: wizard.method,
    );
    return [
      for (var i = 0; i < steps.length; i++) ...[
        if (i > 0) const SizedBox(height: BusyMaxSpacing.lg),
        if (steps[i].alternative && (i == 0 || !steps[i - 1].alternative)) ...[
          Semantics(
            header: true,
            child: Text(
              l10n.registrationGoogleAlternativeConfigurations,
              style: Theme.of(context).textTheme.titleLarge,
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
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: BusyMaxSpacing.sm),
        Text(steps[i].body),
        if (steps[i].values case final values?)
          BusyMaxGroupedList(
            filled: true,
            children: [
              if (steps[i].copyAll)
                YaruListTile.square(
                  title: Text(steps[i].valuesLabel!),
                  trailing: BusyMaxPushButton.standard(
                    key: const ValueKey('registration-copy-all'),
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: values)),
                    child: Text(l10n.registrationCopyAll),
                  ),
                ),
              for (final value in values.split('\n'))
                YaruListTile.square(
                  title: steps[i].copyAll
                      ? SelectableText(value)
                      : Text(steps[i].valuesLabel!),
                  subtitle: steps[i].copyAll ? null : SelectableText(value),
                  trailing: BusyMaxHeaderIconButton(
                    tooltip: l10n.registrationCopy,
                    icon: const Icon(YaruIcons.copy),
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: value)),
                  ),
                ),
            ],
          ),
        if (wizard.failedStep == i) ...[
          const SizedBox(height: BusyMaxSpacing.sm),
          KeyedSubtree(
            key: linkErrorAnchor,
            child: _error(
              l10n.registrationLinkFailed,
              const ValueKey('registration-link-error'),
            ),
          ),
        ],
        if (steps[i].link case final url?) ...[
          const SizedBox(height: BusyMaxSpacing.sm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: BusyMaxPushButton.standard(
              onPressed: wizard.launching ? null : () => openLink(url, i),
              child: Text(steps[i].linkLabel!),
            ),
          ),
        ],
        if (wizard.failedStep == i && steps[i].link != null)
          YaruListTile.square(
            title: SelectableText(steps[i].link!),
            trailing: BusyMaxHeaderIconButton(
              tooltip: l10n.registrationCopy,
              icon: const Icon(YaruIcons.copy),
              onPressed: () =>
                  Clipboard.setData(ClipboardData(text: steps[i].link!)),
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
