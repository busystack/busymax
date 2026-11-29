import 'dart:async';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../dav/ical/ical_attachments.dart';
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
  String? subtitle,
});

/// Renders cached DAV attachments or attachments staged in an editor draft.
class CalDavAttachmentsSection extends ConsumerStatefulWidget {
  const CalDavAttachmentsSection.event({
    super.key,
    required String eventId,
    required this.saveInline,
    this.showHeading = true,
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
       draftGroupBuilder = null;

  const CalDavAttachmentsSection.task({
    super.key,
    required DavTaskAttachmentTarget target,
    required this.saveInline,
    required this.buttonBuilder,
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
       draftGroupBuilder = null;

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
    this.draftRowBuilder,
    this.draftGroupBuilder,
    this.showHeading = true,
  }) : draft = attachments,
       eventId = null,
       task = null;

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
  final DavDraftAttachmentRowBuilder? draftRowBuilder;
  final Widget Function(String, List<Widget>)? draftGroupBuilder;

  @override
  ConsumerState<CalDavAttachmentsSection> createState() =>
      _CalDavAttachmentsSectionState();
}

class _CalDavAttachmentsSectionState
    extends ConsumerState<CalDavAttachmentsSection> {
  bool _saving = false;
  bool _failed = false;
  final _link = TextEditingController();
  bool _addingLink = false;
  String? _linkError;

  void _cancelLink() {
    setState(() {
      _addingLink = false;
      _linkError = null;
      _link.clear();
    });
  }

  void _confirmLink() {
    final uri = safeScheduleWebUri(_link.text.trim());
    if (uri == null) {
      setState(() => _linkError = context.l10n.invalidTaskUrl);
      return;
    }
    widget.addInlineLink?.call(uri);
    _cancelLink();
  }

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
      if (widget.draftRowBuilder != null && widget.draftGroupBuilder != null) {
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
      data: (attachments) => _rows(context, attachments),
    );
  }

  Widget _groupedDraftRows(
    BuildContext context,
    List<IcalAttachment> attachments,
  ) {
    final l10n = context.l10n;
    final row = widget.draftRowBuilder!;
    final rows = [
      for (final attachment in attachments)
        _draftAttachmentRow(context, attachment),
      if (_failed)
        row(l10n.operationFailed, DavDraftAttachmentAction.file, null),
      if (widget.pickFile case final pick?)
        row(l10n.registrationChooseFile, DavDraftAttachmentAction.file, pick),
      if (widget.addInlineLink != null && widget.linkInputBuilder != null)
        if (_addingLink)
          widget.linkInputBuilder!(
            l10n.webLink,
            _link,
            _linkError,
            _confirmLink,
            _cancelLink,
          )
        else
          row(
            l10n.webLink,
            DavDraftAttachmentAction.link,
            () => setState(() => _addingLink = true),
          )
      else if (widget.addLink case final link?)
        row(l10n.webLink, DavDraftAttachmentAction.link, link),
    ];
    return rows.isEmpty
        ? const SizedBox.shrink()
        : widget.draftGroupBuilder!(l10n.attachments, rows);
  }

  Widget _draftAttachmentRow(BuildContext context, IcalAttachment attachment) {
    final l10n = context.l10n;
    final binary = attachment.kind == IcalAttachmentKind.binary;
    final link = eventAttachmentLinks([attachment.uri]).firstOrNull;
    final save = binary && attachment.canSave && widget.saveInline != null;
    final removable =
        widget.remove != null &&
        attachment.parameterValue('DERIVED')?.toUpperCase() != 'TRUE';
    return KeyedSubtree(
      key: save ? ValueKey('dav-attachment-save-${attachment.index}') : null,
      child: widget.draftRowBuilder!(
        binary
            ? davAttachmentFileName(attachment)
            : link?.name ?? attachment.rawValue,
        binary ? DavDraftAttachmentAction.save : DavDraftAttachmentAction.link,
        save && !_saving
            ? () => unawaited(_save(attachment))
            : link == null
            ? null
            : () => unawaited(_open(link.url)),
        subtitle: save
            ? l10n.save
            : link != null
            ? l10n.openLink
            : binary && !attachment.canSave
            ? l10n.attachmentInvalidOrTooLarge
            : null,
        remove: removable ? () => widget.remove!(attachment.index) : null,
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
              if (widget.remove != null &&
                  attachment.parameterValue('DERIVED')?.toUpperCase() != 'TRUE')
                _button(
                  context.l10n.removeAction,
                  () => widget.remove!(attachment.index),
                ),
            ],
          ),
        );
        continue;
      }
      if (attachment.kind != IcalAttachmentKind.binary) continue;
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
    for (final link in eventAttachmentLinks([
      for (final attachment in attachments)
        if (widget.draft == null &&
            (widget.task != null || attachment.fromAlarm))
          attachment.uri,
    ])) {
      rows.add(_button(link.name, () => unawaited(_open(link.url))));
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
