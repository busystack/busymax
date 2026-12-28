import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../app/busymax_window_close.dart';
import '../../dav/dav_errors.dart';
import '../../dav/ical/ical_attachments.dart';
import '../../dav/ical/ical_document.dart';
import '../../dav/ical/ical_recurrence.dart';
import '../../dav/ical/ical_semantics.dart';
import '../../dav/mutation/dav_mutation_patch.dart';
import '../../dav/storage/dav_collection_capabilities.dart';
import '../../db/app_database.dart';
import '../../features/attachments/presentation/dav_attachments_section.dart';
import '../../features/people/presentation/dav_participants_editor.dart';
import '../../features/recurrence/domain/recurrence_rule.dart';
import '../../features/recurrence/presentation/recurrence_summary.dart';
import '../../l10n/localized_formatters.dart';
import '../../ui/common/flutter_material.dart'
    show PopupMenuButton, PopupMenuItem;
import '../journal_component.dart';
import '../journal_editor_transactions.dart';
import '../journal_repository.dart';
import 'journal_component_editor.dart';
import 'journal_controls.dart';
import 'journal_draft_fields.dart';
import 'journal_draft_writer.dart';
import 'journal_person_picker.dart';
import 'journal_property_editor.dart';
import 'journal_providers.dart';
import 'journal_relationships.dart';
import 'material_journal_controls.dart' show showMaterialJournalConfirmation;

final _organizerAddresses = StreamProvider.autoDispose
    .family<List<String>, String>(
      (ref, collectionId) => ref
          .watch(journalRepositoryProvider)
          .watchOrganizerAddresses(collectionId),
    );
typedef JournalSave = Future<void> Function(
  DavCollection? destination,
  DavJournalDraft? persistedDraft,
  JournalEdit values,
);

class JournalEditor extends ConsumerStatefulWidget {
  const JournalEditor({
    super.key,
    required this.repository,
    required this.draftId,
    required this.ui,
    this.navigationCoordinator,
    required this.snapshot,
    required this.source,
    required this.writable,
    required this.busy,
    required this.error,
    required this.close,
    required this.save,
    required this.files,
    required this.run,
    this.conflict,
    this.occurrences,
    this.openOccurrence,
    this.occurrenceScope,
    this.changeOccurrenceStatus,
    this.cancelRange,
    this.delete,
    this.duplicate,
    this.export,
    this.move,
    this.recoverAsNew,
    this.destinationSources = const [],
    required this.accountLabels,
    this.initialDate,
    required this.openReference,
  });

  final JournalControls ui;
  final BusyMaxWindowCloseCoordinator? navigationCoordinator;
  final JournalRepository repository;
  final String draftId;
  final JournalSnapshot? snapshot;
  final DavCollection? source;
  final bool writable;
  final bool busy;
  final String? error;
  final VoidCallback close;
  final JournalSave save;
  final JournalFileActions? files;
  final Future<void> Function(Future<void> Function()) run;
  final Widget? conflict;
  final List<IcalOccurrence> Function(DateTime day)? occurrences;
  final void Function(IcalOccurrence, bool)? openOccurrence;
  final bool? occurrenceScope;
  final VoidCallback? changeOccurrenceStatus;
  final VoidCallback? cancelRange;
  final Future<void> Function(DavJournalDraft?)? delete;
  final VoidCallback? duplicate;
  final VoidCallback? export;
  final Widget Function(bool enabled)? move;
  final Future<void> Function(String content)? recoverAsNew;
  final List<DavCollection> destinationSources;
  final Map<String, String> accountLabels;
  final DateTime? initialDate;
  final Future<void> Function(
    BuildContext,
    DavCollection,
    IcalProperty,
    JournalLinkTarget,
  )
  openReference;

  @override
  ConsumerState<JournalEditor> createState() => _JournalEditorState();
}

class _JournalEditorState extends ConsumerState<JournalEditor> {
  late final _title = TextEditingController(
    text: widget.snapshot?.component.title,
  );
  late final _original = widget.snapshot?.component.component.firstProperty(
    'DTSTART',
  );
  late final _date = TextEditingController(
    text:
        _original?.rawValue ??
        (widget.snapshot == null && widget.initialDate != null
            ? DateFormat('yyyyMMdd').format(widget.initialDate!)
            : null),
  );
  late final _zone = TextEditingController(
    text: _original?.parameterValue('TZID'),
  );
  late String _status = widget.snapshot?.component.status ?? '';
  late String _mode =
      widget.snapshot?.component.start?.kind.name ??
      (widget.snapshot == null && widget.initialDate != null ? 'date' : '');
  String _lastTimedMode = 'floatingDateTime';
  bool _timeValid = true;
  String _frequency = '';
  DateTime? _inspectionDate;
  bool _showOccurrences = false;
  bool _choosingOrganizer = false;
  bool _selectingAttendee = false;
  JournalPropertyDraft? _editingAttendee;
  final _descriptionSettings = <JournalDescriptionDraft>{};
  late final _descriptions = [
    for (final property
        in widget.snapshot?.component.descriptions ?? const <IcalProperty>[])
      JournalDescriptionDraft(property),
  ];
  JournalDescriptionDraft _emptyDescription = JournalDescriptionDraft();
  late final _attachments = [
    ...?widget.snapshot?.component.component.propertiesNamed('ATTACH'),
  ];
  final _attachmentsKey = GlobalKey<CalDavAttachmentsSectionState>();
  DavPendingAttachmentLink? _pendingAttachmentLink;
  JournalPropertyDraft get _url =>
      _details.firstWhere((field) => field.name == 'URL');
  bool get _validUrl =>
      _url.value.text == (_url.original?.rawValue ?? '') ||
      _url.value.text.trim().isEmpty ||
      safeIcalWebUri(_url.value.text) != null;
  late final _details = [
    if (widget.snapshot?.component.component.firstProperty('URL') == null)
      JournalPropertyDraft('URL', _persistDraft),
    for (final property
        in widget.snapshot?.component.component.properties ??
            const <IcalProperty>[])
      if (journalDetailsFields.contains(property.name))
        JournalPropertyDraft(property.name, _persistDraft, property),
  ];
  late final _children = [
    for (final child
        in widget.snapshot?.component.component.components ??
            const <IcalComponent>[])
      JournalChildDraft(child, _persistDraft),
  ];
  bool _showOrganization = false;
  bool _loadingDraft = true;
  bool _staleDraft = false;
  bool _draftLoadFailed = false;
  bool _draftListenersAttached = false;
  bool _draftLeaving = false;
  bool _confirmingClose = false;
  String? _unreadableDraft;
  late String? _draftBaselineRawIcs = widget.snapshot?.effectiveRawIcs;
  bool _saving = false;

  late final _writer = JournalDraftWriter(
    snapshot: _snapshotDraft,
    persist: widget.repository.writeEditorDraft,
    id: widget.draftId,
    baselineDigest: _baselineDigest,
  );

  void _draftStateChanged() => setState(() {});

  // The opening collection identifies the draft. The destination is editable.
  late String? _destinationId = widget.source?.id;

  DavCollection? get _destination => widget.destinationSources
      .where((source) => source.id == _destinationId)
      .firstOrNull;

  bool get _writable {
    if (widget.snapshot != null) return widget.writable;
    final source = _destination;
    return source != null &&
        collectionCapabilitiesFromStored(source).canAttemptCreateJournal;
  }

  late final _baselineDigest = widget.snapshot == null
      ? null
      : sha256
            .convert(utf8.encode(widget.snapshot!.effectiveRawIcs))
            .toString();

  @override
  void initState() {
    super.initState();
    _writer.addListener(_draftStateChanged);
    unawaited(_loadDraft());
  }

  Future<void> _loadDraft() async {
    if (mounted && !_loadingDraft) setState(() => _loadingDraft = true);
    try {
      final draft = await widget.repository.readDraft(widget.draftId);
      if (!mounted) return;
      if (draft != null) {
        _staleDraft = draft.baselineDigest != _baselineDigest;
        if (widget.snapshot == null) _destinationId = draft.collectionId;
        try {
          _restoreDraft(draft.contentJson);
        } on Object {
          _unreadableDraft = draft.contentJson;
        }
      }
      _writer.initialize(draft);
      _draftLoadFailed = false;
    } on Object {
      _draftLoadFailed = true;
    }
    if (!mounted) return;
    if (!_draftListenersAttached) {
      for (final controller in [_title, _date, _zone]) {
        controller.addListener(_persistDraft);
      }
      for (final description in _descriptions) {
        _listenDescription(description);
      }
      _draftListenersAttached = true;
    }
    setState(() => _loadingDraft = false);
  }

  void _restoreDraft(String saved) {
    final fields = JournalDraftFields.decode(saved, _persistDraft);
    _pendingAttachmentLink = fields.pendingLink;
    _title.text = fields.title;
    _date.text = fields.date;
    _zone.text = fields.zone;
    _mode = fields.mode;
    _status = fields.status;
    _frequency = fields.frequency;
    _draftBaselineRawIcs =
        fields.baseline ??
        (_staleDraft ? null : widget.snapshot?.effectiveRawIcs);
    for (final description in _descriptions) {
      description.dispose();
    }
    for (final detail in _details) {
      detail.dispose();
    }
    for (final child in _children) {
      child.dispose();
    }
    _descriptions
      ..clear()
      ..addAll(fields.descriptions);
    if (_draftListenersAttached) {
      for (final description in _descriptions) {
        _listenDescription(description);
      }
    }
    _attachments
      ..clear()
      ..addAll(fields.attachments);
    _details
      ..clear()
      ..addAll(fields.details);
    _children
      ..clear()
      ..addAll(fields.children);
  }

  void _listenDescription(JournalDescriptionDraft draft) {
    for (final controller in [draft.text, draft.language, draft.alternate]) {
      controller.addListener(_persistDraft);
    }
  }

  String _draftContent() => JournalDraftFields(
    title: _title.text,
    date: _date.text,
    zone: _zone.text,
    mode: _mode,
    status: _status,
    frequency: _frequency,
    baseline: _draftBaselineRawIcs,
    descriptions: _descriptions,
    details: _details,
    children: _children,
    attachments: _attachments,
    pendingLink: _pendingAttachmentLink,
  ).encode();

  String? get _draftCollectionId =>
      widget.snapshot?.collection.id ?? _destinationId;

  JournalDraftSnapshot _snapshotDraft() =>
      (collectionId: _draftCollectionId, content: _draftContent());

  void _persistDraft({bool retry = false}) {
    if (_loadingDraft ||
        _saving ||
        _staleDraft ||
        _draftLoadFailed ||
        _unreadableDraft != null) {
      return;
    }
    _writer.changed(retry: retry);
  }

  Future<bool> _flushDraft() async {
    if (_saving ||
        widget.busy ||
        _draftLeaving ||
        _loadingDraft ||
        _draftLoadFailed) {
      return false;
    }
    setState(() => _draftLeaving = true);
    try {
      return await _writer.flush();
    } finally {
      if (mounted) setState(() => _draftLeaving = false);
    }
  }

  Future<void> _requestClose() async {
    if (_saving || widget.busy || _draftLeaving || _confirmingClose) return;
    if (!_writer.hasDraft || _draftLoadFailed) {
      if (_draftLoadFailed || await _flushDraft()) {
        if (mounted) widget.close();
      }
      return;
    }
    final l10n = AppLocalizations.of(context);
    _confirmingClose = true;
    try {
      if (await _confirm(
            title: l10n.discardChanges,
            message: l10n.journalDiscardConfirmation,
            action: l10n.discardChangesAction,
            destructive: true,
          ) &&
          mounted) {
        await _discardDraft();
      }
    } finally {
      _confirmingClose = false;
    }
  }

  void _changeDraft(VoidCallback change) {
    if (_saving || widget.busy || _draftLeaving) return;
    setState(change);
    _persistDraft();
  }

  Future<void> _save() async {
    if (_saving ||
        widget.busy ||
        _staleDraft ||
        !_writable ||
        _draftLoadFailed ||
        _unreadableDraft != null) {
      return;
    }
    if (!_validUrl || _attachmentsKey.currentState?.finishLink() == false) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _saving = true);
    try {
      await _writer.flush();
      if (!mounted || !_writable || _writer.failed) return;
      final oldTitle = widget.snapshot?.component.title;
      await widget.save(
        _destination,
        _writer.persisted,
        JournalEdit(
          title: _title.text.isEmpty && oldTitle != '' ? null : _title.text,
          start: _start(),
          status: _status.isEmpty ? null : _status,
          descriptions: _descriptions.map((draft) => draft.toRaw()).toList(),
          attachments: [
            for (final property in _attachments)
              DavRawPropertyValue(
                value: property.rawValue,
                parameters: property.parameters,
                group: property.group,
              ),
          ],
          frequency: _mode.isEmpty || _frequency.isEmpty
              ? null
              : JournalFrequency.values.byName(_frequency),
          details: [
            for (final field in _details)
              if (field.name != 'URL' || field.value.text.trim().isNotEmpty)
                if (field.name != 'URL' ||
                    field.value.text == field.original?.rawValue)
                  field.toProperty(validate: true)
                else
                  (field.toProperty(validate: true)
                    ..rawValue = field.value.text.trim()),
          ],
          children: _children
              .map((child) => child.toComponent(validate: true))
              .toList(),
        ),
      );
    } on FormatException catch (error) {
      if (mounted) {
        await widget.run(() async {
          throw DavException(
            kind: DavErrorKind.invalidCalendarData,
            code: 'IcalInvalidJournalField',
            safeMessage: error.message,
          );
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _discardDraft() async {
    if (_saving || widget.busy || _draftLeaving || _draftLoadFailed) return;
    await widget.run(() async {
      await _writer.flush();
      await widget.repository.discardIfUnchanged(
        widget.draftId,
        _writer.persisted,
      );
      if (mounted) widget.close();
    });
  }

  String _recoveryJson() => const JsonEncoder.withIndent('  ').convert({
    'format': 'busymax-journal-draft',
    'version': 1,
    'draftId': widget.draftId,
    'savedIcalendar': widget.snapshot?.effectiveRawIcs,
    'editorStateJson': _unreadableDraft ?? _draftContent(),
  });

  @override
  void dispose() {
    _writer.dispose();
    _title.dispose();
    _date.dispose();
    _zone.dispose();
    _emptyDescription.dispose();
    for (final description in _descriptions) {
      description.dispose();
    }
    for (final detail in _details) {
      detail.dispose();
    }
    for (final child in _children) {
      child.dispose();
    }
    super.dispose();
  }

  Widget _attachmentSection(
    AppLocalizations l10n,
    JournalEditorLayout? layout,
    bool canEdit,
  ) {
    if (layout == null) {
      return CalDavAttachmentsSection.draft(
        attachments: readIcalAttachmentProperties(_attachments),
        buttonBuilder: (label, action) => widget.ui.button(label, action),
        saveInline: widget.files?.saveAttachment,
      );
    }
    return DavItemAttachmentsEditor(
      sectionKey: _attachmentsKey,
      properties: _attachments,
      layout: layout,
      controls: widget.ui,
      files: widget.files,
      pendingLink: _pendingAttachmentLink,
      onPendingLinkChanged: (pending) =>
          _changeDraft(() => _pendingAttachmentLink = pending),
      onChanged: canEdit && !widget.busy
          ? (properties) => _changeDraft(
              () => _attachments
                ..clear()
                ..addAll(properties),
            )
          : null,
    );
  }

  IcalProperty? _start() {
    if (_mode.isEmpty) return null;
    final input = _date.text
        .trim()
        .replaceAll('-', '')
        .replaceAll(':', '')
        .toUpperCase();
    final body = input.endsWith('Z')
        ? input.substring(0, input.length - 1)
        : input;
    final value = _mode == 'utcDateTime' ? '${body}Z' : body;
    if (value == _original?.rawValue &&
        _mode == widget.snapshot?.component.start?.kind.name &&
        _zone.text == (_original?.parameterValue('TZID') ?? '')) {
      return _original;
    }
    return IcalProperty(
      group: null,
      name: 'DTSTART',
      parameters: [
        if (_mode == 'date')
          const IcalParameter(
            name: 'VALUE',
            values: ['DATE'],
            wasQuoted: false,
          ),
        if (_mode == 'tzidDateTime')
          IcalParameter(
            name: 'TZID',
            values: [_zone.text.trim()],
            wasQuoted: false,
          ),
        for (final p in _original?.parameters ?? const <IcalParameter>[])
          if (p.name != 'VALUE' && p.name != 'TZID') p,
      ],
      rawValue: value,
      originalPhysicalLines: const [],
      isDirty: true,
    );
  }

  DateTime? get _civilDateTime {
    try {
      return parseIcalTemporal(_start())?.localValue;
    } on DavException {
      return null;
    }
  }

  String _displayDate(AppLocalizations l10n) {
    final date = _civilDateTime;
    if (date == null) return l10n.noDate;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final day = DateFormat.yMMMd(locale).format(date);
    if (_mode == 'date') return day;
    final clock = DateFormat.jm(locale).format(date);
    final zone = switch (_mode) {
      'utcDateTime' => 'UTC',
      'tzidDateTime' => _zone.text,
      _ => '',
    };
    return [day, clock, if (zone.isNotEmpty) zone].join(' · ');
  }

  List<JournalChoice> _timeModes(AppLocalizations l10n) => [
    (id: 'floatingDateTime', label: l10n.journalFloatingTime),
    (id: 'utcDateTime', label: DateTime.utc(2000).timeZoneName),
    (id: 'tzidDateTime', label: l10n.journalZonedTime),
  ];

  void _setOrganizationExpanded(bool expanded) =>
      setState(() => _showOrganization = expanded);

  List<Widget> _destinationRows(
    AppLocalizations l10n,
    JournalEditorLayout? layout,
    bool canChange,
  ) {
    final selected = widget.snapshot == null
        ? _destination
        : widget.source ?? widget.snapshot?.collection;
    final writableSources = widget.destinationSources.where(
      (source) =>
          collectionCapabilitiesFromStored(source).canAttemptCreateJournal,
    );
    final sources = {
      for (final source in writableSources) source.id: source,
      if (selected != null) selected.id: selected,
    }.values;
    String accountLabel(String id) => widget.accountLabels[id] ?? id;
    final accounts = sources.map((source) => source.accountId).toSet().toList()
      ..sort((a, b) => accountLabel(a).compareTo(accountLabel(b)));
    List<DavCollection> journalsFor(String account) =>
        sources.where((source) => source.accountId == account).toList()
          ..sort((a, b) {
            final label = a.displayName.toLowerCase().compareTo(
              b.displayName.toLowerCase(),
            );
            return label == 0 ? a.id.compareTo(b.id) : label;
          });
    void change(String id) {
      if (id == _destinationId || _saving || widget.busy || _draftLeaving) {
        return;
      }
      setState(() => _destinationId = id);
      _persistDraft();
    }

    Widget row(
      String label,
      String selected,
      List<JournalChoice> choices,
      ValueChanged<String> change, {
      Map<String, String?>? colors,
    }) =>
        layout?.destination(
          label,
          selected,
          choices,
          canChange ? change : null,
          journalColors: colors,
        ) ??
        (canChange
            ? widget.ui.choose(label, selected, choices, change)
            : Text(
                choices.firstWhere((choice) => choice.id == selected).label,
              ));
    if (selected == null) {
      return [
        row(
          l10n.journalEditorSource,
          '',
          [
            (id: '', label: l10n.scheduleUnavailable),
            for (final source in sources)
              (
                id: source.id,
                label:
                    '${accountLabel(source.accountId)} · ${source.displayName}',
              ),
          ],
          (id) {
            if (id.isNotEmpty) change(id);
          },
        ),
      ];
    }
    final journals = journalsFor(selected.accountId);
    return [
      row(l10n.account, selected.accountId, [
        for (final id in accounts) (id: id, label: accountLabel(id)),
      ], (id) => change(journalsFor(id).first.id)),
      row(
        l10n.journalEditorSource,
        selected.id,
        [
          for (final source in journals)
            (id: source.id, label: source.displayName),
        ],
        change,
        colors: {for (final source in journals) source.id: source.color},
      ),
    ];
  }

  void _retainPrimaryDescription(JournalDescriptionDraft draft) {
    if (!identical(draft, _emptyDescription)) return;
    _descriptions.add(draft);
    _emptyDescription = JournalDescriptionDraft();
    _listenDescription(draft);
  }

  Widget _descriptionField(
    AppLocalizations l10n,
    JournalEditorLayout? layout,
    JournalDescriptionDraft draft,
  ) {
    if (draft.derived) {
      final text = draft.original!.decodedTextValue;
      return layout?.informationRow(l10n.description, text) ??
          journalAction(widget.ui, l10n.description, null, subtitle: text);
    }
    void changed(String value) {
      if (_saving || widget.busy || _draftLeaving) return;
      if (value.isNotEmpty) _retainPrimaryDescription(draft);
      if (draft.text.text != value) draft.text.text = value;
      _persistDraft();
    }

    return layout?.descriptionField(
          l10n.description,
          draft.text,
          changed,
          key: ObjectKey(draft),
        ) ??
        KeyedSubtree(
          key: ObjectKey(draft),
          child: widget.ui.input(
            l10n.description,
            controller: draft.text,
            onChanged: changed,
            lines: 4,
          ),
        );
  }

  void _setDateMode(String mode) {
    if (_mode == mode) return;
    if (_mode.endsWith('DateTime')) _lastTimedMode = _mode;
    final civil =
        _civilDateTime ??
        DateTime.tryParse(_date.text.trim().replaceFirst(RegExp(r'[Zz]$'), ''));
    _changeDraft(() {
      _mode = mode;
      if (mode == 'tzidDateTime' && _zone.text.isEmpty) _zone.text = 'UTC';
      _timeValid = true;
      if (mode.isNotEmpty && (civil != null || _date.text.isEmpty)) {
        _date.text = DateFormat(
          mode == 'date' ? 'yyyyMMdd' : "yyyyMMdd'T'HHmmss",
        ).format(civil ?? widget.initialDate ?? DateTime.now());
      }
    });
  }

  void _chooseCivilDateTime(DateTime value, {required bool changeDay}) {
    final prior = _civilDateTime;
    final date = changeDay ? value : prior ?? value;
    final time = changeDay ? prior : value;
    String two(int value) => value.toString().padLeft(2, '0');
    final day =
        '${date.year.toString().padLeft(4, '0')}${two(date.month)}${two(date.day)}';
    final clock = time == null
        ? '000000'
        : '${two(time.hour)}${two(time.minute)}${two(time.second)}';
    _changeDraft(() => _date.text = _mode == 'date' ? day : '${day}T$clock');
  }

  Iterable<JournalPropertyDraft> _properties(String name) =>
      _details.where((field) => field.name == name);

  void _setProperty(String name, String? value) {
    final field = _properties(name).firstOrNull;
    if (value == null) {
      if (field != null) _removeProperty(field);
    } else if (field == null) {
      final newField = JournalPropertyDraft(name, _persistDraft);
      newField.value.text = value;
      _details.add(newField);
    } else {
      field.value.text = value;
    }
  }

  void _removeProperty(JournalPropertyDraft field) {
    _details.remove(field);
    WidgetsBinding.instance.addPostFrameCallback((_) => field.dispose());
  }

  List<String> _categoryValues(JournalPropertyDraft field) =>
      decodeIcalTextList(field.toProperty().rawValue)
          .where((value) => value.isNotEmpty)
          .toList();

  void _updateCategories(List<String> values) {
    _changeDraft(() {
      final fields = _properties('CATEGORIES').toList();
      final existing = fields.expand(_categoryValues).toSet();
      for (final field in fields) {
        final before = _categoryValues(field);
        final after = before.where(values.contains).toList();
        if (before.length == after.length) continue;
        if (after.isEmpty) {
          _removeProperty(field);
        } else {
          field.value.text = after.map(encodeIcalText).join(',');
        }
      }
      final added = values.where((value) => !existing.contains(value)).toList();
      if (added.isEmpty) return;
      final field = JournalPropertyDraft('CATEGORIES', _persistDraft);
      field.value.text = added.map(encodeIcalText).join(',');
      _details.add(field);
    });
  }

  List<Widget> _peopleRows(JournalEditorLayout layout, bool canEdit) {
    final l10n = AppLocalizations.of(context);
    final source = widget.snapshot?.collection ?? _destination;
    final organizer = _properties('ORGANIZER').firstOrNull;
    final attendees = _properties('ATTENDEE').toList();
    final participants = _children.where(
      (child) => child.name == 'PARTICIPANT',
    );
    final identities = source == null
        ? const <String>[]
        : ref.watch(_organizerAddresses(source.id)).valueOrNull ?? const [];
    final organizerAddress = organizer?.value.text;
    final originalOrganizer = organizer?.original?.rawValue;
    final canSelect = canEdit && source != null;
    final canChangeOrganizer =
        canSelect &&
        identities.isNotEmpty &&
        !isDerivedJournalProperty(organizer?.original) &&
        (originalOrganizer == null ||
            identities.any(
              (address) =>
                  sameJournalOrganizerAddress(address, originalOrganizer),
            ));
    String? email(String? value) {
      final uri = Uri.tryParse(value ?? '');
      return uri?.scheme == 'mailto' ? uri!.path : null;
    }

    String? label(String? value) => email(value) ?? value;

    void chooseOrganizer(String address) => _changeDraft(() {
      _choosingOrganizer = false;
      if (organizerAddress != null &&
          sameJournalOrganizerAddress(address, organizerAddress)) {
        return;
      }
      if (organizer != null) _removeProperty(organizer);
      final selected = JournalPropertyDraft('ORGANIZER', _persistDraft);
      selected.value.text = address;
      _details.add(selected);
    });

    void openAttendee(JournalPropertyDraft attendee) => setState(() {
      _selectingAttendee = true;
      _editingAttendee = attendee;
    });

    void closeAttendee() {
      _selectingAttendee = false;
      _editingAttendee = null;
    }

    void selectAttendee(String address, String? displayName) =>
        _changeDraft(() {
          final attendee = _editingAttendee!;
          closeAttendee();
          final uri = Uri(scheme: 'mailto', path: address).toString();
          final name = displayName?.trim();
          if (attendee.value.text == uri && name == null) return;
          final previousName = attendee.parameters
              .where((parameter) => parameter.name.text.toUpperCase() == 'CN')
              .firstOrNull;
          if (previousName != null) {
            attendee.parameters.remove(previousName);
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => previousName.dispose(),
            );
          }
          if (name != null && name.isNotEmpty) {
            attendee.parameters.add(
              JournalParameterDraft.fromText(_persistDraft, 'CN', name, true),
            );
          }
          attendee.value.text = uri;
        });

    final storedParticipants = [
      for (final participant in participants) participant.toComponent(),
    ];
    void changeParticipants(List<IcalComponent> revised) => _changeDraft(() {
      final drafts = participants.toList();
      final reused = Map<IcalComponent, JournalChildDraft>.identity();
      for (final (index, item) in storedParticipants.indexed) {
        reused[item] = drafts[index];
      }
      final unused = drafts
          .where(
            (child) => !revised.any((item) => identical(reused[item], child)),
          )
          .toList();
      final next = revised
          .map((item) => reused[item] ?? JournalChildDraft(item, _persistDraft))
          .iterator;
      final children = [
        for (final child in _children)
          if (child.name != 'PARTICIPANT')
            child
          else if (next.moveNext())
            next.current,
      ];
      while (next.moveNext()) {
        children.add(next.current);
      }
      _children
        ..clear()
        ..addAll(children);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final child in unused) {
          child.dispose();
        }
      });
    });

    Widget attendeeGroup(List<Widget> picker) => layout.actionGroup([
      for (final attendee in attendees)
        layout.actionRow(
          attendee.toProperty().parameterValue('CN') ??
              label(attendee.value.text) ??
              l10n.scheduleUnavailable,
          canSelect &&
                  picker.isEmpty &&
                  !isDerivedJournalProperty(attendee.original)
              ? () => openAttendee(attendee)
              : null,
          icon: JournalActionIcon.person,
          edit:
              canSelect &&
                  picker.isEmpty &&
                  !isDerivedJournalProperty(attendee.original)
              ? (
                  label: l10n.journalEditParticipant,
                  run: () => openAttendee(attendee),
                )
              : null,
          remove: !canEdit || isDerivedJournalProperty(attendee.original)
              ? null
              : (
                  label: l10n.removeAction,
                  run: () => _changeDraft(() {
                    if (identical(attendee, _editingAttendee)) {
                      closeAttendee();
                    }
                    _removeProperty(attendee);
                  }),
                ),
        ),
      ...picker,
    ], title: l10n.guests);

    return [
      if (organizer != null || identities.isNotEmpty)
        layout.actionGroup([
          layout.actionRow(
            l10n.organizer,
            canChangeOrganizer
                ? () => setState(() => _choosingOrganizer = !_choosingOrganizer)
                : null,
            icon: JournalActionIcon.person,
            subtitle:
                organizer?.toProperty().parameterValue('CN') ??
                label(organizerAddress) ??
                l10n.journalStatusUnspecified,
            remove: organizer == null || !canChangeOrganizer
                ? null
                : (
                    label: l10n.removeAction,
                    run: () => _changeDraft(() => _removeProperty(organizer)),
                  ),
          ),
          if (_choosingOrganizer && canChangeOrganizer)
            for (final address in identities)
              layout.actionRow(
                label(address)!,
                () => chooseOrganizer(address),
                icon: JournalActionIcon.person,
              ),
        ]),
      if (_selectingAttendee && canSelect)
        JournalPersonPicker(
          key: ObjectKey(_editingAttendee),
          accountId: source.accountId,
          initialEmail: email(_editingAttendee?.value.text),
          existingEmails: [
            for (final attendee in attendees)
              if (!identical(attendee, _editingAttendee))
                if (email(attendee.value.text) case final address?) address,
          ],
          onCancel: () => setState(closeAttendee),
          layout: layout,
          group: attendeeGroup,
          onSelected: selectAttendee,
        )
      else if (attendees.isNotEmpty)
        attendeeGroup(const []),
      DavParticipantsEditor(
        participants: storedParticipants,
        controls: widget.ui,
        layout: layout,
        onChanged: canSelect ? changeParticipants : null,
      ),
    ];
  }

  Future<void> _selectRelationship(
    JournalEditorLayout layout,
    DavCollection source, {
    JournalPropertyDraft? existing,
  }) async {
    final l10n = AppLocalizations.of(context);
    final title = existing == null
        ? l10n.journalAddRelatedItem
        : l10n.journalChangeRelatedItem;
    await layout.openDetails(
      context,
      title,
      (context) => JournalRelationshipPicker(
        ui: widget.ui,
        layout: layout,
        repository: widget.repository,
        source: source,
        originObjectId: widget.snapshot?.entry.davObjectId,
        existing: existing?.toProperty(),
        onSelected: (property) {
          if (!mounted || !_writable) return;
          _changeDraft(() {
            final updated = JournalPropertyDraft(
              property.name,
              _persistDraft,
              property,
            );
            if (existing == null) {
              _details.add(updated);
            } else {
              final index = _details.indexOf(existing);
              _details[index] = updated;
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => existing.dispose(),
              );
            }
          });
          Navigator.of(context).pop();
        },
      ),
    );
  }

  Widget _relationships(JournalEditorLayout layout, bool canEdit, bool locked) {
    final l10n = AppLocalizations.of(context);
    final source = widget.snapshot?.collection ?? _destination;
    final editable = canEdit && _writable && !locked;
    final fields = _details.where(
      (field) => field.name == 'LINK' || field.name == 'RELATED-TO',
    );
    if (fields.isEmpty && !editable) return const SizedBox.shrink();
    return layout.actionGroup([
      for (final field in fields)
        Builder(
          key: ObjectKey(field),
          builder: (anchor) {
            final property = field.toProperty();
            final canChange =
                editable && !isDerivedJournalProperty(field.original);
            final type = property.parameterValue('VALUE')?.toUpperCase();
            final relation = property.parameterValue('RELTYPE')?.toUpperCase();
            final modifiable =
                !const {'REFID', 'CONCEPT'}.contains(relation) &&
                (type == 'UID' ||
                    type == 'URI' ||
                    field.name == 'RELATED-TO' &&
                        (type == null || type == 'TEXT'));
            return JournalRelationshipRow(
              layout: layout,
              repository: widget.repository,
              source: source,
              property: property,
              originObjectId: widget.snapshot?.entry.davObjectId,
              open: locked || source == null
                  ? null
                  : (target) async {
                      if (await _flushDraft() && mounted && anchor.mounted) {
                        await widget.openReference(
                          anchor,
                          source,
                          property,
                          target,
                        );
                      }
                    },
              change: !canChange || !modifiable || source == null
                  ? null
                  : () => _selectRelationship(layout, source, existing: field),
              remove: canChange
                  ? () => _changeDraft(() => _removeProperty(field))
                  : null,
            );
          },
        ),
      if (editable && source != null)
        layout.actionRow(
          l10n.journalAddRelatedItem,
          () => _selectRelationship(layout, source),
          icon: JournalActionIcon.add,
        ),
    ], title: l10n.journalRelatedItems);
  }

  Widget _repeatRow(JournalEditorLayout? layout) {
    final l10n = AppLocalizations.of(context);
    final baseDate = _civilDateTime!;
    final rules = _properties('RRULE').toList();
    final hasExtraDates =
        _properties('RDATE').isNotEmpty || _properties('EXDATE').isNotEmpty;
    final rule = RecurrenceRule.fromIcalendar(
      rules: [
        for (final field in rules) field.value.text,
        if (rules.isEmpty && _frequency.isNotEmpty)
          'FREQ=${_frequency.toUpperCase()}',
      ],
      baseDate: baseDate,
    );
    final timeZone = switch (_mode) {
      'utcDateTime' => 'UTC',
      'tzidDateTime' => _zone.text,
      _ => null,
    };
    final canEdit =
        layout != null &&
        rule.isSupported &&
        rules.every((field) => !isDerivedJournalProperty(field.original));
    return journalAction(
      widget.ui,
      l10n.repeat,
      !canEdit
          ? null
          : () async {
              final result = await layout.editRecurrence(
                context,
                rule,
                baseDate,
                allDay: _mode == 'date',
                floating: _mode == 'floatingDateTime',
                timeZone: timeZone,
              );
              if (result == null || !mounted) return;
              if (result.repeats == rule.repeats &&
                  (!result.repeats || result.toRrule() == rule.toRrule())) {
                return;
              }
              _changeDraft(() {
                _frequency = '';
                _setProperty('RRULE', result.repeats ? result.toRrule() : null);
              });
            },
      icon: JournalActionIcon.repeat,
      subtitle: rule.isSupported && (rule.repeats || !hasExtraDates)
          ? recurrenceRuleSummary(context, rule, timeZone: timeZone)
          : l10n.unsupportedRecurrencePreserved,
    );
  }

  List<Widget> _inspectOccurrences() {
    final l10n = AppLocalizations.of(context);
    final day = _inspectionDate ?? _civilDateTime ?? DateTime.now();
    List<IcalOccurrence> occurrences;
    try {
      occurrences = widget.occurrences!(day);
    } on Object {
      return [Text(l10n.journalOperationFailed)];
    }
    final ui = widget.ui;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final layout = widget.ui is JournalEditorLayout
        ? widget.ui as JournalEditorLayout
        : null;
    final rows = [
      for (final occurrence in occurrences) ...[
        journalAction(
          ui,
          occurrence.summary ?? l10n.untitledJournal,
          null,
          subtitle: [
            localizedDayHeading(locale, occurrence.start.localValue),
            if (occurrence.start.kind != IcalTemporalKind.date)
              DateFormat.jm(locale).format(occurrence.start.localValue),
            if (occurrence.isCancelled) l10n.journalStatusCancelled,
          ].join(' · '),
          icon: JournalActionIcon.repeat,
        ),
        if (!occurrence.isCancelled)
          if (widget.openOccurrence case final open?)
            for (final future in [false, true])
              journalAction(
                ui,
                future ? l10n.journalEditFuture : l10n.journalEditOccurrence,
                () async {
                  if (await _flushDraft() && mounted) open(occurrence, future);
                },
              ),
      ],
    ];
    return [
      ui.pickDate(
        l10n.journalDate,
        day,
        (value) => setState(() => _inspectionDate = value),
      ),
      if (rows.isEmpty)
        Text(l10n.journalNoEntries)
      else
        layout?.actionGroup(rows) ?? Column(children: rows),
    ];
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
    required bool destructive,
  }) {
    final ui = widget.ui;
    if (ui is JournalEditorLayout) {
      return (ui as JournalEditorLayout).confirm(
        context,
        title: title,
        message: message,
        action: action,
        destructive: destructive,
      );
    }
    return showMaterialJournalConfirmation(
      context,
      title: title,
      message: message,
      action: action,
      destructive: destructive,
    );
  }

  Future<void> _runSavedAction(String label, VoidCallback action) async {
    if (_writer.hasDraft &&
        !await _confirm(
          title: label,
          message: AppLocalizations.of(context).journalActionUsesSavedEntry,
          action: label,
          destructive: false,
        )) {
      return;
    }
    if (mounted && await _flushDraft() && mounted) action();
  }

  Future<void> _runDestructiveAction(
    String label,
    String message,
    VoidCallback action,
  ) async {
    if (await _confirm(
          title: label,
          message: message,
          action: label,
          destructive: true,
        ) &&
        mounted &&
        await _flushDraft() &&
        mounted) {
      action();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ui = widget.ui;
    final recovering =
        _writer.hasDraft &&
        (_staleDraft || _unreadableDraft != null || !_writable);
    final canInspectDraft = recovering && _unreadableDraft == null;
    final draftEditable =
        !_staleDraft && !_draftLoadFailed && _unreadableDraft == null;
    final canEdit = (widget.snapshot == null || _writable) && draftEditable;
    final snapshot = widget.snapshot;
    final component = snapshot?.component.component;
    final title = component?.firstProperty('SUMMARY');
    final status = component?.firstProperty('STATUS');
    final derivedDate = isDerivedJournalProperty(_original);
    final timed = !derivedDate && _mode.isNotEmpty && _mode != 'date';
    if (_loadingDraft) return const SizedBox.shrink();
    final locked = _saving || widget.busy || _draftLeaving;
    final draftNeedsRecovery = _writer.failed || _draftLoadFailed || recovering;
    final layout = ui is JournalEditorLayout ? ui as JournalEditorLayout : null;
    Widget group(List<Widget> children, {String? heading}) => children.isEmpty
        ? const SizedBox.shrink()
        : layout?.group(children, title: heading) ??
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              );
    Widget actions(List<Widget> children, {String? heading}) => children.isEmpty
        ? const SizedBox.shrink()
        : layout?.actionGroup(children, title: heading) ??
              group(children, heading: heading);
    Widget disclosure(
      String label,
      bool expanded,
      ValueChanged<bool> change,
      List<Widget> children,
    ) =>
        layout?.details(label, expanded, change, children) ??
        Column(
          children: [
            ui.button(label, () => change(!expanded)),
            if (expanded) ...children,
          ],
        );
    Widget action(
      String label,
      VoidCallback? run, {
      JournalActionIcon? icon,
      JournalSecondaryAction? remove,
      String? subtitle,
      bool destructive = false,
    }) => journalAction(
      ui,
      label,
      run,
      icon: icon,
      remove: remove,
      subtitle: subtitle,
      destructive: destructive,
    );
    final primaryDescription = _descriptions.firstOrNull ?? _emptyDescription;
    Widget info(String label, String value) =>
        layout?.informationRow(label, value) ?? Text(value);
    Widget message(String label) =>
        layout?.actionRow(label, null, wrapTitle: true) ?? Text(label);
    final displayedTitle = isDerivedJournalProperty(title)
        ? title!.decodedTextValue
        : _title.text;
    final statuses = {
      '': l10n.journalStatusUnspecified,
      'DRAFT': l10n.journalStatusDraft,
      'FINAL': l10n.journalStatusFinal,
      'CANCELLED': l10n.journalStatusCancelled,
    };
    final statusLabel = statuses[_status] ?? l10n.scheduleUnavailable;
    final categories = _properties('CATEGORIES').toList();
    final classification = _properties('CLASS').firstOrNull;
    final visibility = classification?.value.text ?? '';
    final visibilityLabels = {
      '': l10n.visibilityDefault,
      'PUBLIC': l10n.visibilityPublic,
      'PRIVATE': l10n.visibilityPrivate,
      'CONFIDENTIAL': l10n.visibilityConfidential,
      if (!const ['', 'PUBLIC', 'PRIVATE', 'CONFIDENTIAL'].contains(visibility))
        visibility: l10n.scheduleUnavailable,
    };
    List<Widget> organization() => [
      group([
        if (canEdit && !isDerivedJournalProperty(status))
          ui.choose(l10n.journalStatus, _status, [
            for (final choice in statuses.entries)
              (id: choice.key, label: choice.value),
            if (!statuses.containsKey(_status))
              (id: _status, label: statusLabel),
          ], (value) => _changeDraft(() => _status = value))
        else
          action(l10n.journalStatus, null, subtitle: statusLabel),
        if (layout != null)
          layout.categoryEditor(
            categories.expand(_categoryValues).toSet().toList(),
            canEdit &&
                    categories.every(
                      (field) => !isDerivedJournalProperty(field.original),
                    )
                ? _updateCategories
                : null,
          ),
        if (canEdit && !isDerivedJournalProperty(classification?.original))
          ui.choose(
            l10n.visibility,
            visibility,
            [
              for (final choice in visibilityLabels.entries)
                (id: choice.key, label: choice.value),
            ],
            (value) => _changeDraft(
              () => _setProperty('CLASS', value.isEmpty ? null : value),
            ),
          )
        else if (classification != null)
          action(l10n.visibility, null, subtitle: visibilityLabels[visibility]),
      ]),
    ];
    List<Widget> descriptionRows(JournalDescriptionDraft draft, int index) {
      final field = _descriptionField(l10n, layout, draft);
      if (draft.derived) {
        return [
          group([field]),
        ];
      }
      final options = <JournalSecondaryAction>[
        (
          label: l10n.journalDescriptionSettings,
          run: () => setState(() {
            if (!_descriptionSettings.remove(draft)) {
              _descriptionSettings.add(draft);
            }
          }),
        ),
        if (_descriptions.contains(draft))
          (
            label: l10n.journalRemoveDescription,
            run: () => _changeDraft(() {
              _descriptionSettings.remove(draft);
              _descriptions.remove(draft);
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => draft.dispose(),
              );
            }),
          ),
      ];
      return [
        group([
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: field),
              KeyedSubtree(
                key: ValueKey('journal-description-options-$index'),
                child:
                    layout?.optionsMenu(l10n.options, options) ??
                    PopupMenuButton<int>(
                      tooltip: l10n.options,
                      itemBuilder: (_) => [
                        for (final (index, option) in options.indexed)
                          PopupMenuItem(
                            value: index,
                            child: Text(option.label),
                          ),
                      ],
                      onSelected: (index) => options[index].run(),
                    ),
              ),
            ],
          ),
          if (_descriptionSettings.contains(draft)) ...[
            ui.input(
              l10n.journalDescriptionLanguage,
              controller: draft.language,
              onChanged: (value) {
                if (value.isNotEmpty) _retainPrimaryDescription(draft);
                _persistDraft();
              },
            ),
            ui.input(
              l10n.journalAlternateRepresentation,
              controller: draft.alternate,
              onChanged: (value) {
                if (value.isNotEmpty) _retainPrimaryDescription(draft);
                _persistDraft();
              },
            ),
          ],
        ]),
      ];
    }

    List<Widget> descriptions() => [
      for (final (index, draft)
          in (_descriptions.isEmpty ? [primaryDescription] : _descriptions)
              .indexed)
        ...descriptionRows(draft, index),
      actions([
        action(
          l10n.journalAddDescription,
          () => _changeDraft(() {
            if (_descriptions.isEmpty) {
              _retainPrimaryDescription(_emptyDescription);
            }
            final draft = JournalDescriptionDraft();
            _listenDescription(draft);
            _descriptions.add(draft);
          }),
          icon: JournalActionIcon.add,
        ),
      ]),
    ];
    bool canEditTechnicalValue(JournalPropertyDraft field) {
      if (field.name == 'RRULE') {
        final date = _civilDateTime;
        final rules = _properties('RRULE');
        return date == null ||
            !RecurrenceRule.fromIcalendar(
              rules: rules.map((rule) => rule.value.text).toList(),
              baseDate: date,
            ).isSupported;
      }
      return !const {
        'CLASS',
        'CATEGORIES',
        'ORGANIZER',
        'ATTENDEE',
        'URL',
      }.contains(field.name);
    }

    List<Widget> technical(JournalEditorLayout layout) => [
      if (canEdit) ...[
        JournalPropertyEditor(
          ui: ui,
          layout: layout,
          fields: _details,
          allowedFields: journalDetailsFields.difference(const {
            'CLASS',
            'CATEGORIES',
            'ORGANIZER',
            'ATTENDEE',
            'URL',
          }),
          canEditValue: canEditTechnicalValue,
          changed: _persistDraft,
          title: l10n.journalAdditionalProperties,
        ),
        JournalComponentEditor(
          parentType: 'VJOURNAL',
          children: _children,
          ui: ui,
          layout: layout,
          changed: _persistDraft,
          title: l10n.journalAdditionalComponents,
        ),
      ],
      if (canInspectDraft)
        layout.group([
          ...journalInformationRows(
            _details.map((field) => field.toProperty()),
            layout,
          ),
          ...journalReadOnlyChildren(
            IcalComponent(
              name: 'VJOURNAL',
              originalBeginLine: 'BEGIN:VJOURNAL',
              originalEndLine: 'END:VJOURNAL',
              children: [for (final child in _children) child.toComponent()],
            ),
            layout,
          ),
        ], title: l10n.journalRetainedDrafts),
      if (component != null)
        layout.actionGroup([
          layout.actionRow(
            l10n.journalStoredProperties,
            () => layout.openDetails(
              context,
              l10n.journalStoredProperties,
              (_) => layout.group([
                ...journalInformationRows(component.properties, layout),
                ...journalReadOnlyChildren(component, layout),
              ]),
            ),
            icon: JournalActionIcon.open,
          ),
        ]),
    ];
    return BusyMaxWindowCloseGuard(
      onCloseRequested: _flushDraft,
      navigationCoordinator: widget.navigationCoordinator,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_requestClose());
        },
        child: AbsorbPointer(
          absorbing: locked,
          child: ExcludeFocus(
            excluding: locked,
            child: _editorBody(
              layout: layout,
              locked: locked,
              canEdit: canEdit,
              canSave:
                  canEdit &&
                  _writable &&
                  !locked &&
                  _validUrl &&
                  (!timed || _timeValid),
              fields: [
                group([
                  if (canEdit && !isDerivedJournalProperty(title))
                    layout?.titleField(
                          l10n.title,
                          _title,
                          isNew: snapshot == null,
                        ) ??
                        ui.input(l10n.title, controller: _title)
                  else
                    info(
                      l10n.title,
                      displayedTitle.isEmpty
                          ? l10n.untitledJournal
                          : displayedTitle,
                    ),
                  if (canEdit && !isDerivedJournalProperty(_url.original))
                    ui.input(
                      l10n.taskUrl,
                      controller: _url.value,
                      onChanged: (_) => setState(() {}),
                    )
                  else if (_url.value.text.isNotEmpty)
                    info(l10n.taskUrl, _url.value.text),
                  if (!_validUrl) message(l10n.invalidTaskUrl),
                ]),
                group(
                  _destinationRows(
                    l10n,
                    layout,
                    snapshot == null && draftEditable,
                  ),
                ),
                group([
                  if (widget.occurrenceScope case final future?)
                    message(
                      future
                          ? l10n.journalEditFuture
                          : l10n.journalEditOccurrence,
                    ),
                  if (snapshot == null && !_writable)
                    message(l10n.davPermissionChanged),
                  if (widget.error case final error?)
                    Semantics(liveRegion: true, child: message(error)),
                  if (_writer.failed ||
                      _draftLoadFailed ||
                      _unreadableDraft != null)
                    Semantics(
                      liveRegion: true,
                      child: message(l10n.journalDraftWriteFailed),
                    ),
                  if (_writer.failed || _draftLoadFailed)
                    action(
                      l10n.retry,
                      locked
                          ? null
                          : () {
                              if (_draftLoadFailed) {
                                unawaited(_loadDraft());
                              } else {
                                _persistDraft(retry: true);
                              }
                            },
                      icon: JournalActionIcon.draft,
                    ),
                  if (_staleDraft) message(l10n.journalDraftStale),
                ]),
                if (widget.conflict case final conflict?)
                  ExcludeFocus(
                    excluding: draftNeedsRecovery,
                    child: AbsorbPointer(
                      absorbing: draftNeedsRecovery,
                      child: conflict,
                    ),
                  ),
                if (canEdit) ...[
                  group([
                    if (derivedDate)
                      info(l10n.journalDate, _displayDate(l10n))
                    else if (layout == null)
                      ui.choose(l10n.journalDate, _mode, [
                        (id: '', label: l10n.noDate),
                        (id: 'date', label: l10n.allDay),
                        ..._timeModes(l10n),
                      ], _setDateMode)
                    else
                      layout.timeMode(
                        _mode.isEmpty ? null : _mode == 'date',
                        (allDay) => _setDateMode(switch (allDay) {
                          null => '',
                          true => 'date',
                          false => _lastTimedMode,
                        }),
                      ),
                  ]),
                  if (!derivedDate && _mode.isNotEmpty)
                    group([
                      ui.pickDate(
                        l10n.startDate,
                        _civilDateTime,
                        (date) => _chooseCivilDateTime(date, changeDay: true),
                      ),
                      if (timed)
                        layout?.timeField(
                              l10n.startTime,
                              _civilDateTime,
                              (time) =>
                                  _chooseCivilDateTime(time, changeDay: false),
                              timeZone: _mode == 'tzidDateTime'
                                  ? _zone.text
                                  : null,
                              onTimeZoneChanged: _mode != 'tzidDateTime'
                                  ? null
                                  : (value) =>
                                        _changeDraft(() => _zone.text = value),
                              onValidityChanged: (valid) {
                                if (_timeValid != valid) {
                                  setState(() => _timeValid = valid);
                                }
                              },
                            ) ??
                            ui.pickTime(
                              l10n.journalPickTime,
                              _civilDateTime,
                              (time) =>
                                  _chooseCivilDateTime(time, changeDay: false),
                            ),
                      if (timed && layout != null)
                        ui.choose(
                          l10n.journalTimeReference,
                          _mode,
                          _timeModes(l10n),
                          _setDateMode,
                        ),
                      if (_mode == 'tzidDateTime' && layout == null)
                        ui.input(l10n.selectTimeZone, controller: _zone),
                    ], heading: l10n.startDateTime),
                  if (!derivedDate &&
                      widget.occurrences != null &&
                      _mode.isNotEmpty &&
                      _mode != 'date' &&
                      _mode != snapshot?.component.start?.kind.name)
                    group([message(l10n.journalSeriesDateModeNotice)]),
                  if (_civilDateTime != null && widget.occurrenceScope == null)
                    actions([_repeatRow(layout)]),
                  ...descriptions(),
                ] else if (_writer.hasDraft || snapshot != null)
                  group([
                    info(l10n.journalDate, _displayDate(l10n)),
                    if (_writer.hasDraft)
                      for (final description in _descriptions)
                        info(l10n.description, description.text.text)
                    else
                      for (final property in snapshot!.component.descriptions)
                        info(l10n.description, property.decodedTextValue),
                  ]),
                if (canEdit || _attachments.isNotEmpty)
                  _attachmentSection(l10n, layout, canEdit),
                if (canEdit || component != null || canInspectDraft)
                  disclosure(
                    l10n.organizationSection,
                    _showOrganization,
                    _setOrganizationExpanded,
                    _showOrganization ? organization() : const [],
                  ),
                if (layout != null) ..._peopleRows(layout, canEdit),
                if (layout != null) _relationships(layout, canEdit, locked),
                actions([
                  if (widget.export case final export?)
                    action(
                      l10n.export,
                      locked || _writer.failed
                          ? null
                          : () {
                              unawaited(_runSavedAction(l10n.export, export));
                            },
                      icon: JournalActionIcon.export,
                    ),
                  if (widget.duplicate case final duplicate?)
                    action(
                      l10n.journalDuplicate,
                      locked || draftNeedsRecovery
                          ? null
                          : () {
                              unawaited(
                                _runSavedAction(
                                  l10n.journalDuplicate,
                                  duplicate,
                                ),
                              );
                            },
                      icon: JournalActionIcon.duplicate,
                    ),
                  if (widget.move case final move?) move(!_writer.hasDraft),
                  if (layout != null &&
                      (canEdit || component != null || canInspectDraft))
                    action(
                      l10n.journalTechnicalDetails,
                      locked
                          ? null
                          : () async {
                              await layout.openDetails(
                                context,
                                l10n.journalTechnicalDetails,
                                (_) => Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: technical(layout),
                                ),
                              );
                              if (mounted) setState(() {});
                            },
                      icon: JournalActionIcon.settings,
                    ),
                ], heading: l10n.advancedSection),
                if (widget.occurrences != null)
                  disclosure(
                    l10n.journalInspectOccurrences,
                    _showOccurrences,
                    (open) => setState(() => _showOccurrences = open),
                    _showOccurrences ? _inspectOccurrences() : const [],
                  ),
                if (recovering || _writer.failed)
                  actions([
                    action(
                      l10n.registrationCopyAll,
                      locked
                          ? null
                          : () => widget.run(
                              () => Clipboard.setData(
                                ClipboardData(text: _recoveryJson()),
                              ),
                            ),
                    ),
                    if (widget.files?.exportDraft != null)
                      action(
                        l10n.journalExportRecovery,
                        locked
                            ? null
                            : () => widget.run(
                                () =>
                                    widget.files!.exportDraft!(_recoveryJson()),
                              ),
                        icon: JournalActionIcon.export,
                      ),
                    if (recovering &&
                        _unreadableDraft == null &&
                        widget.recoverAsNew != null)
                      action(
                        l10n.duplicateLocalItem,
                        locked
                            ? null
                            : () async {
                                if (await _flushDraft() && mounted) {
                                  await widget.recoverAsNew!(_draftContent());
                                }
                              },
                        icon: JournalActionIcon.duplicate,
                      ),
                  ], heading: l10n.journalRetainedDrafts),
                actions([
                  if (widget.delete case final delete?)
                    action(
                      l10n.delete,
                      locked || draftNeedsRecovery
                          ? null
                          : () {
                              unawaited(
                                _runDestructiveAction(
                                  l10n.delete,
                                  [
                                    if (widget.occurrences != null)
                                      l10n.journalDeleteSeries
                                    else
                                      l10n.deleteTaskConfirmation(
                                        displayedTitle.isEmpty
                                            ? l10n.untitledJournal
                                            : displayedTitle,
                                      ),
                                    if (_writer.hasDraft)
                                      l10n.journalDiscardConfirmation,
                                  ].join('\n\n'),
                                  () => unawaited(delete(_writer.persisted)),
                                ),
                              );
                            },
                      destructive: true,
                    ),
                  if (widget.changeOccurrenceStatus case final delete?)
                    action(
                      widget.occurrenceScope == true
                          ? l10n.journalDeleteFuture
                          : l10n.journalDeleteOccurrence,
                      (locked || _writer.hasDraft)
                          ? null
                          : () => _runDestructiveAction(
                              l10n.delete,
                              widget.occurrenceScope == true
                                  ? l10n.journalDeleteFuture
                                  : l10n.journalDeleteOccurrence,
                              delete,
                            ),
                      destructive: true,
                    ),
                  if (widget.cancelRange case final cancel?)
                    action(
                      l10n.journalCancelFuture,
                      (locked || _writer.hasDraft)
                          ? null
                          : () {
                              unawaited(
                                _runDestructiveAction(
                                  l10n.journalCancelFuture,
                                  l10n.journalCancelFuture,
                                  cancel,
                                ),
                              );
                            },
                      destructive: true,
                    ),
                ]),
                if (layout == null)
                  actions([
                    if (canEdit)
                      ui.button(
                        l10n.save,
                        locked || !_writable || (timed && !_timeValid)
                            ? null
                            : _save,
                        primary: true,
                      ),
                    ui.button(l10n.cancel, locked ? null : _requestClose),
                  ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _editorBody({
    required JournalEditorLayout? layout,
    required bool locked,
    required bool canEdit,
    required bool canSave,
    required List<Widget> fields,
  }) {
    final l10n = AppLocalizations.of(context);
    return layout?.editor(
          title: widget.snapshot == null
              ? l10n.newJournalEntry
              : l10n.editJournalEntry,
          closeLabel: canEdit ? l10n.cancel : l10n.close,
          saveLabel: l10n.save,
          close: () => unawaited(_requestClose()),
          save: canSave ? _save : null,
          locked: locked,
          children: fields,
        ) ??
        ListView(padding: const EdgeInsets.all(16), children: fields);
  }
}
