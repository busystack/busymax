import 'package:flutter/widgets.dart';

import '../../dav/ical/dav_native_import.dart';
import '../../dav/ical/ical_attachments.dart';
import '../../features/recurrence/domain/recurrence_rule.dart';

enum JournalActionIcon {
  add,
  check,
  file,
  link,
  export,
  duplicate,
  draft,
  repeat,
  open,
  move,
  settings,
  person,
  remove,
}

typedef JournalSecondaryAction = ({String label, VoidCallback run});

typedef JournalChoice = ({String id, String label});
typedef JournalAttachmentFile = ({String name, List<int> bytes});
typedef DavPickedAttachment = ({
  String name,
  List<int>? bytes,
  String? mimeType,
});

final class JournalFileActions {
  const JournalFileActions({
    required this.read,
    required this.export,
    required this.pickAttachment,
    required this.saveAttachment,
    this.exportCollection,
    this.exportDraft,
    this.pickAttachments,
  });

  final Future<List<int>?> Function() read;
  final Future<void> Function(String raw) export;
  final Future<void> Function(String json)? exportDraft;
  final Future<String?> Function(List<NativeImportResource>)? exportCollection;
  final Future<JournalAttachmentFile?> Function() pickAttachment;
  final Future<List<DavPickedAttachment>> Function({required bool multiple})?
  pickAttachments;

  Future<List<DavPickedAttachment>> chooseAttachments({
    required bool multiple,
  }) async {
    if (pickAttachments case final pick?) return pick(multiple: multiple);
    final file = await pickAttachment();
    return file == null
        ? const []
        : [(name: file.name, bytes: file.bytes, mimeType: null)];
  }

  final Future<String?> Function(IcalAttachment) saveAttachment;
}

abstract interface class JournalControls {
  Widget input(
    String label, {
    TextEditingController? controller,
    ValueChanged<String>? onChanged,
    int lines = 1,
  });
  Widget choose(
    String label,
    String selected,
    List<JournalChoice> choices,
    ValueChanged<String> change,
  );
  Widget button(String label, VoidCallback? action, {bool primary = false});
  Widget pickDate(
    String label,
    DateTime? current,
    ValueChanged<DateTime> change,
  );
  Widget pickTime(
    String label,
    DateTime? current,
    ValueChanged<DateTime> change,
  );
}

/// Adapts journal editing to the host's event and task editor controls.
abstract interface class JournalEditorLayout {
  Widget editor({
    required String title,
    required String closeLabel,
    required String saveLabel,
    required VoidCallback close,
    required VoidCallback? save,
    required bool locked,
    required List<Widget> children,
  });
  Widget group(List<Widget> children, {String? title});
  Widget titleField(
    String label,
    TextEditingController controller, {
    required bool isNew,
  });
  Widget descriptionField(
    String label,
    TextEditingController controller,
    ValueChanged<String> onChanged, {
    required Key key,
  });
  Widget destination(
    String label,
    String selected,
    List<JournalChoice> choices,
    ValueChanged<String>? change, {
    Map<String, String?>? journalColors,
  });
  Widget timeMode(bool? allDay, ValueChanged<bool?> change);
  Widget actionGroup(List<Widget> children, {String? title});
  Widget optionsMenu(String label, List<JournalSecondaryAction> actions);
  Widget actionRow(
    String label,
    VoidCallback? action, {
    String? subtitle,
    JournalActionIcon? icon,
    JournalSecondaryAction? remove,
    JournalSecondaryAction? edit,
    bool destructive = false,
    bool wrapTitle = false,
  });
  Widget categoryEditor(
    List<String> values,
    ValueChanged<List<String>>? change,
  );
  Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String action,
    required bool destructive,
  });
  Future<RecurrenceRule?> editRecurrence(
    BuildContext context,
    RecurrenceRule initial,
    DateTime baseDate, {
    required bool allDay,
    required bool floating,
    required String? timeZone,
  });
  Widget timeField(
    String label,
    DateTime? value,
    ValueChanged<DateTime> change, {
    String? timeZone,
    ValueChanged<String>? onTimeZoneChanged,
    ValueChanged<bool>? onValidityChanged,
  });
  Widget details(
    String label,
    bool expanded,
    ValueChanged<bool> onChanged,
    List<Widget> children,
  );
  Widget inlineInput(
    String label,
    TextEditingController controller,
    String? error,
    VoidCallback confirm,
    VoidCallback cancel, {
    ValueChanged<String>? onChanged,
  });
  Future<void> openDetails(
    BuildContext context,
    String title,
    WidgetBuilder content,
  );
  Widget informationRow(String label, String value);
}

Widget journalAction(
  JournalControls ui,
  String label,
  VoidCallback? action, {
  JournalActionIcon? icon,
  JournalSecondaryAction? remove,
  String? subtitle,
  bool destructive = false,
}) => ui is JournalEditorLayout
    ? (ui as JournalEditorLayout).actionRow(
        label,
        action,
        icon: icon,
        remove: remove,
        subtitle: subtitle,
        destructive: destructive,
      )
    : Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ui.button(label, action),
          if (subtitle != null) Text(subtitle),
          if (remove != null) ui.button(remove.label, remove.run),
        ],
      );
