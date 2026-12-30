import 'package:busymax/src/providers/busy_provider.dart';

import '../dav/ical/ical_recurrence.dart';
import '../db/app_database.dart' show DavJournalEntry;
import '../features/calendar/domain/event_timing_policy.dart';
import '../features/tasks/domain/task_checklist_item.dart';
import '../features/tasks/domain/task_source_links.dart';
import '../features/maps/domain/geographic_point.dart';
import '../journal/journal_subscription_repository.dart';
import 'event_attachment_link.dart';

enum ScheduleItemKind { calendarEvent, task, journal, localReminder }

class ScheduleItemCapabilities {
  const ScheduleItemCapabilities({
    required this.canEdit,
    required this.canDelete,
  });

  static const editable = ScheduleItemCapabilities(
    canEdit: true,
    canDelete: true,
  );
  static const readOnly = ScheduleItemCapabilities(
    canEdit: false,
    canDelete: false,
  );

  final bool canEdit;
  final bool canDelete;
}

sealed class ScheduleItem {
  String get id;
  String get accountId;
  BusyProvider get provider;
  String get sourceId;
  String get title;
  String? get sourceName;
  String? get accountDisplayName;
  String? get accountEmail;
  DateTime? get start;
  DateTime? get end;
  bool get allDay;
  List<String> get categories;
  ScheduleItemKind get kind;
  ScheduleItemCapabilities get capabilities;
}

class JournalScheduleItem implements ScheduleItem {
  const JournalScheduleItem({
    required this.id,
    required this.accountId,
    required this.provider,
    required this.sourceId,
    required this.title,
    required this.start,
    required this.allDay,
    required this.searchText,
    this.entry,
    this.subscription,
    this.occurrence,
    this.sourceName,
    this.accountDisplayName,
    this.accountEmail,
    this.colorHex,
    this.recurring = false,
    this.hasEditorDraft = false,
    this.capabilities = ScheduleItemCapabilities.readOnly,
  });

  @override
  final String id, accountId, sourceId, title;
  @override
  final BusyProvider provider;
  @override
  final DateTime? start;
  @override
  final bool allDay;
  @override
  final String? sourceName, accountDisplayName, accountEmail;
  @override
  final ScheduleItemCapabilities capabilities;
  final String searchText;
  final String? colorHex;
  final bool recurring;
  final bool hasEditorDraft;
  final DavJournalEntry? entry;
  final JournalSubscriptionEntry? subscription;
  final IcalOccurrence? occurrence;

  @override
  DateTime? get end => null;
  @override
  List<String> get categories => const [];
  @override
  ScheduleItemKind get kind => ScheduleItemKind.journal;
}

class CalendarScheduleItem implements ScheduleItem {
  const CalendarScheduleItem({
    required this.id,
    required this.accountId,
    required this.provider,
    required this.sourceId,
    required this.providerCalendarId,
    this.providerEventId,
    required this.title,
    required this.allDay,
    this.start,
    this.providerRecurringEventId,
    this.eventType,
    this.googleStatusProperties = const {},
    this.timingBaseline,
    this.end,
    this.location,
    this.locationPoint,
    this.description,
    this.descriptionContentType,
    this.descriptionHtml,
    this.attendees = const [],
    this.organizer,
    this.joinMeetingUrl,
    this.eventLinkUrl,
    this.attachmentLinks = const [],
    this.attachmentsLoaded = false,
    this.attachmentsMayExist = false,
    this.hasDavResource = false,
    this.startTimeZone,
    this.endTimeZone,
    this.isOrganizer,
    this.guestsCanModify,
    this.locked = false,
    this.currentUserResponse,
    this.canSendReply = false,
    this.implicitScheduling = false,
    this.timingEditable = true,
    this.isFederated = false,
    this.colorHex,
    this.categories = const [],
    this.reminderMinutesBeforeStart = const [],
    this.sourceName,
    this.accountDisplayName,
    this.accountEmail,
    this.capabilities = ScheduleItemCapabilities.editable,
  });

  @override
  final String id;
  @override
  final String accountId;
  @override
  final BusyProvider provider;
  @override
  final String sourceId;
  final String providerCalendarId;
  final String? providerEventId;
  final String? providerRecurringEventId;
  final String? eventType;
  final Map<String, Object?> googleStatusProperties;
  final EventTimingBaseline? timingBaseline;

  bool get canReschedule =>
      timingEditable &&
      // Device series need the editor's linked-occurrence and anchor checks.
      (provider != BusyProvider.deviceCalendars ||
          providerRecurringEventId == null) &&
      start != null &&
      end != null &&
      end!.isAfter(start!) &&
      canEditEventTiming(
        provider: provider,
        canEdit: capabilities.canEdit,
        isOrganizer: provider == BusyProvider.nextcloud && attendees.isEmpty
            ? null
            : isOrganizer,
        locked: locked,
        guestsCanModify: guestsCanModify,
        isFederated: isFederated,
      );
  @override
  final String title;
  @override
  final DateTime? start;
  @override
  final DateTime? end;
  @override
  final bool allDay;
  final String? location;
  final GeographicPoint? locationPoint;
  final String? description;
  final String? descriptionContentType;
  final String? descriptionHtml;
  final List<Map<String, Object?>> attendees;
  final Map<String, Object?>? organizer;
  final String? joinMeetingUrl;
  final String? eventLinkUrl;
  final List<EventAttachmentLink> attachmentLinks;
  final bool attachmentsLoaded;
  final bool attachmentsMayExist;
  final bool hasDavResource;
  final String? startTimeZone;
  final String? endTimeZone;
  final bool implicitScheduling;
  bool get mayNotifyParticipants =>
      provider == BusyProvider.caldav &&
      implicitScheduling &&
      attendees.isNotEmpty;
  final bool? isOrganizer;
  final bool? guestsCanModify;
  final bool locked;
  final String? currentUserResponse;
  final String? colorHex;
  @override
  final List<String> categories;
  final List<int> reminderMinutesBeforeStart;
  @override
  final String? sourceName;
  @override
  final String? accountDisplayName;
  @override
  final String? accountEmail;
  @override
  final ScheduleItemCapabilities capabilities;

  bool get canRespondToInvitation {
    return isOrganizer == false &&
        currentUserResponse != null &&
        (provider == BusyProvider.google ||
            provider == BusyProvider.microsoft ||
            (usesDavScheduling && canSendReply));
  }

  final bool canSendReply;
  final bool timingEditable;
  final bool isFederated;

  bool get usesDavScheduling =>
      provider == BusyProvider.nextcloud ||
      (provider == BusyProvider.caldav && implicitScheduling);
  bool get isDavScheduledMeeting =>
      usesDavScheduling && !isFederated && attendees.isNotEmpty;
  bool get isDavSchedulingAttendee =>
      isDavScheduledMeeting && isOrganizer == false;

  @override
  ScheduleItemKind get kind => ScheduleItemKind.calendarEvent;
}

class TaskScheduleItem implements ScheduleItem {
  const TaskScheduleItem({
    required this.id,
    required this.accountId,
    required this.provider,
    required this.sourceId,
    required this.title,
    required this.completed,
    this.status,
    this.position,
    this.sortOrder,
    this.occurrenceKey,
    required this.allDay,
    this.start,
    this.due,
    this.end,
    this.notes,
    this.isAssigned = false,
    this.originalTaskUrl,
    this.taskUrl,
    this.hasDavResource = false,
    this.sourceLinks = const [],
    this.location,
    this.locationPoint,
    this.categories = const [],
    this.reminder,
    this.parentId,
    this.parentTitle,
    this.hierarchyDepth = 0,
    this.hasSubtasks = false,
    this.checklistItems = const [],
    this.sourceName,
    this.accountDisplayName,
    this.accountEmail,
    this.capabilities = ScheduleItemCapabilities.editable,
  });

  @override
  final String id;
  @override
  final String accountId;
  @override
  final BusyProvider provider;
  @override
  final String sourceId;
  @override
  final String title;
  @override
  final DateTime? start;
  @override
  final DateTime? end;
  @override
  final bool allDay;
  final bool completed;
  final String? status;
  final String? position;
  final int? sortOrder;
  final String? occurrenceKey;
  bool get cancelled => status?.toLowerCase() == 'cancelled';
  bool get actionable => !completed && !cancelled;
  final bool isAssigned;
  final String? originalTaskUrl;
  final String? taskUrl;
  final bool hasDavResource;
  final List<TaskSourceLink> sourceLinks;

  List<TaskSourceLink> get availableSourceLinks => sourceLinks.isNotEmpty
      ? sourceLinks
      : originalTaskUrl == null
      ? const []
      : [TaskSourceLink(url: originalTaskUrl!)];

  /// Actual provider due value, independent of the scheduling start.
  final DateTime? due;
  final String? notes;
  final String? location;
  final GeographicPoint? locationPoint;
  @override
  final List<String> categories;
  final DateTime? reminder;
  final String? parentId;
  final String? parentTitle;
  final int hierarchyDepth;
  final bool hasSubtasks;
  final List<TaskChecklistItemEntity> checklistItems;
  @override
  final String? sourceName;
  @override
  final String? accountDisplayName;
  @override
  final String? accountEmail;
  @override
  final ScheduleItemCapabilities capabilities;

  @override
  ScheduleItemKind get kind => ScheduleItemKind.task;
}
