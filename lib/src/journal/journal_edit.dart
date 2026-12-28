import '../dav/ical/ical_document.dart';
import '../dav/mutation/dav_mutation_patch.dart';
import 'journal_component.dart';

enum JournalFrequency { daily, weekly, monthly, yearly }

const journalDetailsFields = {
  'CLASS',
  'ORGANIZER',
  'URL',
  'COLOR',
  'ATTENDEE',
  'CATEGORIES',
  'COMMENT',
  'CONTACT',
  'RELATED-TO',
  'REQUEST-STATUS',
  'IMAGE',
  'STYLED-DESCRIPTION',
  'STRUCTURED-DATA',
  'LINK',
  'CONCEPT',
  'REFID',
  'RRULE',
  'RDATE',
  'EXDATE',
};
const journalDetailsSingletons = {
  'CLASS',
  'ORGANIZER',
  'URL',
  'COLOR',
  'RRULE',
};

/// Validated editor values, independent of the text controllers and database.
final class JournalEdit {
  const JournalEdit({
    required this.title,
    required this.start,
    required this.status,
    required this.descriptions,
    required this.attachments,
    required this.frequency,
    required this.details,
    required this.children,
  });

  final String? title;
  final IcalProperty? start;
  final String? status;
  final List<DavRawPropertyValue> descriptions;
  final List<DavRawPropertyValue> attachments;
  final JournalFrequency? frequency;
  final List<IcalProperty> details;
  final List<IcalComponent> children;

  /// Preserve properties and parameters the editor did not change.
  List<DavPatchOperation> operationsFor(JournalComponent original) {
    final before = original.component.firstProperty('DTSTART');
    return [
      ..._detailsOperations(original.component, details),
      if (IcalDocument.create(
            components: original.component.components.toList(),
          ).serialize() !=
          IcalDocument.create(components: children).serialize())
        DavPatchOperation.replaceJournalChildren(children),
      if (title != original.title) DavPatchOperation.setText('SUMMARY', title),
      if (status != original.status)
        DavPatchOperation.setRaw('STATUS', status, preserveParameters: true),
      if (start?.serializeLogicalLine() != before?.serializeLogicalLine())
        DavPatchOperation.setRaw(
          'DTSTART',
          start?.rawValue,
          parameters: start?.parameters ?? const [],
        ),
      if (!_sameProperties(original.descriptions, descriptions))
        DavPatchOperation.replaceRepeatedRaw('DESCRIPTION', descriptions),
      if (!_sameProperties(
        original.component.propertiesNamed('ATTACH').toList(),
        attachments,
      ))
        DavPatchOperation.replaceRepeatedRaw('ATTACH', attachments),
    ];
  }
}

bool _sameProperties(
  List<IcalProperty> current,
  List<DavRawPropertyValue> values,
) {
  if (current.length != values.length) return false;
  for (var index = 0; index < current.length; index++) {
    final value = values[index];
    final before = current[index];
    final after = IcalProperty(
      group: value.group,
      name: before.name,
      parameters: value.parameters,
      rawValue: value.value,
      originalPhysicalLines: const [],
    );
    if (before.serializeLogicalLine() != after.serializeLogicalLine()) {
      return false;
    }
  }
  return true;
}

List<DavPatchOperation> _detailsOperations(
  IcalComponent baseline,
  List<IcalProperty> output,
) {
  final changes = <DavPatchOperation>[];
  for (final name in journalDetailsFields) {
    final before = baseline
        .propertiesNamed(name)
        .map((p) => p.serializeLogicalLine())
        .toList();
    final after = output.where((p) => p.name == name).toList();
    if (before.length == after.length &&
        after.indexed.every(
          (item) => item.$2.serializeLogicalLine() == before[item.$1],
        )) {
      continue;
    }
    if (journalDetailsSingletons.contains(name)) {
      if (after.length > 1) {
        // Repeated RRULE is preserved by unrelated edits. Authoring follows the
        // RFC recommendation of a single rule.
        throw const FormatException('Use one value for this journal field.');
      }
      changes.add(
        DavPatchOperation.setRaw(
          name,
          after.firstOrNull?.rawValue,
          parameters: after.firstOrNull?.parameters ?? const [],
        ),
      );
    } else {
      changes.add(
        DavPatchOperation.replaceRepeatedRaw(name, [
          for (final property in after)
            DavRawPropertyValue(
              value: property.rawValue,
              group: property.group,
              parameters: property.parameters,
            ),
        ]),
      );
    }
  }
  return changes;
}
