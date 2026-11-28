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
       pickFile = null,
       remove = null;

  const CalDavAttachmentsSection.task({
    super.key,
    required DavTaskAttachmentTarget target,
    required this.saveInline,
    required this.buttonBuilder,
  }) : eventId = null,
       task = target,
       draft = null,
       addLink = null,
       pickFile = null,
       remove = null,
       showHeading = true;

  const CalDavAttachmentsSection.draft({
    super.key,
    required List<IcalAttachment> attachments,
    required this.saveInline,
    required this.buttonBuilder,
    this.addLink,
    this.pickFile,
    this.remove,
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
  final VoidCallback? pickFile;
  final ValueChanged<int>? remove;

  @override
  ConsumerState<CalDavAttachmentsSection> createState() =>
      _CalDavAttachmentsSectionState();
}

class _CalDavAttachmentsSectionState
    extends ConsumerState<CalDavAttachmentsSection> {
  bool _saving = false;
  bool _failed = false;

  Widget _button(String label, VoidCallback? pressed, {Key? key}) =>
      KeyedSubtree(key: key, child: widget.buttonBuilder(label, pressed));

  @override
  Widget build(BuildContext context) {
    if (widget.draft case final attachments?) {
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
