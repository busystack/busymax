import 'dart:async';

import 'package:busymax/src/features/calendar/presentation/calendar_sharing_view.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaru/yaru.dart';

import '../../../app/busymax_design.dart';
import '../../../app/busymax_dialogs.dart';
import '../../../l10n/l10n.dart';
import '../data/cloud_calendar_sharing_service.dart';
import 'cloud_calendar_sharing_labels.dart';

/// Ubuntu-native permission management. Android and Windows provide their own
/// platform presentations over the same provider-specific service.
class CloudCalendarSharingContent extends CalendarSharingView {
  const CloudCalendarSharingContent({
    super.key,
    required super.sources,
    super.serviceFactory,
  });

  @override
  ConsumerState<CloudCalendarSharingContent> createState() =>
      _CloudCalendarSharingContentState();
}

class _CloudCalendarSharingContentState
    extends CalendarSharingViewState<CloudCalendarSharingContent> {
  Future<CloudCalendarShareSnapshot?> _mutate(
    Future<CloudCalendarShareSnapshot> Function(CloudCalendarSharingService)
    action,
  ) async {
    final result = await session.mutate(action);
    if (!mounted || result == null) return null;
    final warning = result.outcomeUnknown
        ? context.l10n.nextcloudOutcomeUnknown
        : result.refreshError != null
        ? context.l10n.sharingRefreshFailed
        : null;
    if (warning != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(warning)));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final service = session.service;
    final grants = session.snapshot?.grants;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.sources.length > 1)
          BusyMaxMenuButton<String>(
            key: const Key('calendar-sharing-source'),
            tooltip:
                service?.source.summary ?? context.l10n.manageCalendarSharing,
            entries: [
              for (final source in widget.sources)
                BusyMaxMenuEntry(
                  value: source.id,
                  label: source.summary,
                  role: BusyMaxMenuEntryRole.radio,
                  selected: source.id == service?.source.id,
                ),
            ],
            onSelected: (id) => unawaited(
              session.select(
                widget.sources.firstWhere((source) => source.id == id),
              ),
            ),
            enabled: !session.busy,
          ),
        if (session.busy) const YaruCircularProgressIndicator(),
        if (session.error != null) ...[
          SelectableText('${context.l10n.operationFailed}: ${session.error}'),
          if (service != null)
            BusyMaxPushButton.standard(
              onPressed: session.busy
                  ? null
                  : () => unawaited(session.select(service.source)),
              child: Text(context.l10n.retry),
            ),
        ],
        if (service?.isRateLimited == true)
          Text(context.l10n.sharingRateLimited),
        if (session.snapshot?.outcomeUnknown == true) ...[
          Text(context.l10n.nextcloudOutcomeUnknown),
          if (service != null)
            BusyMaxPushButton.standard(
              onPressed: session.busy
                  ? null
                  : () => unawaited(session.select(service.source)),
              child: Text(context.l10n.retry),
            ),
        ] else if (session.snapshot?.refreshError != null) ...[
          Text(context.l10n.sharingRefreshFailed),
          if (service != null)
            BusyMaxPushButton.standard(
              onPressed: session.busy
                  ? null
                  : () => unawaited(session.select(service.source)),
              child: Text(context.l10n.retry),
            ),
        ],
        if (grants != null) ...[
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 290),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final grant in grants)
                  YaruListTile.square(
                    key: Key('calendar-sharing-grant-${grant.id}'),
                    title: Text(grant.recipient),
                    subtitle: Text(
                      calendarSharingRoleLabel(context.l10n, grant.role),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (grant.canChange)
                          BusyMaxMenuButton<String>(
                            tooltip: context.l10n.shareRole,
                            icon: const Icon(Icons.edit_outlined),
                            enabled:
                                !session.busy &&
                                service?.isRateLimited != true &&
                                session.snapshot?.refreshError == null &&
                                session.snapshot?.outcomeUnknown != true,
                            entries: [
                              for (final role in grant.allowedRoles)
                                BusyMaxMenuEntry(
                                  value: role,
                                  label: calendarSharingRoleLabel(
                                    context.l10n,
                                    role,
                                  ),
                                ),
                            ],
                            onSelected: (role) => unawaited(
                              _mutate((service) => service.change(grant, role)),
                            ),
                          ),
                        if (grant.canRevoke)
                          BusyMaxPushButton.standard(
                            onPressed:
                                session.busy ||
                                    service?.isRateLimited == true ||
                                    session.snapshot?.refreshError != null ||
                                    session.snapshot?.outcomeUnknown == true
                                ? null
                                : () => unawaited(_confirmRevoke(grant)),
                            child: const Icon(Icons.person_remove_outlined),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          BusyMaxGroupedList(
            filled: true,
            children: [
              YaruListTile.square(
                title: TextField(
                  key: const Key('calendar-sharing-recipient'),
                  controller: recipient,
                  enabled:
                      !session.busy && session.snapshot?.outcomeUnknown != true,
                  keyboardType: TextInputType.emailAddress,
                  decoration: busyMaxGroupedTextFieldDecoration(
                    context,
                    labelText: context.l10n.shareRecipientEmail,
                  ),
                ),
              ),
            ],
          ),
          if (service != null)
            BusyMaxMenuButton<String>(
              key: ValueKey('calendar-sharing-new-role-${service.source.id}'),
              tooltip: newRole == null
                  ? context.l10n.shareRole
                  : calendarSharingRoleLabel(context.l10n, newRole!),
              enabled:
                  !session.busy && session.snapshot?.outcomeUnknown != true,
              entries: [
                for (final role in service.newGrantRoles)
                  BusyMaxMenuEntry(
                    value: role,
                    label: calendarSharingRoleLabel(context.l10n, role),
                    role: BusyMaxMenuEntryRole.radio,
                    selected: role == newRole,
                  ),
              ],
              onSelected: (role) => setState(() => newRole = role),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: BusyMaxPushButton.standard(
              key: const Key('calendar-sharing-add'),
              onPressed:
                  session.busy ||
                      service?.isRateLimited == true ||
                      newRole == null ||
                      session.snapshot?.refreshError != null ||
                      session.snapshot?.outcomeUnknown == true
                  ? null
                  : () => unawaited(_add()),
              child: Text(context.l10n.addCalendarShare),
            ),
          ),
        ],
        if (service == null && widget.sources.isEmpty)
          Text(context.l10n.sharingPermissionUnavailable),
      ],
    );
  }

  Future<void> _add() async {
    final role = newRole;
    if (role == null) return;
    final result = await _mutate(
      (service) => service.add(recipient: recipient.text, role: role),
    );
    if (mounted && result != null && !result.outcomeUnknown) recipient.clear();
  }

  Future<void> _confirmRevoke(CloudCalendarShareGrant grant) async {
    final serviceBeforeConfirmation = session.service;
    final confirmed = await showBusyMaxConfirm(
      context,
      title: context.l10n.nextcloudRevokeShare,
      message: grant.recipient,
      confirmLabel: context.l10n.nextcloudRevokeShare,
      destructive: true,
    );
    if (confirmed &&
        mounted &&
        identical(serviceBeforeConfirmation, session.service)) {
      await _mutate((service) => service.revoke(grant));
    }
  }
}
