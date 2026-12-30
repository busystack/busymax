import '../features/notifications/daily_summary_policy.dart';

import 'dart:convert';
import 'dart:async';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:busymax/src/providers/busy_provider.dart';

import '../core/time/provider_date_time.dart';
import '../features/maps/domain/geographic_point.dart';
import '../calendar_providers/calendar_colors.dart';
import '../calendar_providers/calendar_provider_capabilities.dart';
import '../calendar_providers/calendar_description.dart';
import '../microsoft_calendar/microsoft_shared_calendar_address.dart';
import '../core/time/stored_temporal_projection.dart';
import '../dav/dav_errors.dart';
import '../dav/ical/ical_recurrence.dart';
import '../dav/ical/ical_semantics.dart';
import '../dav/ical/ical_timezone.dart';
import '../dav/storage/dav_collection_capabilities.dart';
import '../db/app_database.dart';
import '../db/calendar_event_bounds.dart';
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

part 'schedule_task_queries.dart';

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
  static const _coverageCapacity = 64;
  final _completedCoverage =
      <String, ({bool complete, DateTime attemptedAt})>{};
  final Map<String, Future<void>> _coverageInFlight = {};
  final StreamController<void> _coverageChanges =
      StreamController<void>.broadcast();

  bool? cloudCoverageCompleteFor(
    ScheduleRange range, {
    ScheduleFilters filters = const ScheduleFilters(),
  }) => _ensureCloudCoverage == null
      ? true
      : _completedCoverage[_coverageKey(range, filters)]?.complete;

  void dispose() {
    _completedCoverage.clear();
    _coverageInFlight.clear();
    unawaited(_coverageChanges.close());
  }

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
        onDone: controller.close,
      );
      controller.onCancel = () => Future.wait([
        databaseSubscription.cancel(),
        draftSubscription.cancel(),
        coverageSubscription.cancel(),
      ]);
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
    if (ensure == null || _coverageChanges.isClosed) return;
    final key = _coverageKey(range, filters);
    if (_coverageInFlight[key] case final active?) return active;
    final now = _nowUtc();
    final previous = _completedCoverage.remove(key);
    // A failed online request must not suppress reconnect for the entire
    // successful-range freshness window. Bound retries to avoid an offline
    // view triggering a network request on every rebuild.
    final retryInterval = previous?.complete == false
        ? const Duration(seconds: 10)
        : const Duration(minutes: 5);
    if (!retry &&
        previous != null &&
        now.difference(previous.attemptedAt) < retryInterval) {
      _completedCoverage[key] = previous;
      return;
    }
    // Reserve the key before invoking the provider, even for synchronous
    // failures. Pending requests are never evicted with completed ranges.
    final pending = Completer<void>();
    _coverageInFlight[key] = pending.future;
    _coverageChanges.add(null);
    var complete = false;
    try {
      complete = await ensure(range, filters);
    } on Object {
      // An offline result is short-lived and may be retried explicitly.
    } finally {
      _coverageInFlight.remove(key);
      if (!_coverageChanges.isClosed) {
        if (_completedCoverage.length >= _coverageCapacity) {
          _completedCoverage.remove(_completedCoverage.keys.first);
        }
        _completedCoverage[key] = (complete: complete, attemptedAt: now);
        _coverageChanges.add(null);
      }
      pending.complete();
    }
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
    final resources = await journals.scheduleResources(
      sources: sources,
      activeAccounts: context?.providers.keys.toSet() ?? const {},
      retainedObjects: retainedLocalOwners.keys.toSet(),
      start: filters.ignoreDateRange ? null : range.start,
      end: filters.ignoreDateRange ? null : range.end,
    );
    final draftIds = await journals.listEntryDraftIds();
    final items = <JournalScheduleItem>[];
    for (final resource in resources) {
      final entries = resource.entries;
      final seed = entries.firstWhere(
        (entry) => entry.recurrenceIdKey == null,
        orElse: () => entries.first,
      );
      final source = sources[seed.collectionId]!;
      final localOwner = retainedLocalOwners[seed.davObjectId];
      final capabilities = collectionCapabilitiesFromStored(source);
      List<_JournalOccurrence>? expanded;
      final raw = resource.effectiveRawIcs;
      if (raw != null) {
        try {
          final document = IcalSemanticDocument.parse(raw);
          if (document.components.any(
            (component) =>
                component.uid == seed.uid &&
                component.recurrenceIdKey == seed.recurrenceIdKey,
          )) {
            expanded = _journalOccurrences(
              document,
              range,
              filters.ignoreDateRange,
            );
          }
        } on DavException {
          // Keep the projected entry accessible for Diagnostics and recovery.
        }
      }
      final occurrences = expanded ?? entries.map(_JournalOccurrence.fromEntry);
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
          IcalSemanticDocument.fromDocument(entry.recurrenceSet),
          range,
          filters.ignoreDateRange,
        )) {
          items.add(
            JournalScheduleItem(
              id: '$sourceId:$uid:${occurrence.identity ?? ''}',
              subscription: occurrence.component == null
                  ? entry
                  : entry.withJournal(occurrence.component!),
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
      before: ScheduleProjection.day(before),
    );
  }

  Future<ScheduleTaskBucketPage> listNoDateTasks({
    required int limit,
    ScheduleFilters filters = const ScheduleFilters(),
  }) async {
    return _limitedTaskBucket(limit: limit, filters: filters);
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

    final included = {
      for (final item in visibleTasks)
        _taskKey(item.accountId, item.sourceId, item.id),
    };
    final missing = {
      for (final item in visibleTasks)
        if (item.parentId != null &&
            !included.contains(
              _taskKey(item.accountId, item.sourceId, item.parentId!),
            ))
          (account: item.accountId, list: item.sourceId, id: item.parentId!),
    };
    if (missing.isEmpty) return List.of(items);
    final context = await _accountContext(filters);
    if (context == null) return List.of(items);
    final rows = await _ancestorRows(missing, context.accountIds, filters);
    final hierarchy = await _taskHierarchy(rows, ancestorsLoaded: true);
    final result = List<ScheduleItem>.of(items);
    for (final row in rows) {
      final task = row.readTable(_database.tasks);
      if (included.add(_taskKey(task.accountId, task.taskListId, task.id))) {
        result.add(
          _taskItemFromRow(
            row,
            context.providers,
            context.accountDisplayNames,
            context.accountEmails,
            hierarchy,
          ),
        );
      }
    }
    return result;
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
    if (!ignoreDateRange) {
      query.where(calendarEventCandidates(range.start, range.end));
    }
    final rows = await query.get();
    final items = <ScheduleItem>[];
    for (final row in rows) {
      final event = row.readTable(_database.calendarEvents);
      final source = row.readTableOrNull(_database.calendarSources);
      final start = calendarEventStartAsLocal(event);
      final end = calendarEventEndAsLocal(event);
      if (!ignoreDateRange && !_intersects(range, start, end)) {
        continue;
      }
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
          (provider != BusyProvider.deviceCalendars ||
              deviceEventAllowsMutation(raw)) &&
          source != null &&
          !source.readOnly &&
          !source.isDeleted;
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
                (provider != BusyProvider.deviceCalendars ||
                    deviceEventAllowsMutation(raw, delete: true)) &&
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
    BusyProvider.google ||
    BusyProvider.deviceCalendars => organizer?['self'] as bool?,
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
    BusyProvider.deviceCalendars ||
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
      BusyProvider.deviceCalendars ||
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
  IcalSemanticDocument document,
  ScheduleRange range,
  bool ignoreDateRange,
) {
  final resolver = IcalTimeZoneResolver.fromDocument(document);
  final recurring = document.isRecurring;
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
