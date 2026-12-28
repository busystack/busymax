import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../app/busymax_window_close.dart';
import '../../app/providers/account_providers.dart';
import '../../app/providers/dav_providers.dart';
import '../../app/providers/sync_providers.dart';
import '../../core/time/stored_temporal_projection.dart';
import '../../dav/dav_errors.dart';
import '../../dav/ical/ical_document.dart';
import '../../dav/ical/ical_semantics.dart';
import '../../dav/mutation/dav_conflict_repository.dart';
import '../../dav/mutation/dav_pending_operations.dart';
import '../../dav/storage/dav_collection_capabilities.dart';
import '../../dav/xml/dav_xml.dart';
import '../../db/app_database.dart';
import '../../features/sync/sync_request.dart';
import '../../providers/busy_provider.dart';
import '../../schedule/schedule_commands.dart';
import '../../schedule/schedule_item.dart';
import '../journal_editor_transactions.dart';
import '../journal_repository.dart';
import 'journal_component_editor.dart';
import 'journal_controls.dart';
import 'journal_editor.dart';
import 'journal_import_pane.dart';
import 'journal_pane_operation.dart';
import 'journal_providers.dart';

export 'journal_controls.dart';

final _pending = StreamProvider.autoDispose.family<PendingOp?, String>(
  (ref, id) => ref.watch(journalRepositoryProvider).watchPending(id),
);
final _journalConflict = StreamProvider.autoDispose
    .family<DavConflictSnapshot?, String>(
      (ref, id) => ref.watch(journalRepositoryProvider).watchConflict(id),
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

class _JournalPaneState extends ConsumerState<JournalPane>
    with JournalPaneOperation {
  JournalSnapshot? _open;
  JournalOccurrenceDraft? _occurrenceEdit;
  DavCollection? _creationSource;
  String? _creationDraftId;
  List<DavJournalDraft> _newDraftChoices = const [];
  bool _loadingPane = false;
  String? _notice;
  final _recoveryChoices = <String?, int>{};
  final _collectionName = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.action
        case JournalPaneAction.open ||
            JournalPaneAction.create ||
            JournalPaneAction.renameCollection) {
      _loadingPane = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadPane(widget.action));
      });
    }
  }

  Future<void> _loadPane(JournalPaneAction action) async {
    await runOperation(() async {
      final repository = ref.read(journalRepositoryProvider);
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
          return;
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

  @override
  void dispose() {
    _collectionName.dispose();
    super.dispose();
  }

  Future<void> _openReference(
    BuildContext anchorContext,
    DavCollection collection,
    String? originObjectId,
    IcalProperty property,
    JournalLinkTarget reference,
  ) => runOperation(() async {
    final repository = ref.read(journalRepositoryProvider);
    final identity = _linkIdentity(reference);
    final target = (await repository.relatedEntriesFromDraft(
      collection,
      [property],
      originObjectId: originObjectId,
    )).where((item) => _linkIdentity(item) == identity).singleOrNull;
    if (!mounted) return;
    if (target == null) {
      setState(
        () => operationError = AppLocalizations.of(context).scheduleUnavailable,
      );
      return;
    }
    switch (target) {
      case UnresolvedJournalLink():
        setState(
          () =>
              operationError = AppLocalizations.of(context).scheduleUnavailable,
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
            () =>
                operationError = AppLocalizations.of(context)
                    .scheduleUnavailable,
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
    return pane is JournalEditor
        ? pane
        : widget.frameNonEditor?.call(pane) ?? pane;
  }

  Widget _buildPane(BuildContext context) {
    if (widget.action == JournalPaneAction.import) {
      return JournalImportPane(
        controls: widget.controls,
        files: widget.files,
        sourceId: widget.sourceId,
        onClose: widget.onClose,
      );
    }
    final l10n = AppLocalizations.of(context);
    final ui = widget.controls;
    final repository = ref.watch(journalRepositoryProvider);
    final loadedSources = ref.watch(journalSourcesProvider).valueOrNull;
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
          Text(operationError ?? l10n.scheduleUnavailable),
          ui.button(l10n.close, widget.onClose),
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
            ui.button(l10n.close, widget.onClose),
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
      }) => journalAction(ui, label, action, subtitle: subtitle, icon: icon);
      Widget group(List<Widget> rows) =>
          layout?.actionGroup(rows) ?? Column(children: rows);
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          group([
            row(l10n.journalPendingRecovery, null),
            if (!recovery.canReplace) row(l10n.journalRecoveryUncertain, null),
            if (operationError case final error?) row(error, null),
          ]),
          for (final duplicates in competing)
            group([
              for (final (index, component) in duplicates.value.indexed)
                row(
                  component.summary ?? l10n.untitledJournal,
                  !busy && recovery.canReplace && recoveryWritable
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
              busy
                  ? null
                  : () => runOperation(
                      () => Clipboard.setData(ClipboardData(text: report)),
                    ),
            ),
            if (widget.files?.exportDraft != null)
              row(
                l10n.journalExportRecovery,
                busy
                    ? null
                    : () => runOperation(
                        () => widget.files!.exportDraft!(report),
                      ),
              ),
            if (recovery.canCheckServer)
              row(
                l10n.journalCheckRecovery,
                busy
                    ? null
                    : () => runOperation(() async {
                        final op = recovery.operation;
                        await repository.retryOperation(op);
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
                              () =>
                                  operationError = l10n.journalOperationFailed,
                            );
                          }
                        }
                        final fresh = await repository.read(current!.entry);
                        if (mounted) setState(() => _open = fresh);
                      }),
              ),
            row(
              l10n.journalReapplyReviewedUpdate,
              !busy &&
                      recovery.canReplace &&
                      recoveryWritable &&
                      competing.every(
                        (group) => _recoveryChoices.containsKey(group.key),
                      )
                  ? () => runOperation(() async {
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
                      if (mounted) widget.onClose();
                    })
                  : null,
            ),
            row(l10n.close, busy ? null : widget.onClose),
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
          journalAction(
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
              layout.actionRow(l10n.cancel, widget.onClose),
            ])
          else ...[
            if (_creationSource != null)
              ui.button(l10n.newJournalEntry, _beginAnotherDraft),
            ui.button(l10n.cancel, widget.onClose),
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
      return JournalEditor(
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
        busy: busy,
        error: operationError,
        conflict: conflict == null || resolution == null
            ? null
            : _JournalConflict(
                snapshot: conflict,
                capabilities: resolution,
                ui: ui,
                busy: busy,
                resolve: (choice) => runOperation(() async {
                  await ref
                      .read(davConflictResolutionServiceProvider)
                      .resolve(conflict.id, choice);
                  if (mounted) widget.onClose();
                }),
              ),
        close: widget.onClose,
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
            : (selected, future) => runOperation(() async {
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
            : () => runOperation(() async {
                if (occurrence.thisAndFuture) {
                  await repository.deleteOccurrenceRange(occurrence);
                } else {
                  await repository.deleteOccurrence(occurrence);
                }
                if (mounted) widget.onClose();
              }),
        cancelRange: occurrence?.thisAndFuture != true || !writable
            ? null
            : () => runOperation(() async {
                await repository.cancelOccurrenceRange(occurrence!);
                if (mounted) widget.onClose();
              }),
        move: moveSources.isEmpty
            ? null
            : (enabled) => _JournalMoveAction(
                ui: ui,
                enabled: enabled,
                sources: moveSources,
                move: (destination) => runOperation(() async {
                  await repository.move(current!, destination);
                  if (mounted) widget.onClose();
                }),
              ),
        files: widget.files,
        run: runOperation,
        export: current == null || widget.files == null
            ? null
            : () => runOperation(() async {
                final live = await repository.read(current.entry);
                await widget.files!.export(live.effectiveRawIcs);
              }),
        recoverAsNew: current == null || caps?.canAttemptCreateJournal != true
            ? null
            : (content) => runOperation(() async {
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
        save: (destination, persistedDraft, values) => runOperation(() async {
          await repository.saveFromEditor(
            draftId: draftId,
            previous: persistedDraft,
            values: values,
            destination: destination,
            current: current,
            occurrence: occurrence,
          );
          if (mounted) {
            widget.onClose();
          }
        }),
        duplicate:
            current != null &&
                occurrence == null &&
                caps?.canAttemptCreateJournal == true &&
                pending?.state != 'conflict'
            ? () => runOperation(() async {
                await repository.duplicate(current);
                if (mounted) {
                  widget.onClose();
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
            ? (draft) => runOperation(() async {
                await repository.deleteFromEditor(current, draftId, draft);
                if (mounted) {
                  widget.onClose();
                }
              })
            : null,
      );
    }

    return _collectionPane(context, widget.action, filteredSource);
  }

  void _beginAnotherDraft() => setState(() {
    _creationDraftId = JournalRepository.newDraftId(_creationSource!.id);
  });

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
    final repository = ref.watch(journalRepositoryProvider);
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
            final exported = await ref
                .read(nextcloudNativeExportServiceProvider)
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
        if (collectionAction == null && operationError == null)
          Text(l10n.scheduleUnavailable),
        if (_notice?.isNotEmpty == true)
          Semantics(liveRegion: true, child: Text(_notice!)),
        if (operationError != null)
          Semantics(liveRegion: true, child: Text(operationError!)),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: OverflowBar(
            spacing: 8,
            children: [
              ui.button(
                collectionAction == null ? l10n.close : l10n.cancel,
                busy ? null : widget.onClose,
              ),
              if (collectionAction case (final label, final run))
                ui.button(
                  label,
                  busy ||
                          accountId == null ||
                          (source == null &&
                              action != JournalPaneAction.createCollection)
                      ? null
                      : () => runOperation(() async {
                          await run();
                          if (mounted &&
                              _notice == null &&
                              action != JournalPaneAction.exportCollection) {
                            widget.onClose();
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
        journalAction(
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
