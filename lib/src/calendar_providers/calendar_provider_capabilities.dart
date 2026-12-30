import '../providers/busy_provider.dart';

/// Match the native ownership check. Android can lose the other expanded
/// instances when an exception is written before the adapter links a series.
bool deviceEventAllowsMutation(
  Object? raw, {
  bool delete = false,
  bool singleOccurrence = false,
}) {
  final event = raw is Map ? raw['event'] : null;
  if (event is! Map) return false;
  bool present(String key) => event[key]?.toString().trim().isNotEmpty == true;
  if (event['original_id'] != null) {
    if (!present('original_sync_id')) return false;
  } else if (singleOccurrence && (!present('rrule') || !present('_sync_id'))) {
    return false;
  }
  return event['isOrganizer'] == 1 ||
      !delete && event['guestsCanModify'] == 1 ||
      event['organizer'] == null;
}

const microsoftPersonalTenantId = '9188040d-6c67-4c5b-b112-36a304b66dad';

enum MicrosoftAvailabilityAccountType { workSchool, personal, unknown }

MicrosoftAvailabilityAccountType microsoftAvailabilityAccountType(
  String? tenantId,
) {
  final normalized = tenantId?.trim().toLowerCase();
  if (normalized == null ||
      !RegExp(r'^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$')
          .hasMatch(normalized)) {
    return MicrosoftAvailabilityAccountType.unknown;
  }
  return normalized == microsoftPersonalTenantId
      ? MicrosoftAvailabilityAccountType.personal
      : MicrosoftAvailabilityAccountType.workSchool;
}

class CalendarProviderCapabilities {
  const CalendarProviderCapabilities({
    required this.supportsCreateCalendar,
    required this.supportsDeleteCalendar,
    required this.supportsCalendarColor,
    required this.supportsEventColor,
    required this.supportsAllDayEvents,
    required this.supportsTimedEvents,
    required this.supportsRecurringEvents,
    required this.supportsEventReminders,
    required this.supportsAttendees,
    required this.supportsConferenceData,
    required this.supportsAttachments,
    required this.supportsFreeBusy,
    required this.supportsCalendarDelta,
    required this.supportsEventDelta,
  });

  final bool supportsCreateCalendar;
  final bool supportsDeleteCalendar;
  final bool supportsCalendarColor;
  final bool supportsEventColor;
  final bool supportsAllDayEvents;
  final bool supportsTimedEvents;
  final bool supportsRecurringEvents;
  final bool supportsEventReminders;
  final bool supportsAttendees;
  final bool supportsConferenceData;
  final bool supportsAttachments;
  final bool supportsFreeBusy;
  final bool supportsCalendarDelta;
  final bool supportsEventDelta;
}

class CalendarManagementCapabilities {
  const CalendarManagementCapabilities({
    required this.supportsCreate,
    required this.supportsRename,
    required this.supportsDelete,
    required this.supportsColor,
    this.supportsNativeExport = false,
  });

  final bool supportsCreate;
  final bool supportsRename;
  final bool supportsDelete;
  final bool supportsColor;
  final bool supportsNativeExport;
}

const googleCalendarProviderCapabilities = CalendarProviderCapabilities(
  supportsCreateCalendar: true,
  supportsDeleteCalendar: true,
  supportsCalendarColor: true,
  supportsEventColor: true,
  supportsAllDayEvents: true,
  supportsTimedEvents: true,
  supportsRecurringEvents: true,
  supportsEventReminders: true,
  supportsAttendees: true,
  supportsConferenceData: true,
  supportsAttachments: true,
  supportsFreeBusy: true,
  supportsCalendarDelta: true,
  supportsEventDelta: true,
);

const microsoftCalendarProviderCapabilities = CalendarProviderCapabilities(
  supportsCreateCalendar: true,
  supportsDeleteCalendar: true,
  supportsCalendarColor: true,
  supportsEventColor: true,
  supportsAllDayEvents: true,
  supportsTimedEvents: true,
  supportsRecurringEvents: true,
  supportsEventReminders: true,
  supportsAttendees: true,
  supportsConferenceData: true,
  supportsAttachments: false,
  supportsFreeBusy: false,
  supportsCalendarDelta: false,
  supportsEventDelta: true,
);

CalendarManagementCapabilities calendarManagementCapabilities(
  BusyProvider provider,
) {
  if (provider == BusyProvider.nextcloud || provider == BusyProvider.caldav) {
    return const CalendarManagementCapabilities(
      supportsCreate: true,
      supportsRename: true,
      supportsDelete: true,
      supportsColor: true,
      supportsNativeExport: true,
    );
  }
  final cloudCapabilities = switch (provider) {
    BusyProvider.google => googleCalendarProviderCapabilities,
    BusyProvider.microsoft => microsoftCalendarProviderCapabilities,
    BusyProvider.appleICloud ||
    BusyProvider.nextcloud ||
    BusyProvider.caldav ||
    BusyProvider.deviceCalendars ||
    BusyProvider.webCal => null,
  };
  return CalendarManagementCapabilities(
    supportsCreate: cloudCapabilities?.supportsCreateCalendar ?? false,
    supportsRename: cloudCapabilities != null,
    supportsDelete: cloudCapabilities?.supportsDeleteCalendar ?? false,
    supportsColor: cloudCapabilities?.supportsCalendarColor ?? false,
  );
}
