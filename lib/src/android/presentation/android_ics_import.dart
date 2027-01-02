import 'dart:async';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busymax_android_platform/busymax_android_platform.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_bootstrap.dart';
import '../../features/calendar/data/calendar_repository.dart';
import '../../ical/ical_import_service.dart';
import '../../ical/ical_import_session.dart';
import '../../ical/ical_ingestion.dart';
import '../../l10n/ical_import_report_description.dart';
import '../../l10n/l10n.dart';
import '../../providers/busy_provider.dart';

Future<void> showAndroidIcsImport(
  BuildContext context,
  WidgetRef ref, {
  AndroidDocument? document,
  String? destinationId,
}) async {
  try {
    final selected =
        document ??
        await BusyMaxAndroidPlatform.instance.openDocument(
          maximumBytes: icalIngestionDecodedBodyLimit,
        );
    if (selected == null || !context.mounted) {
      return;
    }
    final service = ref.read(icalImportServiceProvider);
    final preview = service.parsePreview(selected.bytes);
    final destinations = await service.writableDestinations(
      destinationId: destinationId,
    );
    if (!context.mounted) {
      return;
    }
    final session = IcalImportSession(preview, destinations);
    final selection = await showDialog<IcalImportSelection>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(context.l10n.importIcsPreview),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  session.native
                      ? context.l10n.nextcloudImportItems(
                          preview.nativePreview.resources.length,
                        )
                      : context.l10n.importEventsFound(preview.eventCount),
                ),
                if (session.native) ...[
                  Text(
                    session.destination?.provider == BusyProvider.nextcloud
                        ? context.l10n.nextcloudNativeImport
                        : context.l10n.caldavNativeImport,
                  ),
                  if (preview.nativePreview.schedulingMethod != null)
                    Text(context.l10n.nextcloudImportMethod),
                ] else if (preview.fieldsThatWillBeOmitted.isNotEmpty)
                  Text(
                    context.l10n.importFieldsOmitted(
                      (preview.fieldsThatWillBeOmitted.toList()..sort()).join(
                        ', ',
                      ),
                    ),
                  ),
                if (preview.invalidEventCount > 0)
                  Text(
                    context.l10n.importInvalidEvents(preview.invalidEventCount),
                  ),
                const SizedBox(height: 16),
                if (destinations.isEmpty)
                  Text(context.l10n.noWritableCalendars)
                else
                  DropdownButtonFormField<CalendarSourceEntity>(
                    isExpanded: true,
                    initialValue: session.destination,
                    decoration: InputDecoration(
                      labelText: context.l10n.importDestinationCalendar,
                    ),
                    items: [
                      for (final source in destinations)
                        DropdownMenuItem(
                          value: source,
                          child: Text(
                            '${source.summary} · ${source.authenticatedAccountEmail ?? source.accountId}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) => setDialogState(() {
                      session.destination = value;
                    }),
                  ),
                if (session.schedulingConsentRequired)
                  CheckboxListTile(
                    key: const ValueKey('caldav-import-scheduling-consent'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.l10n.caldavImportSchedulingWarning),
                    value: session.allowScheduling,
                    onChanged: (value) => setDialogState(
                      () => session.allowScheduling = value == true,
                    ),
                  ),
                if (session.native)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.l10n.nextcloudImportCopies),
                    value: session.newCopies,
                    onChanged: (value) =>
                        setDialogState(() => session.newCopies = value == true),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: session.selection == null
                  ? null
                  : () => Navigator.pop(dialogContext, session.selection),
              child: Text(context.l10n.importIcsConfirm),
            ),
          ],
        ),
      ),
    );
    if (selection == null || !context.mounted) {
      return;
    }
    final report = await service.importSelection(preview, selection);
    if (!context.mounted) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.importIcsComplete),
        content: Text(localizedIcalImportReport(context.l10n, report)),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.l10n.close),
          ),
        ],
      ),
    );
  } on Object catch (error) {
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.importIcsFailed('$error'))),
    );
  }
}
