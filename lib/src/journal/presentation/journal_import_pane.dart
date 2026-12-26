import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../app/providers/account_providers.dart';
import '../../app/providers/repository_providers.dart';
import '../../dav/ical/dav_native_import.dart';
import '../../dav/ical/ical_document.dart';
import '../../dav/storage/dav_collection_capabilities.dart';
import '../../db/app_database.dart';
import '../journal_import_review.dart';
import 'journal_controls.dart';
import 'journal_pane_operation.dart';
import 'journal_providers.dart';

final _importOperation = StreamProvider.autoDispose.family<PendingOp?, String>((
  ref,
  id,
) {
  return ref.watch(journalRepositoryProvider).watchOperation(id);
});

final _importReviews = Provider(
  (ref) => JournalImportReviewRepository(ref.watch(journalRepositoryProvider)),
);
final _importReview = StreamProvider.autoDispose(
  (ref) => ref.watch(_importReviews).watch(),
);

class JournalImportPane extends ConsumerStatefulWidget {
  const JournalImportPane({
    super.key,
    required this.controls,
    required this.files,
    required this.sourceId,
    required this.onClose,
  });

  final JournalControls controls;
  final JournalFileActions? files;
  final String? sourceId;
  final VoidCallback onClose;

  @override
  ConsumerState<JournalImportPane> createState() => _JournalImportPaneState();
}

class _JournalImportPaneState extends ConsumerState<JournalImportPane>
    with JournalPaneOperation {
  bool _loading = true;
  JournalImportReview? _unassignedImport;
  bool _reviewingImport = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_resumeOrImport());
    });
  }

  Future<void> _resumeOrImport() async {
    await runOperation(() async {
      final existing = await ref.read(_importReview.future);
      if (!mounted || existing != null) return;
      if (widget.sourceId case final id?) await _loadImport(id);
    });
    if (mounted) setState(() => _loading = false);
  }

  bool _canImport(DavCollection source, {bool? journalMessage}) {
    final caps = collectionCapabilitiesFromStored(source);
    return caps.canAttemptCreateJournal ||
        (journalMessage != false && caps.canAttemptUpdateJournal);
  }

  Future<void> _loadImport(String sourceId) async {
    final repository = ref.read(journalRepositoryProvider);
    Future<DavCollection?> destination(bool? journalMessage) async =>
        (await repository.listSources())
            .where(
              (source) =>
                  source.id == sourceId &&
                  _canImport(source, journalMessage: journalMessage),
            )
            .firstOrNull;
    if (await destination(_unassignedImport?.preview.isJournalMessage) ==
            null ||
        !mounted) {
      return;
    }
    final files = widget.files;
    if (files == null) return;
    if (_unassignedImport == null) {
      final bytes = await files.read();
      if (!mounted) return;
      if (bytes == null) {
        widget.onClose();
        return;
      }
      final preview = ref
          .read(icalImportServiceProvider)
          .parsePreview(bytes)
          .nativePreview;
      _unassignedImport = JournalImportReview(
        NextcloudNativeImportPreview(
          preview.resources
              .where((entry) => entry.componentType == 'VJOURNAL')
              .toList(),
          preview.rejected,
          preview.schedulingMethod,
        ),
        bytes,
      );
    }
    final review = _unassignedImport!;
    final source = await destination(review.preview.isJournalMessage);
    if (source == null || !mounted) return;
    _reviewingImport = true;
    await ref.read(_importReviews).begin(source, review);
    _unassignedImport = null;
  }

  String _importOutcomeLabel(
    AppLocalizations l10n,
    NativeImportItemResult result,
  ) {
    if (result.status == NativeImportItemStatus.queued) {
      final operationId = result.operationId;
      final operation = operationId == null
          ? null
          : ref.watch(_importOperation(operationId)).valueOrNull;
      if (operation?.lastErrorCode case final code?) {
        return l10n.syncFailed(operation?.lastErrorMessage ?? code);
      }
      return operation == null ? l10n.importQueued(1) : l10n.pendingSync;
    }
    final explanation = result.safeMessage ?? result.code;
    return switch (result.status) {
      NativeImportItemStatus.queued => l10n.pendingSync,
      NativeImportItemStatus.duplicate => l10n.importDuplicatesSkipped(1),
      NativeImportItemStatus.unsupported =>
        explanation == null
            ? l10n.importUnsupportedSets(1)
            : explanation == 'DavImportDestinationDenied'
            ? l10n.davPermissionChanged
            : l10n.importIcsFailed(explanation),
      NativeImportItemStatus.failed => l10n.importIcsFailed(
        explanation ?? l10n.journalOperationFailed,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final review = ref.watch(_importReview).valueOrNull;
    if (_loading) return Center(child: Text(l10n.scheduleLoading));
    final ui = widget.controls;
    final sources =
        ref.watch(journalSourcesProvider).valueOrNull ??
        const <DavCollection>[];
    final accounts = ref.watch(accountsStreamProvider).valueOrNull;
    final labels = {
      if (accounts != null)
        for (final account in accounts) account.id: account.displayLabel,
    };
    String sourceName(DavCollection source) {
      final account = labels[source.accountId];
      return account == null
          ? source.displayName
          : '${source.displayName} · $account';
    }

    final importLayout = ui is JournalEditorLayout
        ? ui as JournalEditorLayout
        : null;
    Widget importRows(List<Widget> rows) =>
        importLayout?.actionGroup(rows) ?? Column(children: rows);
    Widget importInformation(String label, [String? value]) => value == null
        ? importLayout?.actionRow(label, null, wrapTitle: true) ?? Text(label)
        : importLayout?.informationRow(label, value) ??
              Column(children: [Text(label), Text(value)]);
    Widget importDestination(
      String selected,
      Iterable<DavCollection> destinations,
      ValueChanged<String> change,
    ) {
      final choices = [
        (id: '', label: l10n.journalCollection),
        for (final source in destinations)
          (id: source.id, label: sourceName(source)),
      ];
      final row = importLayout?.destination(
        l10n.journalCollection,
        selected,
        choices,
        busy ? null : change,
      );
      return row == null
          ? ui.choose(l10n.journalCollection, selected, choices, change)
          : importLayout!.group([row]);
    }

    if (review == null) {
      final destinations = sources.where(
        (source) => _canImport(
          source,
          journalMessage: _unassignedImport?.preview.isJournalMessage,
        ),
      );
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (operationError != null ||
              widget.sourceId != null ||
              _unassignedImport != null)
            importRows([
              if (operationError != null) importInformation(operationError!),
              if (widget.sourceId != null || _unassignedImport != null)
                importInformation(l10n.davPermissionChanged),
            ]),
          importDestination('', destinations, (id) {
            if (!busy && id.isNotEmpty) runOperation(() => _loadImport(id));
          }),
          importRows([
            journalAction(ui, l10n.close, busy ? null : widget.onClose),
          ]),
        ],
      );
    }
    if (widget.sourceId != null &&
        review.destinationId != widget.sourceId &&
        !_reviewingImport) {
      final destination = sources
          .where((source) => source.id == review.destinationId)
          .firstOrNull;
      final rows = [
        journalAction(
          ui,
          l10n.journalResumeImport,
          () => setState(() => _reviewingImport = true),
          icon: JournalActionIcon.open,
          subtitle: destination == null
              ? l10n.scheduleUnavailable
              : sourceName(destination),
        ),
        journalAction(ui, l10n.close, widget.onClose),
      ];
      return importRows(rows);
    }
    final pendingImport = review.preview;
    final destinations = sources
        .where(
          (source) => _canImport(
            source,
            journalMessage: pendingImport.isJournalMessage,
          ),
        )
        .toList();
    final reviewedId = review.destinationId;
    final destination = destinations
        .where((source) => source.id == reviewedId)
        .firstOrNull;
    final remaining = destination == null
        ? null
        : review.remaining(destination.id);
    final canQueue =
        !busy &&
        destination != null &&
        remaining != null &&
        remaining.resources.isNotEmpty &&
        (pendingImport.schedulingMethod == null ||
            pendingImport.isJournalMessage);
    final VoidCallback? queue = canQueue
        ? () => runOperation(
            () => ref.read(_importReviews).queue(review, destination),
          )
        : null;
    final entries =
        remaining?.resources.take(100) ?? const <NativeImportResource>[];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        importDestination(destination?.id ?? '', destinations, (value) {
          if (busy || value.isEmpty || value == reviewedId) return;
          _reviewingImport = true;
          final selected = destinations.singleWhere(
            (source) => source.id == value,
          );
          runOperation(
            () => ref.read(_importReviews).selectDestination(review, selected),
          );
        }),
        if (pendingImport.schedulingMethod != null ||
            (reviewedId != null && destination == null) ||
            operationError != null)
          importRows([
            if (pendingImport.schedulingMethod case final method?)
              importInformation(
                pendingImport.isJournalMessage
                    ? method
                    : l10n.journalOperationFailed,
              ),
            if (reviewedId != null && destination == null)
              importInformation(l10n.davPermissionChanged),
            if (operationError != null) importInformation(operationError!),
          ]),
        if (entries.isNotEmpty || review.results.isNotEmpty)
          importRows([
            for (final entry in entries)
              importInformation(
                IcalDocument.parse(entry.rawIcs).calendarComponents.first
                        .firstProperty('SUMMARY')
                        ?.decodedTextValue ??
                    entry.uid,
              ),
            for (final result in review.results)
              importInformation(result.uid, _importOutcomeLabel(l10n, result)),
          ]),
        importRows([
          importLayout?.actionRow(
                l10n.save,
                queue,
                icon: JournalActionIcon.check,
              ) ??
              ui.button(l10n.save, queue, primary: true),
          journalAction(ui, l10n.close, busy ? null : widget.onClose),
        ]),
        importRows([
          if (widget.files?.exportDraft != null)
            journalAction(
              ui,
              l10n.journalExportRecovery,
              busy
                  ? null
                  : () => runOperation(
                      () => widget.files!.exportDraft!(review.encode()),
                    ),
              icon: JournalActionIcon.export,
            ),
          journalAction(
            ui,
            l10n.discardChangesAction,
            busy
                ? null
                : () => runOperation(() async {
                    await ref.read(_importReviews).discard(review);
                    if (mounted) widget.onClose();
                  }),
            icon: JournalActionIcon.remove,
          ),
        ]),
      ],
    );
  }
}
