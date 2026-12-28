import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../calendar_providers/calendar_sync_dto.dart';
import '../../core/logging/redacting_logger.dart';
import '../../features/calendar/application/guest_availability_provider.dart';
import '../../features/calendar/domain/event_editor_draft.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../l10n/time_format_scope.dart';

Future<void> showWindowsCloudAvailabilityDialog(
  BuildContext context, {
  required EventEditorDraft draft,
  String? calendarTimeZone,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _WindowsCloudAvailabilityDialog(
    draft: draft,
    calendarTimeZone: calendarTimeZone,
  ),
);

class _WindowsCloudAvailabilityDialog extends ConsumerWidget {
  const _WindowsCloudAvailabilityDialog({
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
    final l10n = AppLocalizations.of(context);
    final date = DateFormat.yMMMd(Localizations.localeOf(context).toString());
    String interval(BusySlotDto slot) =>
        '${formatClockDateTime(context, slot.start.toLocal(), date.format(slot.start.toLocal()))} – '
        '${formatClockDateTime(context, slot.end.toLocal(), date.format(slot.end.toLocal()))}';
    return ContentDialog(
      key: const ValueKey('windows-cloud-availability-dialog'),
      title: Text(l10n.nextcloudGuestAvailability),
      content: SizedBox(
        width: 560,
        height: 400,
        child: state.isLoading
            ? const Center(child: ProgressRing())
            : error != null
            ? Text(redactForLog(error))
            : ListView(
                children: [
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
                          if (result.errors.isNotEmpty)
                            Text(result.errors.join(' · ')),
                        ],
                      ),
                    ),
                ],
              ),
      ),
      actions: [
        Button(
          onPressed: state.isLoading ? null : () => ref.invalidate(request),
          child: Text(l10n.refresh),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.close),
        ),
      ],
    );
  }
}
