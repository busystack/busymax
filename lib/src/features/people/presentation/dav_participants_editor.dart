import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';

import '../../../dav/ical/ical_attachments.dart';
import '../../../dav/ical/ical_document.dart';
import '../../../dav/ical/ical_people.dart';
import '../../../dav/ical/ical_semantics.dart';
import '../../../journal/presentation/journal_controls.dart';
import '../../../l10n/l10n.dart';

/// Ordinary editor for RFC 9073 publishing and participant metadata.
class DavParticipantsEditor extends StatefulWidget {
  const DavParticipantsEditor({
    super.key,
    required this.participants,
    required this.controls,
    required this.layout,
    required this.onChanged,
  });

  final List<IcalComponent> participants;
  final JournalControls controls;
  final JournalEditorLayout layout;
  final ValueChanged<List<IcalComponent>>? onChanged;

  @override
  State<DavParticipantsEditor> createState() => _DavParticipantsEditorState();
}

class _DavParticipantsEditorState extends State<DavParticipantsEditor> {
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _description = TextEditingController();
  final _url = TextEditingController();
  bool _editing = false;
  IcalComponent? _original;
  String _type = icalParticipantTypes.first;
  String? _error;

  void _open([IcalComponent? item]) {
    setState(() {
      _original = item;
      _name.text = item?.firstProperty('SUMMARY')?.decodedTextValue ?? '';
      _address.text = item?.firstProperty('CALENDAR-ADDRESS')?.rawValue ?? '';
      _description.text =
          item?.firstProperty('DESCRIPTION')?.decodedTextValue ?? '';
      _url.text = item?.firstProperty('URL')?.rawValue ?? '';
      _type =
          item?.firstProperty('PARTICIPANT-TYPE')?.rawValue ??
          icalParticipantTypes.first;
      _error = null;
      _editing = true;
    });
  }

  void _close() => setState(() {
    _editing = false;
    _original = null;
    _error = null;
  });

  void _apply() {
    final original = _original;
    final items = widget.participants;
    final change = widget.onChanged;
    final l10n = context.l10n;
    if (change == null) return;
    final name = _name.text.trim();
    final inputAddress = _address.text.trim();
    final previousAddress = original
        ?.firstProperty('CALENDAR-ADDRESS')
        ?.rawValue;
    final address = inputAddress.isEmpty
        ? null
        : isIcalAbsoluteUri(inputAddress)
        ? inputAddress
        : RegExp(r'^[^\s@<>]+@[^\s@<>]+$').hasMatch(inputAddress)
        ? Uri(scheme: 'mailto', path: inputAddress).toString()
        : inputAddress;
    final url = _url.text.trim();
    if (original == null && name.isEmpty && inputAddress.isEmpty) {
      setState(() => _error = l10n.requiredField);
      return;
    }
    if (address != null &&
        address != previousAddress &&
        !isIcalAbsoluteUri(address)) {
      setState(() => _error = l10n.invalidCalendarAddress);
      return;
    }
    if (url.isNotEmpty &&
        url != original?.firstProperty('URL')?.rawValue &&
        safeIcalWebUri(url) == null) {
      setState(() => _error = l10n.invalidTaskUrl);
      return;
    }
    final index = original == null
        ? -1
        : items.indexWhere(
            (item) =>
                semanticComponentHash(item) == semanticComponentHash(original),
          );
    if (original != null && index < 0) {
      setState(() => _error = l10n.operationFailed);
      return;
    }

    final item =
        original?.deepCopy() ??
        IcalComponent(
          name: 'PARTICIPANT',
          originalBeginLine: 'BEGIN:PARTICIPANT',
          originalEndLine: 'END:PARTICIPANT',
          children: [],
          structurallyDirty: true,
        );
    final patcher = IcalDocumentPatcher(
      IcalDocument.create(components: [item]),
    );
    void set(String property, String? value, {bool text = false}) {
      final previous = item.firstProperty(property);
      if ((text ? previous?.decodedTextValue : previous?.rawValue) == value) {
        return;
      }
      patcher.replaceComponentSingletonRaw(
        item,
        property,
        text && value != null ? encodeIcalText(value) : value,
        preserveParameters: true,
      );
    }

    if (original == null) set('UID', '${const Uuid().v4()}@busymax.local');
    set('SUMMARY', name.isEmpty ? null : name, text: true);
    set('CALENDAR-ADDRESS', address);
    set('PARTICIPANT-TYPE', _type);
    set(
      'DESCRIPTION',
      _description.text.isEmpty ? null : _description.text,
      text: true,
    );
    set('URL', url.isEmpty ? null : url);
    final next = [...items];
    if (index == -1) {
      next.add(item);
    } else {
      next[index] = item;
    }
    change(next);
    _close();
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _description.dispose();
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final change = widget.onChanged;
    final items = widget.participants;
    if (items.isEmpty && change == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final layout = widget.layout;
    final controls = widget.controls;
    final editing = _editing && change != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        layout.actionGroup([
          for (final item in items)
            layout.actionRow(
              participantDisplayName(item),
              change == null || participantHasDerivedFields(item) || editing
                  ? null
                  : () => _open(item),
              icon: JournalActionIcon.person,
              subtitle: item.firstProperty('PARTICIPANT-TYPE')?.rawValue,
              wrapTitle: true,
              edit:
                  change == null || participantHasDerivedFields(item) || editing
                  ? null
                  : (
                      label: l10n.journalEditParticipant,
                      run: () => _open(item),
                    ),
              remove:
                  change == null || participantHasDerivedFields(item) || editing
                  ? null
                  : (
                      label: l10n.removeAction,
                      run: () => change([...items]..remove(item)),
                    ),
            ),
          if (change != null && !editing)
            layout.actionRow(
              l10n.journalAddParticipant,
              _open,
              icon: JournalActionIcon.add,
            ),
        ], title: l10n.journalParticipants),
        if (editing)
          layout.group([
            controls.input(l10n.participantName, controller: _name),
            controls.input(
              l10n.participantCalendarAddress,
              controller: _address,
            ),
            controls.choose(l10n.participantType, _type, [
              for (final type in {...icalParticipantTypes, _type})
                (id: type, label: participantTypeLabel(type)),
            ], (value) => setState(() => _type = value)),
            controls.input(
              l10n.participantDescription,
              controller: _description,
              lines: 3,
            ),
            controls.input(l10n.participantUrl, controller: _url),
            if (_error case final error?) Text(error),
            layout.actionRow(
              l10n.doneStatus,
              _apply,
              icon: JournalActionIcon.check,
            ),
            layout.actionRow(l10n.cancel, _close),
          ]),
      ],
    );
  }
}

String participantTypeLabel(String type) => !icalParticipantTypes.contains(type)
    ? type
    : '${type.substring(0, 1)}${type.substring(1).toLowerCase().replaceAll('-', ' ')}';
