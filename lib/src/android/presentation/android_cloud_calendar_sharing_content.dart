import 'dart:async';

import 'package:busymax/src/features/calendar/presentation/calendar_sharing_view.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/calendar/data/cloud_calendar_sharing_service.dart';
import '../../features/calendar/presentation/cloud_calendar_sharing_labels.dart';
import '../../l10n/l10n.dart';

/// Provider-specific permission management, hosted by the Linux and Android
/// native dialog shells. It never edits local sharing state on API failure.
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
          DropdownButtonFormField<String>(
            key: const Key('calendar-sharing-source'),
            initialValue: service?.source.id,
            items: [
              for (final source in widget.sources)
                DropdownMenuItem(value: source.id, child: Text(source.summary)),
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
        if (session.busy) const LinearProgressIndicator(),
        if (session.error != null) ...[
          SelectableText('${context.l10n.operationFailed}: ${session.error}'),
          TextButton(
            onPressed: service == null || session.busy
                ? null
                : () => unawaited(session.select(service.source)),
            child: Text(context.l10n.retry),
          ),
        ],
        if (service?.isRateLimited == true)
          Text(context.l10n.sharingRateLimited),
        if (session.snapshot?.outcomeUnknown == true) ...[
          Text(context.l10n.nextcloudOutcomeUnknown),
          TextButton(
            onPressed: session.busy || service == null
                ? null
                : () => unawaited(session.select(service.source)),
            child: Text(context.l10n.retry),
          ),
        ] else if (session.snapshot?.refreshError != null) ...[
          Text(context.l10n.sharingRefreshFailed),
          TextButton(
            onPressed: session.busy || service == null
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
                  ListTile(
                    key: Key('calendar-sharing-grant-${grant.id}'),
                    title: Text(grant.recipient),
                    subtitle: Text(
                      calendarSharingRoleLabel(context.l10n, grant.role),
                    ),
                    trailing: Wrap(
                      spacing: 4,
                      children: [
                        if (grant.canChange)
                          PopupMenuButton<String>(
                            enabled:
                                !session.busy &&
                                service?.isRateLimited != true &&
                                session.snapshot?.refreshError == null &&
                                session.snapshot?.outcomeUnknown != true,
                            tooltip: context.l10n.shareRole,
                            onSelected: (role) => unawaited(
                              _mutate((s) => s.change(grant, role)),
                            ),
                            itemBuilder: (_) => [
                              for (final role in grant.allowedRoles)
                                PopupMenuItem(
                                  value: role,
                                  child: Text(
                                    calendarSharingRoleLabel(
                                      context.l10n,
                                      role,
                                    ),
                                  ),
                                ),
                            ],
                            icon: const Icon(Icons.edit_outlined),
                          ),
                        if (grant.canRevoke)
                          IconButton(
                            tooltip: context.l10n.nextcloudRevokeShare,
                            onPressed:
                                session.busy ||
                                    service?.isRateLimited == true ||
                                    session.snapshot?.refreshError != null ||
                                    session.snapshot?.outcomeUnknown == true
                                ? null
                                : () => unawaited(_confirmRevoke(grant)),
                            icon: const Icon(Icons.person_remove_outlined),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('calendar-sharing-recipient'),
            controller: recipient,
            enabled: !session.busy && session.snapshot?.outcomeUnknown != true,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: context.l10n.shareRecipientEmail,
            ),
          ),
          DropdownButtonFormField<String>(
            key: ValueKey('calendar-sharing-new-role-${service!.source.id}'),
            initialValue: newRole,
            decoration: InputDecoration(labelText: context.l10n.shareRole),
            items: [
              for (final role in service.newGrantRoles)
                DropdownMenuItem(
                  value: role,
                  child: Text(calendarSharingRoleLabel(context.l10n, role)),
                ),
            ],
            onChanged: session.busy || session.snapshot?.outcomeUnknown == true
                ? null
                : (role) => setState(() => newRole = role),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const Key('calendar-sharing-add'),
              onPressed:
                  session.busy ||
                      service.isRateLimited ||
                      newRole == null ||
                      session.snapshot?.refreshError != null ||
                      session.snapshot?.outcomeUnknown == true
                  ? null
                  : () => unawaited(_add()),
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: Text(context.l10n.addCalendarShare),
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.nextcloudRevokeShare),
        content: Text(grant.recipient),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.nextcloudRevokeShare),
          ),
        ],
      ),
    );
    if (confirmed == true &&
        mounted &&
        identical(serviceBeforeConfirmation, session.service)) {
      await _mutate((service) => service.revoke(grant));
    }
  }
}
