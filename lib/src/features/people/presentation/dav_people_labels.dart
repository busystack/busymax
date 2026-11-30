import '../../../../l10n/generated/app_localizations.dart';

String davAttendeeRoleLabel(AppLocalizations l10n, String role) =>
    switch (role.toUpperCase()) {
      'CHAIR' => l10n.attendeeChair,
      'REQ-PARTICIPANT' => l10n.attendeeRequired,
      'OPT-PARTICIPANT' => l10n.attendeeOptional,
      'NON-PARTICIPANT' => l10n.attendeeNonParticipant,
      _ => role,
    };

String davAttendeeStatusLabel(AppLocalizations l10n, String status) =>
    switch (status.toUpperCase()) {
      'NEEDS-ACTION' => l10n.taskStatusNeedsAction,
      'ACCEPTED' => l10n.responseAccepted,
      'TENTATIVE' => l10n.tentativeInvitation,
      'DECLINED' => l10n.responseDeclined,
      'IN-PROCESS' => l10n.taskStatusInProcess,
      'COMPLETED' => l10n.taskStatusCompleted,
      _ => status,
    };
