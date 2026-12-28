import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../dav/ical/ical_document.dart';
import '../../dav/mutation/dav_mutation_patch.dart';
import '../../features/attachments/presentation/dav_attachments_section.dart';
import '../journal_component.dart';
import '../journal_repository.dart';
import 'journal_component_editor.dart';
import 'journal_property_editor.dart';

class JournalDescriptionDraft {
  JournalDescriptionDraft([this.original])
    : text = TextEditingController(text: original?.decodedTextValue),
      language = TextEditingController(
        text: original?.parameterValue('LANGUAGE'),
      ),
      alternate = TextEditingController(
        text: original?.parameterValue('ALTREP'),
      );
  final IcalProperty? original;
  final TextEditingController text;
  final TextEditingController language;
  final TextEditingController alternate;

  bool get derived => isDerivedJournalProperty(original);

  DavRawPropertyValue toRaw() {
    final parameters = [...?original?.parameters];
    for (final (name, value) in [
      ('LANGUAGE', language.text),
      ('ALTREP', alternate.text),
    ]) {
      if (value == (original?.parameterValue(name) ?? '')) continue;
      parameters.removeWhere((p) => p.name == name);
      if (value.isNotEmpty) {
        parameters.add(
          IcalParameter(
            name: name,
            values: [value],
            wasQuoted: name == 'ALTREP',
          ),
        );
      }
    }
    return DavRawPropertyValue(
      value: text.text == original?.decodedTextValue
          ? original!.rawValue
          : encodeIcalText(text.text),
      parameters: parameters,
      group: original?.group,
    );
  }

  void dispose() {
    text.dispose();
    language.dispose();
    alternate.dispose();
  }
}

/// Versioned journal form data. Decode completely before replacing any live controls.
final class JournalDraftFields {
  const JournalDraftFields({
    required this.title,
    required this.date,
    required this.zone,
    required this.mode,
    required this.status,
    required this.frequency,
    required this.baseline,
    required this.descriptions,
    required this.attachments,
    required this.details,
    required this.children,
    required this.pendingLink,
  });

  final String title;
  final String date;
  final String zone;
  final String mode;
  final String status;
  final String frequency;
  final String? baseline;
  final List<JournalDescriptionDraft> descriptions;
  final List<IcalProperty> attachments;
  final List<JournalPropertyDraft> details;
  final List<JournalChildDraft> children;
  final DavPendingAttachmentLink? pendingLink;

  factory JournalDraftFields.decode(String saved, VoidCallback onChanged) {
    final data = (jsonDecode(saved) as Map).cast<String, Object?>();
    final version = data['version'];
    if (version != null && version != 2) {
      throw const FormatException('Unrecognized journal draft version.');
    }
    final title = data['title'] as String;
    final date = data['date'] as String;
    final zone = data['zone'] as String;
    final mode = data['mode'] as String;
    final status = data['status'] as String;
    final frequency = data['frequency'] as String;
    final baseline = data['baselineRawIcs'] as String?;
    DavPendingAttachmentLink? pendingLink;
    if (data['pendingAttachmentLink'] case final Map pending) {
      pendingLink = (
        index: pending['index'] as int?,
        text: pending['text'] as String,
      );
    }
    final descriptions = <JournalDescriptionDraft>[];
    final attachments = <IcalProperty>[];
    final details = <JournalPropertyDraft>[];
    final children = <JournalChildDraft>[];
    try {
      for (final property in _draftProperties(data, 'DESCRIPTION')) {
        descriptions.add(JournalDescriptionDraft(property));
      }
      attachments.addAll(_draftProperties(data, 'ATTACH'));
      if (data['details'] case final List entries) {
        for (final item in entries.cast<Map>()) {
          final name = item['name'] as String;
          if (!journalDetailsFields.contains(name)) {
            throw const FormatException('Unrecognized journal draft field.');
          }
          final field = item.cast<String, Object?>();
          details.add(
            version == 2
                ? JournalPropertyDraft.fromDraftJson(field, onChanged)
                : JournalPropertyDraft(
                    name,
                    onChanged,
                    journalDraftPropertyFromJson(name, field),
                  ),
          );
        }
      }
      if (data['children'] case final List entries) {
        for (final item in entries.cast<Map>()) {
          final child = item.cast<String, Object?>();
          children.add(
            version == 2
                ? JournalChildDraft.fromDraftJson(child, onChanged)
                : JournalChildDraft(
                    journalChildDraftFromJson(child),
                    onChanged,
                  ),
          );
        }
      }
    } on Object {
      for (final description in descriptions) {
        description.dispose();
      }
      for (final detail in details) {
        detail.dispose();
      }
      for (final child in children) {
        child.dispose();
      }
      rethrow;
    }
    if (!details.any((field) => field.name == 'URL')) {
      details.add(JournalPropertyDraft('URL', onChanged));
    }
    return JournalDraftFields(
      title: title,
      date: date,
      zone: zone,
      mode: mode,
      status: status,
      frequency: frequency,
      baseline: baseline,
      descriptions: descriptions,
      attachments: attachments,
      details: details,
      children: children,
      pendingLink: pendingLink,
    );
  }

  static Iterable<IcalProperty> _draftProperties(
    Map<String, Object?> data,
    String name,
  ) => (data[name] as List).map(
    (item) => journalDraftPropertyFromJson(
      name,
      (item as Map).cast<String, Object?>(),
    ),
  );

  String encode() => jsonEncode({
    'version': 2,
    'baselineRawIcs': baseline,
    'title': title,
    'date': date,
    'zone': zone,
    'mode': mode,
    'status': status,
    'frequency': frequency,
    'details': [for (final field in details) field.toDraftJson()],
    if (pendingLink case final pending?)
      'pendingAttachmentLink': {'index': pending.index, 'text': pending.text},
    'children': [for (final child in children) child.toDraftJson()],
    'DESCRIPTION': [for (final draft in descriptions) draft.toRaw().toJson()],
    'ATTACH': [
      for (final property in attachments) journalDraftPropertyToJson(property),
    ],
  });
}
