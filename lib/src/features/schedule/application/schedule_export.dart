import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/cloud_client_providers.dart';
import '../../../app/providers/repository_providers.dart';
import '../../../app/providers/runtime_providers.dart';
import '../../../providers/busy_provider.dart';
import '../../../schedule/schedule_item.dart';
import 'cloud_calendar_series_export.dart';
import 'schedule_icalendar.dart';

final scheduleExportProvider = Provider((ref) => ScheduleExport(ref));

/// Resolves the authoritative resource before falling back to an occurrence.
/// The caller owns the scope prompt and the platform's save dialog.
final class ScheduleExport {
  const ScheduleExport(this.ref);
  final Ref ref;

  Future<String?> prepare(
    ScheduleItem item, {
    required Future<bool?> Function() chooseSeries,
    bool requireAuthoritative = false,
  }) async {
    if (item is! CalendarScheduleItem && item is! TaskScheduleItem) return null;
    String? rawICalendar;
    if (item is CalendarScheduleItem) {
      final repository = ref.read(calendarRepositoryProvider);
      final detail = await repository.loadEventDetail(item.id);
      final recurring = detail?.hasRecurrenceForExport == true;
      final series =
          recurring &&
              (item.provider != BusyProvider.google ||
                  ref.read(buildConfigProvider).googleSetupAvailable) &&
              canExportAuthoritativeEventSeries(
                provider: item.provider,
                providerEventId: item.providerEventId,
                davCollectionId: detail?.davCollectionId,
              )
          ? await chooseSeries()
          : false;
      if (series == null) return null;
      if (series && item.provider == BusyProvider.google) {
        rawICalendar = await exportGoogleEventSeries(
          client: ref.read(
            googleCalendarApiClientForAccountProvider(item.accountId),
          ),
          calendarId: item.providerCalendarId,
          eventId: item.providerEventId!,
          nowUtc: DateTime.now().toUtc(),
        );
      } else if (series && item.provider == BusyProvider.microsoft) {
        rawICalendar = await exportMicrosoftEventSeries(
          client: ref.read(
            microsoftCalendarApiClientForAccountProvider(item.accountId),
          ),
          calendarId: item.providerCalendarId,
          eventId: item.providerEventId!,
          nowUtc: DateTime.now().toUtc(),
        );
      } else if (series || !recurring || item.provider.isDav) {
        rawICalendar = await repository.nativeEventExport(
          item.id,
          singleOccurrence: recurring && !series,
        );
      }
    }
    if (item is TaskScheduleItem && item.provider.isDav) {
      rawICalendar = await ref
          .read(tasksRepositoryForAccountProvider(item.accountId))
          .nativeTaskExport(item.sourceId, item.id);
    }
    if (requireAuthoritative && rawICalendar == null) {
      throw StateError('The authoritative calendar resource is unavailable.');
    }

    return rawICalendar ??
        scheduleItemToICalendar(item, nowUtc: DateTime.now().toUtc());
  }
}
