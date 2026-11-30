import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../dav/ical/ical_document.dart';
import '../journal_component.dart';
import 'journal_controls.dart';
import 'journal_property_editor.dart';

class JournalChildDraft {
  JournalChildDraft(this.original, VoidCallback changed)
    : fields = [
        for (final property in original.properties)
          if (_editableChildFields(original.name).contains(property.name))
            JournalPropertyDraft(property.name, changed, property),
      ],
      children = [
        for (final child in original.components)
          JournalChildDraft(child, changed),
      ];

  factory JournalChildDraft.create(String type, VoidCallback changed) {
    final component = IcalComponent(
      name: type,
      originalBeginLine: 'BEGIN:$type',
      originalEndLine: 'END:$type',
      children: [
        if (type != 'VSTATUS')
          IcalProperty(
            group: null,
            name: 'UID',
            rawValue: '${const Uuid().v4()}@busymax.local',
            parameters: const [],
            originalPhysicalLines: const [],
            isDirty: true,
          ),
      ],
    );
    final draft = JournalChildDraft(component, changed);
    for (final name in journalChildRequiredFields[type]!) {
      if (component.firstProperty(name) == null) {
        draft.fields.add(JournalPropertyDraft(name, changed));
      }
    }
    return draft;
  }

  final IcalComponent original;
  final List<JournalPropertyDraft> fields;
  final List<JournalChildDraft> children;
  String get name => original.name;

  JournalChildDraft._(this.original, this.fields, this.children);

  Map<String, Object?> toDraftJson({bool includeOriginal = true}) => {
    if (includeOriginal) 'original': journalChildDraftToJson(original),
    'fields': [
      for (final field in fields)
        {
          ...field.toDraftJson(),
          'index': original.children.indexOf(field.original ?? original),
        },
    ],
    'children': [
      for (final child in children)
        {
          ...child.toDraftJson(
            includeOriginal: !original.children.contains(child.original),
          ),
          'index': original.children.indexOf(child.original),
        },
    ],
  };

  static JournalChildDraft fromDraftJson(
    Map<String, Object?> json,
    VoidCallback changed, {
    IcalComponent? original,
  }) {
    final baseline =
        original ??
        journalChildDraftFromJson(
          (json['original'] as Map).cast<String, Object?>(),
        );
    final fields = <JournalPropertyDraft>[];
    final children = <JournalChildDraft>[];
    final result = JournalChildDraft._(baseline, fields, children);
    try {
      for (final field in (json['fields'] as List).cast<Map>()) {
        final index = field['index'] as int;
        fields.add(
          JournalPropertyDraft.fromDraftJson(
            field.cast<String, Object?>(),
            changed,
            original: index < 0
                ? null
                : baseline.children[index] as IcalProperty,
          ),
        );
      }
      for (final child in (json['children'] as List).cast<Map>()) {
        final index = child['index'] as int;
        children.add(
          fromDraftJson(
            child.cast<String, Object?>(),
            changed,
            original: index < 0
                ? null
                : baseline.children[index] as IcalComponent,
          ),
        );
      }
      return result;
    } on Object {
      result.dispose();
      rethrow;
    }
  }

  bool get containsDerived =>
      original.properties.any(isDerivedJournalProperty) ||
      children.any((child) => child.containsDerived);

  IcalComponent toComponent({bool validate = false}) {
    final editable = _editableChildFields(name);
    final remainingFields = fields
        .where((field) => editable.contains(field.name))
        .toList();
    final remainingChildren = [...children];
    final updated = <IcalNode>[];
    for (final node in original.children) {
      if (node is IcalProperty && editable.contains(node.name)) {
        final index = remainingFields.indexWhere(
          (draft) => identical(draft.original, node),
        );
        if (index >= 0) {
          updated.add(
            remainingFields.removeAt(index).toProperty(validate: validate),
          );
        }
      } else if (node is IcalComponent) {
        final index = remainingChildren.indexWhere(
          (draft) => identical(draft.original, node),
        );
        if (index >= 0) {
          updated.add(
            remainingChildren.removeAt(index).toComponent(validate: validate),
          );
        }
      } else {
        updated.add(node.deepCopy());
      }
    }
    final firstChild = updated.indexWhere((node) => node is IcalComponent);
    updated.insertAll(firstChild < 0 ? updated.length : firstChild, [
      for (final field in remainingFields) field.toProperty(validate: validate),
    ]);
    updated.addAll([
      for (final child in remainingChildren)
        child.toComponent(validate: validate),
    ]);
    return IcalComponent(
      name: name,
      originalBeginLine: original.originalBeginLine,
      originalEndLine: original.originalEndLine,
      children: updated,
    );
  }

  void dispose() {
    for (final field in fields) {
      field.dispose();
    }
    for (final child in children) {
      child.dispose();
    }
  }
}

Set<String> _editableChildFields(String name) => {
  ...?journalChildRequiredFields[name],
  ...?journalChildOptionalSingletons[name],
  ...?journalChildRepeatableFields[name],
}.difference(const {'UID', 'DTSTAMP', 'CREATED', 'LAST-MODIFIED', 'SEQUENCE'});

Map<String, Object?> journalChildDraftToJson(IcalComponent component) => {
  'name': component.name,
  'children': [
    for (final node in component.children)
      if (node is IcalComponent)
        journalChildDraftToJson(node)
      else if (node is IcalProperty)
        {'property': node.name, ...journalDraftPropertyToJson(node)},
  ],
};

IcalComponent journalChildDraftFromJson(Map<String, Object?> json) {
  final type = json['name'] as String;
  return IcalComponent(
    name: type,
    originalBeginLine: 'BEGIN:$type',
    originalEndLine: 'END:$type',
    children: [
      for (final node in (json['children'] as List).cast<Map>())
        if (node['property'] case final String name)
          journalDraftPropertyFromJson(name, node.cast<String, Object?>())
        else
          journalChildDraftFromJson(node.cast<String, Object?>()),
    ],
  );
}

class JournalComponentEditor extends StatefulWidget {
  const JournalComponentEditor({
    required this.parentType,
    required this.children,
    required this.ui,
    required this.layout,
    required this.changed,
    this.title,
    super.key,
  });

  final String parentType;
  final List<JournalChildDraft> children;
  final JournalControls ui;
  final JournalEditorLayout layout;
  final VoidCallback changed;
  final String? title;

  @override
  State<JournalComponentEditor> createState() => _JournalComponentEditorState();
}

class _JournalComponentEditorState extends State<JournalComponentEditor> {
  Future<void> _open(JournalChildDraft child) async {
    final layout = widget.layout;
    await layout.openDetails(context, child.name, (context) {
      final l10n = AppLocalizations.of(context);
      final properties = child.original.properties.where(
        (property) => !_editableChildFields(child.name).contains(property.name),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          JournalPropertyEditor(
            ui: widget.ui,
            layout: layout,
            fields: child.fields,
            changed: widget.changed,
            allowedFields: _editableChildFields(child.name),
            requiredFields: journalChildRequiredFields[child.name] ?? const {},
            singletonFields: {
              ...?journalChildRequiredFields[child.name],
              ...?journalChildOptionalSingletons[child.name],
            },
            title: l10n.journalAdditionalProperties,
          ),
          if (properties.isNotEmpty)
            layout.group(
              journalInformationRows(properties, layout).toList(),
              title: l10n.journalStoredProperties,
            ),
          JournalComponentEditor(
            parentType: child.name,
            children: child.children,
            ui: widget.ui,
            layout: layout,
            changed: widget.changed,
            title: l10n.journalAdditionalComponents,
          ),
        ],
      );
    });
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final layout = widget.layout;
    final types = journalChildTypes[widget.parentType] ?? const <String>{};
    if (widget.children.isEmpty && types.isEmpty) {
      return const SizedBox.shrink();
    }
    return layout.group([
      for (final child in widget.children)
        KeyedSubtree(
          key: ObjectKey(child),
          child: layout.actionRow(
            child.name,
            () => _open(child),
            subtitle: child.fields
                .where((field) => _componentSummaryFields.contains(field.name))
                .map((field) => field.value.text)
                .where((value) => value.isNotEmpty)
                .firstOrNull,
            icon: JournalActionIcon.settings,
            remove: child.containsDerived
                ? null
                : (
                    label: l10n.removeAction,
                    run: () {
                      setState(() => widget.children.remove(child));
                      widget.changed();
                      WidgetsBinding.instance.addPostFrameCallback(
                        (_) => child.dispose(),
                      );
                    },
                  ),
          ),
        ),
      if (types.isNotEmpty)
        widget.ui.choose(
          l10n.journalComponentType,
          '',
          [
            (id: '', label: l10n.journalAddComponent),
            for (final type in types) (id: type, label: type),
          ],
          (type) {
            if (type.isEmpty) return;
            final child = JournalChildDraft.create(type, widget.changed);
            setState(() => widget.children.add(child));
            widget.changed();
            _open(child);
          },
        ),
    ], title: widget.title);
  }
}

const _componentSummaryFields = {
  'CALENDAR-ADDRESS',
  'NAME',
  'STATUS',
  'SUMMARY',
};

Iterable<Widget> journalInformationRows(
  Iterable<IcalProperty> properties,
  JournalEditorLayout layout,
) sync* {
  for (final property in properties) {
    yield layout.informationRow(property.name, property.rawValue);
    for (final parameter in property.parameters) {
      yield layout.informationRow(parameter.name, parameter.values.join('\n'));
    }
  }
}

Iterable<Widget> journalReadOnlyChildren(
  IcalComponent component,
  JournalEditorLayout layout,
) sync* {
  for (final child in component.components) {
    yield Builder(
      builder: (context) => layout.actionRow(
        child.name,
        () => layout.openDetails(
          context,
          child.name,
          (_) => layout.group([
            ...journalInformationRows(child.properties, layout),
            ...journalReadOnlyChildren(child, layout),
          ]),
        ),
        icon: JournalActionIcon.settings,
        subtitle: child.properties
            .where(
              (property) => _componentSummaryFields.contains(property.name),
            )
            .map((property) => property.decodedTextValue)
            .firstOrNull,
      ),
    );
  }
}
