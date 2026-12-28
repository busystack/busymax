import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/cloud_client_providers.dart';
import '../../../app/providers/dav_providers.dart';
import '../../../app/providers/runtime_providers.dart';
import '../../../calendar_providers/calendar_sync_dto.dart';
import '../../../dav/nextcloud/nextcloud_scheduling_service.dart';
import '../../../providers/busy_provider.dart';
import '../domain/event_editor_draft.dart';
import 'guest_availability.dart';

typedef GuestAvailability = ({
  List<NextcloudFreeBusyResult> nextcloud,
  Map<String, FreeBusyCalendarResultDto> cloud,
});

/// Desktop cloud dialogs use the draft account. Android also routes
/// Nextcloud requests through the selected scheduling collection.
AutoDisposeFutureProvider<GuestAvailability> guestAvailabilityFor(
  EventEditorDraft draft, {
  String? accountId,
  BusyProvider? provider,
  String? collectionId,
  String? calendarTimeZone,
}) => _guestAvailability((
  draft: draft,
  accountId: accountId ?? draft.accountId,
  provider: provider,
  collectionId: collectionId,
  calendarTimeZone: calendarTimeZone,
));

typedef _Request = ({
  EventEditorDraft draft,
  String accountId,
  BusyProvider? provider,
  String? collectionId,
  String? calendarTimeZone,
});

// A changed draft or account gets its own request. Disposing or refreshing
// the provider detaches outstanding work from the current dialog.
final _guestAvailability = FutureProvider.autoDispose
    .family<GuestAvailability, _Request>((ref, request) async {
      switch (request.provider) {
        case BusyProvider.nextcloud:
          final collectionId = request.collectionId;
          if (collectionId == null) throw StateError('Missing collection');
          final nextcloud = await ref
              .watch(nextcloudSchedulingServiceProvider(request.accountId))
              .freeBusyForDraft(
                collectionId: collectionId,
                draft: request.draft,
                fallbackTimeZone: ref.watch(localTimeZoneProvider),
              );
          return (
            nextcloud: nextcloud,
            cloud: const <String, FreeBusyCalendarResultDto>{},
          );
        case null:
        case BusyProvider.google:
        case BusyProvider.microsoft:
          final cloud = await loadCloudGuestAvailability(
            client: ref.watch(
              calendarRemoteApiClientForAccountProvider(request.accountId),
            ),
            draft: request.draft,
            calendarTimeZone: request.calendarTimeZone,
          );
          return (nextcloud: const <NextcloudFreeBusyResult>[], cloud: cloud);
        default:
          throw StateError('Availability is unsupported');
      }
    });
