import '../features/notifications/daily_summary_policy.dart';

import 'dart:convert';
import 'dart:async';

import 'package:drift/drift.dart';
import 'package:busymax/src/providers/busy_provider.dart';

import '../core/time/provider_date_time.dart';
import '../features/maps/domain/geographic_point.dart';
import '../calendar_providers/calendar_colors.dart';
import '../calendar_providers/calendar_description.dart';
import '../microsoft_calendar/microsoft_shared_calendar_address.dart';
import '../core/time/stored_temporal_projection.dart';
import '../dav/dav_errors.dart';
import '../dav/ical/ical_recurrence.dart';
import '../dav/ical/ical_semantics.dart';
import '../dav/ical/ical_timezone.dart';
import '../dav/storage/dav_collection_capabilities.dart';
import '../db/app_database.dart';
import '../features/accounts/data/accounts_repository.dart';
import '../features/accounts/domain/account_connection_state.dart';
import '../features/calendar/data/calendar_event_detail.dart';
import '../features/calendar/domain/event_timing_policy.dart';
import '../features/calendar/domain/google_status_event.dart';
import '../features/tasks/domain/task_checklist_item.dart';
import '../features/tasks/domain/google_task_assignment_policy.dart';
import '../features/tasks/domain/task_source_links.dart';
import '../features/tasks/domain/task_occurrence.dart';
import '../journal/journal_component.dart';
import '../journal/journal_repository.dart';
import '../journal/journal_subscription_repository.dart';
import 'schedule_filters.dart';
import 'schedule_item.dart';
import 'event_attachment_link.dart';
import 'schedule_projection.dart';
import 'schedule_range.dart';
import 'schedule_sorting.dart';
import 'schedule_search_match.dart';
export 'schedule_search_match.dart' show matchesScheduleQuery;

class ScheduleRepository {
  ScheduleRepository(
    this._database, {
    Future<void> Function(ScheduleRange range, ScheduleFilters filters)?
    ensureProjectionCoverage,
    Future<bool> Function(ScheduleRange range, ScheduleFilters filters)?
    ensureCloudCoverage,
    DateTime Function()? nowUtc,
  }) : _ensureProjectionCoverage = ensureProjectionCoverage,
       _ensureCloudCoverage = ensureCloudCoverage,
       _nowUtc = nowUtc ?? (() => DateTime.now().toUtc());

  final AppDatabase _database;
  final Future<void> Function(ScheduleRange range, ScheduleFilters filters)?
  _ensureProjectionCoverage;
  final Future<bool> Function(ScheduleRange range, ScheduleFilters filters)?
  _ensureCloudCoverage;
  final DateTime Function() _nowUtc;
  final Map<String, bool> _rangeCoverage = {};
  final Map<String, int> _rangeCoverageGeneration = {};
  final Map<String, Future<void>> _coverageInFlight = {};
  final Map<String, DateTime> _coverageLastAttempt = {};
  final StreamController<void> _coverageChanges =
      StreamController<void>.broadcast();

  bool? cloudCoverageCompleteFor(
    ScheduleRange range, {
    ScheduleFilters filters = const ScheduleFilters(),
  }) => _ensureCloudCoverage == null
      ? true
      : _rangeCoverage[_coverageKey(range, filters)];

  String _coverageKey(ScheduleRange range, ScheduleFilters filters) {
    final accounts = filters.accountIds.toList()..sort();
    final sources = filters.sourceFilterActive
        ? (filters.sourceIds.toList()..sort())
        : <String>[];
    return jsonEncode([
      range.start.toUtc().millisecondsSinceEpoch,
      range.end.toUtc().millisecondsSinceEpoch,
      accounts,
      filters.sourceFilterActive,
      sources,
    ]);
  }

  /// Invalidates presentation queries after committed local or sync writes.
  /// Include joined metadata as well as items: permissions, source names and
  /// account availability can change without an item's identity changing.
  Stream<void> watchChanges() {
    final databaseChanges = _database
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            _database.accounts,
            _database.tasks,
            _database.taskLists,
            _database.calendarEvents,
            _database.calendarSources,
            _database.calendarEventAttendees,
            _database.calendarEventReminders,
            _database.calendarColors,
            _database.davCollections,
            _database.davAccountServices,
            _database.davJournalEntries,
            _database.pendingOps,
            _database.webCalSubscriptions,
            _database.scheduleItemOverrides,
          ]),
        )
        .map((_) {});
    return Stream<void>.multi((controller) {
      final databaseSubscription = databaseChanges.listen(controller.add);
      final draftSubscription = JournalRepository(_database)
          .watchEntryDraftIds()
          .skip(1)
          .listen((_) => controller.add(null), onError: controller.addError);
      final coverageSubscription = _coverageChanges.stream.listen(
        controller.add,
      );
      controller.onCancel = () async {
        await databaseSubscription.cancel();
        await draftSubscription.cancel();
        await coverageSubscription.cancel();
      };
    });
  }

  Future<void> retryCloudCoverage(
    ScheduleRange range,
    ScheduleFilters filters,
  ) => _requestCloudCoverage(range, filters, retry: true);

  Future<void> _requestCloudCoverage(
    ScheduleRange range,
    ScheduleFilters filters, {
    bool retry = false,
  }) async {
    final ensure = _ensureCloudCoverage;
    if (ensure == null) return;
    final key = _coverageKey(range, filters);
    if (_coverageInFlight[key] case final active?) return active;
    final now = _nowUtc();
    final previous = _coverageLastAttempt[key];
    // A failed online request must not suppress reconnect for the entire
    // successful-range freshness window. Bound retries to avoid an offline
    // view triggering a network request on every rebuild.
    final retryInterval = _rangeCoverage[key] == false
        ? const Duration(seconds: 10)
        : const Duration(minutes: 5);
    if (!retry &&
        previous != null &&
        now.difference(previous) < retryInterval) {
      return;
    }
    _coverageLastAttempt[key] = now;
    final generation = (_rangeCoverageGeneration[key] ?? 0) + 1;
    _rangeCoverageGeneration[key] = generation;
    _rangeCoverage.remove(key);
    _coverageChanges.add(null);
    final pending = Future<void>.sync(() async {
      bool complete;
      try {
        complete = await ensure(range, filters);
      } on Object {
        complete = false;
      }
      if (_rangeCoverageGeneration[key] == generation) {
        _rangeCoverage[key] = complete;
        _coverageChanges.add(null);
      }
    });
    _coverageInFlight[key] = pending;
    await pending.whenComplete(() {
      _coverageInFlight.remove(key);
    });
  }

  Future<ScheduleTaskTarget?> findTaskTarget({
    required String accountId,
    required String taskListId,
    required String taskId,
  }) async {
    return watchTaskTarget(
      accountId: accountId,
      taskListId: taskListId,
      taskId: taskId,
    ).first;
  }

  /// Watches one live, visible task identified by its full database key.
  ///
  /// A stream is used for deep links so a route can remain pending while an
  /// initial sync inserts the requested task, without polling or retry loops.
  Stream<ScheduleTaskTarget?> watchTaskTarget({
    required String accountId,
    required String taskListId,
    required String taskId,
  }) =>
      _taskTargetQuery(
        accountId: accountId,
        taskListId: taskListId,
        taskId: taskId,
        requireSelected: true,
      ).watchSingleOrNull().map((row) {
        if (row == null ||
            !isVisibleTaskProjection(row.readTable(_database.tasks))) {
          return null;
        }
        final task = row.readTable(_database.tasks);
        return ScheduleTaskTarget(
          accountId: task.accountId,
          taskListId: task.taskListId,
          taskId: task.id,
        );
      });

  /// Loads the live task behind a validated reminder by its full identity.
  Future<TaskScheduleItem?> findReminderTask({
    required String accountId,
    required String taskListId,
    required String taskId,
  }) async {
    final row = await _taskTargetQuery(
      accountId: accountId,
      taskListId: taskListId,
      taskId: taskId,
      requireSelected: false,
    ).getSingleOrNull();
    if (row == null ||
        !isVisibleTaskProjection(row.readTable(_database.tasks))) {
      return null;
    }
    final account = row.readTable(_database.accounts);
    return _taskItemFromRow(
      row,
      {accountId: BusyProviderCodec.requireStorageValue(account.provider)},
      {accountId: account.displayName},
      {accountId: account.email},
      await _taskHierarchy([row]),
    );
  }

  Selectable<TypedResult> _taskTargetQuery({
    required String accountId,
    required String taskListId,
    required String taskId,
    required bool requireSelected,
  }) {
    final query =
        _database.select(_database.tasks).join([
            innerJoin(
              _database.taskLists,
              _database.taskLists.accountId.equalsExp(
                    _database.tasks.accountId,
                  ) &
                  _database.taskLists.id.equalsExp(_database.tasks.taskListId),
            ),
            innerJoin(
              _database.accounts,
              _database.accounts.id.equalsExp(_database.tasks.accountId),
            ),
            leftOuterJoin(
              _database.davCollections,
              _database.davCollections.id.equalsExp(
                    _database.taskLists.davCollectionId,
                  ) &
                  _database.davCollections.accountId.equalsExp(
                    _database.tasks.accountId,
                  ),
            ),
          ])
          ..where(_database.tasks.accountId.equals(accountId))
          ..where(_database.tasks.taskListId.equals(taskListId))
          ..where(_database.tasks.id.equals(taskId))
          ..where(_database.tasks.pendingDelete.equals(false))
          ..where(_database.tasks.serverMissing.equals(false))
          ..where(
            _database.tasks.deleted.isNull() |
                _database.tasks.deleted.equals(false),
          )
          ..where(
            _database.tasks.hidden.isNull() |
                _database.tasks.hidden.equals(false),
          )
          ..where(_database.taskLists.pendingDelete.equals(false))
          ..where(_database.taskLists.serverMissing.equals(false))
          ..where(
            _database.taskLists.davCollectionId.isNull() |
                (_database.davCollections.deleted.equals(false) &
                    _database.davCollections.serverMissing.equals(false) &
                    (requireSelected
                        ? _database.davCollections.tasksSelected.equals(true)
                        : const Constant(true))),
          )
          ..where(
            _database.accounts.authState.isIn(
              requireSelected
                  ? accountCachedAvailableStates
                  : accountLocalReminderEligibleStates,
            ),
          );
    if (!requireSelected) {
      query
        ..where(_database.taskLists.remindersEnabled.equals(true))
        ..where(
          _database.taskLists.davCollectionId.isNull() |
              _database.davCollections.taskProjectionEnabled.equals(true),
        );
    }
    return query;
  }

  Future<List<ScheduleItem>> listItems({
    required ScheduleRange range,
    ScheduleFilters filters = const ScheduleFilters(),
  }) async {
    if (filters.requiresCalendarCoverage) {
      unawaited(_requestCloudCoverage(range, filters));
      await _ensureProjectionCoverage?.call(range, filters);
    }
    final context = await _accountContext(filters);
    final ignoreDateRange = filters.ignoreDateRange;

    final items = <ScheduleItem>[
      if (filters.includeCalendarEvents && context != null)
        ...await _calendarItems(
          range,
          filters,
          ignoreDateRange,
          context.accountIds,
          context.providers,
          context.accountDisplayNames,
          context.accountEmails,
        ),
      if (filters.includeTasks && context != null)
        ...await _taskItems(
          range,
          filters,
          ignoreDateRange,
          context.accountIds,
          context.providers,
          context.accountDisplayNames,
          context.accountEmails,
        ),
      if (filters.includeJournals)
        ...await _journalItems(range, filters, context),
    ];
    final filtered = items
        .where((item) => matchesScheduleFilters(item, filters, range: range))
        .toList();
    filtered.sort(compareScheduleItems);
    return filtered;
  }

  Future<List<JournalScheduleItem>> _journalItems(
    ScheduleRange range,
    ScheduleFilters filters,
    _ScheduleAccountContext? context,
  ) async {
    if (filters.journalSourceFilterActive && filters.journalSourceIds.isEmpty) {
      return const [];
    }
    bool visibleSource(String source) =>
        !filters.journalSourceFilterActive ||
        filters.journalSourceIds.contains(source);

    final journals = JournalRepository(_database);
    final retainedLocalOwners = filters.ignoreDateRange
        ? await _signedOutJournalOwners(filters.accountIds)
        : const <String, Account>{};
    final retainedAccountIds = retainedLocalOwners.values
        .map((owner) => owner.id)
        .toSet();
    final sources = {
      for (final source in await journals.listSources())
        if (visibleSource(source.id) &&
            (context?.providers.containsKey(source.accountId) == true ||
                retainedAccountIds.contains(source.accountId)))
          source.id: source,
    };
    final byObject = <String, List<DavJournalEntry>>{};
    for (final entry in await journals.listEntries(
      collectionIds: sources.keys.toSet(),
    )) {
      if (context?.providers.containsKey(entry.accountId) == true ||
          retainedLocalOwners.containsKey(entry.davObjectId)) {
        byObject.putIfAbsent(entry.davObjectId, () => []).add(entry);
      }
    }
    final draftIds = await journals.listEntryDraftIds();
    final items = <JournalScheduleItem>[];
    for (final entries in byObject.values) {
      final seed = entries.firstWhere(
        (entry) => entry.recurrenceIdKey == null,
        orElse: () => entries.first,
      );
      final source = sources[seed.collectionId]!;
      final localOwner = retainedLocalOwners[seed.davObjectId];
      final capabilities = collectionCapabilitiesFromStored(source);
      List<_JournalOccurrence> occurrences;
      try {
        final snapshot = await journals.read(seed);
        occurrences = _journalOccurrences(
          snapshot.effectiveRawIcs,
          range,
          filters.ignoreDateRange,
        );
      } on DavException {
        // Keep the projected entry accessible for Diagnostics and recovery.
        occurrences = [
          for (final entry in entries) _JournalOccurrence.fromEntry(entry),
        ];
      }
      for (final occurrence in occurrences) {
        final entry = entries.firstWhere(
          (entry) => entry.recurrenceIdKey == occurrence.componentKey,
          orElse: () => seed,
        );
        items.add(
          JournalScheduleItem(
            id: '${entry.componentId}:${occurrence.identity ?? ''}',
            entry: entry,
            occurrence: occurrence.occurrence,
            accountId: source.accountId,
            provider:
                context?.providers[source.accountId] ??
                BusyProviderCodec.requireStorageValue(localOwner!.provider),
            sourceId: source.id,
            sourceName: source.displayName,
            accountDisplayName:
                context?.accountDisplayNames[source.accountId] ??
                localOwner?.displayName,
            accountEmail:
                context?.accountEmails[source.accountId] ?? localOwner?.email,
            title: occurrence.title,
            searchText: occurrence.searchText,
            start: occurrence.start,
            allDay: occurrence.allDay,
            colorHex: source.color,
            recurring: occurrence.recurring,
            hasEditorDraft:
                draftIds.contains(
                  JournalRepository.entryDraftId(entry.componentId),
                ) ||
                draftIds.contains(
                  JournalRepository.entryDraftId(seed.componentId),
                ) ||
                (occurrence.identity != null &&
                    [false, true].any(
                      (scope) => draftIds.contains(
                        JournalRepository.occurrenceDraftId(
                          seed.componentId,
                          occurrence.identity,
                          scope,
                        ),
                      ),
                    )),
            capabilities: ScheduleItemCapabilities(
              canEdit: capabilities.canAttemptUpdateJournal,
              canDelete: capabilities.canAttemptDeleteJournal,
            ),
          ),
        );
      }
    }

    final subscriptionEntries =
        context?.providers.containsValue(BusyProvider.webCal) == true
        ? await listJournalSubscriptions(
            _database,
            sourceIds: filters.journalSourceFilterActive
                ? filters.journalSourceIds
                : null,
          )
        : const <JournalSubscriptionEntry>[];
    final subscriptions = <(String, String), JournalSubscriptionEntry>{};
    for (final entry in subscriptionEntries) {
      if (!visibleSource(entry.source.id) ||
          context?.providers.containsKey(entry.source.accountId) != true) {
        continue;
      }
      final uid = entry.journal.component.firstProperty('UID')?.rawValue;
      if (uid != null) {
        subscriptions.putIfAbsent((entry.source.id, uid), () => entry);
      }
    }
    for (final MapEntry(key: (sourceId, uid), value: entry)
        in subscriptions.entries) {
      try {
        for (final occurrence in _journalOccurrences(
          entry.resource(),
          range,
          filters.ignoreDateRange,
        )) {
          items.add(
            JournalScheduleItem(
              id: '$sourceId:$uid:${occurrence.identity ?? ''}',
              subscription: occurrence.component == null
                  ? entry
                  : JournalSubscriptionEntry(
                      entry.source,
                      entry.subscription,
                      occurrence.component!,
                    ),
              accountId: entry.source.accountId,
              provider: BusyProvider.webCal,
              sourceId: sourceId,
              sourceName: entry.source.summary,
              accountDisplayName:
                  context?.accountDisplayNames[entry.source.accountId],
              accountEmail: context?.accountEmails[entry.source.accountId],
              title: occurrence.title,
              searchText: occurrence.searchText,
              start: occurrence.start,
              allDay: occurrence.allDay,
              colorHex: entry.source.backgroundColor,
              recurring: occurrence.recurring,
            ),
          );
        }
      } on DavException {
        // Invalid data from one feed must leave other sources visible.
      }
    }
    return items;
  }

  // A signed-out account's local intent still needs a route to recovery.
  // Search can expose those specific pending journal objects.
  Future<Map<String, Account>> _signedOutJournalOwners(
    Set<String> accountIds,
  ) async {
    final accounts = _database.accounts;
    final pending = _database.pendingOps;
    final query =
        _database.select(pending).join([
            innerJoin(accounts, accounts.id.equalsExp(pending.accountId)),
          ])
          ..where(pending.entityType.equals('journal'))
          ..where(pending.davObjectId.isNotNull())
          ..where(
            accounts.authState.equals(
              AccountConnectionState.signedOut.storageValue,
            ),
          );
    if (accountIds.isNotEmpty) query.where(accounts.id.isIn(accountIds));
    return {
      for (final row in await query.get())
        row.read(pending.davObjectId)!: row.readTable(accounts),
    };
  }

  /// Lists every visible task without applying a calendar date window.
  ///
  /// The Tasks workspace is a complete task collection, unlike the Schedule
  /// workspace, whose projections are intentionally bounded by a visible
  /// range. Keeping this query here also ensures every platform observes the
  /// same account, source, completion, search, and hierarchy rules.
  Future<List<TaskScheduleItem>> listAllTasks({
    ScheduleFilters filters = const ScheduleFilters(
      includeCalendarEvents: false,
      taskCompletion: ScheduleTaskCompletion.all,
      showNoDateTasks: true,
    ),
  }) async {
    if (!filters.includeTasks) return const [];
    final context = await _accountContext(filters);
    if (context == null) return const [];

    // The Tasks workspace explicitly requests every local task.
    final items = await _taskItems(
      ScheduleRange.day(DateTime.now()),
      filters,
      true,
      context.accountIds,
      context.providers,
      context.accountDisplayNames,
      context.accountEmails,
    );
    final tasks = items.whereType<TaskScheduleItem>().where((item) {
      return filters.query.trim().isEmpty ||
          matchesScheduleQuery(item, filters.query);
    }).toList()..sort(compareScheduleItems);
    return ScheduleProjection.arrangeHierarchy(tasks);
  }

  Future<ScheduleTaskBucketPage> listOverdueTasks({
    required DateTime before,
    required int limit,
    ScheduleFilters filters = const ScheduleFilters(),
  }) async {
    return _limitedTaskBucket(
      limit: limit,
      filters: filters,
      databaseFilter: _taskDeadlineBefore(ScheduleProjection.day(before)),
      itemFilter: (item) {
        final due = item.due;
        return item.actionable &&
            due != null &&
            ScheduleProjection.day(due)
                .isBefore(ScheduleProjection.day(before));
      },
    );
  }

  Future<ScheduleTaskBucketPage> listNoDateTasks({
    required int limit,
    ScheduleFilters filters = const ScheduleFilters(),
  }) async {
    return _limitedTaskBucket(
      limit: limit,
      filters: filters,
      databaseFilter: _taskNoDate(),
      itemFilter: (item) => item.start == null,
    );
  }

  /// Adds every available ancestor of the tasks already present in [items].
  ///
  /// Agenda task buckets are paginated independently. Without this closure, a
  /// no-date child can be loaded while its overdue parent sits beyond the
  /// current overdue page, leaving one logical task tree split across sections.
  Future<List<ScheduleItem>> includeTaskAncestors(
    List<ScheduleItem> items, {
    ScheduleFilters filters = const ScheduleFilters(),
  }) async {
    final visibleTasks = items.whereType<TaskScheduleItem>().toList();
    if (!filters.includeTasks ||
        visibleTasks.isEmpty ||
        (filters.taskListFilterActive && filters.taskListKeys.isEmpty)) {
      return List<ScheduleItem>.of(items);
    }

    final context = await _accountContext(filters);
    if (context == null) return List<ScheduleItem>.of(items);

    final query =
        _database.select(_database.tasks).join([
            leftOuterJoin(
              _database.taskLists,
              _database.taskLists.accountId.equalsExp(
                    _database.tasks.accountId,
                  ) &
                  _database.taskLists.id.equalsExp(_database.tasks.taskListId),
            ),
            leftOuterJoin(
              _database.davCollections,
              _database.davCollections.id.equalsExp(
                _database.taskLists.davCollectionId,
              ),
            ),
          ])
          ..where(_database.tasks.accountId.isIn(context.accountIds))
          ..where(_database.tasks.pendingDelete.equals(false))
          ..where(_database.tasks.serverMissing.equals(false))
          ..where(
            _database.tasks.deleted.isNull() |
                _database.tasks.deleted.equals(false),
          )
          ..where(
            _database.tasks.hidden.isNull() |
                _database.tasks.hidden.equals(false),
          )
          ..where(
            _database.taskLists.id.isNull() |
                (_database.taskLists.serverMissing.equals(false) &
                    _database.taskLists.pendingDelete.equals(false)),
          )
          ..where(
            _database.taskLists.davCollectionId.isNull() |
                _database.davCollections.tasksSelected.equals(true),
          );
    if (filters.taskListFilterActive) {
      query.where(_taskListFilter(filters.taskListKeys));
    }

    final rows = (await query.get())
        .where((row) => isVisibleTaskProjection(row.readTable(_database.tasks)))
        .toList();
    if (rows.isEmpty) return List<ScheduleItem>.of(items);

    final tasks = <Task>[];
    final rowsById = <String, TypedResult>{};
    for (final row in rows) {
      final task = row.readTable(_database.tasks);
      tasks.add(task);
      rowsById[_taskKey(task.accountId, task.taskListId, task.id)] = row;
    }
    final hierarchy = _TaskHierarchyContext(tasks);
    final tasksById = <String, Task>{
      for (final task in tasks)
        _taskKey(task.accountId, task.taskListId, task.id): task,
    };
    final includedKeys = {
      for (final task in visibleTasks)
        _taskKey(task.accountId, task.sourceId, task.id),
    };
    final ancestorKeys = <String>{};

    for (final visibleTask in visibleTasks) {
      Task? current =
          tasksById[_taskKey(
            visibleTask.accountId,
            visibleTask.sourceId,
            visibleTask.id,
          )];
      final visiting = <String>{};
      while (current != null) {
        final currentKey = _taskKey(
          current.accountId,
          current.taskListId,
          current.id,
        );
        if (!visiting.add(currentKey)) break;
        final parent = hierarchy.parentOf(current);
        if (parent == null || parent.id == current.id) break;
        final parentKey = _taskKey(
          parent.accountId,
          parent.taskListId,
          parent.id,
        );
        if (includedKeys.add(parentKey)) ancestorKeys.add(parentKey);
        current = parent;
      }
    }

    if (ancestorKeys.isEmpty) return List<ScheduleItem>.of(items);
    return [
      ...items,
      for (final key in ancestorKeys)
        if (rowsById[key] case final row?)
          _taskItemFromRow(
            row,
            context.providers,
            context.accountDisplayNames,
            context.accountEmails,
            hierarchy,
          ),
    ];
  }

  Future<List<String>> _accountIds(ScheduleFilters filters) async {
    final query = _database.select(_database.accounts)
      ..where((row) => row.authState.isIn(accountCachedAvailableStates));
    if (filters.accountIds.isNotEmpty) {
      query.where((row) => row.id.isIn(filters.accountIds));
    }
    final accounts = await query.get();
    return accounts.map((account) => account.id).toList();
  }

  Future<_ScheduleAccountContext?> _accountContext(
    ScheduleFilters filters,
  ) async {
    final accountIds = await _accountIds(filters);
    if (accountIds.isEmpty) {
      return null;
    }
    final accounts = await (_database.select(
      _database.accounts,
    )..where((row) => row.id.isIn(accountIds))).get();
    return _ScheduleAccountContext(
      accountIds: accountIds,
      providers: {
        for (final account in accounts)
          account.id: BusyProviderCodec.requireStorageValue(account.provider),
      },
      accountDisplayNames: {
        for (final account in accounts) account.id: account.displayName,
      },
      accountEmails: {
        for (final account in accounts) account.id: account.email,
      },
    );
  }

  Future<List<ScheduleItem>> _calendarItems(
    ScheduleRange range,
    ScheduleFilters filters,
    bool ignoreDateRange,
    List<String> accountIds,
    Map<String, BusyProvider> providers,
    Map<String, String?> accountDisplayNames,
    Map<String, String?> accountEmails,
  ) async {
    if (filters.sourceFilterActive && filters.sourceIds.isEmpty) {
      return const [];
    }
    final query =
        _database.select(_database.calendarEvents).join([
            leftOuterJoin(
              _database.davCollections,
              _database.davCollections.id.equalsExp(
                _database.calendarEvents.davCollectionId,
              ),
            ),
            leftOuterJoin(
              _database.davAccountServices,
              _database.davAccountServices.accountId.equalsExp(
                _database.calendarEvents.accountId,
              ),
            ),
            leftOuterJoin(
              _database.calendarSources,
              _database.calendarSources.id.equalsExp(
                _database.calendarEvents.calendarSourceId,
              ),
            ),
          ])
          ..where(_database.calendarEvents.accountId.isIn(accountIds))
          ..where(_database.calendarEvents.isDeleted.equals(false))
          ..where(_database.calendarEvents.isCancelled.equals(false))
          ..where(
            _database.calendarSources.isDeleted.isNull() |
                _database.calendarSources.isDeleted.equals(false),
          );
    if (filters.sourceFilterActive) {
      query.where(
        _database.calendarEvents.calendarSourceId.isIn(filters.sourceIds),
      );
    }
    final rows = await query.get();
    final items = <ScheduleItem>[];
    for (final row in rows) {
      final event = row.readTable(_database.calendarEvents);
      final source = row.readTableOrNull(_database.calendarSources);
      final start = calendarEventStartAsLocal(event);
      final end = calendarEventEndAsLocal(event);
      final descriptionBody = _eventDescriptionBody(event);
      final provider =
          providers[event.accountId] ??
          BusyProviderCodec.requireStorageValue(event.provider);
      final attendees = _jsonMapListFromString(event.attendeesJson);
      final organizer = _jsonMapFromString(event.organizerJson);
      final conference = _jsonValueFromString(event.conferenceJson);
      final raw = _jsonMapFromString(event.rawJson) ?? const {};
      final sourceRaw = _jsonMapFromString(source?.rawJson) ?? const {};
      final restrictedPrivate =
          provider == BusyProvider.microsoft &&
          source != null &&
          MicrosoftSharedPrimaryCalendarAddress.parse(
                source.providerCalendarId,
              ) !=
              null &&
          (sourceRaw['_busymaxOwnerAccessUnavailable'] == true ||
              (event.visibility?.toLowerCase() == 'private' &&
                  sourceRaw['canViewPrivateItems'] != true));
      final isOrganizer = _eventIsOrganizer(provider, organizer, raw);
      final sourceWritable =
          source != null && !source.readOnly && !source.isDeleted;
      final collection = row.readTableOrNull(_database.davCollections);
      final implicitScheduling = davUsesImplicitScheduling(
        row.readTableOrNull(_database.davAccountServices),
      );
      final usesDavScheduling =
          provider == BusyProvider.nextcloud ||
          (provider == BusyProvider.caldav && implicitScheduling);
      final scheduling =
          _jsonMapFromString(collection?.safeDisplayMetadataJson) ??
          const <String, Object?>{};
      final davCapabilities = collection == null
          ? null
          : collectionCapabilitiesFromStored(collection);
      if (!ignoreDateRange && !_intersects(range, start, end)) {
        continue;
      }
      final detail = CalendarEventDetail.fromRow(event);
      items.add(
        CalendarScheduleItem(
          id: event.id,
          accountId: event.accountId,
          provider: provider,
          sourceId: event.calendarSourceId,
          providerCalendarId: event.providerCalendarId,
          providerEventId: event.providerEventId,
          providerRecurringEventId: detail.recurringMutationSeriesId,
          eventType: restrictedPrivate ? null : event.eventType,
          googleStatusProperties: restrictedPrivate
              ? const {}
              : googleStatusPropertiesFromRaw(event.eventType, raw),
          timingBaseline: EventTimingBaseline.fromDetail(detail),
          title: restrictedPrivate ? '•••' : event.title,
          allDay: event.allDay,
          start: start,
          end: end,
          location: restrictedPrivate ? null : event.location,
          locationPoint: restrictedPrivate
              ? null
              : GeographicPoint.tryParse(
                  latitude: event.locationLatitude,
                  longitude: event.locationLongitude,
                ),
          description: restrictedPrivate ? null : event.description,
          descriptionContentType: restrictedPrivate
              ? null
              : descriptionBody.contentType,
          descriptionHtml: restrictedPrivate ? null : descriptionBody.html,
          attendees: restrictedPrivate ? const [] : attendees,
          implicitScheduling: implicitScheduling,
          organizer: restrictedPrivate ? null : organizer,
          joinMeetingUrl: restrictedPrivate
              ? null
              : _eventJoinMeetingUrl(provider, conference, raw),
          eventLinkUrl: restrictedPrivate
              ? null
              : (event.davCollectionId != null || _isWebUrl(event.webLink)
                    ? event.webLink
                    : null),
          attachmentLinks: restrictedPrivate || event.davCollectionId != null
              ? const []
              : eventAttachmentLinks(detail.attachments),
          attachmentsLoaded:
              !restrictedPrivate &&
              (event.davCollectionId != null || detail.attachments is List),
          attachmentsMayExist:
              !restrictedPrivate &&
              event.davCollectionId == null &&
              (raw['hasAttachments'] == true ||
                  eventAttachmentLinks(detail.attachments).isNotEmpty),
          hasDavResource: event.davCollectionId != null && !restrictedPrivate,
          startTimeZone: event.startTimeZone,
          endTimeZone: event.endTimeZone,
          isOrganizer: isOrganizer,
          isFederated:
              provider == BusyProvider.nextcloud &&
              scheduling['federated'] == true,
          canSendReply:
              usesDavScheduling &&
              !restrictedPrivate &&
              scheduling['canReply'] == true &&
              raw['canRespond'] != false &&
              davCapabilities?.canUpdateEvent == true,
          timingEditable:
              !usesDavScheduling ||
              (provider == BusyProvider.caldav && isOrganizer == null) ||
              attendees.isEmpty ||
              (isOrganizer == true && scheduling['canInvite'] == true) ||
              scheduling['federated'] == true,
          guestsCanModify: provider == BusyProvider.google
              ? raw['guestsCanModify'] == true
              : null,
          locked: provider == BusyProvider.google && raw['locked'] == true,
          currentUserResponse: restrictedPrivate
              ? null
              : _eventCurrentUserResponse(provider, attendees, raw),
          categories: restrictedPrivate
              ? const []
              : _stringListFromJson(event.categoriesJson),
          reminderMinutesBeforeStart: _eventReminderMinutes(
            provider,
            event.remindersJson,
            source: source,
          ),
          colorHex:
              event.colorHex ??
              calendarSourceBackgroundColorHex(
                provider: provider,
                backgroundColor: source?.backgroundColor,
                colorId: source?.colorId,
              ),
          sourceName: source?.summary,
          accountDisplayName: accountDisplayNames[event.accountId],
          accountEmail: accountEmails[event.accountId],
          capabilities: ScheduleItemCapabilities(
            canEdit:
                !restrictedPrivate &&
                (provider.isDav
                    ? davCapabilities?.canAttemptUpdateEvent == true &&
                          source?.isDeleted == false
                    : sourceWritable) &&
                _eventAllowsFullEditing(
                  provider,
                  isOrganizer,
                  raw,
                  attendees.isNotEmpty,
                ),
            canDelete:
                !restrictedPrivate &&
                (provider.isDav
                    ? davCapabilities?.canAttemptDeleteEvent == true &&
                          source?.isDeleted == false
                    : sourceWritable),
          ),
        ),
      );
    }
    return items;
  }

  Future<List<ScheduleItem>> _taskItems(
    ScheduleRange range,
    ScheduleFilters filters,
    bool ignoreDateRange,
    List<String> accountIds,
    Map<String, BusyProvider> providers,
    Map<String, String?> accountDisplayNames,
    Map<String, String?> accountEmails,
  ) async {
    if (filters.taskListFilterActive && filters.taskListKeys.isEmpty) {
      return const [];
    }
    final query =
        _database.select(_database.tasks).join([
            leftOuterJoin(
              _database.taskLists,
              _database.taskLists.accountId.equalsExp(
                    _database.tasks.accountId,
                  ) &
                  _database.taskLists.id.equalsExp(_database.tasks.taskListId),
            ),
            leftOuterJoin(
              _database.davCollections,
              _database.davCollections.id.equalsExp(
                _database.taskLists.davCollectionId,
              ),
            ),
          ])
          ..where(_database.tasks.accountId.isIn(accountIds))
          ..where(_database.tasks.pendingDelete.equals(false))
          ..where(_database.tasks.serverMissing.equals(false))
          ..where(
            _database.tasks.deleted.isNull() |
                _database.tasks.deleted.equals(false),
          )
          ..where(
            _database.tasks.hidden.isNull() |
                _database.tasks.hidden.equals(false),
          )
          ..where(
            _database.taskLists.id.isNull() |
                (_database.taskLists.serverMissing.equals(false) &
                    _database.taskLists.pendingDelete.equals(false)),
          )
          ..where(
            (filters.notificationDeadline != null
                    ? const Constant(true)
                    : _database.taskLists.davCollectionId.isNull()) |
                _database.davCollections.tasksSelected.equals(true),
          );
    if (filters.taskListFilterActive) {
      query.where(_taskListFilter(filters.taskListKeys));
    }
    switch (filters.taskCompletion) {
      case ScheduleTaskCompletion.open:
        query.where(_taskIncomplete());
      case ScheduleTaskCompletion.completed:
        query.where(_database.tasks.status.equals('completed'));
      case ScheduleTaskCompletion.all:
        break;
    }
    if (!ignoreDateRange && !filters.useTaskDueDate) {
      final inRange =
          _taskScheduledInRange(range) |
          _database.tasks.davCollectionId.isNotNull();
      query.where(filters.showNoDateTasks ? inRange | _taskNoDate() : inRange);
    }
    final rows = (await query.get())
        .where((row) => isVisibleTaskProjection(row.readTable(_database.tasks)))
        .toList();
    final notificationKeys = filters.notificationDeadline == null
        ? null
        : {
            for (final task in await notificationTasksDueOn(
              _database,
              filters.notificationDeadline!,
            ))
              '${task.accountId}\u0000${task.taskListId}\u0000${task.id}',
          };
    final hierarchy = await _taskHierarchy(rows);
    final items = <ScheduleItem>[];
    for (final row in rows) {
      if (filters.notificationDeadline != null) {
        final task = row.readTable(_database.tasks);
        if (!notificationKeys!.contains(
          '${task.accountId}\u0000${task.taskListId}\u0000${task.id}',
        )) {
          continue;
        }
        final due = taskDeadlineAsLocal(task);
        final day = filters.notificationDeadline!;
        if (due == null ||
            due.year != day.year ||
            due.month != day.month ||
            due.day != day.day ||
            task.status == 'cancelled' ||
            task.status == 'completed') {
          continue;
        }
      }
      final item = _taskItemFromRow(
        row,
        providers,
        accountDisplayNames,
        accountEmails,
        hierarchy,
      );
      if (!matchesTaskCompletion(item, filters.taskCompletion)) {
        continue;
      }
      final start = item.start;
      final end = item.end;
      if (!filters.useTaskDueDate &&
          start == null &&
          !filters.showNoDateTasks) {
        continue;
      }
      if (!filters.useTaskDueDate &&
          start != null &&
          !ignoreDateRange &&
          !_intersects(range, start, end)) {
        continue;
      }
      items.add(item);
    }
    return items;
  }

  Future<ScheduleTaskBucketPage> _limitedTaskBucket({
    required int limit,
    required ScheduleFilters filters,
    required Expression<bool> databaseFilter,
    required bool Function(TaskScheduleItem item) itemFilter,
  }) async {
    if (!filters.includeTasks ||
        (filters.taskListFilterActive && filters.taskListKeys.isEmpty)) {
      return const ScheduleTaskBucketPage(items: [], hasMore: false);
    }

    final context = await _accountContext(filters);
    if (context == null) {
      return const ScheduleTaskBucketPage(items: [], hasMore: false);
    }

    final effectiveLimit = limit < 1 ? 1 : limit;
    final includesDav = context.providers.values.any(
      (provider) => provider.isDav,
    );
    final query =
        _database.select(_database.tasks).join([
            leftOuterJoin(
              _database.taskLists,
              _database.taskLists.accountId.equalsExp(
                    _database.tasks.accountId,
                  ) &
                  _database.taskLists.id.equalsExp(_database.tasks.taskListId),
            ),
            leftOuterJoin(
              _database.davCollections,
              _database.davCollections.id.equalsExp(
                _database.taskLists.davCollectionId,
              ),
            ),
          ])
          ..where(_database.tasks.accountId.isIn(context.accountIds))
          ..where(_database.tasks.pendingDelete.equals(false))
          ..where(_database.tasks.serverMissing.equals(false))
          ..where(
            _database.tasks.deleted.isNull() |
                _database.tasks.deleted.equals(false),
          )
          ..where(
            _database.tasks.hidden.isNull() |
                _database.tasks.hidden.equals(false),
          )
          ..where(
            _database.taskLists.id.isNull() |
                (_database.taskLists.serverMissing.equals(false) &
                    _database.taskLists.pendingDelete.equals(false)),
          )
          ..where(
            _database.taskLists.davCollectionId.isNull() |
                _database.davCollections.tasksSelected.equals(true),
          )
          ..where(
            includesDav
                ? databaseFilter | _database.tasks.davCollectionId.isNotNull()
                : databaseFilter,
          );
    if (filters.taskListFilterActive) {
      query.where(_taskListFilter(filters.taskListKeys));
    }
    switch (filters.taskCompletion) {
      case ScheduleTaskCompletion.open:
        query.where(_taskIncomplete());
      case ScheduleTaskCompletion.completed:
        query.where(_database.tasks.status.equals('completed'));
      case ScheduleTaskCompletion.all:
        break;
    }
    query.orderBy([
      OrderingTerm.asc(_database.tasks.dueUtc),
      OrderingTerm.asc(_database.tasks.microsoftStartDateTime),
      OrderingTerm.asc(_database.tasks.microsoftDueDateTime),
      OrderingTerm.asc(_database.taskLists.title),
      OrderingTerm.asc(_database.tasks.parent),
      OrderingTerm.asc(_database.tasks.position),
      OrderingTerm.asc(_database.tasks.title),
    ]);

    final rows = (await query.get())
        .where((row) => isVisibleTaskProjection(row.readTable(_database.tasks)))
        .toList();
    final hierarchy = await _taskHierarchy(rows);
    final items = <TaskScheduleItem>[];
    for (final row in rows) {
      final item = _taskItemFromRow(
        row,
        context.providers,
        context.accountDisplayNames,
        context.accountEmails,
        hierarchy,
      );
      if (!matchesTaskCompletion(item, filters.taskCompletion)) {
        continue;
      }
      if (!itemFilter(item)) {
        continue;
      }
      items.add(item);
    }

    items.sort(compareScheduleItems);
    final orderedItems = ScheduleProjection.arrangeHierarchy(items);
    final visibleItems = orderedItems.take(effectiveLimit).toList();
    return ScheduleTaskBucketPage(
      items: visibleItems,
      hasMore: orderedItems.length > effectiveLimit,
    );
  }

  TaskScheduleItem _taskItemFromRow(
    TypedResult row,
    Map<String, BusyProvider> providers,
    Map<String, String?> accountDisplayNames,
    Map<String, String?> accountEmails,
    _TaskHierarchyContext hierarchy,
  ) {
    final task = row.readTable(_database.tasks);
    final provider = providers[task.accountId];
    if (provider == null) {
      throw StateError('Schedule task account provider is unavailable.');
    }
    final list = row.readTableOrNull(_database.taskLists);
    final davCollection = row.readTableOrNull(_database.davCollections);
    final start = _taskStart(task, provider);
    final parent = hierarchy.parentOf(task);
    final unresolvedParentId = task.parent ?? task.parentUid;
    final checklistItems = decodeTaskChecklistItems(
      task.microsoftChecklistItemsJson,
    );
    return TaskScheduleItem(
      id: task.id,
      accountId: task.accountId,
      provider: provider,
      sourceId: task.taskListId,
      title: task.title,
      completed: task.status == 'completed',
      status: task.status,
      position: task.position,
      sortOrder: task.sortOrder,
      occurrenceKey: davTaskOccurrenceKey(
        davCollectionId: task.davCollectionId,
        recurrenceJson: task.recurrenceJson,
        recurrenceIdKey: task.recurrenceIdKey,
        providerMetadataJson: task.providerMetadataJson,
      ),
      allDay: _taskAllDay(task, provider),
      start: start,
      end: _taskEnd(task, provider),
      due: _taskDue(task, provider),
      notes: task.notes ?? task.bodyContent,
      isAssigned:
          provider == BusyProvider.google &&
          GoogleTaskAssignmentPolicy.fromJson(task.assignmentInfoJson)
              .isAssigned,
      taskUrl: task.taskUrl,
      hasDavResource: task.davCollectionId != null,
      originalTaskUrl: provider == BusyProvider.google
          ? GoogleTaskAssignmentPolicy.fromJson(task.assignmentInfoJson)
                .originalTaskUrl
          : null,
      sourceLinks: provider == BusyProvider.google
          ? googleTaskSourceLinks(
              assignmentInfoJson: task.assignmentInfoJson,
              linksJson: task.linksJson,
              webViewLink: task.webViewLink,
            )
          : const [],
      location: task.taskLocation,
      locationPoint: GeographicPoint.tryParse(
        latitude: task.locationLatitude,
        longitude: task.locationLongitude,
      ),
      categories: _stringListFromJson(task.categoriesJson),
      reminder: task.microsoftIsReminderOn == true
          ? providerDateTimeAsLocal(
              task.microsoftReminderDateTime,
              task.microsoftReminderTimeZone,
            )
          : null,
      parentId: parent?.id ?? unresolvedParentId,
      parentTitle: parent?.title,
      hierarchyDepth: hierarchy.depthOf(task),
      hasSubtasks: hierarchy.hasChildren(task) || checklistItems.isNotEmpty,
      checklistItems: checklistItems,
      sourceName: list?.title,
      accountDisplayName: accountDisplayNames[task.accountId],
      accountEmail: accountEmails[task.accountId],
      capabilities: _taskScheduleCapabilities(davCollection),
    );
  }

  Future<_TaskHierarchyContext> _taskHierarchy(
    List<TypedResult> visibleRows,
  ) async {
    if (visibleRows.isEmpty) return _TaskHierarchyContext.empty;
    final visibleTasks = [
      for (final row in visibleRows) row.readTable(_database.tasks),
    ];
    final accountIds = {for (final task in visibleTasks) task.accountId};
    final listKeys = {
      for (final task in visibleTasks)
        _taskListKey(task.accountId, task.taskListId),
    };
    final allRows =
        await (_database.select(_database.tasks)..where(
              (row) =>
                  row.accountId.isIn(accountIds) &
                  row.pendingDelete.equals(false) &
                  row.serverMissing.equals(false) &
                  (row.deleted.isNull() | row.deleted.equals(false)) &
                  (row.hidden.isNull() | row.hidden.equals(false)),
            ))
            .get();
    return _TaskHierarchyContext(
      allRows
          .where(
            (task) => listKeys.contains(
              _taskListKey(task.accountId, task.taskListId),
            ),
          )
          .toList(),
    );
  }

  Expression<bool> _taskIncomplete() {
    return _database.tasks.status.isNull() |
        (_database.tasks.status.equals('completed').not() &
            _database.tasks.status.equals('cancelled').not());
  }

  Expression<bool> _taskListFilter(Set<ScheduleTaskListKey> taskListKeys) {
    Expression<bool> matches = const Constant(false);
    for (final key in taskListKeys) {
      matches =
          matches |
          (_database.tasks.accountId.equals(key.accountId) &
              _database.tasks.taskListId.equals(key.taskListId));
    }
    return matches;
  }

  Expression<bool> _taskNoDate() {
    return _database.tasks.dueUtc.isNull() &
        _database.tasks.microsoftStartDateTime.isNull() &
        _database.tasks.microsoftDueDateTime.isNull();
  }

  // Written provider dates are not local dates for timed Microsoft tasks.
  // SQLite cannot resolve their named zones. Keep these candidates for the
  // existing instant-aware projection/filter, as we already do for DAV rows.
  Expression<bool> _providerTimedTask() =>
      _database.tasks.microsoftStartDateTime.like('%T%') |
      _database.tasks.microsoftDueDateTime.like('%T%');

  Expression<bool> _taskDeadlineBefore(DateTime before) {
    final beforeKey = _dateKey(before);
    return _providerTimedTask() |
        _textBefore(_database.tasks.dueUtc, beforeKey) |
        _textBefore(_database.tasks.microsoftDueDateTime, beforeKey);
  }

  Expression<bool> _taskScheduledInRange(ScheduleRange range) {
    final startKey = _dateKey(range.start);
    final endKey = _dateKey(range.end);
    return _providerTimedTask() |
        _textInRange(_database.tasks.dueUtc, startKey, endKey) |
        _textInRange(_database.tasks.microsoftStartDateTime, startKey, endKey) |
        _textInRange(_database.tasks.microsoftDueDateTime, startKey, endKey);
  }
}

class ScheduleTaskTarget {
  const ScheduleTaskTarget({
    required this.accountId,
    required this.taskListId,
    required this.taskId,
  });

  final String accountId;
  final String taskListId;
  final String taskId;

  @override
  bool operator ==(Object other) {
    return other is ScheduleTaskTarget &&
        other.accountId == accountId &&
        other.taskListId == taskListId &&
        other.taskId == taskId;
  }

  @override
  int get hashCode => Object.hash(accountId, taskListId, taskId);
}

class ScheduleTaskBucketPage {
  const ScheduleTaskBucketPage({required this.items, required this.hasMore});

  final List<TaskScheduleItem> items;
  final bool hasMore;
}

class _ScheduleAccountContext {
  const _ScheduleAccountContext({
    required this.accountIds,
    required this.providers,
    required this.accountDisplayNames,
    required this.accountEmails,
  });

  final List<String> accountIds;
  final Map<String, BusyProvider> providers;
  final Map<String, String?> accountDisplayNames;
  final Map<String, String?> accountEmails;
}

class _TaskHierarchyContext {
  _TaskHierarchyContext(List<Task> tasks)
    : _byId = {
        for (final task in tasks)
          _taskKey(task.accountId, task.taskListId, task.id): task,
      },
      _byUid = {
        for (final task in tasks)
          if (task.icalUid != null && task.icalUid!.isNotEmpty)
            _taskKey(task.accountId, task.taskListId, task.icalUid!): task,
      } {
    for (final task in tasks) {
      final parent = parentOf(task);
      if (parent != null && parent.id != task.id) {
        _parentsWithChildren.add(
          _taskKey(parent.accountId, parent.taskListId, parent.id),
        );
      }
    }
  }

  static final empty = _TaskHierarchyContext(const []);

  final Map<String, Task> _byId;
  final Map<String, Task> _byUid;
  final Map<String, Task?> _parents = {};
  final Map<String, int> _depths = {};
  final Set<String> _parentsWithChildren = {};

  Task? parentOf(Task task) {
    final key = _taskKey(task.accountId, task.taskListId, task.id);
    if (_parents.containsKey(key)) return _parents[key];
    Task? parent;
    final parentId = task.parent;
    if (parentId != null && parentId.isNotEmpty) {
      final lookup = _taskKey(task.accountId, task.taskListId, parentId);
      parent = _byId[lookup] ?? _byUid[lookup];
    }
    final parentUid = task.parentUid;
    if (parent == null && parentUid != null && parentUid.isNotEmpty) {
      final lookup = _taskKey(task.accountId, task.taskListId, parentUid);
      parent = _byUid[lookup] ?? _byId[lookup];
    }
    _parents[key] = parent;
    return parent;
  }

  int depthOf(Task task) => _resolveDepth(task, <String>{});

  int _resolveDepth(Task task, Set<String> visiting) {
    final key = _taskKey(task.accountId, task.taskListId, task.id);
    final cached = _depths[key];
    if (cached != null) return cached;
    if (!visiting.add(key)) return 0;
    final parent = parentOf(task);
    final depth = parent == null
        ? (task.parent != null || task.parentUid != null ? 1 : 0)
        : parent.id == task.id
        ? 0
        : 1 + _resolveDepth(parent, visiting);
    visiting.remove(key);
    _depths[key] = depth;
    return depth;
  }

  bool hasChildren(Task task) => _parentsWithChildren.contains(
    _taskKey(task.accountId, task.taskListId, task.id),
  );
}

String _taskListKey(String accountId, String taskListId) =>
    '$accountId\u0000$taskListId';

String _taskKey(String accountId, String taskListId, String taskId) =>
    '$accountId\u0000$taskListId\u0000$taskId';

Expression<bool> _textBefore(GeneratedColumn<String> value, String upperBound) {
  return value.isNotNull() & value.isSmallerThanValue(upperBound);
}

Expression<bool> _textInRange(
  GeneratedColumn<String> value,
  String lowerBound,
  String upperBound,
) {
  return value.isNotNull() &
      value.isBiggerOrEqualValue(lowerBound) &
      value.isSmallerThanValue(upperBound);
}

String _dateKey(DateTime value) {
  final day = DateTime(value.year, value.month, value.day);
  return [
    day.year.toString().padLeft(4, '0'),
    day.month.toString().padLeft(2, '0'),
    day.day.toString().padLeft(2, '0'),
  ].join('-');
}

({String? contentType, String? html}) _eventDescriptionBody(
  CalendarEvent event,
) {
  if (event.provider != BusyProvider.microsoft.storageValue) {
    return (contentType: null, html: null);
  }
  final rawJson = event.rawJson;
  if (rawJson == null || rawJson.isEmpty) {
    return (contentType: null, html: null);
  }
  final raw = jsonDecode(rawJson) as Map<String, Object?>;
  final body = raw['body'];
  if (body is! Map) {
    return (contentType: null, html: null);
  }
  final map = body.cast<String, Object?>();
  final contentType = map['contentType']?.toString();
  if (!isHtmlContentType(contentType)) {
    return (contentType: contentType, html: null);
  }
  final html = map['content']?.toString();
  return (contentType: contentType, html: html);
}

DateTime? _taskDue(Task task, BusyProvider provider) {
  if (provider == BusyProvider.microsoft) {
    return providerDateTimeAsLocal(
      task.microsoftDueDateTime,
      task.microsoftDueTimeZone,
    );
  }
  if (_isDavProvider(provider)) {
    final due = _davTaskScheduleTemporal(task, dueOnly: true);
    if (due != null) return _parseDavTaskTemporal(due);
    // DAV's legacy dueUtc projection can contain DTSTART when DUE is absent.
    if (_jsonMapFromString(task.providerMetadataJson)
            ?.containsKey('nativeStart') ==
        true) {
      return null;
    }
    return _parseDateTime(task.dueUtc);
  }
  return _parseDate(task.dueUtc);
}

DateTime? _taskStart(Task task, BusyProvider provider) {
  if (provider == BusyProvider.microsoft) {
    return providerDateTimeAsLocal(
          task.microsoftStartDateTime,
          task.microsoftStartTimeZone,
        ) ??
        providerDateTimeAsLocal(
          task.microsoftDueDateTime,
          task.microsoftDueTimeZone,
        ) ??
        _parseDate(task.dueUtc);
  }
  if (_isDavProvider(provider)) {
    final native = _davTaskScheduleTemporal(task);
    return _parseDavTaskTemporal(native) ?? _parseDateTime(task.dueUtc);
  }
  return _parseDate(task.dueUtc);
}

DateTime? _taskEnd(Task task, BusyProvider provider) {
  final start = _taskStart(task, provider);
  if (start == null) {
    return null;
  }
  if (_taskAllDay(task, provider)) {
    return DateTime(start.year, start.month, start.day + 1);
  }
  return start.add(const Duration(minutes: 30));
}

bool _taskAllDay(Task task, BusyProvider provider) {
  if (provider == BusyProvider.google) {
    return true;
  }
  if (_isDavProvider(provider)) {
    final native = _davTaskScheduleTemporal(task);
    return native?.kind == 'date' ||
        (native == null && _isDateOnly(task.dueUtc ?? ''));
  }
  final scheduleDateTimes = [
    task.microsoftStartDateTime,
    task.microsoftDueDateTime,
  ].whereType<String>().where((value) => value.isNotEmpty);
  return scheduleDateTimes.isEmpty || scheduleDateTimes.every(_isDateOnly);
}

bool _isDateOnly(String value) => !value.contains('T');

bool _isDavProvider(BusyProvider provider) => provider.isDav;

_DavTaskTemporal? _davTaskScheduleTemporal(Task task, {bool dueOnly = false}) {
  final source = task.providerMetadataJson;
  if (source == null || source.isEmpty) return null;
  try {
    final decoded = jsonDecode(source);
    if (decoded is! Map) return null;
    for (final entry in const [
      (nativeKey: 'nativeStart', utcKey: 'startUtc'),
      (nativeKey: 'nativeDue', utcKey: 'dueUtc'),
    ]) {
      if (dueOnly && entry.nativeKey != 'nativeDue') continue;
      final value = decoded[entry.nativeKey];
      if (value is! Map) continue;
      final raw = value['raw'];
      final kind = value['kind'];
      if (raw is String && raw.isNotEmpty && kind is String) {
        final instantRaw = decoded[entry.utcKey];
        return _DavTaskTemporal(
          raw: raw,
          kind: kind,
          instantUtc: instantRaw is String
              ? DateTime.tryParse(instantRaw)?.toUtc()
              : null,
        );
      }
    }
  } on FormatException {
    return null;
  }
  return null;
}

DateTime? _parseDavTaskTemporal(_DavTaskTemporal? temporal) {
  if (temporal == null) return null;
  if (temporal.instantUtc != null) return temporal.instantUtc!.toLocal();
  final match = RegExp(
    r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(?:Z)?)?$',
  ).firstMatch(temporal.raw);
  if (match == null) return null;
  final parts = [
    for (var index = 1; index <= 6; index++)
      int.tryParse(match.group(index) ?? '') ?? 0,
  ];
  final wall = DateTime(
    parts[0],
    parts[1],
    parts[2],
    parts[3],
    parts[4],
    parts[5],
  );
  if (temporal.kind != 'utcDateTime') return wall;
  return DateTime.utc(
    wall.year,
    wall.month,
    wall.day,
    wall.hour,
    wall.minute,
    wall.second,
  ).toLocal();
}

ScheduleItemCapabilities _taskScheduleCapabilities(DavCollection? collection) {
  if (collection == null) return ScheduleItemCapabilities.editable;
  try {
    final capabilities = collectionCapabilitiesFromStored(collection);
    return ScheduleItemCapabilities(
      canEdit: capabilities.canAttemptUpdateTask,
      canDelete: capabilities.canAttemptDeleteTask,
    );
  } on Object {
    // Corrupt or stale capability state must fail closed in mutation UI.
    return ScheduleItemCapabilities.readOnly;
  }
}

final class _DavTaskTemporal {
  const _DavTaskTemporal({
    required this.raw,
    required this.kind,
    required this.instantUtc,
  });

  final String raw;
  final String kind;
  final DateTime? instantUtc;
}

bool _intersects(ScheduleRange range, DateTime? start, DateTime? end) {
  if (start == null) {
    return true;
  }
  final effectiveEnd = end ?? start.add(const Duration(minutes: 1));
  return effectiveEnd.isAfter(range.start) && start.isBefore(range.end);
}

DateTime? _parseDate(String? value) {
  if (value == null || value.length < 10) {
    return null;
  }
  return DateTime.tryParse(value.substring(0, 10));
}

DateTime? _parseDateTime(String? value) {
  if (value == null || value.isEmpty) {
    return null;
  }
  return DateTime.tryParse(value);
}

List<String> _stringListFromJson(String? value) {
  if (value == null || value.isEmpty) {
    return const [];
  }
  try {
    final decoded = jsonDecode(value);
    if (decoded is List) {
      return [
        for (final item in decoded)
          if (item != null && item.toString().trim().isNotEmpty)
            item.toString().trim(),
      ];
    }
  } on FormatException {
    return const [];
  }
  return const [];
}

Object? _jsonValueFromString(String? value) {
  if (value == null || value.isEmpty) {
    return null;
  }
  try {
    return jsonDecode(value);
  } on FormatException {
    return null;
  }
}

List<Map<String, Object?>> _jsonMapListFromString(String? value) {
  final decoded = _jsonValueFromString(value);
  if (decoded is! List) {
    return const [];
  }
  return [
    for (final item in decoded)
      if (item is Map) Map<String, Object?>.from(item),
  ];
}

Map<String, Object?>? _jsonMapFromString(String? value) {
  final decoded = _jsonValueFromString(value);
  return decoded is Map ? Map<String, Object?>.from(decoded) : null;
}

bool? _eventIsOrganizer(
  BusyProvider provider,
  Map<String, Object?>? organizer,
  Map<String, Object?> raw,
) {
  return switch (provider) {
    BusyProvider.google => organizer?['self'] as bool?,
    BusyProvider.microsoft ||
    BusyProvider.caldav ||
    BusyProvider.nextcloud => raw['isOrganizer'] as bool?,
    BusyProvider.appleICloud || BusyProvider.webCal => null,
  };
}

bool _eventAllowsFullEditing(
  BusyProvider provider,
  bool? isOrganizer,
  Map<String, Object?> raw,
  bool hasAttendees,
) {
  if (provider == BusyProvider.webCal) return false;
  if ((provider == BusyProvider.nextcloud || provider == BusyProvider.caldav) &&
      hasAttendees &&
      isOrganizer == false &&
      raw['federated'] != true) {
    return false;
  }
  if (provider != BusyProvider.google) return true;
  return raw['locked'] != true &&
      (isOrganizer == true || raw['guestsCanModify'] == true);
}

String? _eventCurrentUserResponse(
  BusyProvider provider,
  List<Map<String, Object?>> attendees,
  Map<String, Object?> raw,
) {
  if (provider == BusyProvider.google ||
      provider == BusyProvider.nextcloud ||
      provider == BusyProvider.caldav) {
    for (final attendee in attendees) {
      if (attendee['self'] == true) {
        return attendee['responseStatus']?.toString();
      }
    }
    return null;
  }
  if (provider == BusyProvider.microsoft) {
    final responseStatus = raw['responseStatus'];
    if (responseStatus is Map) {
      return responseStatus['response']?.toString();
    }
  }
  return null;
}

String? _eventJoinMeetingUrl(
  BusyProvider provider,
  Object? conference,
  Map<String, Object?> raw,
) {
  if (conference is Map) {
    if (provider == BusyProvider.microsoft) {
      final joinUrl = conference['joinUrl']?.toString().trim();
      if (_isWebUrl(joinUrl)) return joinUrl;
    }
    if (provider == BusyProvider.google) {
      final entryPoints = conference['entryPoints'];
      if (entryPoints is List) {
        for (final entry in entryPoints.whereType<Map>()) {
          if (entry['entryPointType']?.toString() != 'video') continue;
          final uri = entry['uri']?.toString().trim();
          if (_isWebUrl(uri)) return uri;
        }
      }
    }
  }
  final fallback = switch (provider) {
    BusyProvider.google => raw['hangoutLink']?.toString().trim(),
    BusyProvider.microsoft => raw['onlineMeetingUrl']?.toString().trim(),
    BusyProvider.nextcloud => _nextcloudConferenceUrl(raw),
    BusyProvider.appleICloud ||
    BusyProvider.caldav ||
    BusyProvider.webCal => null,
  };
  return _isWebUrl(fallback) ? fallback : null;
}

String? _nextcloudConferenceUrl(Map<String, Object?> raw) {
  final links = raw['conferenceLinks'];
  if (links is! List) return null;
  for (final link in links.whereType<Map>()) {
    final features = link['features']?.toString().toUpperCase() ?? '';
    final url = link['url']?.toString().trim();
    if ((features.contains('VIDEO') || features.contains('AUDIO')) &&
        _isWebUrl(url)) {
      return url;
    }
  }
  return null;
}

bool _isWebUrl(String? value) {
  if (value == null || value.isEmpty) return false;
  final uri = Uri.tryParse(value);
  return uri != null &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty;
}

List<int> _eventReminderMinutes(
  BusyProvider provider,
  String? value, {
  CalendarSource? source,
}) {
  if (value == null || value.isEmpty) {
    return const [];
  }
  try {
    final decoded = jsonDecode(value);
    if (decoded is! Map) {
      return const [];
    }
    final map = decoded.cast<String, Object?>();
    final minutes = switch (provider) {
      BusyProvider.microsoft =>
        map['isReminderOn'] == true
            ? [map['reminderMinutesBeforeStart']]
            : const <Object?>[],
      BusyProvider.google =>
        map['useDefault'] == true
            ? _googleDefaultReminderMinutes(source)
            : switch (map['overrides']) {
                final List<Object?> overrides => [
                  for (final item in overrides)
                    if (item is Map && item['method'] == 'popup')
                      item['minutes'],
                ],
                _ => const <Object?>[],
              },
      BusyProvider.appleICloud ||
      BusyProvider.nextcloud ||
      BusyProvider.caldav ||
      BusyProvider.webCal => switch (map['minutes'] ?? map['overrides']) {
        final List<Object?> values => values,
        final int value => [value],
        _ => const <Object?>[],
      },
    };
    return [
      for (final value in minutes)
        if (value is int && value >= 0) value,
    ]..sort();
  } on FormatException {
    return const [];
  }
}

List<Object?> _googleDefaultReminderMinutes(CalendarSource? source) {
  final raw = source?.rawJson;
  if (raw == null || raw.isEmpty) {
    return const [];
  }
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      return const [];
    }
    final reminders = decoded['defaultReminders'];
    if (reminders is! List) {
      return const [];
    }
    return [
      for (final item in reminders)
        if (item is Map && item['method'] == 'popup') item['minutes'],
    ];
  } on FormatException {
    return const [];
  }
}

List<_JournalOccurrence> _journalOccurrences(
  String raw,
  ScheduleRange range,
  bool ignoreDateRange,
) {
  final document = IcalSemanticDocument.parse(raw);
  final resolver = IcalTimeZoneResolver.fromDocument(document);
  final recurring =
      document.components.length > 1 ||
      document.components.any(
        (component) =>
            component.recurrenceId != null ||
            component.recurrenceRules.isNotEmpty ||
            component.recurrenceDates.isNotEmpty,
      );
  _JournalOccurrence project(
    IcalSemanticComponent component, {
    IcalOccurrence? occurrence,
  }) {
    final journal = JournalComponent(component.documentComponent);
    final temporal = occurrence?.start ?? component.start;
    return _JournalOccurrence(
      component: journal,
      componentKey:
          occurrence?.identityComponent.recurrenceIdKey ??
          component.recurrenceIdKey,
      identity: occurrence?.occurrenceKey ?? component.recurrenceIdKey,
      occurrence: occurrence,
      start: temporal == null ? null : _journalDisplayTime(temporal, resolver),
      allDay: temporal?.isDate ?? false,
      title: occurrence?.summary ?? journal.title ?? '',
      searchText: journal.searchText,
      recurring: recurring,
    );
  }

  if (ignoreDateRange || !recurring) {
    return [for (final component in document.components) project(component)];
  }
  // The recurrence expander uses UTC wall fields for floating values and DATE.
  // Include both boundary days, then apply the visible range in display time.
  final instances = IcalRecurrenceExpander().expand(
    document,
    rangeStartUtc: range.start.toUtc().subtract(const Duration(days: 1)),
    rangeEndUtc: range.end.toUtc().add(const Duration(days: 1)),
  );
  return [
    for (final component in document.components)
      if (component.start == null) project(component),
    for (final instance in instances)
      if (!instance.isCancelled)
        project(instance.effectiveComponent, occurrence: instance),
  ];
}

DateTime _journalDisplayTime(
  IcalTemporalValue value,
  IcalTimeZoneResolver resolver,
) {
  if (value.kind == IcalTemporalKind.utcDateTime ||
      value.kind == IcalTemporalKind.tzidDateTime) {
    return resolver.toUtc(value).toLocal();
  }
  final wall = value.localValue;
  return DateTime(
    wall.year,
    wall.month,
    wall.day,
    wall.hour,
    wall.minute,
    wall.second,
  );
}

class _JournalOccurrence {
  const _JournalOccurrence({
    this.component,
    this.componentKey,
    this.identity,
    this.occurrence,
    required this.start,
    required this.allDay,
    required this.title,
    required this.searchText,
    this.recurring = false,
  });

  factory _JournalOccurrence.fromEntry(DavJournalEntry entry) {
    final value = entry.startValue;
    final date = value == null ? null : DateTime.tryParse(value);
    return _JournalOccurrence(
      componentKey: entry.recurrenceIdKey,
      identity: entry.recurrenceIdKey,
      start: date?.toLocal(),
      allDay: entry.startKind == IcalTemporalKind.date.name,
      title: entry.title ?? '',
      searchText: entry.searchText,
    );
  }

  final JournalComponent? component;
  final String? componentKey;
  final String? identity;
  final IcalOccurrence? occurrence;
  final DateTime? start;
  final bool allDay;
  final String title;
  final String searchText;
  final bool recurring;
}
