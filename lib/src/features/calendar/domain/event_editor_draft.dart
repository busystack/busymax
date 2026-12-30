import '../../../dav/ical/ical_attachments.dart';
import '../../../dav/ical/ical_people.dart';
import '../../../dav/ical/ical_document.dart';
import '../../../dav/dav_errors.dart';
import '../../../dav/mutation/dav_mutation_patch.dart';
import '../../../core/time/provider_date_time.dart';
import '../../../calendar_providers/calendar_description.dart';
import '../../maps/domain/geographic_point.dart';
import '../../maps/domain/location_result.dart';
import '../../../providers/busy_provider.dart';
import '../data/calendar_event_detail.dart';
import 'google_status_event.dart';

enum RecurringEventMutationScope {
  entireSeries,
  singleOccurrence,
  thisAndFuture,
}

bool supportsThisAndFollowingEventMutation(BusyProvider provider) =>
    provider != BusyProvider.deviceCalendars &&
    provider != BusyProvider.microsoft;

/// BusyMax matches guest addresses case-insensitively while retaining the
/// address supplied by the provider or guest.
String eventAttendeeIdentity(String email) => email.trim().toLowerCase();

bool containsEventAttendee(
  Iterable<EventAttendeeDraft> attendees,
  String email,
) {
  final identity = eventAttendeeIdentity(email);
  return attendees.any(
    (attendee) => eventAttendeeIdentity(attendee.email) == identity,
  );
}

class EventAttendeeDraft {
  const EventAttendeeDraft({
    required this.email,
    this.displayName,
    this.optional = false,
    this.self = false,
    this.organizer = false,
    this.responseStatus,
    this.rawJson = const {},
  });

  factory EventAttendeeDraft.fromJson(Map<String, Object?> json) {
    if (json['value'] case final String address) {
      final parameters = {
        for (final p in json['parameters'] as List? ?? const [])
          if (p is Map && p['values'] is List)
            p['name']: (p['values'] as List).firstOrNull?.toString(),
      };
      String decoded(String value) {
        try {
          return Uri.decodeComponent(value);
        } on FormatException {
          return value;
        }
      }

      return EventAttendeeDraft(
        email: address.toLowerCase().startsWith('mailto:')
            ? decoded(address.substring(7))
            : address,
        displayName: parameters['CN'],
        optional: parameters['ROLE'] == 'OPT-PARTICIPANT',
        self: json['self'] == true,
        organizer: json['organizer'] == true,
        responseStatus:
            json['responseStatus']?.toString() ??
            parameters['PARTSTAT'] ??
            'NEEDS-ACTION',
        rawJson: Map.unmodifiable(json),
      );
    }
    final emailAddress = switch (json['emailAddress']) {
      final Map value => value.cast<String, Object?>(),
      _ => const <String, Object?>{},
    };
    final email = json['email']?.toString();
    final address =
        json['address']?.toString() ?? emailAddress['address']?.toString();
    return EventAttendeeDraft(
      email: (email == null || email.isEmpty) ? address ?? '' : email,
      displayName:
          json['displayName']?.toString() ??
          json['name']?.toString() ??
          emailAddress['name']?.toString(),
      optional:
          json['optional'] == true ||
          json['type']?.toString().toLowerCase() == 'optional',
      self: json['self'] == true,
      organizer: json['organizer'] == true,
      responseStatus:
          json['responseStatus']?.toString() ??
          switch (json['status']) {
            final Map value => value['response']?.toString(),
            _ => null,
          },
      rawJson: Map.unmodifiable(json),
    );
  }

  final String email;
  final String? displayName;
  final bool optional;
  final bool self;
  final bool organizer;
  final String? responseStatus;

  /// Provider-owned attendee metadata retained when changing only the role.
  final Map<String, Object?> rawJson;

  EventAttendeeDraft withOptional(bool value) => EventAttendeeDraft(
    email: email,
    displayName: displayName,
    optional: value,
    self: self,
    organizer: organizer,
    responseStatus: responseStatus,
    rawJson: rawJson,
  );

  Map<String, Object?> toGoogleJson() {
    return {
      'email': email,
      if (rawJson['additionalGuests'] is int)
        'additionalGuests': rawJson['additionalGuests'],
      if (rawJson['comment'] is String) 'comment': rawJson['comment'],
      if (rawJson['resource'] is bool) 'resource': rawJson['resource'],
      if (displayName != null && displayName!.isNotEmpty)
        'displayName': displayName,
      if (optional) 'optional': true,
      if (responseStatus != null && responseStatus!.isNotEmpty)
        'responseStatus': responseStatus,
    };
  }

  Map<String, Object?> toMicrosoftJson() {
    return {
      'emailAddress': {
        'address': email,
        if (displayName != null && displayName!.isNotEmpty) 'name': displayName,
      },
      'type': optional ? 'optional' : 'required',
    };
  }

  @override
  bool operator ==(Object other) {
    return other is EventAttendeeDraft &&
        other.email == email &&
        other.displayName == displayName &&
        other.optional == optional &&
        other.self == self &&
        other.organizer == organizer &&
        other.responseStatus == responseStatus;
  }

  @override
  int get hashCode => Object.hash(
    email,
    displayName,
    optional,
    self,
    organizer,
    responseStatus,
  );
}

class EventEditorDraft {
  const EventEditorDraft({
    required this.accountId,
    required this.sourceId,
    required this.providerCalendarId,
    required this.title,
    required this.allDay,
    this.eventId,
    this.originalDetail,
    this.providerRecurringEventId,
    this.eventType,
    this.googleStatusProperties = const {},
    this.googleStatusChanged = false,
    this.recurringMutationScope,
    this.seriesTimingApproval,
    this.start,
    this.end,
    this.startTimeZone,
    this.endTimeZone,
    this.location,
    this.originalLocation,
    this.locationPoint,
    this.locationChange = const LocationChange.unchanged(),
    this.description,
    this.url = '',
    this.attachments,
    this.attachmentsBaseline,
    this.participants,
    this.urlBaseline,
    this.descriptionContentType,
    this.descriptionHtml,
    this.descriptionEditUnsafe = false,
    this.recurrence,
    this.recurrenceChanged = false,
    this.reminders,
    this.remindersChanged = false,
    this.attendees = const [],
    this.attendeesChanged = false,
    this.importance,
    this.showAs,
    this.visibilityOrSensitivity,
    this.colorId,
    this.eventLabelId,
    this.eventLabelChanged = false,
    this.categories = const [],
    this.categoriesChanged = false,
    this.createConference = false,
    this.conference,
    this.responseRequested,
    this.hideAttendees,
    this.allowNewTimeProposals,
    this.isOrganizer,
    this.canManageAttendees = true,
  });

  factory EventEditorDraft.newEvent({
    required String accountId,
    required String sourceId,
    required String providerCalendarId,
    required DateTime start,
    required DateTime end,
  }) {
    return EventEditorDraft(
      accountId: accountId,
      sourceId: sourceId,
      providerCalendarId: providerCalendarId,
      title: '',
      allDay: false,
      start: start,
      end: end,
      isOrganizer: true,
    );
  }

  factory EventEditorDraft.fromEventDetail(CalendarEventDetail detail) {
    final raw = _jsonMap(detail.raw);
    final organizer = _jsonMapOrNull(detail.organizer);
    final body = detail.provider == BusyProvider.microsoft
        ? _jsonMapOrNull(raw['body'])
        : null;
    final descriptionContentType = body?['contentType']?.toString();
    final descriptionHtml = descriptionContentType?.toLowerCase() == 'html'
        ? (body?['content']?.toString())
        : null;
    final isOrganizer = switch (detail.provider) {
      BusyProvider.google ||
      BusyProvider.deviceCalendars => _jsonBool(organizer?['self']),
      BusyProvider.microsoft => _jsonBool(raw['isOrganizer']),
      BusyProvider.nextcloud ||
      BusyProvider.caldav => _jsonBool(raw['isOrganizer']),
      BusyProvider.appleICloud || BusyProvider.webCal => null,
    };
    final hideAttendees = switch (detail.provider) {
      BusyProvider.google =>
        raw['guestsCanSeeOtherGuests'] is bool
            ? !(raw['guestsCanSeeOtherGuests'] as bool)
            : null,
      BusyProvider.microsoft => _jsonBool(raw['hideAttendees']),
      BusyProvider.appleICloud ||
      BusyProvider.nextcloud ||
      BusyProvider.caldav ||
      BusyProvider.deviceCalendars ||
      BusyProvider.webCal => null,
    };

    return EventEditorDraft.existing(
      eventId: detail.id,
      originalDetail: detail,
      accountId: detail.accountId,
      sourceId: detail.sourceId,
      providerCalendarId: detail.providerCalendarId,
      providerRecurringEventId: detail.recurringMutationSeriesId,
      eventType: detail.eventType,
      googleStatusProperties: detail.provider == BusyProvider.google
          ? googleStatusPropertiesFromRaw(detail.eventType, raw)
          : const {},
      title: detail.title,
      allDay: detail.allDay,
      start: _eventEditorDateTime(
        allDay: detail.allDay,
        date: detail.startDate,
        dateTime: detail.startDateTime,
        timeZone: detail.startTimeZone,
      ),
      end: _eventEditorDateTime(
        allDay: detail.allDay,
        date: detail.endDate,
        dateTime: detail.endDateTime,
        timeZone: detail.endTimeZone,
      ),
      startTimeZone: detail.startTimeZone,
      endTimeZone: detail.endTimeZone,
      location: detail.location,
      locationPoint: detail.locationPoint,
      description: detail.description,
      url: detail.davCollectionId == null ? '' : detail.webLink ?? '',
      descriptionContentType: descriptionContentType,
      descriptionHtml: descriptionHtml,
      recurrence: detail.recurrence,
      reminders: detail.reminders,
      attendees: [
        for (final attendee in _jsonMapList(detail.attendees))
          EventAttendeeDraft.fromJson(attendee),
      ],
      importance: raw['importance']?.toString(),
      showAs: detail.transparencyOrShowAs,
      visibilityOrSensitivity: detail.visibility,
      colorId: detail.colorId,
      eventLabelId: detail.provider == BusyProvider.google
          ? raw['eventLabelId']?.toString()
          : null,
      categories: _jsonStringList(detail.categories),
      conference: detail.conference,
      responseRequested: _jsonBool(raw['responseRequested']),
      hideAttendees: hideAttendees,
      allowNewTimeProposals: _jsonBool(raw['allowNewTimeProposals']),
      isOrganizer: isOrganizer,
      canManageAttendees:
          detail.provider == BusyProvider.caldav ||
              detail.provider == BusyProvider.nextcloud
          ? raw['canManageAttendees'] == true
          : detail.provider != BusyProvider.google ||
                isOrganizer == true ||
                detail.guestsCanInviteOthers,
    );
  }

  factory EventEditorDraft.existing({
    required String eventId,
    CalendarEventDetail? originalDetail,
    required String accountId,
    required String sourceId,
    required String providerCalendarId,
    required String title,
    required bool allDay,
    DateTime? start,
    DateTime? end,
    String? location,
    GeographicPoint? locationPoint,
    String? providerRecurringEventId,
    String? eventType,
    Map<String, Object?> googleStatusProperties = const {},
    RecurringEventMutationScope? recurringMutationScope,
    String? description,
    String url = '',
    String? descriptionContentType,
    String? descriptionHtml,
    String? startTimeZone,
    String? endTimeZone,
    Object? recurrence,
    Object? reminders,
    List<EventAttendeeDraft> attendees = const [],
    String? importance,
    String? showAs,
    String? visibilityOrSensitivity,
    String? colorId,
    String? eventLabelId,
    List<String> categories = const [],
    bool createConference = false,
    Object? conference,
    bool? responseRequested,
    bool? hideAttendees,
    bool? allowNewTimeProposals,
    bool? isOrganizer,
    bool canManageAttendees = true,
  }) {
    return EventEditorDraft(
      eventId: eventId,
      originalDetail: originalDetail,
      accountId: accountId,
      sourceId: sourceId,
      providerCalendarId: providerCalendarId,
      providerRecurringEventId: providerRecurringEventId,
      eventType: eventType,
      googleStatusProperties: googleStatusProperties,
      recurringMutationScope: recurringMutationScope,
      title: title,
      allDay: allDay,
      start: start,
      end: end,
      startTimeZone: startTimeZone,
      endTimeZone: endTimeZone,
      location: location,
      originalLocation: location,
      locationPoint: locationPoint,
      description: description,
      url: url,
      descriptionContentType: descriptionContentType,
      descriptionHtml: descriptionHtml,
      recurrence: recurrence,
      reminders: reminders,
      attendees: attendees,
      importance: importance,
      showAs: showAs,
      visibilityOrSensitivity: visibilityOrSensitivity,
      colorId: colorId,
      eventLabelId: eventLabelId,
      categories: categories,
      createConference: createConference,
      conference: conference,
      responseRequested: responseRequested,
      hideAttendees: hideAttendees,
      allowNewTimeProposals: allowNewTimeProposals,
      isOrganizer: isOrganizer,
      canManageAttendees: canManageAttendees,
    );
  }

  final String? eventId;
  final CalendarEventDetail? originalDetail;
  final String? providerRecurringEventId;
  final String? eventType;
  final Map<String, Object?> googleStatusProperties;
  final bool googleStatusChanged;
  final RecurringEventMutationScope? recurringMutationScope;
  final String? seriesTimingApproval;
  final String accountId;
  final String sourceId;
  final String providerCalendarId;
  final String title;
  final bool allDay;
  final DateTime? start;
  final DateTime? end;
  final String? startTimeZone;
  final String? endTimeZone;

  /// Resolves the editor's civil wall times in their provider zones before
  /// passing an interval to cloud availability endpoints.
  ({DateTime start, DateTime end})? cloudAvailabilityInterval({
    String? calendarTimeZone,
  }) {
    final wallStart = start;
    final wallEnd = end;
    if (wallStart == null || wallEnd == null) return null;
    final dateOnlyZone = allDay ? calendarTimeZone : null;
    return (
      start: providerWallTimeToInstant(
        wallStart,
        startTimeZone ?? dateOnlyZone,
      ),
      end: providerWallTimeToInstant(
        wallEnd,
        endTimeZone ?? startTimeZone ?? dateOnlyZone,
      ),
    );
  }

  final String? location;
  final String? originalLocation;
  final GeographicPoint? locationPoint;
  final LocationChange locationChange;
  GeographicPoint? get effectiveLocationPoint =>
      locationChange.changed ? locationChange.selection?.point : locationPoint;
  final String? description;
  final String url;
  final List<DavRawPropertyValue>? attachments;
  final String? attachmentsBaseline;
  final DavParticipantsDraft? participants;
  final String? urlBaseline;
  String get observedUrl =>
      urlBaseline ??
      (originalDetail?.davCollectionId == null
          ? ''
          : originalDetail?.webLink ?? '');
  bool get urlChanged => url != observedUrl;
  bool get hasValidUrl =>
      !urlChanged || url.trim().isEmpty || safeIcalWebUri(url) != null;

  EventEditorDraft retargetDavLinks(
    RecurringEventMutationScope scope, {
    required IcalItemLinks from,
    required IcalItemLinks to,
  }) {
    final original = editableAttachmentProperties(from);
    final destination = editableAttachmentProperties(to);
    final edited = attachments;
    final targetUrl = to.url?.rawValue ?? '';
    if ((urlChanged &&
            (observedUrl != (from.url?.rawValue ?? '') ||
                (to.url?.isDerived == true && url != targetUrl))) ||
        (attachmentsBaseline != null &&
            attachmentsBaseline !=
                icalAttachmentInventoryFingerprint(original))) {
      throw const DavException(
        kind: DavErrorKind.conflict,
        code: 'DavItemLinksChanged',
        safeMessage: 'The calendar links changed. Reopen the editor to apply these changes.',
      );
    }

    // Compare the authored inventory with the displayed component. Rows
    // unique to the other scope have no corresponding deletion or replacement.
    List<DavRawPropertyValue>? transferred;
    if (edited != null) {
      final authored = edited
          .map((value) => value.toProperty('ATTACH'))
          .toList();
      Map<String, int> counts(Iterable<IcalProperty> rows) {
        final result = <String, int>{};
        for (final row in rows) {
          result.update(
            icalAttachmentPropertyFingerprint(row),
            (n) => n + 1,
            ifAbsent: () => 1,
          );
        }
        return result;
      }

      bool take(Map<String, int> rows, IcalProperty row) {
        final key = icalAttachmentPropertyFingerprint(row);
        final remaining = rows[key] ?? 0;
        if (remaining == 0) return false;
        rows[key] = remaining - 1;
        return true;
      }

      final authoredCounts = counts(authored);
      final removed = counts(
        original.where((row) => !take(authoredCounts, row)),
      );
      final originalCounts = counts(original);
      final rebased = [
        ...destination.where((row) => !take(removed, row)),
        ...authored.where((row) => !take(originalCounts, row)),
      ];
      if (icalAttachmentInventoryFingerprint(destination) !=
          icalAttachmentInventoryFingerprint(rebased)) {
        transferred = rebased
            .map(DavRawPropertyValue.fromProperty)
            .toList(growable: false);
      }
    }
    return copyWith(
      recurringMutationScope: scope,
      url: urlChanged ? url : targetUrl,
      urlBaseline: targetUrl,
      attachments: transferred,
      attachmentsBaseline: transferred == null
          ? null
          : icalAttachmentInventoryFingerprint(destination),
      clearAttachmentEdits: transferred == null,
    );
  }

  final String? descriptionContentType;
  final String? descriptionHtml;

  /// An attempted body edit must not enter the local queue when Graph's
  /// provider-owned online-meeting subtree cannot be isolated exactly.
  final bool descriptionEditUnsafe;

  String? get _microsoftMeetingUrl {
    if (originalDetail?.provider != BusyProvider.microsoft) return null;
    final original = _jsonMap(originalDetail?.raw);
    final onlineMeeting = _jsonMapOrNull(original['onlineMeeting']);
    final current = conference is Map ? conference as Map : null;
    return current?['joinUrl']?.toString() ??
        onlineMeeting?['joinUrl']?.toString() ??
        original['onlineMeetingUrl']?.toString();
  }

  bool get _hasMicrosoftOnlineMeeting {
    if (originalDetail?.provider != BusyProvider.microsoft) return false;
    final original = _jsonMap(originalDetail?.raw);
    return original['isOnlineMeeting'] == true ||
        _microsoftMeetingUrl?.isNotEmpty == true;
  }

  MicrosoftMeetingBodyParts? get _originalMeetingBodyParts {
    final url = _microsoftMeetingUrl;
    if (url == null || url.isEmpty) return null;
    final body = _jsonMapOrNull(_jsonMap(originalDetail?.raw)['body']);
    if (body?['contentType']?.toString().toLowerCase() != 'html') return null;
    try {
      return splitMicrosoftMeetingBodyHtml(
        originalHtml: body?['content']?.toString() ?? '',
        meetingUrl: url,
      );
    } on FormatException {
      return null;
    }
  }

  bool get _descriptionIsOriginal {
    final body = _jsonMapOrNull(_jsonMap(originalDetail?.raw)['body']);
    return description == originalDetail?.description &&
        descriptionHtml == body?['content'];
  }

  String? get editableDescription {
    final parts = _descriptionIsOriginal ? _originalMeetingBodyParts : null;
    return parts == null
        ? description
        : htmlCalendarDescriptionToPlainText(parts.editableHtml);
  }

  String? get editableDescriptionHtml =>
      (_descriptionIsOriginal ? _originalMeetingBodyParts : null)
          ?.editableHtml ??
      descriptionHtml;
  final Object? recurrence;

  /// True only after the editor deliberately changes the hydrated value.
  final bool recurrenceChanged;
  final Object? reminders;

  /// True only after the editor deliberately changes the hydrated value.
  final bool remindersChanged;
  final List<EventAttendeeDraft> attendees;

  /// True only after the editor deliberately changes the hydrated list.
  final bool attendeesChanged;
  final String? importance;
  final String? showAs;
  final String? visibilityOrSensitivity;
  final String? colorId;
  final String? eventLabelId;

  /// A null label with this flag set is an explicit removal.
  final bool eventLabelChanged;
  final List<String> categories;

  /// True only after the editor deliberately changes the hydrated list.
  final bool categoriesChanged;
  final bool createConference;
  final Object? conference;
  final bool? responseRequested;
  final bool? hideAttendees;
  final bool? allowNewTimeProposals;
  final bool? isOrganizer;
  final bool canManageAttendees;

  bool get canSave =>
      title.trim().isNotEmpty && hasValidInterval && hasValidUrl;

  bool get hasValidInterval {
    final start = this.start;
    final end = this.end;
    if (start == null || end == null) return false;
    if (!allDay) {
      final startInstant = providerDateTimeAsUtcInstant(
        providerWallTimeIso8601String(start),
        startTimeZone,
      );
      final endInstant = providerDateTimeAsUtcInstant(
        providerWallTimeIso8601String(end),
        endTimeZone,
      );
      return startInstant != null &&
          endInstant != null &&
          endInstant.isAfter(startInstant);
    }
    final startDate = DateTime.utc(start.year, start.month, start.day);
    final endDate = DateTime.utc(end.year, end.month, end.day);
    return endDate.isAfter(startDate);
  }

  /// Normalizes an invalid interval after editing a date or toggling all-day.
  /// Timed defaults represent one elapsed hour in the end field's time zone.
  EventEditorDraft withValidEnd() {
    final start = this.start;
    if (start == null || hasValidInterval) return this;
    if (allDay) {
      return copyWith(
        end: DateTime.utc(start.year, start.month, start.day + 1),
      );
    }
    final instant = providerDateTimeAsUtcInstant(
      providerWallTimeIso8601String(start),
      startTimeZone,
    )!.add(const Duration(hours: 1));
    return copyWith(
      end: providerDateTimeAsCivilTime(instant.toIso8601String(), endTimeZone),
    );
  }

  EventEditorDraft copyWith({
    LocationChange? locationChange,
    String? accountId,
    String? sourceId,
    String? providerCalendarId,
    String? title,
    bool? allDay,
    DateTime? start,
    DateTime? end,
    String? startTimeZone,
    String? endTimeZone,
    String? location,
    String? description,
    String? url,
    List<DavRawPropertyValue>? attachments,
    String? attachmentsBaseline,
    DavParticipantsDraft? participants,
    bool clearParticipantEdits = false,
    String? urlBaseline,
    bool clearAttachmentEdits = false,
    String? descriptionContentType,
    String? descriptionHtml,
    Object? recurrence,
    bool? recurrenceChanged,
    Object? reminders,
    bool? remindersChanged,
    List<EventAttendeeDraft>? attendees,
    bool? attendeesChanged,
    String? importance,
    String? showAs,
    String? visibilityOrSensitivity,
    String? colorId,
    String? eventLabelId,
    String? eventType,
    Map<String, Object?>? googleStatusProperties,
    bool? googleStatusChanged,
    bool? eventLabelChanged,
    List<String>? categories,
    bool? categoriesChanged,
    bool? createConference,
    Object? conference,
    bool? responseRequested,
    bool? hideAttendees,
    bool? allowNewTimeProposals,
    bool? isOrganizer,
    bool? canManageAttendees,
    RecurringEventMutationScope? recurringMutationScope,
    String? seriesTimingApproval,
    bool clearLocation = false,
    bool clearDescription = false,
    bool clearRecurrence = false,
    bool clearReminders = false,
    bool clearImportance = false,
    bool clearShowAs = false,
    bool clearVisibilityOrSensitivity = false,
    bool clearColorId = false,
    bool clearEventLabelId = false,
    bool clearConference = false,
    bool clearRecurringMutationScope = false,
  }) {
    final locationWasProvided = clearLocation || location != null;
    final candidateLocation = clearLocation ? null : location ?? this.location;
    final matchesOriginalLocation =
        (candidateLocation ?? '') == (originalLocation ?? '');
    final updatedLocation = matchesOriginalLocation
        ? originalLocation
        : candidateLocation;
    final descriptionEdited =
        clearDescription ||
        (description != null && description != this.description) ||
        (descriptionHtml != null && descriptionHtml != this.descriptionHtml);
    var nextDescriptionContentType = clearDescription
        ? null
        : descriptionContentType ?? this.descriptionContentType;
    var nextDescriptionHtml = clearDescription
        ? null
        : descriptionHtml ?? this.descriptionHtml;
    var nextDescriptionEditUnsafe = descriptionEditUnsafe;
    final originalBody = _jsonMapOrNull(
      _jsonMapOrNull(originalDetail?.raw)?['body'],
    );
    if (originalDetail?.provider == BusyProvider.microsoft &&
        descriptionHtml == null &&
        !clearDescription &&
        description == originalDetail?.description) {
      nextDescriptionContentType = originalBody?['contentType']?.toString();
      if (nextDescriptionContentType?.toLowerCase() == 'html') {
        nextDescriptionHtml = originalBody?['content']?.toString();
      } else {
        nextDescriptionHtml = null;
      }
    } else if (originalDetail?.provider == BusyProvider.microsoft &&
        descriptionEdited) {
      final meetingUrl = _microsoftMeetingUrl;
      if (descriptionHtml != null || _hasMicrosoftOnlineMeeting) {
        final editedHtml =
            descriptionHtml ??
            calendarDescriptionToHtml(
              clearDescription ? '' : description ?? this.description ?? '',
              const [],
            );
        try {
          if (_hasMicrosoftOnlineMeeting &&
              (meetingUrl == null || meetingUrl.isEmpty)) {
            throw const FormatException(
              'The online meeting URL is unavailable.',
            );
          }
          nextDescriptionHtml = preserveMicrosoftMeetingBodyHtml(
            editedHtml: editedHtml,
            originalHtml: originalBody?['content']?.toString() ?? '',
            meetingUrl: meetingUrl,
          );
          nextDescriptionEditUnsafe = false;
        } on FormatException {
          nextDescriptionHtml = editedHtml;
          nextDescriptionEditUnsafe = true;
        }
        nextDescriptionContentType = 'html';
      } else {
        // Plain edits are authoritative; the old HTML must not override them.
        nextDescriptionHtml = null;
        nextDescriptionContentType = 'text';
        nextDescriptionEditUnsafe = false;
      }
    }
    return EventEditorDraft(
      eventId: eventId,
      originalDetail: originalDetail,
      providerRecurringEventId: providerRecurringEventId,
      eventType: eventType ?? this.eventType,
      googleStatusProperties:
          googleStatusProperties ?? this.googleStatusProperties,
      googleStatusChanged:
          googleStatusChanged ??
          (this.googleStatusChanged ||
              googleStatusProperties != null ||
              eventType != null),
      recurringMutationScope: clearRecurringMutationScope
          ? null
          : recurringMutationScope ?? this.recurringMutationScope,
      seriesTimingApproval: seriesTimingApproval ?? this.seriesTimingApproval,
      accountId: accountId ?? this.accountId,
      sourceId: sourceId ?? this.sourceId,
      providerCalendarId: providerCalendarId ?? this.providerCalendarId,
      title: title ?? this.title,
      allDay: allDay ?? this.allDay,
      start: start ?? this.start,
      end: end ?? this.end,
      startTimeZone: startTimeZone ?? this.startTimeZone,
      endTimeZone: endTimeZone ?? this.endTimeZone,
      location: updatedLocation,
      originalLocation: originalLocation,
      locationPoint: locationPoint,
      locationChange:
          locationChange ??
          (!locationWasProvided
              ? this.locationChange
              : !matchesOriginalLocation
              ? const LocationChange.clear()
              : const LocationChange.unchanged()),
      url: url ?? this.url,
      urlBaseline: urlBaseline ?? this.urlBaseline,
      attachments: clearAttachmentEdits
          ? null
          : attachments ?? this.attachments,
      attachmentsBaseline: clearAttachmentEdits
          ? null
          : attachmentsBaseline ?? this.attachmentsBaseline,
      participants: clearParticipantEdits
          ? null
          : participants ?? this.participants,
      description: clearDescription ? null : description ?? this.description,
      descriptionContentType: nextDescriptionContentType,
      descriptionHtml: nextDescriptionHtml,
      descriptionEditUnsafe: nextDescriptionEditUnsafe,
      recurrence: clearRecurrence ? null : recurrence ?? this.recurrence,
      recurrenceChanged:
          recurrenceChanged ??
          (this.recurrenceChanged || recurrence != null || clearRecurrence),
      reminders: clearReminders ? null : reminders ?? this.reminders,
      remindersChanged:
          remindersChanged ??
          (this.remindersChanged || reminders != null || clearReminders),
      attendees: attendees ?? this.attendees,
      attendeesChanged:
          attendeesChanged ?? (this.attendeesChanged || attendees != null),
      importance: clearImportance ? null : importance ?? this.importance,
      showAs: clearShowAs ? null : showAs ?? this.showAs,
      visibilityOrSensitivity: clearVisibilityOrSensitivity
          ? null
          : visibilityOrSensitivity ?? this.visibilityOrSensitivity,
      colorId: clearColorId ? null : colorId ?? this.colorId,
      eventLabelId: clearEventLabelId
          ? null
          : eventLabelId ?? this.eventLabelId,
      eventLabelChanged:
          eventLabelChanged ??
          (this.eventLabelChanged || eventLabelId != null || clearEventLabelId),
      categories: categories ?? this.categories,
      categoriesChanged:
          categoriesChanged ?? (this.categoriesChanged || categories != null),
      createConference: createConference ?? this.createConference,
      conference: clearConference ? null : conference ?? this.conference,
      responseRequested: responseRequested ?? this.responseRequested,
      hideAttendees: hideAttendees ?? this.hideAttendees,
      allowNewTimeProposals:
          allowNewTimeProposals ?? this.allowNewTimeProposals,
      isOrganizer: isOrganizer ?? this.isOrganizer,
      canManageAttendees: canManageAttendees ?? this.canManageAttendees,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is EventEditorDraft &&
        other.eventId == eventId &&
        other.originalDetail == originalDetail &&
        other.providerRecurringEventId == providerRecurringEventId &&
        other.eventType == eventType &&
        other.googleStatusProperties == googleStatusProperties &&
        other.googleStatusChanged == googleStatusChanged &&
        other.recurringMutationScope == recurringMutationScope &&
        other.seriesTimingApproval == seriesTimingApproval &&
        other.accountId == accountId &&
        other.sourceId == sourceId &&
        other.providerCalendarId == providerCalendarId &&
        other.title == title &&
        other.allDay == allDay &&
        other.start == start &&
        other.end == end &&
        other.startTimeZone == startTimeZone &&
        other.endTimeZone == endTimeZone &&
        other.location == location &&
        other.url == url &&
        other.attachments == attachments &&
        other.attachmentsBaseline == attachmentsBaseline &&
        other.participants == participants &&
        other.urlBaseline == urlBaseline &&
        other.originalLocation == originalLocation &&
        other.locationPoint == locationPoint &&
        other.locationChange == locationChange &&
        other.description == description &&
        other.descriptionContentType == descriptionContentType &&
        other.descriptionHtml == descriptionHtml &&
        other.descriptionEditUnsafe == descriptionEditUnsafe &&
        other.recurrence == recurrence &&
        other.recurrenceChanged == recurrenceChanged &&
        other.reminders == reminders &&
        other.remindersChanged == remindersChanged &&
        _listEquals(other.attendees, attendees) &&
        other.attendeesChanged == attendeesChanged &&
        other.importance == importance &&
        other.showAs == showAs &&
        other.visibilityOrSensitivity == visibilityOrSensitivity &&
        other.colorId == colorId &&
        other.eventLabelId == eventLabelId &&
        other.eventLabelChanged == eventLabelChanged &&
        _listEquals(other.categories, categories) &&
        other.categoriesChanged == categoriesChanged &&
        other.createConference == createConference &&
        other.conference == conference &&
        other.responseRequested == responseRequested &&
        other.hideAttendees == hideAttendees &&
        other.allowNewTimeProposals == allowNewTimeProposals &&
        other.isOrganizer == isOrganizer &&
        other.canManageAttendees == canManageAttendees;
  }

  @override
  int get hashCode => Object.hashAll([
    eventId,
    originalDetail,
    providerRecurringEventId,
    eventType,
    googleStatusProperties,
    googleStatusChanged,
    recurringMutationScope,
    seriesTimingApproval,
    accountId,
    sourceId,
    providerCalendarId,
    title,
    allDay,
    start,
    end,
    startTimeZone,
    endTimeZone,
    location,
    url,
    attachments,
    attachmentsBaseline,
    participants,
    urlBaseline,
    originalLocation,
    locationPoint,
    locationChange,
    description,
    descriptionContentType,
    descriptionHtml,
    descriptionEditUnsafe,
    recurrence,
    recurrenceChanged,
    reminders,
    remindersChanged,
    Object.hashAll(attendees),
    attendeesChanged,
    importance,
    showAs,
    visibilityOrSensitivity,
    colorId,
    eventLabelId,
    eventLabelChanged,
    Object.hashAll(categories),
    categoriesChanged,
    createConference,
    conference,
    responseRequested,
    hideAttendees,
    allowNewTimeProposals,
    isOrganizer,
    canManageAttendees,
  ]);
}

bool _listEquals<T>(List<T> first, List<T> second) {
  if (identical(first, second)) {
    return true;
  }
  if (first.length != second.length) {
    return false;
  }
  for (var index = 0; index < first.length; index += 1) {
    if (first[index] != second[index]) {
      return false;
    }
  }
  return true;
}

DateTime? _eventEditorDateTime({
  required bool allDay,
  required String? date,
  required String? dateTime,
  required String? timeZone,
}) {
  final value = allDay ? date ?? dateTime : dateTime;
  if (value == null || value.isEmpty) return null;
  return providerDateTimeAsCivilTime(value, timeZone);
}

Map<String, Object?> _jsonMap(Object? value) {
  return _jsonMapOrNull(value) ?? const {};
}

Map<String, Object?>? _jsonMapOrNull(Object? value) {
  return value is Map ? Map<String, Object?>.from(value) : null;
}

List<Map<String, Object?>> _jsonMapList(Object? value) {
  if (value is! List) return const [];
  return [
    for (final item in value)
      if (item is Map) Map<String, Object?>.from(item),
  ];
}

List<String> _jsonStringList(Object? value) {
  if (value is! List) return const [];
  return [
    for (final item in value)
      if (item != null && item.toString().trim().isNotEmpty)
        item.toString().trim(),
  ];
}

bool? _jsonBool(Object? value) => value is bool ? value : null;
