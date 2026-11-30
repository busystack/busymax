import 'dart:convert';

import '../../../dav/ical/ical_document.dart';
import '../../../dav/mutation/dav_mutation_patch.dart';

/// The authored attendee inventory and the component it was edited against.
final class DavTaskAssignmentDraft {
  const DavTaskAssignmentDraft({required this.attendees, this.baseline});

  final List<DavRawPropertyValue> attendees;
  final String? baseline;

  static String fingerprint(IcalComponent component) => jsonEncode([
    for (final name in ['ORGANIZER', 'ATTENDEE'])
      for (final property in component.propertiesNamed(name))
        property.serializeLogicalLine(),
  ]);

  static DavTaskAssignmentDraft? fromJson(Object? value) {
    if (value == null) return null;
    if (value is! Map || value['attendees'] is! List) {
      throw const FormatException('Invalid task assignment draft.');
    }
    return DavTaskAssignmentDraft(
      attendees: DavRawPropertyValue.listFromJson(value['attendees'])!,
      baseline: value['baseline'] as String?,
    );
  }

  Map<String, Object?> toJson() => {
    'attendees': [for (final attendee in attendees) attendee.toJson()],
    if (baseline != null) 'baseline': baseline,
  };
}

enum DavTaskAssignmentResponse {
  accept('ACCEPTED'),
  tentative('TENTATIVE'),
  decline('DECLINED'),
  inProgress('IN-PROCESS'),
  complete('COMPLETED');

  const DavTaskAssignmentResponse(this.status);
  final String status;
}
