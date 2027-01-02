import '../../l10n/ical_import_report_description.dart';

import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../app/app_bootstrap.dart';
import '../../providers/busy_provider.dart';
import 'windows_calendar_color.dart';
import '../../webcal/webcal_subscription_service.dart';
import '../../features/calendar/data/calendar_repository.dart';
import '../../ical/ical_import_service.dart';
import '../../ical/ical_import_session.dart';
import '../../ical/ical_ingestion.dart';

Future<void> showWindowsIcsImportFlow(
  BuildContext context,
  WidgetRef ref, {
  String? filePath,
  String? destinationId,
}) async {
  const typeGroup = XTypeGroup(
    label: 'iCalendar',
    extensions: ['ics'],
    mimeTypes: ['text/calendar'],
  );
  final selected = filePath == null
      ? await openFile(acceptedTypeGroups: const [typeGroup])
      : XFile(filePath);
  if (selected == null || !context.mounted) return;
  try {
    if (await selected.length() > icalIngestionDecodedBodyLimit) {
      throw const IcalIngestionException(
        'IcalBodyTooLarge',
        'The calendar data exceeds the 16 MiB limit.',
      );
    }
    final service = ref.read(icalImportServiceProvider);
    final preview = service.parsePreview(await selected.readAsBytes());
    final destinations = await service.writableDestinations(
      destinationId: destinationId,
    );
    if (!context.mounted) return;
    final selection = await showDialog<IcalImportSelection>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _WindowsIcsPreviewDialog(
        preview: preview,
        destinations: destinations,
      ),
    );
    if (selection == null || !context.mounted) return;
    final report = await service.importSelection(preview, selection);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => _WindowsIcsReportDialog(report: report),
    );
  } on Object catch (error) {
    if (!context.mounted) return;
    final code = switch (error) {
      IcalIngestionException(:final code) => code,
      FileSystemException(:final osError) =>
        osError?.errorCode.toString() ?? 'FileError',
      _ => 'IcalImportFailed',
    };
    await showDialog<void>(
      context: context,
      builder: (context) => ContentDialog(
        title: Text(AppLocalizations.of(context).importIcsPreview),
        content: InfoBar(
          title: Text(AppLocalizations.of(context).importIcsFailed(code)),
          severity: InfoBarSeverity.error,
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).close),
          ),
        ],
      ),
    );
  }
}

class _WindowsIcsPreviewDialog extends StatefulWidget {
  const _WindowsIcsPreviewDialog({
    required this.preview,
    required this.destinations,
  });

  final IcalImportPreview preview;
  final List<CalendarSourceEntity> destinations;

  @override
  State<_WindowsIcsPreviewDialog> createState() =>
      _WindowsIcsPreviewDialogState();
}

class _WindowsIcsPreviewDialogState extends State<_WindowsIcsPreviewDialog> {
  late final _session = IcalImportSession(widget.preview, widget.destinations);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final native = _session.native;
    final schedulingConsentRequired = _session.schedulingConsentRequired;
    final omitted = native
        ? <String>[]
        : (widget.preview.fieldsThatWillBeOmitted.toList()..sort());
    return ContentDialog(
      title: Text(l10n.importIcsPreview),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            native
                ? l10n.nextcloudImportItems(
                    widget.preview.nativePreview.resources.length,
                  )
                : l10n.importEventsFound(widget.preview.eventCount),
          ),
          if (native) ...[
            Text(l10n.nextcloudNativeImport),
            if (widget.preview.nativePreview.schedulingMethod != null)
              Text(l10n.nextcloudImportMethod),
            LayoutBuilder(
              builder: (context, constraints) => Checkbox(
                content: SizedBox(
                  width: constraints.maxWidth - 36,
                  child: Text(l10n.nextcloudImportCopies),
                ),
                checked: _session.newCopies,
                onChanged: (value) =>
                    setState(() => _session.newCopies = value == true),
              ),
            ),
          ],
          if (schedulingConsentRequired)
            LayoutBuilder(
              builder: (context, constraints) => Checkbox(
                key: const ValueKey('caldav-import-scheduling-consent'),
                content: SizedBox(
                  width: constraints.maxWidth - 36,
                  child: Text(l10n.caldavImportSchedulingWarning),
                ),
                checked: _session.allowScheduling,
                onChanged: (value) =>
                    setState(() => _session.allowScheduling = value == true),
              ),
            ),
          if (widget.preview.invalidEventCount > 0)
            Text(l10n.importInvalidEvents(widget.preview.invalidEventCount)),
          if (omitted.isNotEmpty)
            Text(l10n.importFieldsOmitted(omitted.join(', '))),
          const SizedBox(height: 16),
          if (widget.destinations.isEmpty)
            InfoBar(
              title: Text(l10n.noWritableCalendars),
              severity: InfoBarSeverity.warning,
            )
          else
            InfoLabel(
              label: l10n.importDestinationCalendar,
              child: ComboBox<CalendarSourceEntity>(
                isExpanded: true,
                value: _session.destination,
                items: [
                  for (final source in widget.destinations)
                    ComboBoxItem(value: source, child: Text(source.summary)),
                ],
                onChanged: (value) => setState(() {
                  _session.destination = value;
                }),
              ),
            ),
        ],
      ),
      actions: [
        Button(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _session.selection == null
              ? null
              : () => Navigator.of(context).pop(_session.selection),
          child: Text(l10n.importIcsConfirm),
        ),
      ],
    );
  }
}

class _WindowsIcsReportDialog extends StatelessWidget {
  const _WindowsIcsReportDialog({required this.report});

  final IcalImportReport report;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ContentDialog(
      title: Text(l10n.importIcsComplete),
      content: Text(localizedIcalImportReport(l10n, report)),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.close),
        ),
      ],
    );
  }
}

Future<void> showWindowsWebCalSubscriptionFlow(
  BuildContext context,
  WidgetRef ref, {
  String? initialUrl,
}) async {
  final url = TextEditingController(text: initialUrl);
  final name = TextEditingController();
  var busy = false;
  String? error, color;
  WebCalSubscriptionPreview? preview;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) {
        final l10n = AppLocalizations.of(context);
        return ContentDialog(
          title: Text(l10n.subscribeToCalendar),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.subscriptionAutomaticReadOnly),
              const SizedBox(height: 12),
              InfoLabel(
                label: l10n.calendarLink,
                child: TextBox(
                  controller: url,
                  enabled: !busy,
                  onChanged: (_) => setState(() {
                    preview = null;
                    error = null;
                  }),
                ),
              ),
              const SizedBox(height: 12),
              InfoLabel(
                label: l10n.subscriptionName,
                child: TextBox(
                  controller: name,
                  enabled: !busy,
                  placeholder: preview?.metadata.name,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                title: Text(l10n.calendarColor),
                leading: Icon(
                  FluentIcons.circle_fill,
                  color: _calendarSwatch(color ?? preview?.metadata.color),
                ),
                trailing: const Icon(FluentIcons.chevron_right),
                onPressed: busy
                    ? null
                    : () async {
                        final current = color ?? preview?.metadata.color;
                        final choice = await showWindowsCalendarColor(
                          context,
                          BusyProvider.webCal,
                          l10n.calendarColor,
                          (choice) =>
                              choice.backgroundColor.toLowerCase() ==
                              current?.toLowerCase(),
                          currentColor: current,
                        );
                        if (choice != null && dialogContext.mounted) {
                          setState(() => color = choice.backgroundColor);
                        }
                      },
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                InfoBar(title: Text(error!), severity: InfoBarSeverity.error),
              ],
            ],
          ),
          actions: [
            Button(
              onPressed: busy ? null : () => Navigator.pop(dialogContext),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: busy || url.text.trim().isEmpty
                  ? null
                  : () async {
                      setState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        final service = ref.read(
                          webCalSubscriptionServiceProvider,
                        );
                        final loaded = preview;
                        if (loaded == null) {
                          final result = await service.previewSubscription(
                            url.text,
                            languageTag: Localizations.localeOf(context)
                                .toLanguageTag(),
                          );
                          if (dialogContext.mounted) {
                            setState(() => preview = result);
                          }
                        } else {
                          await service.confirmSubscription(
                            loaded,
                            localName: name.text,
                            color: color,
                          );
                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext);
                          }
                        }
                      } on FormatException {
                        if (dialogContext.mounted) {
                          setState(() => error = l10n.subscriptionUrlInvalid);
                        }
                      } on Object catch (failure) {
                        if (dialogContext.mounted) {
                          final code = failure is WebCalSubscriptionException
                              ? failure.code
                              : l10n.operationFailed;
                          setState(
                            () =>
                                error = l10n.subscriptionOperationFailed(code),
                          );
                        }
                      } finally {
                        if (dialogContext.mounted) setState(() => busy = false);
                      }
                    },
              child: busy
                  ? const SizedBox(width: 16, height: 16, child: ProgressRing())
                  : Text(
                      preview == null
                          ? l10n.checkCalendarLink
                          : l10n.addSubscriptionAction,
                    ),
            ),
          ],
        );
      },
    ),
  );
  url.dispose();
  name.dispose();
}

Color? _calendarSwatch(String? hex) =>
    hex == null ? null : Color(int.parse('ff${hex.substring(1)}', radix: 16));
