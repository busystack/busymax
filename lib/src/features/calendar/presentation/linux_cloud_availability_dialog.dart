import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:yaru/yaru.dart';

import '../../../app/busymax_design.dart';
import '../../../app/busymax_dialogs.dart';
import '../../../calendar_providers/calendar_sync_dto.dart';
import '../../../core/logging/redacting_logger.dart';
import '../../../l10n/l10n.dart';
import '../../../l10n/time_format_scope.dart';
import '../application/guest_availability_provider.dart';
import '../domain/event_editor_draft.dart';

Future<void> showLinuxCloudAvailabilityDialog(
  BuildContext context, {
  required EventEditorDraft draft,
  String? calendarTimeZone,
}) => showBusyMaxModalDialog<void>(
  context,
  barrierDismissible: false,
  builder: (_) => _LinuxCloudAvailabilityDialog(
    draft: draft,
    calendarTimeZone: calendarTimeZone,
  ),
);

class _LinuxCloudAvailabilityDialog extends ConsumerWidget {
  const _LinuxCloudAvailabilityDialog({
    required this.draft,
    this.calendarTimeZone,
  });

  final EventEditorDraft draft;
  final String? calendarTimeZone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final request = guestAvailabilityFor(
      draft,
      calendarTimeZone: calendarTimeZone,
    );
    final state = ref.watch(request);
    final error = state.isLoading ? null : state.error;
    final l10n = context.l10n;
    final date = DateFormat.yMMMd(Localizations.localeOf(context).toString());
    String interval(BusySlotDto slot) =>
        '${formatClockDateTime(context, slot.start.toLocal(), date.format(slot.start.toLocal()))} – '
        '${formatClockDateTime(context, slot.end.toLocal(), date.format(slot.end.toLocal()))}';
    return BusyMaxDialogShell(
      key: const ValueKey('linux-cloud-availability-dialog'),
      title: l10n.nextcloudGuestAvailability,
      maxWidth: 600,
      actions: [
        BusyMaxPushButton.standard(
          onPressed: state.isLoading ? null : () => ref.invalidate(request),
          child: Text(l10n.refresh),
        ),
        BusyMaxPushButton.suggested(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.close),
        ),
      ],
      children: [
        if (state.isLoading)
          const Center(child: YaruCircularProgressIndicator()),
        if (error != null) Text(redactForLog(error)),
        if (!state.isLoading && error == null)
          for (final result in state.requireValue.cloud.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(result.calendarId),
                  Text(
                    !result.succeeded
                        ? l10n.nextcloudAvailabilityUnknown
                        : result.busySlots.isEmpty
                        ? l10n.nextcloudAvailabilityFree
                        : result.busySlots.map(interval).join('\n'),
                  ),
                  if (result.errors.isNotEmpty) Text(result.errors.join(' · ')),
                ],
              ),
            ),
      ],
    );
  }
}
