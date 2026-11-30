import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../app/app_bootstrap.dart';
import '../../app/busymax_window_close.dart';
import '../../ui/common/flutter_material.dart'
    show PopupMenuButton, PopupMenuItem;
import '../../core/time/stored_temporal_projection.dart';
import '../../dav/dav_errors.dart';
import '../../dav/ical/ical_attachments.dart';
import '../../dav/ical/ical_document.dart';
import '../../dav/ical/ical_recurrence.dart';
import '../../dav/ical/ical_semantics.dart';
import '../../dav/ical/dav_native_import.dart';
import '../../dav/ical/dav_native_export.dart';
import '../../dav/mutation/dav_conflict_repository.dart';
import '../../dav/mutation/dav_mutation_patch.dart';
import '../../dav/mutation/dav_pending_operations.dart';
import '../../dav/storage/dav_collection_capabilities.dart';
import '../../dav/xml/dav_xml.dart';
import '../../db/app_database.dart';
import '../../features/attachments/presentation/dav_attachments_section.dart';
import '../../features/schedule/presentation/schedule_search_result_text.dart';
import '../../schedule/schedule_filters.dart';
import '../../schedule/schedule_range.dart';
import '../../schedule/schedule_search_criteria.dart';
import '../../features/recurrence/domain/recurrence_rule.dart';
import '../../features/recurrence/presentation/recurrence_summary.dart';
import '../../l10n/localized_formatters.dart';
import '../../features/sync/sync_request.dart';
import '../../providers/busy_provider.dart';
import '../../schedule/schedule_commands.dart';
import '../../schedule/schedule_item.dart';
import '../journal_component.dart';
import '../journal_import_review.dart';
import '../journal_repository.dart';

import 'journal_controls.dart';
import 'journal_component_editor.dart';
import 'journal_property_editor.dart';
import 'journal_person_picker.dart';
import 'material_journal_controls.dart' show showMaterialJournalConfirmation;

export 'journal_controls.dart';

final _importOperation = StreamProvider.autoDispose.family<PendingOp?, String>((
  ref,
  id,
) {
  final database = ref.watch(databaseProvider);
  return (database.select(
    database.pendingOps,
  )..where((row) => row.id.equals(id))).watchSingleOrNull();
});

final _journalRepository = Provider(
  (ref) => JournalRepository(ref.watch(databaseProvider)),
);
final _importReviews = Provider(
  (ref) => JournalImportReviewRepository(ref.watch(_journalRepository)),
);
final _importReview = StreamProvider.autoDispose(
  (ref) => ref.watch(_importReviews).watch(),
);
final _journalSources = StreamProvider.autoDispose(
  (ref) => ref.watch(_journalRepository).watchSources(),
);
final _organizerAddresses = StreamProvider.autoDispose
    .family<List<String>, String>(
      (ref, accountId) =>
          ref.watch(_journalRepository).watchOrganizerAddresses(accountId),
    );
final _pending = StreamProvider.autoDispose.family<PendingOp?, String>(
  (ref, id) => ref.watch(_journalRepository).watchPending(id),
);
final _journalConflict = StreamProvider.autoDispose
    .family<DavConflictSnapshot?, String>(
      (ref, id) => ref.watch(_journalRepository).watchConflict(id),
    );

Object _linkIdentity(JournalLinkTarget target) => switch (target) {
  LinkedJournal(:final entry) => (
    'journal',
    entry.accountId,
    entry.collectionId,
    entry.componentId,
  ),
  LinkedEvent(:final event) => (
    'event',
    event.accountId,
    event.calendarSourceId,
    event.id,
  ),
  LinkedTask(:final task) => ('task', task.accountId, task.taskListId, task.id),
  LinkedXml(:final uri) => ('xml', uri),
  UnresolvedJournalLink(:final valueType, :final value) => (valueType, value),
};

String _linkLabel(JournalLinkTarget target, AppLocalizations l10n) =>
    switch (target) {
      LinkedJournal(:final entry) => entry.title ?? l10n.untitledJournal,
      LinkedEvent(:final event) => event.title,
      LinkedTask(:final task) => task.title,
      LinkedXml(:final uri) => uri.toString(),
      UnresolvedJournalLink(:final value) => value,
    };

enum JournalPaneAction {
  open,
  create,
  import,
  createCollection,
  renameCollection,
  removeCollection,
  exportCollection,
}

String journalPaneTitle(AppLocalizations l10n, JournalPaneAction action) =>
    switch (action) {
      JournalPaneAction.open => l10n.journalDetails,
      JournalPaneAction.create => l10n.newJournalEntry,
      JournalPaneAction.import => l10n.importIcsFile,
      JournalPaneAction.createCollection => l10n.newJournalSource,
      JournalPaneAction.renameCollection => l10n.rename,
      JournalPaneAction.removeCollection => l10n.journalDeleteCollection,
      JournalPaneAction.exportCollection => l10n.journalExportCollection,
    };

class JournalPane extends ConsumerStatefulWidget {
  const JournalPane({
    required this.controls,
    this.files,
    this.navigationCoordinator,
    this.openScheduleItem,
    this.onRefresh,
    required this.action,
    this.item,
    this.sourceId,
    this.accountId,
    this.initialDate,
    this.initialOccurrenceScope,
    required this.onClose,
    this.openLinkedJournal,
    this.frameNonEditor,
    super.key,
  });

  final JournalControls controls;
  final JournalFileActions? files;
  final Future<void> Function(SyncScope)? onRefresh;
  final JournalPaneAction action;
  final JournalScheduleItem? item;
  final String? sourceId;
  final String? accountId;
  final DateTime? initialDate;
  final bool? initialOccurrenceScope;
  final VoidCallback onClose;
  final Future<void> Function(BuildContext, JournalScheduleItem)?
  openLinkedJournal;
  final Widget Function(Widget child)? frameNonEditor;
  final BusyMaxWindowCloseCoordinator? navigationCoordinator;
  final Future<void> Function(BuildContext, ScheduleWorkspaceCommand)?
  openScheduleItem;

  @override
  ConsumerState<JournalPane> createState() => _JournalPaneState();
}

class _JournalPaneState extends ConsumerState<JournalPane> {
  String? _error;
  JournalSnapshot? _open;
  JournalOccurrenceDraft? _occurrenceEdit;
  DavCollection? _creationSource;
  String? _creationDraftId;
  List<DavJournalDraft> _newDraftChoices = const [];
  bool _busy = false;
  bool _loadingPane = false;
  JournalImportReview? _unassignedImport;
  bool _reviewingImport = false;
  String? _notice;
  final _recoveryChoices = <String?, int>{};
  final _collectionName = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.action
        case JournalPaneAction.open ||
            JournalPaneAction.create ||
            JournalPaneAction.import ||
            JournalPaneAction.renameCollection) {
      _loadingPane = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadPane(widget.action));
      });
    }
  }

  Future<void> _loadPane(JournalPaneAction action) async {
    await _run(() async {
      final repository = ref.read(_journalRepository);
      switch (action) {
        case JournalPaneAction.open:
          final item = widget.item!;
          if (item.entry case final entry?) {
            final current = await repository.read(entry);
            if (!mounted) return;
            if (widget.initialOccurrenceScope case final future?) {
              final occurrence = item.occurrence;
              if (occurrence != null && current.pendingRecovery == null) {
                final draft = repository.inspectOccurrence(
                  current,
                  current.resolveOccurrence(occurrence),
                  thisAndFuture: future,
                );
                setState(() => _occurrenceEdit = draft);
              }
            }
            setState(() => _open = current);
          }
        case JournalPaneAction.create:
          final sources = await repository.watchSources().first;
          final writable = sources.where(
            (source) =>
                collectionCapabilitiesFromStored(source)
                    .canAttemptCreateJournal,
          );
          final source =
              writable
                  .where((source) => source.id == widget.sourceId)
                  .firstOrNull ??
              writable
                  .where((source) => source.accountId == widget.accountId)
                  .firstOrNull ??
              writable.firstOrNull;
          final drafts = await repository.listNewDrafts();
          final openingCollection = widget.sourceId ?? source?.id;
          final matching = openingCollection == null
              ? drafts
              : drafts
                    .where(
                      (draft) => JournalRepository.matchesNewDraft(
                        draft,
                        openingCollection,
                      ),
                    )
                    .toList();
          if (!mounted) return;
          setState(() {
            _creationSource = source;
            if (matching.length == 1) {
              _creationDraftId = matching.single.id;
            } else if (drafts.isEmpty) {
              _creationDraftId = JournalRepository.newDraftId(source?.id);
            } else {
              _newDraftChoices = drafts;
            }
          });
        case JournalPaneAction.import:
          if (await ref.read(_importReviews).watch().first != null) return;
          if (widget.sourceId case final id?) await _loadImport(id);
        case JournalPaneAction.renameCollection:
          final source = (await repository.watchSources().first)
              .where((source) => source.id == widget.sourceId)
              .firstOrNull;
          if (mounted && source != null) {
            _collectionName.text = source.displayName;
          }
        case JournalPaneAction.createCollection ||
            JournalPaneAction.removeCollection ||
            JournalPaneAction.exportCollection:
          break;
      }
    });
    if (mounted) setState(() => _loadingPane = false);
  }

  bool _canImport(DavCollection source, {bool? journalMessage}) {
    final caps = collectionCapabilitiesFromStored(source);
    return caps.canAttemptCreateJournal ||
        (journalMessage != false && caps.canAttemptUpdateJournal);
  }

  Future<void> _loadImport(String sourceId) async {
    final repository = ref.read(_journalRepository);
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

  @override
  void dispose() {
    _collectionName.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await operation();
    } on DavException catch (error) {
      if (mounted) setState(() => _error = error.safeMessage);
    } on Object {
      if (mounted) {
        setState(
          () => _error = AppLocalizations.of(context).journalOperationFailed,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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

  void _closeEntry() => widget.onClose();

  Future<void> _openReference(
    BuildContext anchorContext,
    DavCollection collection,
    String? originObjectId,
    IcalProperty property,
    JournalLinkTarget reference,
  ) => _run(() async {
    final repository = ref.read(_journalRepository);
    final identity = _linkIdentity(reference);
    final target = (await repository.relatedEntriesFromDraft(
      collection,
      [property],
      originObjectId: originObjectId,
    )).where((item) => _linkIdentity(item) == identity).singleOrNull;
    if (!mounted) return;
    if (target == null) {
      setState(() => _error = AppLocalizations.of(context).scheduleUnavailable);
      return;
    }
    switch (target) {
      case UnresolvedJournalLink():
        setState(
          () => _error = AppLocalizations.of(context).scheduleUnavailable,
        );
      case LinkedJournal(:final entry):
        final next = await repository.read(entry);
        if (!mounted) return;
        if (widget.openLinkedJournal case final open?) {
          final account = await ref
              .read(accountsRepositoryProvider)
              .accountById(entry.accountId);
          if (!mounted || account == null) return;
          await open(
            anchorContext.mounted ? anchorContext : context,
            JournalScheduleItem(
              id: entry.componentId,
              accountId: entry.accountId,
              provider: account.provider,
              sourceId: entry.collectionId,
              sourceName: next.collection.displayName,
              accountDisplayName: account.displayLabel,
              title: next.component.title ?? '',
              start: DateTime.tryParse(entry.startValue ?? '')?.toLocal(),
              allDay: entry.startKind == IcalTemporalKind.date.name,
              searchText: entry.searchText,
              colorHex: next.collection.color,
              entry: entry,
            ),
          );
          return;
        }
        setState(() {
          _open = next;
          _occurrenceEdit = null;
        });
      case LinkedXml(:final uri):
        if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
            mounted) {
          setState(
            () => _error = AppLocalizations.of(context).scheduleUnavailable,
          );
        }
      case LinkedEvent() || LinkedTask():
        final sequence = DateTime.now().microsecondsSinceEpoch;
        final command = switch (target) {
          LinkedEvent(:final event) => ScheduleWorkspaceCommand(
            ScheduleWorkspaceCommandKind.openCalendarEvent,
            sequence,
            date: calendarEventStartAsLocal(event),
            accountId: event.accountId,
            sourceId: event.calendarSourceId,
            itemId: event.id,
          ),
          LinkedTask(:final task) => ScheduleWorkspaceCommand(
            ScheduleWorkspaceCommandKind.openTask,
            sequence,
            accountId: task.accountId,
            sourceId: task.taskListId,
            itemId: task.id,
          ),
          _ => throw StateError('Expected a schedule reference.'),
        };
        if (widget.openScheduleItem case final open?) {
          await open(context, command);
        } else {
          widget.onClose();
          ref.read(scheduleWorkspaceCommandProvider.notifier).state = command;
        }
    }
  });

  @override
  Widget build(BuildContext context) {
    final pane = _buildPane(context);
    return pane is _JournalEditor
        ? pane
        : widget.frameNonEditor?.call(pane) ?? pane;
  }

  Widget _buildPane(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ui = widget.controls;
    final repository = ref.watch(_journalRepository);
    final loadedSources = ref.watch(_journalSources).valueOrNull;
    final sources = loadedSources ?? const <DavCollection>[];
    final filteredSource = sources
        .where((source) => source.id == widget.sourceId)
        .firstOrNull;
    final current = _open;
    final editorSource = current == null
        ? _creationSource
        : sources.where((s) => s.id == current.collection.id).firstOrNull;
    final caps = editorSource == null
        ? null
        : collectionCapabilitiesFromStored(editorSource);
    final pending = current == null
        ? null
        : ref.watch(_pending(current.entry.davObjectId)).valueOrNull;
    final conflictId = pending?.conflictSnapshotId;
    final conflict = conflictId == null
        ? null
        : ref.watch(_journalConflict(conflictId)).valueOrNull;
    final resolution = conflict == null
        ? null
        : ref
              .watch(davConflictsStreamProvider)
              .valueOrNull
              ?.where((item) => item.id == conflict.id)
              .firstOrNull;
    final authoringOffline =
        pending?.operationType == 'dav.create' &&
        pending?.state == 'pending' &&
        pending?.attemptCount == 0;
    final writable = current == null
        ? caps?.canAttemptCreateJournal ?? false
        : (authoringOffline ||
                  editorSource?.journalInventoryComplete == true) &&
              caps?.canAttemptUpdateJournal == true &&
              pending?.state != 'conflict';
    if (_loadingPane && current == null && _creationDraftId == null) {
      return Center(child: Text(l10n.scheduleLoading));
    }
    if (widget.action == JournalPaneAction.open && current == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_error ?? l10n.scheduleUnavailable),
          ui.button(l10n.close, _closeEntry),
        ],
      );
    }

    if (current?.pendingRecovery case final recovery?) {
      final recoveryWritable = recovery.operation.operationType == 'dav.create'
          ? caps?.canAttemptCreateJournal == true
          : caps?.canAttemptUpdateJournal == true;
      if (editorSource?.journalInventoryComplete != true || !recoveryWritable) {
        return Column(
          children: [
            Text(l10n.davPermissionChanged),
            ui.button(l10n.close, _closeEntry),
          ],
        );
      }
      final layout = ui is JournalEditorLayout
          ? ui as JournalEditorLayout
          : null;
      final competing = DavJournalPendingRecovery.competingComponents(
        IcalSemanticDocument.parse(recovery.invalidCandidate),
      ).entries;
      final report = const JsonEncoder.withIndent('  ')
          .convert(recovery.toJson());
      Widget row(
        String label,
        VoidCallback? action, {
        String? subtitle,
        JournalActionIcon? icon,
      }) => _journalAction(ui, label, action, subtitle: subtitle, icon: icon);
      Widget group(List<Widget> rows) =>
          layout?.actionGroup(rows) ?? Column(children: rows);
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          group([
            row(l10n.journalPendingRecovery, null),
            if (!recovery.canReplace) row(l10n.journalRecoveryUncertain, null),
            if (_error case final error?) row(error, null),
          ]),
          for (final duplicates in competing)
            group([
              for (final (index, component) in duplicates.value.indexed)
                row(
                  component.summary ?? l10n.untitledJournal,
                  !_busy && recovery.canReplace && recoveryWritable
                      ? () => setState(
                          () => _recoveryChoices[duplicates.key] = index,
                        )
                      : null,
                  subtitle: component.recurrenceId?.rawValue ?? l10n.noDate,
                  icon: _recoveryChoices[duplicates.key] == index
                      ? JournalActionIcon.check
                      : JournalActionIcon.draft,
                ),
              if (layout != null)
                row(
                  l10n.journalTechnicalDetails,
                  () => layout.openDetails(
                    context,
                    l10n.journalTechnicalDetails,
                    (context) => Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final component in duplicates.value)
                          layout.group([
                            ...journalInformationRows(
                              component.documentComponent.properties,
                              layout,
                            ),
                            ...journalReadOnlyChildren(
                              component.documentComponent,
                              layout,
                            ),
                          ], title: component.summary ?? l10n.untitledJournal),
                      ],
                    ),
                  ),
                  icon: JournalActionIcon.settings,
                ),
            ]),
          group([
            row(
              l10n.registrationCopyAll,
              _busy
                  ? null
                  : () => _run(
                      () => Clipboard.setData(ClipboardData(text: report)),
                    ),
            ),
            if (widget.files?.exportDraft != null)
              row(
                l10n.journalExportRecovery,
                _busy
                    ? null
                    : () => _run(() => widget.files!.exportDraft!(report)),
              ),
            if (recovery.canCheckServer)
              row(
                l10n.journalCheckRecovery,
                _busy
                    ? null
                    : () => _run(() async {
                        final op = recovery.operation;
                        await DavPendingOperationQueue(
                          database: repository.database,
                        ).retryBlockedOperation(
                          accountId: op.accountId,
                          operationId: op.id,
                        );
                        final scope = davCollectionSyncScope(
                          op.accountId,
                          editorSource!.id,
                        );
                        if (widget.onRefresh case final refresh?) {
                          await refresh(scope);
                        } else {
                          final outcome = await ref.read(
                            manualSyncRunnerProvider,
                          )(scope);
                          if (outcome.needsAttention && mounted) {
                            setState(
                              () => _error = l10n.journalOperationFailed,
                            );
                          }
                        }
                        final fresh = await repository.read(current!.entry);
                        if (mounted) setState(() => _open = fresh);
                      }),
              ),
            row(
              l10n.journalReapplyReviewedUpdate,
              !_busy &&
                      recovery.canReplace &&
                      recoveryWritable &&
                      competing.every(
                        (group) => _recoveryChoices.containsKey(group.key),
                      )
                  ? () => _run(() async {
                      final fresh = await repository.read(current!.entry);
                      final reviewed = fresh.pendingRecovery;
                      if (reviewed == null ||
                          reviewed.invalidCandidate !=
                              recovery.invalidCandidate ||
                          reviewed.operation.mutationPatchJson !=
                              recovery.operation.mutationPatchJson ||
                          reviewed.operation.requestJson !=
                              recovery.operation.requestJson ||
                          !reviewed.canReplace) {
                        throw const DavException(
                          kind: DavErrorKind.conflict,
                          code: 'DavJournalRecoveryChanged',
                          safeMessage: 'Reopen this journal to review the current pending update.',
                        );
                      }
                      await repository.repairPendingUpdate(
                        reviewed,
                        _recoveryChoices,
                      );
                      if (mounted) _closeEntry();
                    })
                  : null,
            ),
            row(l10n.close, _busy ? null : _closeEntry),
          ]),
        ],
      );
    }

    if (_creationDraftId == null && _newDraftChoices.isNotEmpty) {
      final layout = ui is JournalEditorLayout
          ? ui as JournalEditorLayout
          : null;
      final labels = {
        for (final source in sources) source.id: source.displayName,
      };
      final rows = [
        for (final draft in _newDraftChoices)
          _journalAction(
            ui,
            _retainedDraftTitle(draft, l10n),
            () => setState(() => _creationDraftId = draft.id),
            icon: JournalActionIcon.draft,
            subtitle: labels[draft.collectionId] ?? l10n.scheduleUnavailable,
          ),
      ];
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          layout?.group(rows, title: l10n.journalRetainedDrafts) ??
              Column(children: rows),
          if (layout != null)
            layout.actionGroup([
              if (_creationSource != null)
                layout.actionRow(
                  l10n.newJournalEntry,
                  _beginAnotherDraft,
                  icon: JournalActionIcon.add,
                ),
              layout.actionRow(l10n.cancel, _closeEntry),
            ])
          else ...[
            if (_creationSource != null)
              ui.button(l10n.newJournalEntry, _beginAnotherDraft),
            ui.button(l10n.cancel, _closeEntry),
          ],
        ],
      );
    }
    if (current != null || _creationDraftId != null) {
      final occurrence = _occurrenceEdit;
      final editing = occurrence?.component ?? current;
      final draftId = current == null
          ? _creationDraftId!
          : occurrence == null
          ? JournalRepository.entryDraftId(current.entry.componentId)
          : JournalRepository.occurrenceDraftId(
              current.entry.componentId,
              editing!.entry.recurrenceIdKey,
              occurrence.thisAndFuture,
            );
      final moveSources =
          current == null ||
              occurrence != null ||
              !writable ||
              caps?.supportsMove != true ||
              caps?.canAttemptDeleteJournal != true ||
              authoringOffline
          ? const <DavCollection>[]
          : sources
                .where(
                  (source) =>
                      source.accountId == current.entry.accountId &&
                      source.id != current.entry.collectionId &&
                      collectionCapabilitiesFromStored(source)
                          .canAttemptCreateJournal,
                )
                .toList();
      return _JournalEditor(
        key: ValueKey(draftId),
        repository: repository,
        draftId: draftId,
        ui: ui,
        navigationCoordinator: widget.navigationCoordinator,
        snapshot: editing,
        initialDate: widget.initialDate,
        destinationSources: current == null
            ? loadedSources ?? [if (_creationSource case final source?) source]
            : const [],
        accountLabels: {
          for (final account
              in ref.watch(accountsStreamProvider).valueOrNull ?? const [])
            account.id: account.selectorLabel,
        },
        openReference: (anchor, source, property, target) => _openReference(
          anchor,
          source,
          editing?.entry.davObjectId,
          property,
          target,
        ),
        source: editorSource,
        writable: writable,
        busy: _busy,
        error: _error,
        conflict: conflict == null || resolution == null
            ? null
            : _JournalConflict(
                snapshot: conflict,
                capabilities: resolution,
                ui: ui,
                busy: _busy,
                resolve: (choice) => _run(() async {
                  await ref
                      .read(davConflictResolutionServiceProvider)
                      .resolve(conflict.id, choice);
                  if (mounted) _closeEntry();
                }),
              ),
        close: _closeEntry,
        occurrences:
            current == null ||
                occurrence != null ||
                !current.component.component.properties.any(
                  (property) => const {
                    'RRULE',
                    'RDATE',
                    'RECURRENCE-ID',
                  }.contains(property.name),
                )
            ? null
            : (day) => repository.occurrencesOn(current, day),
        openOccurrence: current == null || occurrence != null || !writable
            ? null
            : (selected, future) => _run(() async {
                final next = repository.inspectOccurrence(
                  current,
                  selected,
                  thisAndFuture: future,
                );
                if (mounted) setState(() => _occurrenceEdit = next);
              }),
        occurrenceScope: occurrence?.thisAndFuture,
        changeOccurrenceStatus: occurrence == null || !writable
            ? null
            : () => _run(() async {
                if (occurrence.thisAndFuture) {
                  await repository.deleteOccurrenceRange(occurrence);
                } else {
                  await repository.deleteOccurrence(occurrence);
                }
                if (mounted) _closeEntry();
              }),
        cancelRange: occurrence?.thisAndFuture != true || !writable
            ? null
            : () => _run(() async {
                await repository.cancelOccurrenceRange(occurrence!);
                if (mounted) _closeEntry();
              }),
        move: moveSources.isEmpty
            ? null
            : (enabled) => _JournalMoveAction(
                ui: ui,
                enabled: enabled,
                sources: moveSources,
                move: (destination) => _run(() async {
                  await repository.move(current!, destination);
                  if (mounted) _closeEntry();
                }),
              ),
        files: widget.files,
        run: _run,
        export: current == null || widget.files == null
            ? null
            : () => _run(() async {
                final live = await repository.read(current.entry);
                await widget.files!.export(live.effectiveRawIcs);
              }),
        recoverAsNew: current == null || caps?.canAttemptCreateJournal != true
            ? null
            : (content) => _run(() async {
                final source = editorSource!;
                final refresh = await ref.read(manualSyncRunnerProvider)(
                  davCollectionSyncScope(source.accountId, source.id),
                );
                if (refresh.needsAttention) {
                  throw const DavException(
                    kind: DavErrorKind.authorization,
                    code: 'DavJournalRecoveryRefreshRequired',
                    safeMessage: 'Refresh the journal collection to check its permissions before recovering this draft.',
                  );
                }
                final live = await repository.prepareDraftRecovery(
                  source,
                  content,
                );
                if (!mounted) return;
                setState(() {
                  _open = null;
                  _occurrenceEdit = null;
                  _creationSource = live.source;
                  _creationDraftId = live.draftId;
                });
              }),
        save:
            (
              destination,
              persistedDraft,
              title,
              start,
              status,
              descriptions,
              attachments,
              frequency,
              details,
              children,
            ) => _run(() async {
              await repository.database.transaction(() async {
                await repository.checkEditorDraft(draftId, persistedDraft);
                if (current == null) {
                  await repository.create(
                    destination!,
                    title: title,
                    start: start,
                    status: status,
                    descriptions: descriptions,
                    attachments: attachments,
                    frequency: frequency,
                    details: details,
                    children: children,
                  );
                } else {
                  final original = editing!.component;
                  final before = original.component.firstProperty('DTSTART');
                  final operations = [
                    ...journalDetailsOperations(original.component, details),
                    if (IcalDocument.create(
                          components: original.component.components.toList(),
                        ).serialize() !=
                        IcalDocument.create(components: children).serialize())
                      DavPatchOperation.replaceJournalChildren(children),
                    if (title != original.title)
                      DavPatchOperation.setText('SUMMARY', title),
                    if (status != original.status)
                      DavPatchOperation.setRaw(
                        'STATUS',
                        status,
                        preserveParameters: true,
                      ),
                    if (start?.serializeLogicalLine() !=
                        before?.serializeLogicalLine())
                      DavPatchOperation.setRaw(
                        'DTSTART',
                        start?.rawValue,
                        parameters: start?.parameters ?? const [],
                      ),
                    if (!_sameProperties(original.descriptions, descriptions))
                      DavPatchOperation.replaceRepeatedRaw(
                        'DESCRIPTION',
                        descriptions,
                      ),
                    if (!_sameProperties(
                      original.component.propertiesNamed('ATTACH').toList(),
                      attachments,
                    ))
                      DavPatchOperation.replaceRepeatedRaw(
                        'ATTACH',
                        attachments,
                      ),
                  ];
                  if (occurrence == null) {
                    await repository.edit(current, operations);
                  } else {
                    await repository.editOccurrence(occurrence, operations);
                  }
                }
                await repository.discardDraft(draftId);
              });
              if (mounted) {
                _closeEntry();
              }
            }),
        duplicate:
            current != null &&
                occurrence == null &&
                caps?.canAttemptCreateJournal == true &&
                pending?.state != 'conflict'
            ? () => _run(() async {
                await repository.duplicate(current);
                if (mounted) {
                  _closeEntry();
                }
              })
            : null,
        delete:
            current != null &&
                occurrence == null &&
                caps?.canAttemptDeleteJournal == true &&
                pending?.state != 'conflict' &&
                (editorSource?.journalInventoryComplete == true ||
                    authoringOffline)
            ? (draft) => _run(() async {
                await repository.database.transaction(() async {
                  await repository.checkEditorDraft(draftId, draft);
                  await repository.deleteResource(current);
                  await repository.discardDraft(draftId);
                });
                if (mounted) {
                  _closeEntry();
                }
              })
            : null,
      );
    }

    final reviewState = ref.watch(_importReview);
    final review = reviewState.valueOrNull;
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
          (id: source.id, label: _journalSourceName(source)),
      ];
      final row = importLayout?.destination(
        l10n.journalCollection,
        selected,
        choices,
        _busy ? null : change,
      );
      return row == null
          ? ui.choose(l10n.journalCollection, selected, choices, change)
          : importLayout!.group([row]);
    }

    if (widget.action == JournalPaneAction.import && review == null) {
      final destinations = sources.where(
        (source) => _canImport(
          source,
          journalMessage: _unassignedImport?.preview.isJournalMessage,
        ),
      );
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_error != null ||
              widget.sourceId != null ||
              _unassignedImport != null)
            importRows([
              if (_error != null) importInformation(_error!),
              if (widget.sourceId != null || _unassignedImport != null)
                importInformation(l10n.davPermissionChanged),
            ]),
          importDestination('', destinations, (id) {
            if (!_busy && id.isNotEmpty) _run(() => _loadImport(id));
          }),
          importRows([
            _journalAction(ui, l10n.close, _busy ? null : _closeEntry),
          ]),
        ],
      );
    }
    if (widget.action == JournalPaneAction.import &&
        review != null &&
        widget.sourceId != null &&
        review.destinationId != widget.sourceId &&
        !_reviewingImport) {
      final destination = sources
          .where((source) => source.id == review.destinationId)
          .firstOrNull;
      final rows = [
        _journalAction(
          ui,
          l10n.journalResumeImport,
          () => setState(() => _reviewingImport = true),
          icon: JournalActionIcon.open,
          subtitle: destination == null
              ? l10n.scheduleUnavailable
              : _journalSourceName(destination),
        ),
        _journalAction(ui, l10n.close, _closeEntry),
      ];
      return importRows(rows);
    }
    if (widget.action == JournalPaneAction.import && review != null) {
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
          !_busy &&
          destination != null &&
          remaining != null &&
          remaining.resources.isNotEmpty &&
          (pendingImport.schedulingMethod == null ||
              pendingImport.isJournalMessage);
      final VoidCallback? queue = canQueue
          ? () =>
                _run(() => ref.read(_importReviews).queue(review, destination))
          : null;
      final entries =
          remaining?.resources.take(100) ?? const <NativeImportResource>[];
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          importDestination(destination?.id ?? '', destinations, (value) {
            if (_busy || value.isEmpty || value == reviewedId) return;
            _reviewingImport = true;
            final selected = destinations.singleWhere(
              (source) => source.id == value,
            );
            _run(
              () =>
                  ref.read(_importReviews).selectDestination(review, selected),
            );
          }),
          if (pendingImport.schedulingMethod != null ||
              (reviewedId != null && destination == null) ||
              _error != null)
            importRows([
              if (pendingImport.schedulingMethod case final method?)
                importInformation(
                  pendingImport.isJournalMessage
                      ? method
                      : l10n.journalOperationFailed,
                ),
              if (reviewedId != null && destination == null)
                importInformation(l10n.davPermissionChanged),
              if (_error != null) importInformation(_error!),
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
                importInformation(
                  result.uid,
                  _importOutcomeLabel(l10n, result),
                ),
            ]),
          importRows([
            importLayout?.actionRow(
                  l10n.save,
                  queue,
                  icon: JournalActionIcon.check,
                ) ??
                ui.button(l10n.save, queue, primary: true),
            _journalAction(ui, l10n.close, _busy ? null : _closeEntry),
          ]),
          importRows([
            if (widget.files?.exportDraft != null)
              _journalAction(
                ui,
                l10n.journalExportRecovery,
                _busy
                    ? null
                    : () => _run(
                        () => widget.files!.exportDraft!(review.encode()),
                      ),
                icon: JournalActionIcon.export,
              ),
            _journalAction(
              ui,
              l10n.discardChangesAction,
              _busy
                  ? null
                  : () => _run(() async {
                      await ref.read(_importReviews).discard(review);
                      if (mounted) _closeEntry();
                    }),
              icon: JournalActionIcon.remove,
            ),
          ]),
        ],
      );
    }
    return _collectionPane(context, widget.action, filteredSource);
  }

  void _beginAnotherDraft() => setState(() {
    _creationDraftId = JournalRepository.newDraftId(_creationSource!.id);
  });

  String _journalSourceName(DavCollection source) {
    final account = ref
        .watch(accountsStreamProvider)
        .valueOrNull
        ?.where((account) => account.id == source.accountId)
        .firstOrNull;
    return account == null
        ? source.displayName
        : '${source.displayName} · ${account.displayLabel}';
  }

  Widget _collectionPane(
    BuildContext context,
    JournalPaneAction action,
    DavCollection? source,
  ) {
    final l10n = AppLocalizations.of(context);
    final ui = widget.controls;
    final accountId = source?.accountId ?? widget.accountId;
    final account = ref
        .watch(accountsStreamProvider)
        .valueOrNull
        ?.where((account) => account.id == accountId)
        .firstOrNull;
    final repository = ref.watch(_journalRepository);
    final collectionAction = switch (action) {
      JournalPaneAction.createCollection => (
        l10n.create,
        () async {
          final result = await ref
              .read(
                davCalendarCollectionMutationServiceForAccountProvider(
                  accountId!,
                ),
              )
              .createJournalCollection(_collectionName.text.trim());
          if (mounted && result.refreshPending) {
            setState(() => _notice = l10n.pendingSync);
          }
        },
      ),
      JournalPaneAction.renameCollection => (
        l10n.save,
        () async {
          final name = _collectionName.text.trim();
          if (name.isEmpty) {
            throw const FormatException('A collection name is required.');
          }
          final changes = {
            const DavPropertyName(davNamespace, 'displayname'): name,
          };
          if (account?.provider == BusyProvider.nextcloud) {
            await ref
                .read(nextcloudCollectionServiceProvider(accountId!))
                .update(source!.id, changes);
          } else {
            await ref
                .read(davCollectionAdministrationProvider(accountId!))
                .update(source!.id, changes);
          }
        },
      ),
      JournalPaneAction.removeCollection => (
        l10n.delete,
        () async {
          if (await repository.hasDrafts(source!.id)) {
            throw DavException(
              kind: DavErrorKind.conflict,
              code: 'DavJournalDraftsRemain',
              safeMessage: l10n.journalCollectionHasDrafts,
            );
          }
          if (account?.provider == BusyProvider.nextcloud) {
            await ref
                .read(nextcloudCollectionServiceProvider(accountId!))
                .remove(source.id);
          } else {
            await ref
                .read(davCollectionAdministrationProvider(accountId!))
                .remove(source.id);
          }
        },
      ),
      JournalPaneAction.exportCollection
          when widget.files?.exportCollection != null =>
        (
          l10n.export,
          () async {
            final exported = await DavNativeExportService(repository.database)
                .collectionForReview(accountId!, source!.id);
            final path = await widget.files!.exportCollection!(
              exported.resources
                  .where((item) => item.componentType == 'VJOURNAL')
                  .toList(),
            );
            if (mounted) {
              setState(
                () => _notice = [
                  if (path != null) l10n.exportedFile(path),
                  if (exported.excludedJournalCount > 0)
                    l10n.journalCollectionExportRecovery,
                ].join('\n'),
              );
            }
          },
        ),
      _ => null,
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (source != null) Text(source.displayName),
        if (action == JournalPaneAction.removeCollection)
          Text(
            account?.provider == BusyProvider.nextcloud && source != null
                ? l10n.deleteCalendarConfirmation(source.displayName)
                : l10n.journalDeleteCollectionConfirmation,
          ),
        if (action == JournalPaneAction.createCollection ||
            action == JournalPaneAction.renameCollection)
          ui.input(l10n.title, controller: _collectionName),
        if (collectionAction == null && _error == null)
          Text(l10n.scheduleUnavailable),
        if (_notice?.isNotEmpty == true)
          Semantics(liveRegion: true, child: Text(_notice!)),
        if (_error != null) Semantics(liveRegion: true, child: Text(_error!)),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: OverflowBar(
            spacing: 8,
            children: [
              ui.button(
                collectionAction == null ? l10n.close : l10n.cancel,
                _busy ? null : _closeEntry,
              ),
              if (collectionAction case (final label, final run))
                ui.button(
                  label,
                  _busy ||
                          accountId == null ||
                          (source == null &&
                              action != JournalPaneAction.createCollection)
                      ? null
                      : () => _run(() async {
                          await run();
                          if (mounted &&
                              _notice == null &&
                              action != JournalPaneAction.exportCollection) {
                            _closeEntry();
                          }
                        }),
                  primary: true,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _JournalConflict extends StatelessWidget {
  const _JournalConflict({
    required this.snapshot,
    required this.capabilities,
    required this.ui,
    required this.busy,
    required this.resolve,
  });

  final DavConflictSnapshot snapshot;
  final DavConflictEntity capabilities;
  final JournalControls ui;
  final bool busy;
  final ValueChanged<DavConflictResolution> resolve;

  List<IcalComponent> _components(String raw) {
    if (raw.isEmpty) return const [];
    try {
      return IcalDocument.parse(raw).calendarComponents
          .where((component) => component.name == 'VJOURNAL')
          .toList(growable: false);
    } on FormatException {
      return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controls = ui;
    final layout = controls is JournalEditorLayout
        ? controls as JournalEditorLayout
        : null;
    Widget information(String label, String value) =>
        layout?.informationRow(label, value) ?? Text(value);
    final rows = [
      for (final (choice, label, allowed) in [
        (
          DavConflictResolution.keepServer,
          l10n.keepServerVersion,
          capabilities.canKeepServer,
        ),
        (
          DavConflictResolution.reapplyLocal,
          l10n.reapplyLocalChange,
          capabilities.canReapplyLocal,
        ),
        (
          DavConflictResolution.duplicateLocal,
          l10n.duplicateLocalItem,
          capabilities.canDuplicate,
        ),
      ])
        _journalAction(
          ui,
          label,
          !busy && allowed ? () => resolve(choice) : null,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (layout == null)
          Text(l10n.conflictBlocked)
        else
          layout.actionGroup([layout.actionRow(l10n.conflictBlocked, null)]),
        for (final (label, raw) in [
          (l10n.pendingLocally, snapshot.localCandidateRawIcs),
          (l10n.keepServerVersion, snapshot.remoteRawIcs),
        ])
          if (_components(raw).isNotEmpty)
            (layout?.group([
                  for (final component in _components(raw))
                    for (final property in component.properties)
                      if (switch (property.name) {
                            'SUMMARY' => l10n.title,
                            'DESCRIPTION' => l10n.description,
                            'DTSTART' || 'RECURRENCE-ID' => l10n.journalDate,
                            'STATUS' => l10n.journalStatus,
                            _ => null,
                          }
                          case final field?)
                        information(field, property.decodedTextValue),
                ], title: label) ??
                Text(label)),
        layout?.actionGroup(rows) ?? Column(children: rows),
      ],
    );
  }
}

typedef _JournalSave = Future<void> Function(
  DavCollection? destination,
  DavJournalDraft? persistedDraft,
  String? title,
  IcalProperty? start,
  String? status,
  List<DavRawPropertyValue> descriptions,
  List<DavRawPropertyValue> attachments,
  JournalFrequency? frequency,
  List<IcalProperty> details,
  List<IcalComponent> children,
);

class _JournalEditor extends ConsumerStatefulWidget {
  const _JournalEditor({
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
  final _JournalSave save;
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
  ConsumerState<_JournalEditor> createState() => _JournalEditorState();
}

class _DescriptionDraft {
  _DescriptionDraft([this.original])
    : text = TextEditingController(text: original?.decodedTextValue),
      language = TextEditingController(
        text: original?.parameterValue('LANGUAGE'),
      ),
      alternate = TextEditingController(
        text: original?.parameterValue('ALTREP'),
      );
  final IcalProperty? original;
  final TextEditingController text;
  final TextEditingController language;
  final TextEditingController alternate;

  bool get derived => isDerivedJournalProperty(original);

  DavRawPropertyValue toRaw() {
    final parameters = [...?original?.parameters];
    for (final (name, value) in [
      ('LANGUAGE', language.text),
      ('ALTREP', alternate.text),
    ]) {
      if (value == (original?.parameterValue(name) ?? '')) continue;
      parameters.removeWhere((p) => p.name == name);
      if (value.isNotEmpty) {
        parameters.add(
          IcalParameter(
            name: name,
            values: [value],
            wasQuoted: name == 'ALTREP',
          ),
        );
      }
    }
    return DavRawPropertyValue(
      value: text.text == original?.decodedTextValue
          ? original!.rawValue
          : encodeIcalText(text.text),
      parameters: parameters,
      group: original?.group,
    );
  }

  void dispose() {
    text.dispose();
    language.dispose();
    alternate.dispose();
  }
}

class _JournalEditorState extends ConsumerState<_JournalEditor> {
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
  bool _selectingParticipant = false;
  JournalPropertyDraft? _editingAttendee;
  JournalChildDraft? _editingParticipant;
  final _descriptionSettings = <_DescriptionDraft>{};
  late final _descriptions = [
    for (final property
        in widget.snapshot?.component.descriptions ?? const <IcalProperty>[])
      _DescriptionDraft(property),
  ];
  _DescriptionDraft _emptyDescription = _DescriptionDraft();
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
  bool _hasDraft = false;
  DavJournalDraft? _persistedDraft;
  bool _staleDraft = false;
  bool _draftFailed = false;
  bool _draftLoadFailed = false;
  bool _draftListenersAttached = false;
  bool _draftLeaving = false;
  bool _confirmingClose = false;
  String? _unreadableDraft;
  late String? _draftBaselineRawIcs = widget.snapshot?.effectiveRawIcs;
  bool _saving = false;
  Future<void> _draftWrite = Future.value();
  ({String? collectionId, String content})? _lastDraft;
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
    unawaited(_loadDraft());
  }

  Future<void> _loadDraft() async {
    if (mounted && !_loadingDraft) setState(() => _loadingDraft = true);
    try {
      final draft = await widget.repository.readDraft(widget.draftId);
      if (!mounted) return;
      if (draft != null) {
        _hasDraft = true;
        _persistedDraft = draft;
        _staleDraft = draft.baselineDigest != _baselineDigest;
        if (widget.snapshot == null) _destinationId = draft.collectionId;
        try {
          _restoreDraft(draft.contentJson);
        } on Object {
          _unreadableDraft = draft.contentJson;
        }
      }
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
    _lastDraft = (collectionId: _draftCollectionId, content: _draftContent());
    setState(() => _loadingDraft = false);
  }

  void _restoreDraft(String saved) {
    final data = (jsonDecode(saved) as Map).cast<String, Object?>();
    final version = data['version'];
    if (version != null && version != 2) {
      throw const FormatException('Unrecognized journal draft version.');
    }
    final title = data['title'] as String;
    final date = data['date'] as String;
    final zone = data['zone'] as String;
    final mode = data['mode'] as String;
    final status = data['status'] as String;
    final frequency = data['frequency'] as String;
    final baseline = data['baselineRawIcs'] as String?;
    final descriptions = <_DescriptionDraft>[];
    final attachments = <IcalProperty>[];
    final details = <JournalPropertyDraft>[];
    final children = <JournalChildDraft>[];
    try {
      for (final property in _draftProperties(data, 'DESCRIPTION')) {
        descriptions.add(_DescriptionDraft(property));
      }
      attachments.addAll(_draftProperties(data, 'ATTACH'));
      if (data['details'] case final List entries) {
        for (final item in entries.cast<Map>()) {
          final name = item['name'] as String;
          if (!journalDetailsFields.contains(name)) {
            throw const FormatException('Unrecognized journal draft field.');
          }
          final field = item.cast<String, Object?>();
          details.add(
            version == 2
                ? JournalPropertyDraft.fromDraftJson(field, _persistDraft)
                : JournalPropertyDraft(
                    name,
                    _persistDraft,
                    journalDraftPropertyFromJson(name, field),
                  ),
          );
        }
      }
      if (data['children'] case final List entries) {
        for (final item in entries.cast<Map>()) {
          final child = item.cast<String, Object?>();
          children.add(
            version == 2
                ? JournalChildDraft.fromDraftJson(child, _persistDraft)
                : JournalChildDraft(
                    journalChildDraftFromJson(child),
                    _persistDraft,
                  ),
          );
        }
      }
    } on Object {
      for (final description in descriptions) {
        description.dispose();
      }
      for (final detail in details) {
        detail.dispose();
      }
      for (final child in children) {
        child.dispose();
      }
      rethrow;
    }
    if (!details.any((field) => field.name == 'URL')) {
      details.add(JournalPropertyDraft('URL', _persistDraft));
    }
    if (data['pendingAttachmentLink'] case final Map pending) {
      _pendingAttachmentLink = (
        index: pending['index'] as int?,
        text: pending['text'] as String,
      );
    }
    _title.text = title;
    _date.text = date;
    _zone.text = zone;
    _mode = mode;
    _status = status;
    _frequency = frequency;
    _draftBaselineRawIcs =
        baseline ?? (_staleDraft ? null : widget.snapshot?.effectiveRawIcs);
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
      ..addAll(descriptions);
    if (_draftListenersAttached) {
      for (final description in _descriptions) {
        _listenDescription(description);
      }
    }
    _attachments
      ..clear()
      ..addAll(attachments);
    _details
      ..clear()
      ..addAll(details);
    _children
      ..clear()
      ..addAll(children);
  }

  Iterable<IcalProperty> _draftProperties(
    Map<String, Object?> data,
    String name,
  ) => (data[name] as List).map(
    (item) => journalDraftPropertyFromJson(
      name,
      (item as Map).cast<String, Object?>(),
    ),
  );

  void _listenDescription(_DescriptionDraft draft) {
    for (final controller in [draft.text, draft.language, draft.alternate]) {
      controller.addListener(_persistDraft);
    }
  }

  String _draftContent() => jsonEncode({
    'version': 2,
    'baselineRawIcs': _draftBaselineRawIcs,
    'title': _title.text,
    'date': _date.text,
    'zone': _zone.text,
    'mode': _mode,
    'status': _status,
    'frequency': _frequency,
    'details': [for (final field in _details) field.toDraftJson()],
    if (_pendingAttachmentLink case final pending?)
      'pendingAttachmentLink': {'index': pending.index, 'text': pending.text},
    'children': [for (final child in _children) child.toDraftJson()],
    'DESCRIPTION': [for (final draft in _descriptions) draft.toRaw().toJson()],
    'ATTACH': [
      for (final property in _attachments) journalDraftPropertyToJson(property),
    ],
  });

  String? get _draftCollectionId =>
      widget.snapshot?.collection.id ?? _destinationId;

  void _persistDraft({bool retry = false}) {
    if (_loadingDraft ||
        _saving ||
        _staleDraft ||
        _draftLoadFailed ||
        _unreadableDraft != null) {
      return;
    }
    final collectionId = _draftCollectionId;
    final draft = (collectionId: collectionId, content: _draftContent());
    if (!retry && draft == _lastDraft) return;
    _lastDraft = draft;
    if (!_hasDraft) setState(() => _hasDraft = true);
    if (collectionId == null) {
      if (!_draftFailed) setState(() => _draftFailed = true);
      return;
    }
    final repository = widget.repository;
    final id = widget.draftId;
    final digest = _baselineDigest;
    _draftWrite = _draftWrite.then((_) async {
      try {
        _persistedDraft = await repository.writeEditorDraft(
          id: id,
          collectionId: collectionId,
          baselineDigest: digest,
          contentJson: draft.content,
          previous: _persistedDraft,
        );
        if (mounted && _lastDraft == draft && _draftFailed) {
          setState(() => _draftFailed = false);
        }
      } on Object {
        if (mounted) setState(() => _draftFailed = true);
      }
    });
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
      Future<void> pending;
      do {
        pending = _draftWrite;
        await pending;
      } while (!identical(pending, _draftWrite));
      return !_draftFailed;
    } finally {
      if (mounted) setState(() => _draftLeaving = false);
    }
  }

  Future<void> _requestClose() async {
    if (_saving || widget.busy || _draftLeaving || _confirmingClose) return;
    if (!_hasDraft || _draftLoadFailed) {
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
      await _draftWrite;
      if (!mounted || !_writable) return;
      final oldTitle = widget.snapshot?.component.title;
      await widget.save(
        _destination,
        _persistedDraft,
        _title.text.isEmpty && oldTitle != '' ? null : _title.text,
        _start(),
        _status.isEmpty ? null : _status,
        _descriptions.map((draft) => draft.toRaw()).toList(),
        [
          for (final property in _attachments)
            DavRawPropertyValue(
              value: property.rawValue,
              parameters: property.parameters,
              group: property.group,
            ),
        ],
        _mode.isEmpty || _frequency.isEmpty
            ? null
            : JournalFrequency.values.byName(_frequency),
        [
          for (final field in _details)
            if (field.name != 'URL' || field.value.text.trim().isNotEmpty)
              if (field.name != 'URL' ||
                  field.value.text == field.original?.rawValue)
                field.toProperty(validate: true)
              else
                (field.toProperty(validate: true)
                  ..rawValue = field.value.text.trim()),
        ],
        _children.map((child) => child.toComponent(validate: true)).toList(),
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
      await _draftWrite;
      await widget.repository.database.transaction(() async {
        if (await widget.repository.readDraft(widget.draftId) ==
            _persistedDraft) {
          await widget.repository.discardDraft(widget.draftId);
        }
      });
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

  void _retainPrimaryDescription(_DescriptionDraft draft) {
    if (!identical(draft, _emptyDescription)) return;
    _descriptions.add(draft);
    _emptyDescription = _DescriptionDraft();
    _listenDescription(draft);
  }

  Widget _descriptionField(
    AppLocalizations l10n,
    JournalEditorLayout? layout,
    _DescriptionDraft draft,
  ) {
    if (draft.derived) {
      final text = draft.original!.decodedTextValue;
      return layout?.informationRow(l10n.description, text) ??
          _journalAction(widget.ui, l10n.description, null, subtitle: text);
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
        : ref.watch(_organizerAddresses(source.accountId)).valueOrNull ??
              const [];
    final organizerAddress = organizer?.value.text;
    final canSelect = canEdit && source != null;
    final canChangeOrganizer =
        canSelect &&
        identities.isNotEmpty &&
        !isDerivedJournalProperty(organizer?.original) &&
        (organizerAddress == null ||
            identities.any(
              (address) =>
                  sameJournalOrganizerAddress(address, organizerAddress),
            ));
    String? email(String? value) {
      final uri = Uri.tryParse(value ?? '');
      return uri?.scheme == 'mailto' ? uri!.path : null;
    }

    String? label(String? value) => email(value) ?? value;
    JournalPropertyDraft? field(JournalChildDraft child, String name) =>
        child.fields.where((field) => field.name == name).firstOrNull;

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

    void openParticipant({
      JournalPropertyDraft? attendee,
      JournalChildDraft? participant,
    }) => setState(() {
      _selectingParticipant = true;
      _editingAttendee = attendee;
      _editingParticipant = participant;
    });

    void closeParticipant() {
      _selectingParticipant = false;
      _editingAttendee = null;
      _editingParticipant = null;
    }

    void setField(JournalChildDraft child, String name, String value) {
      final property = field(child, name);
      if (property == null) {
        child.fields.add(
          JournalPropertyDraft(name, _persistDraft)..value.text = value,
        );
      } else {
        property.value.text = value;
      }
    }

    void selectParticipant(String address, String? displayName) =>
        _changeDraft(() {
          final attendee = _editingAttendee;
          final participant = _editingParticipant;
          closeParticipant();
          final uri = Uri(scheme: 'mailto', path: address).toString();
          final name = displayName?.trim();
          if (attendee != null) {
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
            return;
          }
          final selected =
              participant ??
              JournalChildDraft.create('PARTICIPANT', _persistDraft);
          if (participant == null) {
            setField(selected, 'PARTICIPANT-TYPE', 'ACTIVE');
            _children.add(selected);
          }
          setField(selected, 'CALENDAR-ADDRESS', uri);
          if (name != null && name.isNotEmpty) {
            setField(selected, 'SUMMARY', encodeIcalText(name));
          }
        });

    Widget participantGroup(List<Widget> picker) => layout.actionGroup([
      for (final attendee in attendees)
        layout.actionRow(
          attendee.toProperty().parameterValue('CN') ??
              label(attendee.value.text) ??
              l10n.scheduleUnavailable,
          canSelect &&
                  picker.isEmpty &&
                  !isDerivedJournalProperty(attendee.original)
              ? () => openParticipant(attendee: attendee)
              : null,
          icon: JournalActionIcon.person,
          edit:
              canSelect &&
                  picker.isEmpty &&
                  !isDerivedJournalProperty(attendee.original)
              ? (
                  label: l10n.journalEditParticipant,
                  run: () => openParticipant(attendee: attendee),
                )
              : null,
          remove: !canEdit || isDerivedJournalProperty(attendee.original)
              ? null
              : (
                  label: l10n.removeAction,
                  run: () => _changeDraft(() {
                    if (identical(attendee, _editingAttendee)) {
                      closeParticipant();
                    }
                    _removeProperty(attendee);
                  }),
                ),
        ),
      for (final participant in participants)
        layout.actionRow(
          field(participant, 'SUMMARY')?.toProperty().decodedTextValue ??
              label(field(participant, 'CALENDAR-ADDRESS')?.value.text) ??
              participant.original.firstProperty('UID')?.rawValue ??
              l10n.scheduleUnavailable,
          canSelect && picker.isEmpty && !participant.containsDerived
              ? () => openParticipant(participant: participant)
              : null,
          icon: JournalActionIcon.person,
          edit: canSelect && picker.isEmpty && !participant.containsDerived
              ? (
                  label: l10n.journalEditParticipant,
                  run: () => openParticipant(participant: participant),
                )
              : null,
          remove: !canEdit || participant.containsDerived
              ? null
              : (
                  label: l10n.removeAction,
                  run: () => _changeDraft(() {
                    if (identical(participant, _editingParticipant)) {
                      closeParticipant();
                    }
                    _children.remove(participant);
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => participant.dispose(),
                    );
                  }),
                ),
        ),
      if (canSelect && picker.isEmpty)
        layout.actionRow(
          l10n.journalAddParticipant,
          openParticipant,
          icon: JournalActionIcon.add,
        ),
      ...picker,
    ], title: l10n.journalParticipants);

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
      if (_selectingParticipant && canSelect)
        JournalPersonPicker(
          key: ObjectKey(_editingAttendee ?? _editingParticipant ?? source),
          accountId: source.accountId,
          initialEmail: email(
            _editingAttendee?.value.text ??
                (_editingParticipant == null
                    ? null
                    : field(
                        _editingParticipant!,
                        'CALENDAR-ADDRESS',
                      )?.value.text),
          ),
          existingEmails: [
            for (final attendee in attendees)
              if (!identical(attendee, _editingAttendee))
                if (email(attendee.value.text) case final address?) address,
            for (final participant in participants)
              if (!identical(participant, _editingParticipant))
                if (email(field(participant, 'CALENDAR-ADDRESS')?.value.text)
                    case final address?)
                  address,
          ],
          onCancel: () => setState(closeParticipant),
          layout: layout,
          group: participantGroup,
          onSelected: selectParticipant,
        )
      else if (attendees.isNotEmpty || participants.isNotEmpty || canSelect)
        participantGroup(const []),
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
      (context) => _JournalRelationshipPicker(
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
            return _JournalRelationshipRow(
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
    return _journalAction(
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
        _journalAction(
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
              _journalAction(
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
    if (_hasDraft &&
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
        _hasDraft && (_staleDraft || _unreadableDraft != null || !_writable);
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
    final draftNeedsRecovery = _draftFailed || _draftLoadFailed || recovering;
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
    }) => _journalAction(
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
    List<Widget> descriptionRows(_DescriptionDraft draft, int index) {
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
            final draft = _DescriptionDraft();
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
                  if (_draftFailed ||
                      _draftLoadFailed ||
                      _unreadableDraft != null)
                    Semantics(
                      liveRegion: true,
                      child: message(l10n.journalDraftWriteFailed),
                    ),
                  if (_draftFailed || _draftLoadFailed)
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
                ] else if (_hasDraft || snapshot != null)
                  group([
                    info(l10n.journalDate, _displayDate(l10n)),
                    if (_hasDraft)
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
                      locked || _draftFailed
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
                  if (widget.move case final move?) move(!_hasDraft),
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
                if (recovering || _draftFailed)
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
                                    if (_hasDraft)
                                      l10n.journalDiscardConfirmation,
                                  ].join('\n\n'),
                                  () => unawaited(delete(_persistedDraft)),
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
                      (locked || _hasDraft)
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
                      (locked || _hasDraft)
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

class _JournalMoveAction extends StatelessWidget {
  const _JournalMoveAction({
    required this.ui,
    required this.sources,
    required this.move,
    required this.enabled,
  });

  final JournalControls ui;
  final List<DavCollection> sources;
  final ValueChanged<DavCollection> move;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controls = ui;
    if (controls is! JournalEditorLayout) return const SizedBox.shrink();
    final layout = controls as JournalEditorLayout;
    return layout.actionRow(
      l10n.journalMove,
      !enabled
          ? null
          : () async {
              String selection = '';
              DavCollection? destination;
              await layout.openDetails(
                context,
                l10n.journalMove,
                (context) => StatefulBuilder(
                  builder: (context, setDetailsState) => layout.group([
                    controls.choose(l10n.journalCollection, selection, [
                      (id: '', label: l10n.journalStatusUnspecified),
                      for (final source in sources)
                        (id: source.id, label: source.displayName),
                    ], (id) => setDetailsState(() => selection = id)),
                    layout.actionRow(
                      l10n.journalMove,
                      selection.isEmpty
                          ? null
                          : () {
                              destination = sources.singleWhere(
                                (source) => source.id == selection,
                              );
                              Navigator.of(context).pop();
                            },
                      icon: JournalActionIcon.move,
                    ),
                  ]),
                ),
              );
              if (context.mounted && destination != null) move(destination!);
            },
      icon: JournalActionIcon.move,
    );
  }
}

Widget _journalAction(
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

String _retainedDraftTitle(DavJournalDraft draft, AppLocalizations l10n) {
  try {
    final data = jsonDecode(draft.contentJson);
    if (data is Map &&
        data['title'] is String &&
        (data['title'] as String).isNotEmpty) {
      return data['title'] as String;
    }
  } on FormatException {
    // The editor can export an unreadable draft for recovery.
  }
  return l10n.untitledJournal;
}

bool _sameProperties(
  List<IcalProperty> current,
  List<DavRawPropertyValue> values,
) {
  if (current.length != values.length) return false;
  for (var index = 0; index < current.length; index++) {
    final value = values[index];
    final before = current[index];
    final after = IcalProperty(
      group: value.group,
      name: before.name,
      parameters: value.parameters,
      rawValue: value.value,
      originalPhysicalLines: const [],
    );
    if (before.serializeLogicalLine() != after.serializeLogicalLine()) {
      return false;
    }
  }
  return true;
}

class _JournalRelationshipRow extends ConsumerStatefulWidget {
  const _JournalRelationshipRow({
    required this.layout,
    required this.repository,
    required this.source,
    required this.property,
    required this.originObjectId,
    required this.open,
    required this.change,
    required this.remove,
  });

  final JournalEditorLayout layout;
  final JournalRepository repository;
  final DavCollection? source;
  final IcalProperty property;
  final String? originObjectId;
  final ValueChanged<JournalLinkTarget>? open;
  final VoidCallback? change;
  final VoidCallback? remove;

  @override
  ConsumerState<_JournalRelationshipRow> createState() =>
      _JournalRelationshipRowState();
}

class _JournalRelationshipRowState
    extends ConsumerState<_JournalRelationshipRow> {
  Object? _lookupKey;
  Future<List<JournalLinkTarget>>? _target;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final source = widget.source;
    final revision = ref.watch(scheduleDataRevisionProvider);
    final reference = (
      source?.accountId,
      source?.id,
      widget.originObjectId,
      widget.property.serializeLogicalLine(),
    );
    final key = (reference, revision);
    if (key != _lookupKey) {
      _lookupKey = key;
      _target = source == null
          ? null
          : widget.repository.relatedEntriesFromDraft(source, [
              widget.property,
            ], originObjectId: widget.originObjectId);
    }
    return FutureBuilder<List<JournalLinkTarget>>(
      key: ValueKey(reference),
      future: _target,
      builder: (context, snapshot) {
        final target = snapshot.data?.singleOrNull;
        final resolved = target != null && target is! UnresolvedJournalLink;
        // Opening a resolved target is the primary action. Unresolved
        // references can still be retargeted or removed.
        return widget.layout.actionRow(
          target == null ? widget.property.rawValue : _linkLabel(target, l10n),
          resolved && widget.open != null
              ? () => widget.open!(target)
              : widget.change,
          subtitle: resolved ? null : l10n.scheduleUnavailable,
          icon: JournalActionIcon.link,
          edit: resolved && widget.change != null
              ? (label: l10n.journalChangeRelatedItem, run: widget.change!)
              : null,
          remove: widget.remove == null
              ? null
              : (label: l10n.removeAction, run: widget.remove!),
        );
      },
    );
  }
}

class _JournalRelationshipPicker extends ConsumerStatefulWidget {
  const _JournalRelationshipPicker({
    required this.ui,
    required this.layout,
    required this.repository,
    required this.source,
    required this.originObjectId,
    required this.existing,
    required this.onSelected,
  });

  final JournalControls ui;
  final JournalEditorLayout layout;
  final JournalRepository repository;
  final DavCollection source;
  final String? originObjectId;
  final IcalProperty? existing;
  final ValueChanged<IcalProperty> onSelected;

  @override
  ConsumerState<_JournalRelationshipPicker> createState() =>
      _JournalRelationshipPickerState();
}

class _JournalRelationshipPickerState
    extends ConsumerState<_JournalRelationshipPicker> {
  final _query = TextEditingController();
  Future<List<ScheduleItem>>? _results;
  bool _selecting = false;
  bool _unavailable = false;

  void _search(String query) {
    setState(() {
      _unavailable = false;
      _results = query.trim().isEmpty
          ? null
          : ref
                .read(scheduleRepositoryProvider)
                .listItems(
                  range: ScheduleRange.day(DateTime.now()),
                  filters: ScheduleFilters(
                    accountIds: {widget.source.accountId},
                    query: query,
                    includeJournals: true,
                    ignoreDateRange: true,
                    useTaskDueDate: true,
                    taskCompletion: ScheduleTaskCompletion.all,
                  ),
                );
    });
  }

  Future<void> _select(ScheduleItem item) async {
    if (_selecting) return;
    setState(() {
      _selecting = true;
      _unavailable = false;
    });
    IcalProperty? property;
    try {
      property = await widget.repository.relationshipForItem(
        widget.source,
        item,
        existing: widget.existing,
        originObjectId: widget.originObjectId,
      );
    } on Object {
      property = null;
    } finally {
      if (mounted) {
        setState(() {
          _selecting = false;
          _unavailable = property == null;
        });
      }
    }
    if (property != null && mounted) widget.onSelected(property);
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final criteria = ScheduleSearchCriteria(
      referenceDate: DateTime.now(),
      firstWeekday: DateTime.monday,
      sourceIds: const {},
      taskListKeys: const {},
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.layout.group([
          widget.ui.input(
            l10n.windowsSearch,
            controller: _query,
            onChanged: _search,
          ),
        ]),
        if (_unavailable)
          widget.layout.actionGroup([
            widget.layout.actionRow(l10n.scheduleUnavailable, null),
          ]),
        FutureBuilder<List<ScheduleItem>>(
          future: _results,
          builder: (context, snapshot) {
            if (_results == null) return const SizedBox.shrink();
            if (snapshot.hasError) {
              return widget.layout.actionGroup([
                widget.layout.actionRow(l10n.scheduleUnavailable, null),
              ]);
            }
            final items = snapshot.data;
            if (items == null) return const SizedBox.shrink();
            final results =
                items
                    .where(
                      (item) =>
                          item is! JournalScheduleItem ||
                          item.entry != null &&
                              item.entry!.davObjectId != widget.originObjectId,
                    )
                    .toList()
                  ..sort(compareScheduleSearchResultPresentation);
            return widget.layout.actionGroup([
              if (results.isEmpty)
                widget.layout.actionRow(
                  l10n.scheduleNoSearchResultsDescription,
                  null,
                ),
              for (final item in results)
                widget.layout.actionRow(
                  item.title,
                  _selecting ? null : () => unawaited(_select(item)),
                  icon: JournalActionIcon.link,
                  subtitle: scheduleSearchResultText(
                    context,
                    item,
                    criteria,
                    _query.text,
                  ),
                ),
            ]);
          },
        ),
      ],
    );
  }
}
