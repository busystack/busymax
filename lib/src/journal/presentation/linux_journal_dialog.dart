import 'package:busymax/src/ui/common/flutter_material.dart';

import '../../app/busymax_design.dart';
import '../../app/busymax_dialogs.dart';
import '../../l10n/l10n.dart';
import '../../schedule/schedule_item.dart';
import 'journal_desktop_files.dart';
import 'journal_pane.dart';
import 'linux_journal_controls.dart';

Future<void> showLinuxJournalDialog(
  BuildContext context,
  JournalPaneAction action, {
  JournalScheduleItem? item,
  String? sourceId,
  String? accountId,
  DateTime? initialDate,
  bool? initialOccurrenceScope,
  Future<void> Function(BuildContext, JournalScheduleItem)? openLinkedJournal,
}) {
  final editing =
      action == JournalPaneAction.create || action == JournalPaneAction.open;
  JournalPane pane(BuildContext context) => JournalPane(
    action: action,
    item: item,
    sourceId: sourceId,
    accountId: accountId,
    initialDate: initialDate,
    openLinkedJournal: openLinkedJournal,
    initialOccurrenceScope: initialOccurrenceScope,
    controls: const LinuxJournalControls(),
    files: journalDesktopFiles,
    onClose: () => Navigator.of(context).pop(),
  );
  if (editing) {
    return showBusyMaxModalEditorDialog<void>(
      context,
      maxWidth: BusyMaxSizes.detailsWidth,
      maxHeight: 720,
      builder: pane,
    );
  }
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => BusyMaxSurfaceScope(
      role: BusyMaxSurfaceRole.dialog,
      child: Dialog(
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: BusyMaxSizes.detailsWidth,
          height: MediaQuery.sizeOf(context).height * .72,
          child: Column(
            children: [
              BusyMaxDialogTitleBar(
                title: Text(journalPaneTitle(context.l10n, action)),
              ),
              Expanded(child: pane(context)),
            ],
          ),
        ),
      ),
    ),
  );
}
