import 'package:flutter/widgets.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../dav/ical/ical_document.dart';
import '../../dav/mutation/dav_mutation_patch.dart';
import '../journal_component.dart';
import 'journal_controls.dart';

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

final class JournalPropertyDraft {
  JournalPropertyDraft(
    this.name,
    VoidCallback changed, [
    IcalProperty? original,
  ]) : original = original,
       value = TextEditingController(
         text: _textValue(name, original?.parameters ?? const [])
             ? original?.decodedTextValue
             : original?.rawValue,
       ),
       parameters = [
         for (final parameter
             in original?.parameters ?? const <IcalParameter>[])
           JournalParameterDraft(changed, parameter),
       ] {
    value.addListener(changed);
  }

  final String name;
  final IcalProperty? original;
  final TextEditingController value;
  final List<JournalParameterDraft> parameters;

  Map<String, Object?> toDraftJson() => {
    'name': name,
    'value': value.text,
    if (original case final property?)
      'original': journalDraftPropertyToJson(property),
    'parameters': [
      for (final parameter in parameters)
        {
          'name': parameter.name.text,
          'value': parameter.value.text,
          'quoted': parameter.quoted,
        },
    ],
  };

  static JournalPropertyDraft fromDraftJson(
    Map<String, Object?> json,
    VoidCallback changed, {
    IcalProperty? original,
  }) {
    final name = json['name'] as String;
    final value = json['value'] as String;
    final parameters = [
      for (final item in (json['parameters'] as List).cast<Map>())
        (
          name: item['name'] as String,
          value: item['value'] as String,
          quoted: item['quoted'] as bool,
        ),
    ];
    if (json['original'] case final Map saved) {
      original ??= journalDraftPropertyFromJson(
        name,
        saved.cast<String, Object?>(),
      );
    }
    final result = JournalPropertyDraft(name, () {}, original);
    result.value.text = value;
    result.value.addListener(changed);
    for (final parameter in result.parameters) {
      parameter.dispose();
    }
    result.parameters
      ..clear()
      ..addAll([
        for (final parameter in parameters)
          JournalParameterDraft.fromText(
            changed,
            parameter.name,
            parameter.value,
            parameter.quoted,
          ),
      ]);
    return result;
  }

  IcalProperty toProperty({bool validate = false}) {
    final fields = parameters
        .map((p) => p.parameter(validate: validate))
        .toList();
    final text = _textValue(name, fields);
    final raw =
        (text ? original?.decodedTextValue : original?.rawValue) ==
                value.text &&
            text == _textValue(name, original?.parameters ?? const [])
        ? original!.rawValue
        : text
        ? encodeIcalText(value.text)
        : value.text;
    if (validate && !text && (raw.contains('\r') || raw.contains('\n'))) {
      throw const FormatException('Enter one calendar value per field.');
    }
    final updated = IcalProperty(
      group: original?.group,
      name: name,
      parameters: fields,
      rawValue: raw,
      originalPhysicalLines: const [],
      isDirty: true,
    );
    return updated.serializeLogicalLine() == original?.serializeLogicalLine()
        ? original!
        : updated;
  }

  void dispose() {
    value.dispose();
    for (final parameter in parameters) {
      parameter.dispose();
    }
  }
}

bool _textValue(String name, List<IcalParameter> parameters) {
  final type = parameters
      .where((p) => p.name == 'VALUE')
      .firstOrNull
      ?.values
      .firstOrNull;
  if (type != null) {
    return type.toUpperCase() == 'TEXT' &&
        name != 'CATEGORIES' &&
        name != 'REQUEST-STATUS';
  }
  return const {
    'COMMENT',
    'CONTACT',
    'COLOR',
    'REFID',
    'DESCRIPTION',
    'NAME',
    'SUMMARY',
  }.contains(name);
}

final class JournalParameterDraft {
  JournalParameterDraft(VoidCallback changed, [IcalParameter? original])
    : this.fromText(
        changed,
        original?.name ?? '',
        original?.values.join('\n') ?? '',
        original?.wasQuoted ?? false,
      );

  JournalParameterDraft.fromText(
    VoidCallback changed,
    String rawName,
    String rawValue,
    this.quoted,
  ) : name = TextEditingController(text: rawName),
      value = TextEditingController(text: rawValue) {
    name.addListener(changed);
    value.addListener(changed);
  }

  final TextEditingController name;
  final TextEditingController value;
  final bool quoted;

  IcalParameter parameter({required bool validate}) {
    final token = name.text.trim().toUpperCase();
    if (validate && !RegExp(r'^[A-Z0-9-]+$').hasMatch(token)) {
      throw const FormatException('Enter a valid iCalendar parameter name.');
    }
    return IcalParameter(
      name: token,
      values: value.text.split('\n'),
      wasQuoted: quoted,
    );
  }

  void dispose() {
    name.dispose();
    value.dispose();
  }
}

Map<String, Object?> journalDraftPropertyToJson(IcalProperty property) => {
  ...DavRawPropertyValue(
    value: property.rawValue,
    group: property.group,
    parameters: property.parameters,
  ).toJson(),
  if (!property.isDirty && property.originalPhysicalLines.isNotEmpty)
    'lines': property.originalPhysicalLines,
};

/// Draft input may be incomplete. Mutation patches use the validated decoder.
IcalProperty journalDraftPropertyFromJson(
  String name,
  Map<String, Object?> json,
) {
  final lines = (json['lines'] as List?)?.cast<String>() ?? const <String>[];
  return IcalProperty(
    name: name,
    group: json['group'] as String?,
    rawValue: json['value'] as String,
    parameters: [
      for (final parameter in (json['parameters'] as List).cast<Map>())
        IcalParameter(
          name: parameter['name'] as String,
          values: (parameter['values'] as List).cast<String>(),
          wasQuoted: parameter['wasQuoted'] as bool,
        ),
    ],
    originalPhysicalLines: lines,
    isDirty: lines.isEmpty,
  );
}

List<DavPatchOperation> journalDetailsOperations(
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

const _systemMetadata = {
  'UID',
  'DTSTAMP',
  'CREATED',
  'LAST-MODIFIED',
  'SEQUENCE',
};

class JournalPropertyEditor extends StatefulWidget {
  const JournalPropertyEditor({
    required this.ui,
    required this.layout,
    required this.fields,
    required this.changed,
    this.allowedFields = journalDetailsFields,
    this.singletonFields = journalDetailsSingletons,
    this.requiredFields = const {},
    this.canEditValue,
    this.title,
    super.key,
  });

  final JournalControls ui;
  final JournalEditorLayout layout;
  final List<JournalPropertyDraft> fields;
  final VoidCallback changed;
  final Set<String> allowedFields;
  final Set<String> singletonFields;
  final Set<String> requiredFields;
  final bool Function(JournalPropertyDraft)? canEditValue;
  final String? title;

  @override
  State<JournalPropertyEditor> createState() => _JournalPropertyEditorState();
}

class _JournalPropertyEditorState extends State<JournalPropertyEditor> {
  void update(VoidCallback operation) {
    if (!mounted) return;
    setState(operation);
    widget.changed();
  }

  bool _canEditValue(JournalPropertyDraft field) =>
      !_systemMetadata.contains(field.name) &&
      !isDerivedJournalProperty(field.original) &&
      (widget.canEditValue?.call(field) ?? true);

  Future<void> _open(JournalPropertyDraft field) async {
    final layout = widget.layout;
    final canEditParameters =
        !_systemMetadata.contains(field.name) &&
        !isDerivedJournalProperty(field.original);
    await layout.openDetails(
      context,
      field.name,
      (context) => StatefulBuilder(
        builder: (context, setDetailsState) {
          final l10n = AppLocalizations.of(context);
          void change(VoidCallback mutation) =>
              setDetailsState(() => update(mutation));

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              layout.group([
                if (_canEditValue(field))
                  widget.ui.input(field.name, controller: field.value)
                else
                  layout.informationRow(field.name, field.value.text),
              ]),
              for (final parameter in field.parameters)
                KeyedSubtree(
                  key: ObjectKey(parameter),
                  child: layout.group([
                    if (canEditParameters) ...[
                      widget.ui.input(
                        l10n.journalParameterName,
                        controller: parameter.name,
                      ),
                      widget.ui.input(
                        l10n.journalParameterValues,
                        controller: parameter.value,
                        lines: 2,
                      ),
                      layout.actionRow(
                        l10n.removeAction,
                        () => change(() {
                          field.parameters.remove(parameter);
                          WidgetsBinding.instance.addPostFrameCallback(
                            (_) => parameter.dispose(),
                          );
                        }),
                        icon: JournalActionIcon.remove,
                      ),
                    ] else
                      layout.informationRow(
                        parameter.name.text,
                        parameter.value.text,
                      ),
                  ]),
                ),
              if (canEditParameters)
                layout.actionGroup([
                  layout.actionRow(
                    l10n.journalAddParameter,
                    () => change(
                      () => field.parameters.add(
                        JournalParameterDraft(widget.changed),
                      ),
                    ),
                    icon: JournalActionIcon.add,
                  ),
                ]),
            ],
          );
        },
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final layout = widget.layout;
    final choices = widget.allowedFields.where(
      (name) =>
          !widget.singletonFields.contains(name) ||
          !widget.fields.any((field) => field.name == name),
    );
    return layout.group([
      for (final field in widget.fields)
        KeyedSubtree(
          key: ObjectKey(field),
          child: layout.actionRow(
            field.name,
            () => _open(field),
            subtitle: field.value.text.isEmpty ? null : field.value.text,
            icon: JournalActionIcon.settings,
            remove:
                !_canEditValue(field) ||
                    widget.requiredFields.contains(field.name)
                ? null
                : (
                    label: l10n.removeAction,
                    run: () => update(() {
                      widget.fields.remove(field);
                      WidgetsBinding.instance.addPostFrameCallback(
                        (_) => field.dispose(),
                      );
                    }),
                  ),
          ),
        ),
      if (choices.isNotEmpty)
        widget.ui.choose(
          l10n.journalPropertyType,
          '',
          [
            (id: '', label: l10n.journalAddProperty),
            for (final name in choices) (id: name, label: name),
          ],
          (name) {
            if (name.isEmpty) return;
            final field = JournalPropertyDraft(name, widget.changed);
            update(() => widget.fields.add(field));
            _open(field);
          },
        ),
    ], title: widget.title);
  }
}
