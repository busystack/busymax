import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_bootstrap.dart';
import '../../features/accounts/data/accounts_repository.dart';
import '../../l10n/l10n.dart';
import '../../l10n/registration_description.dart';
import '../../providers/busy_provider.dart';

class AndroidRegistrationCard extends ConsumerWidget {
  const AndroidRegistrationCard({
    super.key,
    required this.account,
    required this.onMigrate,
  });
  final AccountEntity account;
  final VoidCallback onMigrate;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref
        .watch(registrationSummariesProvider)
        .valueOrNull?[account.id];
    if (summary == null) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Text(l10n.registrationDescription(summary)),
            if (summary.showRetirementNotice) ...[
              Text(
                l10n.registrationRetirementNotice(
                  account.provider.displayName,
                  l10n.registrationMicrosoftApp,
                ),
              ),
              Text(l10n.registrationContinue),
            ],
            if (account.provider == BusyProvider.microsoft)
              TextButton(
                onPressed: onMigrate,
                child: Text(
                  summary.showRetirementNotice
                      ? l10n.registrationMigrate
                      : l10n.registrationReplace,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class AndroidAppleCredentialsDialog extends StatefulWidget {
  const AndroidAppleCredentialsDialog({super.key, this.fixedEmail});

  final String? fixedEmail;

  @override
  State<AndroidAppleCredentialsDialog> createState() =>
      _AndroidAppleCredentialsDialogState();
}

class _AndroidAppleCredentialsDialogState
    extends State<AndroidAppleCredentialsDialog> {
  late final TextEditingController _email = TextEditingController(
    text: widget.fixedEmail,
  );
  final TextEditingController _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.l10n.connectAppleICloudTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _email,
            enabled: widget.fixedEmail == null,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: context.l10n.appleAccountEmail,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: InputDecoration(
              labelText: context.l10n.appleAppSpecificPassword,
              helperText: context.l10n.appleAppSpecificPasswordHelp,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: _email.text.trim().isEmpty || _password.text.trim().isEmpty
              ? null
              : () => Navigator.pop(context, (
                  _email.text.trim(),
                  _password.text.trim(),
                )),
          child: Text(context.l10n.connectAccountAction),
        ),
      ],
    );
  }
}
