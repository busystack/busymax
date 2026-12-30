import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/logging/redacting_logger.dart';
import '../../dav/nextcloud/nextcloud_scheduling_service.dart';
import '../../features/calendar/application/guest_availability_provider.dart';
import '../../features/calendar/domain/event_editor_draft.dart';
import '../../l10n/l10n.dart';
import '../../l10n/time_format_scope.dart';
import '../../providers/busy_provider.dart';

Future<void> showAndroidGuestAvailabilityDialog(
  BuildContext context, {
  required String accountId,
  required BusyProvider provider,
  required EventEditorDraft draft,
  String? calendarTimeZone,
  String? collectionId,
}) => showDialog<void>(
  context: context,
  builder: (_) => AndroidGuestAvailabilityDialog(
    accountId: accountId,
    provider: provider,
    collectionId: collectionId,
    draft: draft,
    calendarTimeZone: calendarTimeZone,
  ),
);

class AndroidGuestAvailabilityDialog extends ConsumerWidget {
  const AndroidGuestAvailabilityDialog({
    super.key,
    required this.accountId,
    required this.provider,
    required this.draft,
    this.calendarTimeZone,
    this.collectionId,
  });

  final String accountId;
  final BusyProvider provider;
  final String? collectionId;
  final EventEditorDraft draft;
  final String? calendarTimeZone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (provider == BusyProvider.google ||
        provider == BusyProvider.deviceCalendars) {
      return const SizedBox.shrink();
    }
    final request = guestAvailabilityFor(
      draft,
      accountId: accountId,
      provider: provider,
      collectionId: collectionId,
      calendarTimeZone: calendarTimeZone,
    );
    final state = ref.watch(request);
    final error = state.isLoading ? null : state.error;
    final date = DateFormat.yMMMd(Localizations.localeOf(context).toString());
    String interval(DateTime start, DateTime end) =>
        '${formatClockDateTime(context, start.toLocal(), date.format(start.toLocal()))} – '
        '${formatClockDateTime(context, end.toLocal(), date.format(end.toLocal()))}';
    return AlertDialog(
      key: const ValueKey('android-guest-availability-dialog'),
      title: Text(context.l10n.nextcloudGuestAvailability),
      content: SizedBox(
        width: 520,
        height: (MediaQuery.sizeOf(context).height * .55).clamp(180, 520),
        child: state.isLoading
            ? const Center(child: CircularProgressIndicator())
            : error != null
            ? SingleChildScrollView(child: Text(redactForLog(error)))
            : ListView(
                children: [
                  for (final result in state.requireValue.nextcloud)
                    _AvailabilityEntry(
                      recipient: result.recipient.replaceFirst(
                        RegExp(r'^mailto:', caseSensitive: false),
                        '',
                      ),
                      free:
                          result.availability !=
                              NextcloudAvailability.unknown &&
                          result.intervals.isEmpty,
                      unknown:
                          result.availability == NextcloudAvailability.unknown,
                      intervals: [
                        for (final value in result.intervals)
                          interval(value.startUtc, value.endUtc),
                      ],
                    ),
                  for (final entry in state.requireValue.cloud.entries)
                    _AvailabilityEntry(
                      recipient: entry.key,
                      free:
                          entry.value.succeeded &&
                          entry.value.busySlots.isEmpty,
                      unknown: !entry.value.succeeded,
                      intervals: [
                        for (final value in entry.value.busySlots)
                          interval(value.start, value.end),
                      ],
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: state.isLoading ? null : () => ref.invalidate(request),
          child: Text(context.l10n.refresh),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.close),
        ),
      ],
    );
  }
}

class _AvailabilityEntry extends StatelessWidget {
  const _AvailabilityEntry({
    required this.recipient,
    required this.free,
    required this.unknown,
    required this.intervals,
  });

  final String recipient;
  final bool free;
  final bool unknown;
  final List<String> intervals;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(
          recipient,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Text(
          unknown
              ? context.l10n.nextcloudAvailabilityUnknown
              : free
              ? context.l10n.nextcloudAvailabilityFree
              : context.l10n.nextcloudAvailabilityBusy,
        ),
        for (final value in intervals) SelectableText(value),
      ],
    ),
  );
}
