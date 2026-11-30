import 'dart:convert';

import '../../db/app_database.dart';
import '../../providers/busy_provider.dart';
import '../dav_errors.dart';
import '../discovery/dav_discovery_models.dart';
import '../ical/ical_document.dart';
import '../ical/ical_recurrence.dart';
import '../ical/ical_semantics.dart';
import '../ical/ical_timezone.dart';
import '../xml/dav_xml.dart';
import '../storage/dav_collection_capabilities.dart';

/// Uses discovered calendar addresses and the selected principal/home context.
/// A login name is never treated as an organizer or attendee address.
final class NextcloudSchedulingPolicy {
  const NextcloudSchedulingPolicy({
    required this.addresses,
    required this.outbox,
    required this.inbox,
    required this.principal,
    required this.canInvite,
    required this.canReply,
    required this.canQueryFreeBusy,
    required this.federated,
    this.canReadInbox = false,
    this.canAcknowledgeInbox = false,
  });
  final Set<String> addresses;
  final Uri? outbox;
  final Uri? inbox;
  final Uri? principal;
  final bool canInvite;
  final bool canReply;
  final bool canQueryFreeBusy;
  final bool federated;
  final bool canReadInbox, canAcknowledgeInbox;
  String? get organizerAddress =>
      addresses.where((a) => a.startsWith('mailto:')).firstOrNull;
  Map<String, Object?> get projection => {
    'calendarUserAddresses': addresses.toList(),
    'canInvite': canInvite,
    'canReply': canReply,
    'canQueryFreeBusy': canQueryFreeBusy,
    'federated': federated,
  };
  bool ownsAddress(String? address) =>
      address != null && addresses.contains(normalizeCalendarAddress(address));

  bool canEditTaskPeople(IcalComponent component) {
    final organizer = component.firstProperty('ORGANIZER');
    return !_isServerScheduled(component) ||
        (canInvite && ownsAddress(organizer?.rawValue));
  }

  Iterable<IcalProperty> replyAttendees(IcalComponent component) {
    final organizer = component.firstProperty('ORGANIZER');
    if (!canReply ||
        !_usesServerScheduling(organizer) ||
        ownsAddress(organizer?.rawValue)) {
      return const [];
    }
    return component.propertiesNamed('ATTENDEE').where(_canReplyAs);
  }

  bool _canReplyAs(IcalProperty row) =>
      !row.isDerived && ownsAddress(row.rawValue) && _usesServerScheduling(row);

  static Future<NextcloudSchedulingPolicy> load(
    AppDatabase database,
    DavCollection collection,
  ) async {
    final service =
        await (database.select(database.davAccountServices)
              ..where((r) => r.accountId.equals(collection.accountId)))
            .getSingleOrNull();
    return NextcloudSchedulingPolicy.fromStored(collection, service);
  }

  static Future<NextcloudSchedulingPolicy?> loadForProvider(
    AppDatabase database,
    DavCollection collection,
    BusyProvider provider,
  ) async {
    if (provider == BusyProvider.nextcloud) return load(database, collection);
    if (provider != BusyProvider.caldav) return null;
    final service =
        await (database.select(database.davAccountServices)
              ..where((r) => r.accountId.equals(collection.accountId)))
            .getSingleOrNull();
    return davUsesImplicitScheduling(service)
        ? NextcloudSchedulingPolicy.fromStored(collection, service)
        : null;
  }

  factory NextcloudSchedulingPolicy.fromStored(
    DavCollection collection,
    DavAccountService? service,
  ) {
    final metadata = _map(collection.safeDisplayMetadataJson);
    final capabilities = _map(service?.capabilitiesJson);
    final principalHref =
        metadata['principalHref']?.toString() ?? service?.principalHref;
    final homeHref =
        metadata['calendarHomeHref']?.toString() ?? service?.calendarHomeHref;
    final contexts = [
      for (final value
          in capabilities['principalContexts'] as List? ?? const [])
        if (value is Map)
          DavPrincipalContext.fromJson(Map<String, Object?>.from(value)),
    ];
    final context = contexts
        .where(
          (c) =>
              _samePath(c.principalHref.toString(), principalHref) &&
              _samePath(c.calendarHomeHref.toString(), homeHref),
        )
        .firstOrNull;
    final owner = Uri.tryParse(collection.ownerHref ?? '')?.path ?? '';
    // Stable Nextcloud returns principals/remote-users/<opaque id> for
    // federated owners. This identifies a returned identity; it never builds
    // an account or collection URL from a user name.
    final federated =
        metadata['federated'] == true ||
        owner.split('/').contains('remote-users');
    // Feature negotiation is service-wide; permission to send still comes
    // exclusively from the selected principal's discovered outbox below.
    final features = {
      ...?context?.serverFeatures,
      ...(capabilities['serverFeatures'] as List? ?? const [])
          .whereType<String>(),
    };
    final types = (jsonDecode(collection.resourceTypesJson) as List)
        .whereType<String>()
        .toSet();
    final supported =
        features.contains('calendar-auto-schedule') &&
        service?.lastDiscoveryErrorCode == null &&
        context != null &&
        (owner.isEmpty || _samePath(owner, context.principalHref.toString())) &&
        !collection.deleted &&
        !collection.serverMissing &&
        !federated &&
        !types.contains('{http://calendarserver.org/ns/}subscribed') &&
        (collection.eventProjectionEnabled || collection.taskProjectionEnabled);
    final privileges = context?.outboxPrivileges ?? const <String>{};
    final inboxPrivileges = context?.inboxPrivileges ?? const <String>{};
    final inboxAvailable =
        context?.scheduleInboxHref != null &&
        service?.lastDiscoveryErrorCode == null;
    bool inboxPrivilege(String name) =>
        inboxAvailable &&
        (inboxPrivileges.contains('{DAV:}all') ||
            inboxPrivileges.contains('{DAV:}$name') ||
            (name == 'unbind' && inboxPrivileges.contains('{DAV:}write')));
    bool send(String name) =>
        supported &&
        context.scheduleOutboxHref != null &&
        (privileges.contains('{DAV:}all') ||
            privileges.contains('{$caldavNamespace}schedule-send') ||
            privileges.contains('{$caldavNamespace}$name'));
    return NextcloudSchedulingPolicy(
      addresses: Set.unmodifiable(
        (context?.calendarUserAddresses ?? const <Uri>[]).map(
          (u) => normalizeCalendarAddress(u.toString()),
        ),
      ),
      outbox: context?.scheduleOutboxHref,
      inbox: context?.scheduleInboxHref,
      principal: context?.principalHref,
      canInvite: send('schedule-send-invite'),
      canReply: send('schedule-send-reply'),
      canQueryFreeBusy: send('schedule-send-freebusy'),
      federated: federated,
      canReadInbox:
          inboxAvailable &&
          (context?.inboxPrivilegesKnown != true || inboxPrivilege('read')),
      canAcknowledgeInbox: inboxPrivilege('read') && inboxPrivilege('unbind'),
    );
  }

  void requireOrganizer(IcalSemanticDocument document) {
    final masters = document.components.where(
      (c) => c.componentType == 'VEVENT' && c.recurrenceId == null,
    );
    final organizer = masters.firstOrNull?.documentComponent
        .firstProperty('ORGANIZER')
        ?.rawValue;
    if (!canInvite || !ownsAddress(organizer)) {
      throw schedulingDenied('DavOrganizerSchedulingDenied');
    }
  }

  /// Validates the entire backing object, not merely the clicked projection.
  /// CalDAV performs implicit scheduling for ordinary PUT/DELETE too.
  void validateChange({
    String? baseline,
    String? candidate,
    bool silentImport = false,
  }) {
    if (silentImport) return;
    final before = baseline == null
        ? null
        : IcalSemanticDocument.parse(baseline);
    final after = candidate == null
        ? null
        : IcalSemanticDocument.parse(candidate);
    _validateTaskAssignmentChange(before, after);
    final events = [
      ...?before?.components,
      ...?after?.components,
    ].where((c) => c.componentType == 'VEVENT').toList();
    if (!events.any((c) => _isServerScheduled(c.documentComponent))) {
      return;
    }
    if (federated) {
      // Content editing remains governed by its ACL. It must not promise an
      // invitation/reply operation that this server explicitly skips.
      if (candidate != null && _schedulingAddressesChanged(before, after)) {
        throw schedulingDenied('DavFederatedSchedulingUnsupported');
      }
      return;
    }
    final organizer = events
        .firstWhere((c) => _isServerScheduled(c.documentComponent))
        .documentComponent
        .firstProperty('ORGANIZER')!
        .rawValue;
    if (ownsAddress(organizer)) {
      if (!canInvite) throw schedulingDenied('DavSendInviteDenied');
      if (events.any(
        (c) => c.organizers.any(
          (o) =>
              normalizeCalendarAddress(o['value'].toString()) !=
              normalizeCalendarAddress(organizer),
        ),
      )) {
        throw schedulingDenied('DavOrganizerIdentityChanged');
      }
      return;
    }
    if (!events.any((c) => replyAttendees(c.documentComponent).isNotEmpty)) {
      throw schedulingDenied('DavSchedulingIdentityUnavailable');
    }
    if (candidate == null) {
      return; // An attendee removal is an implicit decline.
    }
    if (before == null) {
      throw schedulingDenied('DavAttendeeCannotCreateMeeting');
    }
    String zones(IcalSemanticDocument document) => IcalDocument.create(
      components: document.timeZones.map((z) => z.deepCopy()).toList(),
    ).serialize(canonicalizeUntouched: true);
    if (zones(before) != zones(after!)) {
      throw schedulingDenied('DavAttendeeCannotChangeMeeting');
    }
    final original = {
      for (final c in before.components) c.recurrenceIdKey ?? 'master': c,
    };
    final remaining = {
      for (final c in after.components) c.recurrenceIdKey ?? 'master',
    };
    if (!remaining.containsAll(original.keys)) {
      throw schedulingDenied('DavAttendeeCannotChangeMeeting');
    }
    for (final changed in after.components) {
      final current =
          original[changed.recurrenceIdKey ?? 'master'] ?? original['master'];
      if (current == null) {
        throw schedulingDenied('DavAttendeeCannotChangeMeeting');
      }
      // Detached attendee replies may carry a represented occurrence's dates,
      // but cannot rewrite organizer-controlled meeting data.
      final addedException = !original.containsKey(
        changed.recurrenceIdKey ?? 'master',
      );
      if (addedException && !_sameOccurrenceTiming(before, changed)) {
        throw schedulingDenied('DavAttendeeCannotChangeMeeting');
      }
      final allowed = {
        'ATTENDEE',
        'TRANSP',
        'VALARM',
        'DTSTAMP',
        'LAST-MODIFIED',
        if (addedException) ...{
          'DTSTART',
          'DTEND',
          'DURATION',
          'RECURRENCE-ID',
          'RRULE',
          'RDATE',
          'EXDATE',
        },
      };
      final left = _protectedProperties(current.documentComponent, allowed);
      final right = _protectedProperties(changed.documentComponent, allowed);
      if (left != right ||
          !_otherAttendeesUnchanged(
            current.documentComponent,
            changed.documentComponent,
          )) {
        throw schedulingDenied('DavAttendeeCannotChangeMeeting');
      }
    }
  }

  void _validateTaskAssignmentChange(
    IcalSemanticDocument? before,
    IcalSemanticDocument? after,
  ) {
    if ((before ?? after)?.dominantComponentType != 'VTODO') return;
    final original = {
      for (final task in before?.components ?? const <IcalSemanticComponent>[])
        task.recurrenceIdKey: task.documentComponent,
    };
    final current = {
      for (final task in after?.components ?? const <IcalSemanticComponent>[])
        task.recurrenceIdKey: task.documentComponent,
    };
    final scheduled = [
      ...original.values.where(_isServerScheduled),
      ...current.values.where(_isServerScheduled),
    ];
    if (scheduled.isEmpty) return;

    final organizer = normalizeCalendarAddress(
      scheduled.first.firstProperty('ORGANIZER')!.rawValue,
    );
    if (scheduled.any(
      (component) =>
          normalizeCalendarAddress(
            component.firstProperty('ORGANIZER')!.rawValue,
          ) !=
          organizer,
    )) {
      throw schedulingDenied('DavOrganizerIdentityChanged');
    }
    if (ownsAddress(organizer)) {
      if (!canInvite) throw schedulingDenied('DavSendInviteDenied');
      for (final entry in current.entries) {
        final prior = original[entry.key] ?? original[null];
        final priorOrganizer = prior?.firstProperty('ORGANIZER');
        if (priorOrganizer != null &&
            _isServerScheduled(prior!) &&
            !_sameOrganizer(priorOrganizer, entry.value)) {
          throw schedulingDenied('DavOrganizerIdentityChanged');
        }
        _validateOrganizerTaskAttendees(prior, entry.value);
      }
      return;
    }

    if (before == null ||
        !original.values.any((task) => replyAttendees(task).isNotEmpty)) {
      throw schedulingDenied('DavTaskAssignmentDenied');
    }
    if (after == null) return;

    const replyFields = {'ATTENDEE', 'DTSTAMP', 'LAST-MODIFIED'};
    const personalProgress = {'PERCENT-COMPLETE', 'COMPLETED'};
    if (original.length != current.length ||
        !current.keys.toSet().containsAll(original.keys) ||
        _timeZoneInventory(before) != _timeZoneInventory(after)) {
      throw schedulingDenied('DavAttendeeCannotChangeTask');
    }
    for (final entry in original.entries) {
      final previous = entry.value;
      final updated = current[entry.key]!;
      final owned = replyAttendees(previous).toSet();
      final allowed = {
        ...replyFields,
        if (owned.isNotEmpty) ...{...personalProgress, 'TRANSP', 'VALARM'},
      };
      if (_protectedProperties(previous, allowed) !=
              _protectedProperties(updated, allowed) ||
          !_otherAttendeesUnchanged(
            previous,
            updated,
            allowRsvpChange: false,
          )) {
        throw schedulingDenied('DavAttendeeCannotChangeTask');
      }
      final beforeRows = previous.propertiesNamed('ATTENDEE').toList();
      final afterRows = updated.propertiesNamed('ATTENDEE').toList();
      for (final (index, row) in beforeRows.indexed) {
        final next = afterRows[index];
        if (row.serializeLogicalLine() == next.serializeLogicalLine()) continue;
        if (!owned.contains(row) ||
            !_canReplyAs(next) ||
            !davTaskResponseStatuses.contains(
              next.parameterValue('PARTSTAT'),
            ) ||
            next.parameters.where((p) => p.name == 'PARTSTAT').length != 1) {
          throw schedulingDenied('DavAttendeeCannotChangeTask');
        }
      }
    }
  }

  void _validateOrganizerTaskAttendees(
    IcalComponent? previous,
    IcalComponent updated,
  ) {
    // The organizer can reset an attendee to NEEDS-ACTION, but the attendee
    // supplies their own acceptance and individual task progress.
    final priorRows = previous?.propertiesNamed('ATTENDEE') ?? const [];
    for (final row in updated.propertiesNamed('ATTENDEE')) {
      if (!_usesServerScheduling(row)) continue;
      final status = _participationStatus(row);
      if (status == 'NEEDS-ACTION' || ownsAddress(row.rawValue)) continue;
      final address = normalizeCalendarAddress(row.rawValue);
      if (!priorRows.any(
        (p) =>
            normalizeCalendarAddress(p.rawValue) == address &&
            _participationStatus(p) == status,
      )) {
        throw schedulingDenied('DavTaskAssignmentDenied');
      }
    }
  }

  void validateMoveTo(
    NextcloudSchedulingPolicy destination,
    String baseline,
    String candidate,
  ) {
    final document = IcalSemanticDocument.parse(baseline);
    if (!document.components.any(
      (c) =>
          (c.componentType == 'VEVENT' || c.componentType == 'VTODO') &&
          _isServerScheduled(c.documentComponent),
    )) {
      return;
    }
    if (principal == null ||
        destination.principal == null ||
        !_samePath(principal.toString(), destination.principal.toString()) ||
        addresses.intersection(destination.addresses).isEmpty ||
        federated != destination.federated) {
      throw schedulingDenied('DavMeetingMoveIdentityChanged');
    }
    // Native MOVE skips cancellation on stable Nextcloud/Sabre. Any following
    // timing/content PUT is checked under the same effective identity.
    validateChange(baseline: baseline, candidate: candidate);
    destination.validateChange(baseline: baseline, candidate: candidate);
  }

  bool _otherAttendeesUnchanged(
    IcalComponent before,
    IcalComponent after, {
    bool allowRsvpChange = true,
  }) {
    String protected(IcalProperty p) {
      final clone = p.deepCopy();
      if (_canReplyAs(p)) {
        clone.parameters.removeWhere(
          (p) =>
              p.name == 'PARTSTAT' ||
              (allowRsvpChange &&
                  (p.name == 'RSVP' || p.name == 'SCHEDULE-STATUS')),
        );
      }
      return clone.serializeLogicalLine();
    }

    final a = before.propertiesNamed('ATTENDEE').map(protected).toList()
      ..sort();
    final b = after.propertiesNamed('ATTENDEE').map(protected).toList()..sort();
    return jsonEncode(a) == jsonEncode(b);
  }
}

const davTaskResponseStatuses = {
  'ACCEPTED',
  'TENTATIVE',
  'DECLINED',
  'IN-PROCESS',
  'COMPLETED',
};

bool _usesServerScheduling(IcalProperty? property) =>
    property != null &&
    (property.parameterValue('SCHEDULE-AGENT')?.toUpperCase() ?? 'SERVER') ==
        'SERVER';

bool _isServerScheduled(IcalComponent component) =>
    _usesServerScheduling(component.firstProperty('ORGANIZER')) &&
    component.propertiesNamed('ATTENDEE').any(_usesServerScheduling);

bool _sameOrganizer(IcalProperty previous, IcalComponent next) {
  final organizer = next.firstProperty('ORGANIZER');
  return _usesServerScheduling(organizer) &&
      normalizeCalendarAddress(previous.rawValue) ==
          normalizeCalendarAddress(organizer!.rawValue);
}

String _participationStatus(IcalProperty row) =>
    row.parameterValue('PARTSTAT')?.toUpperCase() ?? 'NEEDS-ACTION';

String _timeZoneInventory(IcalSemanticDocument document) => IcalDocument.create(
  components: document.timeZones.map((z) => z.deepCopy()).toList(),
).serialize(canonicalizeUntouched: true);

bool _sameOccurrenceTiming(
  IcalSemanticDocument before,
  IcalSemanticComponent changed,
) {
  final id = changed.recurrenceId;
  if (id == null || changed.start == null || changed.end == null) return false;
  final resolver = IcalTimeZoneResolver.fromDocument(before);
  final instant = resolver.toUtc(id);
  final occurrences = IcalRecurrenceExpander().expand(
    before,
    rangeStartUtc: instant.subtract(const Duration(days: 2)),
    rangeEndUtc: instant.add(const Duration(days: 2)),
  );
  final expected = occurrences
      .where((o) => o.recurrenceId.recurrenceKey == id.recurrenceKey)
      .firstOrNull;
  return expected?.end != null &&
      resolver.toUtc(expected!.start) == resolver.toUtc(changed.start!) &&
      resolver.toUtc(expected.end!) == resolver.toUtc(changed.end!);
}

String normalizeCalendarAddress(String address) {
  final uri = Uri.tryParse(address.trim());
  try {
    return uri?.scheme.toLowerCase() == 'mailto'
        ? 'mailto:${Uri.decodeComponent(uri!.path).toLowerCase()}'
        : address.trim().toLowerCase();
  } on FormatException {
    return address.trim().toLowerCase();
  }
}

DavException schedulingDenied(String code) => DavException(
  kind: DavErrorKind.authorization,
  code: code,
  safeMessage: 'The selected calendar or scheduling identity does not permit this meeting operation.',
);
Map<String, Object?> _map(String? source) {
  try {
    final value = jsonDecode(source ?? '{}');
    return value is Map ? Map<String, Object?>.from(value) : const {};
  } on FormatException {
    return const {};
  }
}

bool _samePath(String? a, String? b) =>
    a != null &&
    b != null &&
    Uri.parse(a).path.replaceFirst(RegExp(r'/+$'), '') ==
        Uri.parse(b).path.replaceFirst(RegExp(r'/+$'), '');
String _protectedProperties(IcalComponent component, Set<String> allowed) {
  final values =
      component.properties
          .where((p) => !allowed.contains(p.name))
          .map((p) => p.serializeLogicalLine())
          .toList()
        ..sort();
  return jsonEncode([
    values,
    component.components
        .where((child) => !allowed.contains(child.name))
        .map(semanticComponentHash)
        .toList(),
  ]);
}

bool _schedulingAddressesChanged(
  IcalSemanticDocument? a,
  IcalSemanticDocument? b,
) {
  if (a == null || b == null) return true;
  String signature(IcalSemanticDocument document) => jsonEncode([
    for (final c in document.components)
      [c.recurrenceIdKey, c.organizers, c.attendees],
  ]);
  return signature(a) != signature(b);
}
