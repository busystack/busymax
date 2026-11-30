import 'dart:async';
import 'dart:convert';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../dav/ical/ical_attachments.dart';
import '../../../dav/ical/ical_document.dart';
import '../../../dav/mutation/dav_mutation_patch.dart';
import '../../../journal/presentation/journal_controls.dart';
import '../../../l10n/l10n.dart';
import '../../../schedule/event_attachment_link.dart';
import '../../schedule/presentation/schedule_event_details_format.dart';
import '../dav_attachment_providers.dart';
import 'dav_attachment_file_name.dart';

typedef DavAttachmentButtonBuilder = Widget Function(
  String label,
  VoidCallback? onPressed,
);

typedef DavAttachmentLinkInputBuilder = Widget Function(
  String label,
  TextEditingController controller,
  String? error,
  VoidCallback confirm,
  VoidCallback cancel,
);

enum DavDraftAttachmentAction { file, link, save }

typedef DavDraftAttachmentRowBuilder = Widget Function(
  String label,
  DavDraftAttachmentAction icon,
  VoidCallback? action, {
  VoidCallback? remove,
  VoidCallback? edit,
  String? subtitle,
});

typedef DavPendingAttachmentLink = ({int? index, String text});

/// Renders cached DAV attachments or attachments staged in an editor draft.
class CalDavAttachmentsSection extends ConsumerStatefulWidget {
  const CalDavAttachmentsSection.event({
    super.key,
    required String eventId,
    required this.saveInline,
    this.showHeading = true,
    this.layout,
    required this.buttonBuilder,
  }) : eventId = eventId,
       task = null,
       draft = null,
       addLink = null,
       linkInputBuilder = null,
       addInlineLink = null,
       pickFile = null,
       remove = null,
       draftRowBuilder = null,
       draftGroupBuilder = null,
       editLink = null,
       replaceFile = null,
       pendingLink = null,
       onPendingLinkChanged = null;

  const CalDavAttachmentsSection.task({
    super.key,
    required DavTaskAttachmentTarget target,
    required this.saveInline,
    required this.buttonBuilder,
    this.layout,
  }) : eventId = null,
       task = target,
       draft = null,
       addLink = null,
       linkInputBuilder = null,
       addInlineLink = null,
       pickFile = null,
       remove = null,
       showHeading = true,
       draftRowBuilder = null,
       draftGroupBuilder = null,
       editLink = null,
       replaceFile = null,
       pendingLink = null,
       onPendingLinkChanged = null;

  const CalDavAttachmentsSection.draft({
    super.key,
    required List<IcalAttachment> attachments,
    required this.saveInline,
    required this.buttonBuilder,
    this.addLink,
    this.linkInputBuilder,
    this.addInlineLink,
    this.pickFile,
    this.remove,
    this.editLink,
    this.replaceFile,
    this.pendingLink,
    this.onPendingLinkChanged,
    this.draftRowBuilder,
    this.draftGroupBuilder,
    this.showHeading = true,
    this.layout,
  }) : draft = attachments,
       eventId = null,
       task = null;

  final JournalEditorLayout? layout;
  final String? eventId;
  final DavTaskAttachmentTarget? task;
  final bool showHeading;
  final Future<String?> Function(IcalAttachment)? saveInline;
  final DavAttachmentButtonBuilder buttonBuilder;
  final List<IcalAttachment>? draft;
  final VoidCallback? addLink;
  final DavAttachmentLinkInputBuilder? linkInputBuilder;
  final ValueChanged<Uri>? addInlineLink;
  final VoidCallback? pickFile;
  final ValueChanged<int>? remove;
  final bool Function(int, String)? editLink;
  final ValueChanged<int>? replaceFile;
  final DavPendingAttachmentLink? pendingLink;
  final ValueChanged<DavPendingAttachmentLink?>? onPendingLinkChanged;
  final DavDraftAttachmentRowBuilder? draftRowBuilder;
  final Widget Function(String, List<Widget>)? draftGroupBuilder;

  @override
  ConsumerState<CalDavAttachmentsSection> createState() =>
      CalDavAttachmentsSectionState();
}

class CalDavAttachmentsSectionState
    extends ConsumerState<CalDavAttachmentsSection> {
  bool _saving = false;
  bool _failed = false;
  final _link = TextEditingController();
  bool _addingLink = false;
  int? _editingLink;
  IcalAttachment? _editingAttachment;
  String? _linkError;

  @override
  void initState() {
    super.initState();
    if (widget.pendingLink case final pending?) {
      _addingLink = true;
      _editingLink = pending.index;
      _link.text = pending.text;
    }
    _link.addListener(_persistLink);
  }

  void _persistLink() => widget.onPendingLinkChanged?.call(
    _addingLink ? (index: _editingLink, text: _link.text) : null,
  );

  void _beginLink([IcalAttachment? attachment]) {
    setState(() {
      _addingLink = true;
      _editingLink = attachment?.index;
      _editingAttachment = attachment;
      _linkError = null;
      _link.text = attachment?.rawValue ?? '';
    });
    _persistLink();
  }

  void _cancelLink() {
    setState(() {
      _addingLink = false;
      _editingLink = null;
      _editingAttachment = null;
      _linkError = null;
      _link.clear();
    });
    _persistLink();
  }

  /// Commits a typed attachment as part of the editor's ordinary Save action.
  bool finishLink() {
    if (!_addingLink || (_editingLink == null && _link.text.isEmpty)) {
      return true;
    }
    return _confirmLink();
  }

  bool _confirmLink() {
    final editing = _editingLink;
    final original = _editingAttachment?.property.serializeLogicalLine();
    if (editing != null &&
        !(widget.draft?.any(
              (attachment) =>
                  attachment.index == editing &&
                  attachment.isEditable &&
                  (original == null ||
                      attachment.property.serializeLogicalLine() == original),
            ) ??
            false)) {
      setState(() => _linkError = context.l10n.attachmentsNotLoaded);
      return false;
    }
    final uri = safeScheduleWebUri(_link.text);
    final index = _editingLink;
    if (uri == null ||
        (index == null
            ? widget.addInlineLink == null
            : widget.editLink == null)) {
      setState(() => _linkError = context.l10n.invalidTaskUrl);
      return false;
    }
    if (index == null) {
      widget.addInlineLink!(uri);
    } else if (!widget.editLink!(index, _link.text.trim())) {
      setState(() => _linkError = context.l10n.attachmentsNotLoaded);
      return false;
    }
    _cancelLink();
    return true;
  }

  Widget _linkInput(String label) => widget.linkInputBuilder!(
    label,
    _link,
    _linkError,
    _confirmLink,
    _cancelLink,
  );

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Widget _button(String label, VoidCallback? pressed, {Key? key}) =>
      KeyedSubtree(key: key, child: widget.buttonBuilder(label, pressed));

  @override
  Widget build(BuildContext context) {
    if (widget.draft case final attachments?) {
      if (widget.layout != null ||
          (widget.draftRowBuilder != null &&
              widget.draftGroupBuilder != null)) {
        return _groupedDraftRows(context, attachments);
      }
      return _rows(context, attachments);
    }
    final result = widget.task == null
        ? ref.watch(davEventAttachmentsProvider(widget.eventId!))
        : ref.watch(davTaskAttachmentsProvider(widget.task!));
    return result.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => Text(context.l10n.attachmentsNotLoaded),
      data: (attachments) => widget.layout == null
          ? _rows(context, attachments)
          : _groupedDraftRows(context, attachments),
    );
  }

  Widget _groupedDraftRows(
    BuildContext context,
    List<IcalAttachment> attachments,
  ) {
    final l10n = context.l10n;
    final row = _rowBuilder(context);
    final rows = [
      for (final attachment in attachments)
        if (_addingLink &&
            _editingLink == attachment.index &&
            widget.linkInputBuilder != null)
          _linkInput(l10n.webLink)
        else
          _draftAttachmentRow(context, attachment),
      if (_failed)
        row(l10n.operationFailed, DavDraftAttachmentAction.file, null),
      if (widget.pickFile case final pick?)
        row(l10n.registrationChooseFile, DavDraftAttachmentAction.file, pick),
      if (widget.addInlineLink != null && widget.linkInputBuilder != null)
        if (_addingLink && _editingLink == null)
          _linkInput(l10n.webLink)
        else
          row(
            l10n.webLink,
            DavDraftAttachmentAction.link,
            _addingLink ? null : () => _beginLink(),
          )
      else if (widget.addLink case final link?)
        row(l10n.webLink, DavDraftAttachmentAction.link, link),
    ];
    return rows.isEmpty
        ? const SizedBox.shrink()
        : widget.layout?.actionGroup(
                rows,
                title: widget.showHeading ? l10n.attachments : null,
              ) ??
              widget.draftGroupBuilder!(l10n.attachments, rows);
  }

  DavDraftAttachmentRowBuilder _rowBuilder(BuildContext context) {
    if (widget.draftRowBuilder case final row?) return row;
    final l10n = context.l10n;
    return (label, icon, action, {remove, edit, subtitle}) =>
        widget.layout!.actionRow(
          label,
          action,
          subtitle: subtitle,
          icon: switch (icon) {
            DavDraftAttachmentAction.file ||
            DavDraftAttachmentAction.save => JournalActionIcon.file,
            DavDraftAttachmentAction.link => JournalActionIcon.link,
          },
          wrapTitle: true,
          remove: remove == null
              ? null
              : (label: l10n.removeAction, run: remove),
          edit: edit == null
              ? null
              : (label: l10n.registrationReplaceFile, run: edit),
        );
  }

  Widget _draftAttachmentRow(BuildContext context, IcalAttachment attachment) {
    final l10n = context.l10n;
    final binary = attachment.kind == IcalAttachmentKind.binary;
    final url = attachment.uri;
    final launchable = safeScheduleWebUri(url) != null;
    final save = binary && attachment.canSave && widget.saveInline != null;
    final editable = attachment.isEditable && !_addingLink;
    final remove = editable ? widget.remove : null;
    final canEditLink =
        !binary &&
        widget.editLink != null &&
        editable &&
        widget.linkInputBuilder != null;
    final replaceFile = binary && editable ? widget.replaceFile : null;
    return KeyedSubtree(
      key: save ? ValueKey('dav-attachment-save-${attachment.index}') : null,
      child: _rowBuilder(context)(
        binary ? davAttachmentFileName(attachment) : attachment.rawValue,
        binary ? DavDraftAttachmentAction.save : DavDraftAttachmentAction.link,
        save && !_saving
            ? () => unawaited(_save(attachment))
            : launchable
            ? () => unawaited(_open(url!))
            : null,
        subtitle: save
            ? attachment.mimeType
            : (binary ? !attachment.canSave : attachment.uri == null)
            ? l10n.attachmentInvalidOrTooLarge
            : null,
        remove: remove == null ? null : () => remove(attachment.index),
        edit: canEditLink
            ? () => _beginLink(attachment)
            : replaceFile != null
            ? () => replaceFile(attachment.index)
            : null,
      ),
    );
  }

  Widget _rows(BuildContext context, List<IcalAttachment> attachments) {
    final rows = <Widget>[];
    for (final attachment in attachments) {
      if (widget.draft != null) {
        final link = eventAttachmentLinks([attachment.uri]).firstOrNull;
        rows.add(
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (attachment.kind == IcalAttachmentKind.binary) ...[
                Text(davAttachmentFileName(attachment)),
                if (attachment.canSave && widget.saveInline != null)
                  _button(
                    context.l10n.save,
                    _saving ? null : () => unawaited(_save(attachment)),
                    key: ValueKey('dav-attachment-save-${attachment.index}'),
                  ),
              ] else if (link != null)
                _button(link.name, () => unawaited(_open(link.url)))
              else
                Text(attachment.rawValue),
              if (widget.remove != null && attachment.isEditable)
                _button(
                  context.l10n.removeAction,
                  () => widget.remove!(attachment.index),
                ),
            ],
          ),
        );
        continue;
      }
      if (attachment.kind == IcalAttachmentKind.uri) {
        final uri = attachment.uri;
        rows.add(
          safeScheduleWebUri(uri) != null
              ? _button(
                  eventAttachmentLinks([uri]).single.name,
                  () => unawaited(_open(uri!)),
                )
              : SelectableText(attachment.rawValue),
        );
        continue;
      }
      final name = davAttachmentFileName(attachment);
      rows.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(attachment.mimeType),
            if (attachment.canSave)
              _button(
                '${context.l10n.save} $name',
                _saving ? null : () => unawaited(_save(attachment)),
                key: ValueKey('dav-attachment-save-${attachment.index}'),
              )
            else ...[
              Text(name),
              Text(context.l10n.attachmentInvalidOrTooLarge),
            ],
          ],
        ),
      );
    }
    if (widget.addLink != null || widget.pickFile != null) {
      rows.add(
        Wrap(
          spacing: 8,
          children: [
            if (widget.addLink != null)
              _button(context.l10n.webLink, widget.addLink),
            if (widget.pickFile != null)
              _button(context.l10n.registrationChooseFile, widget.pickFile),
          ],
        ),
      );
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showHeading) Text(context.l10n.attachments),
        if (_failed) Text(context.l10n.operationFailed),
        for (final row in rows)
          Padding(padding: const EdgeInsets.only(top: 4), child: row),
      ],
    );
  }

  Future<void> _open(String uri) async {
    if (await openScheduleWebLink(uri) || !mounted) return;
    setState(() => _failed = true);
  }

  Future<void> _save(IcalAttachment attachment) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.saveInline?.call(attachment);
    } on Object {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

/// Edits top-level ATTACH properties staged in the containing item's draft.
class DavItemAttachmentsEditor extends StatefulWidget {
  const DavItemAttachmentsEditor({
    super.key,
    required this.sectionKey,
    required this.properties,
    required this.layout,
    required this.controls,
    required this.files,
    required this.onChanged,
    this.pendingLink,
    this.onPendingLinkChanged,
  });

  final GlobalKey<CalDavAttachmentsSectionState> sectionKey;
  final List<IcalProperty> properties;
  final JournalEditorLayout layout;
  final JournalControls controls;
  final JournalFileActions? files;
  final ValueChanged<List<IcalProperty>>? onChanged;
  final DavPendingAttachmentLink? pendingLink;
  final ValueChanged<DavPendingAttachmentLink?>? onPendingLinkChanged;

  @override
  State<DavItemAttachmentsEditor> createState() =>
      _DavItemAttachmentsEditorState();
}

class _DavItemAttachmentsEditorState extends State<DavItemAttachmentsEditor> {
  bool _picking = false;
  List<String> _failed = const [];
  List<IcalProperty>? _staged;

  List<IcalProperty> get _properties => _staged ?? widget.properties;

  @override
  void didUpdateWidget(DavItemAttachmentsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    _staged = null;
  }

  void _change(void Function(List<IcalProperty>) apply) {
    final onChanged = widget.onChanged;
    if (onChanged == null) return;
    final properties = List<IcalProperty>.of(_properties);
    apply(properties);
    // Keep consecutive actions consistent until the parent renders its draft.
    final changed = _staged = List.unmodifiable(properties);
    onChanged(changed);
  }

  int? _locate(List<IcalProperty> rendered, int index) {
    final original = rendered[index];
    final current = _properties;
    final retained = current.indexOf(original);
    if (retained >= 0) return retained;

    // Some editors rebuild properties from their durable raw values. Match the
    // full line, including group and parameters, and retain the duplicate order.
    final line = original.serializeLogicalLine();
    bool matches(IcalProperty property) =>
        property.rawValue == original.rawValue &&
        property.serializeLogicalLine() == line;
    final candidates = [
      for (final (position, property) in current.indexed)
        if (matches(property)) position,
    ];
    if (candidates.isEmpty ||
        candidates.length != rendered.where(matches).length) {
      return null;
    }
    return candidates[rendered.take(index).where(matches).length];
  }

  Future<void> _pick([int? Function()? locate]) async {
    final files = widget.files;
    if (files == null || widget.onChanged == null || _picking) return;
    final selectedIndex = locate?.call();
    if (locate != null && selectedIndex == null) return;
    final original = selectedIndex == null ? null : _properties[selectedIndex];
    setState(() {
      _picking = true;
      _failed = const [];
    });
    try {
      final selected = await files.chooseAttachments(multiple: locate == null);
      if (!mounted || widget.onChanged == null || selected.isEmpty) return;
      final index = locate?.call();
      if (locate != null && index == null) return;
      final failures = <String>[];
      final additions = <IcalProperty>[];
      for (final file in selected) {
        final bytes = file.bytes;
        if (bytes == null ||
            (index == null &&
                _properties.length + additions.length >=
                    maximumIcalAttachments)) {
          failures.add(file.name);
          continue;
        }
        additions.add(_binaryProperty(file, bytes, original));
      }
      if (additions.isNotEmpty) {
        _change((properties) {
          if (index == null) {
            properties.addAll(additions);
          } else {
            properties[index] = additions.single;
          }
        });
      }
      setState(() => _failed = failures);
    } on Object {
      if (mounted) setState(() => _failed = ['']);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final layout = widget.layout;
    final files = widget.files;
    final properties = List<IcalProperty>.of(_properties);
    final editable = widget.onChanged != null;
    final canAdd = editable && properties.length < maximumIcalAttachments;
    if (properties.length > maximumIcalAttachments) {
      return layout.actionGroup([
        layout.informationRow(l10n.attachments, l10n.attachmentsNotLoaded),
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CalDavAttachmentsSection.draft(
          key: widget.sectionKey,
          layout: layout,
          attachments: readIcalAttachmentProperties(properties),
          buttonBuilder: (label, action) =>
              widget.controls.button(label, action),
          saveInline: files?.saveAttachment,
          linkInputBuilder: layout.inlineInput,
          pendingLink: widget.pendingLink,
          onPendingLinkChanged: widget.onPendingLinkChanged,
          addInlineLink: canAdd
              ? (uri) => _change(
                  (values) => values.add(
                    DavRawPropertyValue(value: uri.toString())
                        .toProperty('ATTACH'),
                  ),
                )
              : null,
          editLink: editable && !_picking
              ? (index, text) {
                  final position = _locate(properties, index);
                  if (position == null) return false;
                  _change((values) {
                    values[position] = values[position].deepCopy()
                      ..rawValue = text
                      ..isDirty = true;
                  });
                  return true;
                }
              : null,
          pickFile: canAdd && files != null && !_picking
              ? () => unawaited(_pick())
              : null,
          replaceFile: editable && files != null && !_picking
              ? (index) => unawaited(_pick(() => _locate(properties, index)))
              : null,
          remove: editable && !_picking
              ? (index) {
                  final position = _locate(properties, index);
                  if (position != null) {
                    _change((values) => values.removeAt(position));
                  }
                }
              : null,
        ),
        for (final file in _failed)
          layout.informationRow(file, l10n.attachmentInvalidOrTooLarge),
      ],
    );
  }
}

IcalProperty _binaryProperty(
  DavPickedAttachment file,
  List<int> bytes,
  IcalProperty? original,
) {
  const updated = {
    'VALUE',
    'ENCODING',
    'FMTTYPE',
    'FILENAME',
    'X-FILENAME',
    'X-NAME',
    'SIZE',
  };
  IcalParameter parameter(String name, String value) =>
      IcalParameter(name: name, values: [value], wasQuoted: false);
  final fileName = boundedAttachmentFileName(file.name) ?? 'attachment.bin';
  return DavRawPropertyValue(
    value: base64.encode(bytes),
    group: original?.group,
    parameters: [
      for (final parameter in original?.parameters ?? const <IcalParameter>[])
        if (!updated.contains(parameter.name)) parameter,
      parameter('VALUE', 'BINARY'),
      parameter('ENCODING', 'BASE64'),
      parameter('FMTTYPE', icalAttachmentMimeType(file.mimeType)),
      parameter('X-FILENAME', fileName),
    ],
  ).toProperty('ATTACH');
}
