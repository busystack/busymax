import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../app/providers/schedule_providers.dart';
import '../../dav/ical/ical_document.dart';
import '../../db/app_database.dart';
import '../../features/schedule/presentation/schedule_search_result_text.dart';
import '../../schedule/schedule_filters.dart';
import '../../schedule/schedule_item.dart';
import '../../schedule/schedule_range.dart';
import '../../schedule/schedule_search_criteria.dart';
import '../journal_repository.dart';
import 'journal_controls.dart';

String _linkLabel(JournalLinkTarget target, AppLocalizations l10n) =>
    switch (target) {
      LinkedJournal(:final entry) => entry.title ?? l10n.untitledJournal,
      LinkedEvent(:final event) => event.title,
      LinkedTask(:final task) => task.title,
      LinkedXml(:final uri) => uri.toString(),
      UnresolvedJournalLink(:final value) => value,
    };

class JournalRelationshipRow extends ConsumerStatefulWidget {
  const JournalRelationshipRow({
    super.key,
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
  ConsumerState<JournalRelationshipRow> createState() =>
      _JournalRelationshipRowState();
}

class _JournalRelationshipRowState
    extends ConsumerState<JournalRelationshipRow> {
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

class JournalRelationshipPicker extends ConsumerStatefulWidget {
  const JournalRelationshipPicker({
    super.key,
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
  ConsumerState<JournalRelationshipPicker> createState() =>
      _JournalRelationshipPickerState();
}

class _JournalRelationshipPickerState
    extends ConsumerState<JournalRelationshipPicker> {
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
