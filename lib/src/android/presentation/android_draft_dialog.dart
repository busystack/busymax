import 'package:busymax/src/ui/common/flutter_material.dart';

import '../../features/recurrence/domain/recurrence_rule.dart';
import '../../features/recurrence/presentation/recurrence_summary.dart';
import '../../l10n/l10n.dart';

class AndroidDraftReadFailure extends StatelessWidget {
  const AndroidDraftReadFailure({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(leading: const CloseButton()),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.l10n.oauthSecureStorageUnavailable),
            TextButton(onPressed: onRetry, child: Text(context.l10n.retry)),
          ],
        ),
      ),
    ),
  );
}

Future<bool> confirmAndroidDraftDiscard(
  BuildContext context, {
  String? message,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.discardChanges),
        content: message == null ? null : Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.l10n.discardChangesAction),
          ),
        ],
      ),
    ) ??
    false;

Future<bool?> showAndroidDraftRecoveryDialog(
  BuildContext context, {
  String? message,
}) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (dialogContext) => AlertDialog(
    title: Text(context.l10n.discardChanges),
    content: message == null ? null : Text(message),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(dialogContext, false),
        child: Text(context.l10n.discardChangesAction),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(dialogContext, true),
        child: Text(context.l10n.nextcloudRestore),
      ),
    ],
  ),
);

/// A retained draft is never bound to the live editor until its destination
/// and baseline can be verified. Users can still copy their work.
class AndroidEventDraftPreview extends StatelessWidget {
  const AndroidEventDraftPreview({
    super.key,
    required this.draft,
    required this.onDiscard,
  });

  final Map<String, Object?> draft;
  final VoidCallback? onDiscard;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
    String? date(String field) {
      final value = DateTime.tryParse(draft[field]?.toString() ?? '');
      if (value == null) return null;
      return [
        material.formatMediumDate(value),
        if (draft['allDay'] != true) ...[
          TimeOfDay.fromDateTime(value).format(context),
          if (draft['${field}TimeZone'] case final String zone) zone,
        ],
      ].join(' ');
    }

    final start = DateTime.tryParse(draft['start']?.toString() ?? '');
    final fields = [
      (l10n.title, draft['title']),
      (l10n.startDateTime, date('start')),
      (l10n.endDateTime, date('end')),
      if (draft['deviceSubmission'] != null) ...[
        if (draft['reminderMinutes'] case final int minutes)
          (
            l10n.reminder,
            switch (minutes) {
              < 0 => l10n.noReminders,
              0 => l10n.reminderAtStart,
              _ => l10n.reminderMinutesBefore(minutes),
            },
          ),
        if (draft['recurrenceRule'] case final String rule when start != null)
          (
            l10n.repeat,
            recurrenceRuleSummary(
              context,
              RecurrenceRule.fromJson(rule, baseDate: start),
            ),
          ),
      ],
      (l10n.location, draft['location']),
      (l10n.description, draft['description']),
      (l10n.taskUrl, draft['url']),
      (l10n.guests, draft['guests']),
      (
        l10n.categories,
        switch (draft['categories']) {
          final List names => names.join('\n'),
          final value => value,
        },
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: Text(l10n.journalDraftSaved),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(l10n.nextcloudConflict),
          for (final (label, value) in fields)
            if (value is String && value.isNotEmpty)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(label),
                subtitle: SelectableText(value),
              ),
          OutlinedButton(
            onPressed: onDiscard,
            child: Text(l10n.discardChangesAction),
          ),
        ],
      ),
    );
  }
}
