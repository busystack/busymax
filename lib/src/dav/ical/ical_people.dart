import '../dav_errors.dart';
import 'ical_attachments.dart' show isIcalAbsoluteUri, safeIcalWebUri;
import 'ical_document.dart';
import 'ical_semantics.dart';

const icalParticipantTypes = [
  'ACTIVE',
  'INACTIVE',
  'SPONSOR',
  'CONTACT',
  'BOOKING-CONTACT',
  'EMERGENCY-CONTACT',
  'PUBLICITY-CONTACT',
  'PLANNER-CONTACT',
  'PERFORMER',
  'SPEAKER',
];

const icalParticipationRoles = [
  'CHAIR',
  'REQ-PARTICIPANT',
  'OPT-PARTICIPANT',
  'NON-PARTICIPANT',
];

/// Organizer and scheduling attendees are CAL-ADDRESS properties.
final class IcalPerson {
  const IcalPerson({
    required this.address,
    this.name,
    this.role,
    this.status,
    this.scheduleStatus,
  });

  factory IcalPerson.fromProperty(IcalProperty property) => IcalPerson(
    address: property.rawValue,
    name: property.parameterValue('CN'),
    role: property.parameterValue('ROLE'),
    status: property.parameterValue('PARTSTAT'),
    scheduleStatus: property.parameterValue('SCHEDULE-STATUS'),
  );

  final String address;
  final String? name;
  final String? role;
  final String? status;
  final String? scheduleStatus;
  String get displayName =>
      name?.isNotEmpty == true ? name! : displayCalendarAddress(address);
}

String displayCalendarAddress(String address) {
  final uri = Uri.tryParse(address);
  return uri?.scheme == 'mailto' ? uri!.path : address;
}

final class IcalPeople {
  const IcalPeople({
    this.organizer,
    this.attendees = const [],
    this.participants = const [],
  });

  factory IcalPeople.fromComponent(IcalComponent component) => IcalPeople(
    organizer: switch (component.firstProperty('ORGANIZER')) {
      final property? => IcalPerson.fromProperty(property),
      null => null,
    },
    attendees: component
        .propertiesNamed('ATTENDEE')
        .map(IcalPerson.fromProperty)
        .toList(growable: false),
    participants: component
        .componentsNamed('PARTICIPANT')
        .toList(growable: false),
  );

  final IcalPerson? organizer;
  final List<IcalPerson> attendees;
  final List<IcalComponent> participants;
}

String? participantUid(IcalComponent participant) =>
    participant.firstProperty('UID')?.rawValue;

bool participantHasDerivedFields(IcalComponent participant) =>
    participant.properties.any((property) => property.isDerived) ||
    participant.components.any(participantHasDerivedFields);

String participantDisplayName(IcalComponent participant) =>
    participant.firstProperty('SUMMARY')?.decodedTextValue ??
    displayCalendarAddress(
      participant.firstProperty('CALENDAR-ADDRESS')?.rawValue ??
          participantUid(participant) ??
          '',
    );

final _participantToken = RegExp(r'^[A-Za-z0-9-]+$');

/// Replaces the participant children while retaining all other child components
/// and reusing the original nodes for unchanged participants.
void replaceIcalParticipants(
  IcalComponent target,
  List<IcalComponent> participants,
) {
  final existing = target.componentsNamed('PARTICIPANT').toList();
  final original = <String, List<IcalComponent>>{};
  for (final participant in existing.reversed) {
    original
        .putIfAbsent(semanticComponentHash(participant), () => [])
        .add(participant);
  }
  final signatures = participants.map(semanticComponentHash).toList();
  final remaining = [...signatures];
  for (final participant in existing.where(participantHasDerivedFields)) {
    if (!remaining.remove(semanticComponentHash(participant))) {
      throw const DavException(
        kind: DavErrorKind.invalidCalendarData,
        code: 'IcalDerivedParticipant',
        safeMessage: 'A derived participant can only be changed at its source.',
      );
    }
  }
  final uids = <String?, int>{};
  for (final participant in participants) {
    uids.update(
      participantUid(participant),
      (count) => count + 1,
      ifAbsent: () => 1,
    );
  }
  final available = original.map(
    (hash, matches) => MapEntry(hash, matches.length),
  );
  for (final (index, participant) in participants.indexed) {
    final hash = signatures[index];
    final count = available[hash] ?? 0;
    if (count > 0) {
      available[hash] = count - 1;
      continue;
    }
    final uid = participantUid(participant);
    final type = participant.firstProperty('PARTICIPANT-TYPE')?.rawValue;
    final previous = existing
        .where((value) => participantUid(value) == uid)
        .firstOrNull;
    bool validValue(String name, bool Function(String) validate) {
      final value = participant.firstProperty(name)?.rawValue;
      return value == null ||
          previous?.firstProperty(name)?.rawValue == value ||
          validate(value);
    }

    if (participant.name != 'PARTICIPANT' ||
        uid == null ||
        uid.trim().isEmpty ||
        uids[uid] != 1 ||
        participant.propertiesNamed('UID').length != 1 ||
        type == null ||
        !_participantToken.hasMatch(type) ||
        participant.propertiesNamed('PARTICIPANT-TYPE').length != 1 ||
        const [
          'SUMMARY',
          'CALENDAR-ADDRESS',
          'DESCRIPTION',
          'URL',
        ].any((name) => participant.propertiesNamed(name).length > 1) ||
        !validValue('CALENDAR-ADDRESS', isIcalAbsoluteUri) ||
        !validValue('URL', (value) => safeIcalWebUri(value) != null)) {
      throw const DavException(
        kind: DavErrorKind.invalidCalendarData,
        code: 'IcalInvalidParticipant',
        safeMessage: 'The calendar item contains an invalid participant.',
      );
    }
  }
  final next = participants.indexed.map((entry) {
    final (index, participant) = entry;
    final matches = original[signatures[index]];
    return matches?.isNotEmpty == true
        ? matches!.removeLast()
        : participant.deepCopy();
  }).iterator;
  final children = <IcalNode>[
    for (final child in target.children)
      if (child is! IcalComponent || child.name != 'PARTICIPANT')
        child
      else if (next.moveNext())
        next.current,
  ];
  while (next.moveNext()) {
    children.add(next.current);
  }
  target.children
    ..clear()
    ..addAll(children);
  target.structurallyDirty = true;
}

/// Draft inventory plus the compare-and-set value of the component that was
/// displayed. Stored alongside the event or task's existing editor draft.
final class DavParticipantsDraft {
  const DavParticipantsDraft({
    required this.baseline,
    required this.participants,
  });

  final String baseline;
  final List<IcalComponent> participants;

  static String fingerprint(Iterable<IcalComponent> participants) =>
      participants.map(semanticComponentHash).join('\n');

  static DavParticipantsDraft? fromJson(Object? value) {
    if (value == null) return null;
    if (value is! Map ||
        value['baseline'] is! String ||
        value['ics'] is! String) {
      throw const FormatException('Invalid participant draft.');
    }
    return DavParticipantsDraft(
      baseline: value['baseline'] as String,
      participants: decodeParticipants(value['ics'] as String),
    );
  }

  static List<IcalComponent> decodeParticipants(String serialized) {
    final components = IcalDocument.parse(serialized).calendarComponents;
    if (components.any((value) => value.name != 'PARTICIPANT')) {
      throw const FormatException('Invalid participant inventory.');
    }
    return List.unmodifiable(components);
  }

  String get serializedParticipants =>
      IcalDocument.create(components: participants).serialize();

  Map<String, Object?> toJson() => {
    'baseline': baseline,
    'ics': serializedParticipants,
  };

  void requireBaseline(Iterable<IcalComponent> observed) {
    if (baseline != fingerprint(observed)) throw participantsChanged;
  }

  /// Transfer explicit deltas when the editor switches recurrence scope.
  /// An edited UID with different data in the destination needs review.
  DavParticipantsDraft? retarget({
    required List<IcalComponent> from,
    required List<IcalComponent> to,
  }) {
    requireBaseline(from);
    Map<String, IcalComponent> byUid(List<IcalComponent> values) {
      final map = <String, IcalComponent>{};
      for (final value in values) {
        final id = participantUid(value);
        if (id == null || map.containsKey(id)) throw participantsChanged;
        map[id] = value;
      }
      return map;
    }

    if (fingerprint(from) == fingerprint(to)) return this;
    final before = byUid(from);
    final desired = byUid(participants);
    final target = byUid(to);
    for (final uid in {...before.keys, ...desired.keys}) {
      String? signature(IcalComponent? component) =>
          component == null ? null : semanticComponentHash(component);
      final initial = signature(before[uid]);
      final changed = signature(desired[uid]);
      if (initial == changed) continue;
      final present = signature(target[uid]);
      if (present == changed) continue;
      if (present != null && present != initial) throw participantsChanged;
      if (desired[uid] case final value?) {
        target[uid] = value;
      } else {
        target.remove(uid);
      }
    }
    final baseline = fingerprint(to);
    final retargeted = target.values.toList(growable: false);
    return fingerprint(retargeted) == baseline
        ? null
        : DavParticipantsDraft(baseline: baseline, participants: retargeted);
  }
}

const participantsChanged = DavException(
  kind: DavErrorKind.conflict,
  code: 'DavParticipantsChanged',
  safeMessage:
      'Calendar participants changed. Reopen this item to review them.',
);
