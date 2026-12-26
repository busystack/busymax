import 'dart:async';

import 'package:busymax/src/features/calendar/presentation/calendar_sharing_view.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../features/calendar/data/calendar_repository.dart';
import '../../features/calendar/data/cloud_calendar_sharing_service.dart';
import '../../features/calendar/presentation/cloud_calendar_sharing_labels.dart';

Future<void> showWindowsCloudCalendarSharingDialog(
  BuildContext context, {
  required List<CalendarSourceEntity> sources,
  CloudCalendarSharingService Function(CalendarSourceEntity)? serviceFactory,
}) => showDialog<void>(
  context: context,
  builder: (dialogContext) => ContentDialog(
    title: Text(AppLocalizations.of(dialogContext).manageCalendarSharing),
    content: SizedBox(
      width: 540,
      child: SingleChildScrollView(
        child: _WindowsCloudCalendarSharingContent(
          sources: sources,
          serviceFactory: serviceFactory,
        ),
      ),
    ),
    actions: [
      Button(
        onPressed: () => Navigator.pop(dialogContext),
        child: Text(AppLocalizations.of(dialogContext).close),
      ),
    ],
  ),
);

class _WindowsCloudCalendarSharingContent extends CalendarSharingView {
  const _WindowsCloudCalendarSharingContent({
    required super.sources,
    super.serviceFactory,
  });

  @override
  ConsumerState<_WindowsCloudCalendarSharingContent> createState() =>
      _WindowsCloudCalendarSharingContentState();
}

class _WindowsCloudCalendarSharingContentState
    extends CalendarSharingViewState<_WindowsCloudCalendarSharingContent> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final service = session.service;
    final grants = session.snapshot?.grants;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.sources.length > 1)
          ComboBox<String>(
            key: const Key('windows-sharing-source'),
            value: service?.source.id,
            isExpanded: true,
            items: [
              for (final source in widget.sources)
                ComboBoxItem(value: source.id, child: Text(source.summary)),
            ],
            onChanged: session.busy
                ? null
                : (id) {
                    if (id == null) return;
                    unawaited(
                      session.select(
                        widget.sources.firstWhere((e) => e.id == id),
                      ),
                    );
                  },
          ),
        if (session.busy) const ProgressBar(),
        if (session.error != null) ...[
          InfoBar(
            title: Text(l10n.operationFailed),
            content: SelectableText('${session.error}'),
            severity: InfoBarSeverity.error,
          ),
          Button(
            onPressed: service == null || session.busy
                ? null
                : () => unawaited(session.select(service.source)),
            child: Text(l10n.retry),
          ),
        ],
        if (service?.isRateLimited == true)
          InfoBar(
            title: Text(l10n.sharingRateLimited),
            severity: InfoBarSeverity.warning,
          ),
        if (session.snapshot?.outcomeUnknown == true)
          Column(
            children: [
              InfoBar(
                title: Text(l10n.nextcloudOutcomeUnknown),
                severity: InfoBarSeverity.warning,
              ),
              Button(
                onPressed: session.busy || service == null
                    ? null
                    : () => unawaited(session.select(service.source)),
                child: Text(l10n.retry),
              ),
            ],
          )
        else if (session.snapshot?.refreshError != null)
          Column(
            children: [
              InfoBar(
                title: Text(l10n.sharingRefreshFailed),
                severity: InfoBarSeverity.warning,
              ),
              Button(
                onPressed: session.busy || service == null
                    ? null
                    : () => unawaited(session.select(service.source)),
                child: Text(l10n.retry),
              ),
            ],
          ),
        if (grants != null) ...[
          SizedBox(
            height: 230,
            child: ListView(
              children: [
                for (final grant in grants)
                  Padding(
                    key: Key('windows-sharing-grant-${grant.id}'),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(grant.recipient),
                        Text(calendarSharingRoleLabel(l10n, grant.role)),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (grant.canChange)
                              DropDownButton(
                                title: Text(l10n.shareRole),
                                items: [
                                  for (final role in grant.allowedRoles)
                                    MenuFlyoutItem(
                                      text: Text(
                                        calendarSharingRoleLabel(l10n, role),
                                      ),
                                      onPressed:
                                          session.busy ||
                                              service?.isRateLimited == true ||
                                              session.snapshot?.refreshError !=
                                                  null ||
                                              session
                                                      .snapshot
                                                      ?.outcomeUnknown ==
                                                  true
                                          ? null
                                          : () => unawaited(
                                              session.mutate(
                                                (s) => s.change(grant, role),
                                              ),
                                            ),
                                    ),
                                ],
                              ),
                            if (grant.canRevoke)
                              Button(
                                onPressed:
                                    session.busy ||
                                        service?.isRateLimited == true ||
                                        session.snapshot?.refreshError !=
                                            null ||
                                        session.snapshot?.outcomeUnknown == true
                                    ? null
                                    : () => unawaited(_confirmRevoke(grant)),
                                child: Text(l10n.nextcloudRevokeShare),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          InfoLabel(
            label: l10n.shareRecipientEmail,
            child: TextBox(
              key: const Key('windows-sharing-recipient'),
              controller: recipient,
              enabled:
                  !session.busy && session.snapshot?.outcomeUnknown != true,
            ),
          ),
          const SizedBox(height: 8),
          InfoLabel(
            label: l10n.shareRole,
            child: ComboBox<String>(
              key: const Key('windows-sharing-new-role'),
              value: newRole,
              isExpanded: true,
              items: [
                for (final role in service!.newGrantRoles)
                  ComboBoxItem(
                    value: role,
                    child: Text(calendarSharingRoleLabel(l10n, role)),
                  ),
              ],
              onChanged:
                  session.busy || session.snapshot?.outcomeUnknown == true
                  ? null
                  : (value) => setState(() => newRole = value),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: Button(
              key: const Key('windows-sharing-add'),
              onPressed:
                  session.busy ||
                      service.isRateLimited ||
                      newRole == null ||
                      session.snapshot?.refreshError != null ||
                      session.snapshot?.outcomeUnknown == true
                  ? null
                  : () => unawaited(_add()),
              child: Text(l10n.addCalendarShare),
            ),
          ),
        ],
        if (service == null && widget.sources.isEmpty)
          Text(l10n.sharingPermissionUnavailable),
      ],
    );
  }

  Future<void> _add() async {
    final role = newRole;
    if (role == null) return;
    final result = await session.mutate(
      (service) => service.add(recipient: recipient.text, role: role),
    );
    if (mounted && result != null && !result.outcomeUnknown) recipient.clear();
  }

  Future<void> _confirmRevoke(CloudCalendarShareGrant grant) async {
    final l10n = AppLocalizations.of(context);
    final serviceBeforeConfirmation = session.service;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => ContentDialog(
        title: Text(l10n.nextcloudRevokeShare),
        content: Text(grant.recipient),
        actions: [
          Button(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.nextcloudRevokeShare),
          ),
        ],
      ),
    );
    if (confirmed == true &&
        mounted &&
        identical(serviceBeforeConfirmation, session.service)) {
      await session.mutate((service) => service.revoke(grant));
    }
  }
}
