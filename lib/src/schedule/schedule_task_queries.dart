part of 'schedule_repository.dart';

extension _ScheduleTaskQueries on ScheduleRepository {
  JoinedSelectStatement<HasResultSet, dynamic> _visibleTasks(
    List<String> accountIds,
    ScheduleFilters filters, {
    ScheduleTaskCompletion completion = ScheduleTaskCompletion.all,
    bool includeUnselected = false,
  }) {
    final query =
        _database.select(_database.tasks).join([
            innerJoin(
              _database.accounts,
              _database.accounts.id.equalsExp(_database.tasks.accountId),
            ),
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
          ..where(_visibleTaskRow(_database.tasks, completion))
          ..where(
            _database.taskLists.id.isNull() |
                (_database.taskLists.serverMissing.equals(false) &
                    _database.taskLists.pendingDelete.equals(false)),
          )
          ..where(
            (includeUnselected
                    ? const Constant(true)
                    : _database.taskLists.davCollectionId.isNull()) |
                _database.davCollections.tasksSelected.equals(true),
          );
    if (filters.taskListFilterActive) {
      query.where(_taskListFilter(filters.taskListKeys));
    }
    return query;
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
    final query = _visibleTasks(
      accountIds,
      filters,
      completion: filters.taskCompletion,
      includeUnselected: filters.notificationDeadline != null,
    );
    if (!ignoreDateRange && !filters.useTaskDueDate) {
      final inRange = _taskScheduledInRange(range) | _nativeDavDate();
      query.where(
        filters.showNoDateTasks
            ? inRange | _taskNoDate(_database.tasks)
            : inRange,
      );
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
    DateTime? before,
  }) async {
    if (!filters.includeTasks ||
        (filters.taskListFilterActive && filters.taskListKeys.isEmpty)) {
      return const ScheduleTaskBucketPage(items: [], hasMore: false);
    }

    final context = await _accountContext(filters);
    if (context == null) {
      return const ScheduleTaskBucketPage(items: [], hasMore: false);
    }

    final pageSize = limit < 1 ? 1 : limit;
    final tasks = _database.tasks;
    final davAccounts = context.providers.entries
        .where((entry) => entry.value.isDav)
        .map((entry) => entry.key)
        .toList();
    final microsoftAccounts = [
      for (final entry in context.providers.entries)
        if (entry.value == BusyProvider.microsoft) entry.key,
    ];
    final dav = tasks.accountId.isIn(davAccounts);
    final databaseFilter = before == null
        ? _taskNoDate(_database.tasks)
        : _taskDeadlineBefore(before) | _nativeDavDate();
    bool matches(Task task) {
      final provider = context.providers[task.accountId]!;
      final completed = task.status == 'completed';
      final open = !completed && task.status?.toLowerCase() != 'cancelled';
      if (filters.taskCompletion == ScheduleTaskCompletion.open && !open ||
          filters.taskCompletion == ScheduleTaskCompletion.completed &&
              !completed) {
        return false;
      }
      if (before == null) return _taskStart(task, provider) == null;
      final due = _taskDue(task, provider);
      return open &&
          due != null &&
          ScheduleProjection.day(due).isBefore(before);
    }

    // Ordered runs supply at most one page of eligible siblings each.
    // Date-only tasks and timed tasks use different sort keys. Merge their
    // prefixes in Dart to preserve local-day grouping and all-day precedence.
    final timed =
        (tasks.microsoftStartDateTime.isNotNull() &
            tasks.microsoftStartDateTime.length.equals(10).not()) |
        (tasks.microsoftDueDateTime.isNotNull() &
            tasks.microsoftDueDateTime.length.equals(10).not());
    final needsProjection =
        (before == null ? const Constant(false) : _nativeDavDate()) |
        tasks.parentUid.isNotNull() |
        (dav & tasks.parent.isNotNull()) |
        _database.taskTitleNeedsProjection;
    final siblingOrder = [
      OrderingTerm.asc(tasks.accountId),
      OrderingTerm.asc(tasks.taskListId),
      OrderingTerm.asc(coalesce([tasks.parent, const Constant('')])),
      OrderingTerm.asc(
        CaseWhenExpression(
          cases: [
            CaseWhen(dav, then: coalesce([tasks.sortOrder, const Constant(0)])),
          ],
        ),
      ),
      OrderingTerm.asc(
        CaseWhenExpression(
          cases: [
            CaseWhen(
              dav.not(),
              then: coalesce([tasks.position, const Constant('')]),
            ),
          ],
        ),
      ),
      OrderingTerm.asc(_database.taskTitleOrder),
      OrderingTerm.asc(tasks.id),
    ];
    final runs = <_AgendaRun>[
      (
        filter: timed.not() & needsProjection.not(),
        order: [
          if (before != null)
            OrderingTerm.asc(
              coalesce([
                tasks.microsoftStartDateTime,
                tasks.microsoftDueDateTime,
                tasks.dueUtc,
              ]).substr(1, 10),
            ),
          ...siblingOrder,
        ],
      ),
    ];
    Expression<bool> projected = needsProjection | timed;
    if (before != null && microsoftAccounts.isNotEmpty) {
      final due = _microsoftAgendaInstant(
        tasks.microsoftDueDateTime,
        tasks.microsoftDueTimeZone,
      );
      final start = _microsoftAgendaInstant(
        tasks.microsoftStartDateTime,
        tasks.microsoftStartTimeZone,
      );
      final ordered =
          needsProjection.not() &
          tasks.accountId.isIn(microsoftAccounts) &
          due.isNotNull() &
          (tasks.microsoftStartDateTime.isNull() | start.isNotNull());
      runs.add((
        filter: ordered & due.isSmallerThanValue(before.microsecondsSinceEpoch),
        order: [
          OrderingTerm.asc(coalesce([start, due])),
          ...siblingOrder,
        ],
      ));
      projected = projected & ordered.not();
    }
    // Named time zones, DAV temporals and unresolved parents still need the
    // exact provider projection. Keep at most one batch and a bounded heap.
    runs.add((filter: projected, order: null));
    final hasParent = _hasMatchingAgendaParent(
      googleAccounts: [
        for (final entry in context.providers.entries)
          if (entry.value == BusyProvider.google) entry.key,
      ],
      microsoftAccounts: microsoftAccounts,
      completion: filters.taskCompletion,
      before: before,
    );
    final roots = [
      for (final run in runs)
        (
          filter: hasParent == null ? run.filter : run.filter & hasParent.not(),
          order: run.order,
        ),
    ];
    final cycles = _AgendaPrefix(pageSize + 1);
    final emitted = <String>{};
    Future<List<_AgendaCandidate>> siblings(
      Task? parent,
      int count,
      List<_AgendaRun> queries,
    ) async {
      final best = _AgendaPrefix(count);
      for (final run in queries) {
        final ordered = run.order != null;
        final batchSize = ordered ? count : 100;
        var accepted = 0;
        var offset = 0;
        int? after;
        while (true) {
          final query =
              _visibleTasks(
                  context.accountIds,
                  filters,
                  completion: filters.taskCompletion,
                )
                ..where(databaseFilter)
                ..where(run.filter);
          if (parent != null) {
            final keys = _references(parent).map((ref) => ref.id).toList();
            query.where(
              tasks.accountId.equals(parent.accountId) &
                  tasks.taskListId.equals(parent.taskListId) &
                  (tasks.parent.isIn(keys) | tasks.parentUid.isIn(keys)),
            );
          }
          query.orderBy(run.order ?? [OrderingTerm.asc(tasks.rowId)]);
          if (!ordered) {
            query.addColumns([tasks.rowId]);
            if (after != null) {
              query.where(tasks.rowId.isBiggerThanValue(after));
            }
          }
          final batch = await (query..limit(batchSize, offset: offset)).get();
          if (batch.isEmpty) break;
          final rows = batch.where((row) {
            final task = row.readTable(tasks);
            return !emitted.contains(
                  _taskKey(task.accountId, task.taskListId, task.id),
                ) &&
                isVisibleTaskProjection(task) &&
                matches(task);
          }).toList();
          final hierarchy = await _taskHierarchy(rows);
          for (final row in rows) {
            final task = row.readTable(tasks);
            final actualParent = hierarchy.parentOf(task);
            var cyclic = false;
            if (parent != null) {
              if (actualParent?.id != parent.id) continue;
            } else if (actualParent != null && matches(actualParent)) {
              // A child belongs to its parent's page even if it sorts earlier.
              // Invalid cycles have no root and are emitted last, as in the
              // unpaginated hierarchy.
              cyclic = hierarchy.inCycle(task);
              if (!cyclic) continue;
            }
            final item = _taskItemFromRow(
              row,
              context.providers,
              context.accountDisplayNames,
              context.accountEmails,
              hierarchy,
            );
            if (!cyclic) accepted++;
            (cyclic ? cycles : best).add((
              task: task,
              item: item,
              hasChildren: hierarchy.hasChildren(task),
            ));
          }
          if (batch.length < batchSize || (ordered && accepted >= count)) {
            break;
          }
          if (!ordered) {
            after = batch.last.read(tasks.rowId);
          } else {
            offset += batch.length;
          }
        }
      }
      return best.ordered;
    }

    final items = <TaskScheduleItem>[];
    Future<void> emit(List<_AgendaCandidate> candidates) async {
      for (final candidate in candidates) {
        if (items.length > pageSize) return;
        final task = candidate.task;
        if (!emitted.add(_taskKey(task.accountId, task.taskListId, task.id))) {
          continue;
        }
        items.add(candidate.item);
        if (candidate.hasChildren && items.length <= pageSize) {
          await emit(await siblings(task, pageSize + 1 - items.length, runs));
        }
      }
    }

    await emit(await siblings(null, pageSize + 1, roots));
    // A cycle has no root. Only after exhausting the rooted trees can any
    // deferred, unvisited children belong on this page.
    if (hasParent != null && items.length <= pageSize) {
      await siblings(null, pageSize + 1, [(filter: hasParent, order: null)]);
    }
    await emit(cycles.ordered);
    return ScheduleTaskBucketPage(
      items: items.take(pageSize).toList(),
      hasMore: items.length > pageSize,
    );
  }

  // Exclude children before LIMIT when the parent can be resolved exactly
  // by the scoped primary key. DAV UIDs and provider-specific date/time
  // conversion still go through the full hierarchy and projection checks.
  Expression<bool>? _hasMatchingAgendaParent({
    required List<String> googleAccounts,
    required List<String> microsoftAccounts,
    required ScheduleTaskCompletion completion,
    required DateTime? before,
  }) {
    if (googleAccounts.isEmpty && microsoftAccounts.isEmpty) return null;
    final task = _database.tasks;
    final parent = task.createAlias('agenda_parent');
    // The outer row already establishes list visibility and selection.
    final lookup = _database.selectOnly(parent)
      ..addColumns([parent.id])
      ..where(parent.accountId.equalsExp(task.accountId))
      ..where(parent.taskListId.equalsExp(task.taskListId))
      ..where(parent.id.equalsExp(task.parent))
      ..where(
        _visibleTaskRow(
          parent,
          before == null ? completion : ScheduleTaskCompletion.open,
        ),
      )
      ..where(parent.recurrenceIdKey.isNull());
    if (before == null) {
      lookup.where(_taskNoDate(parent));
    } else {
      // Only suppress a root when the provider deadline is unambiguous.
      // Invalid dates and named zones stay on the Dart projection path.
      Expression<bool> earlierDay(Expression<String> day) =>
          day.isSmallerThanValue(_dateKey(before)) &
          FunctionCallExpression<String>('date', [
            day,
            const Constant('+0 days'),
          ]).equalsExp(day);

      Expression<bool> overdue =
          parent.accountId.isIn(googleAccounts) &
          earlierDay(parent.dueUtc.substr(1, 10));
      if (microsoftAccounts.isNotEmpty) {
        final due = _microsoftAgendaInstant(
          parent.microsoftDueDateTime,
          parent.microsoftDueTimeZone,
        );
        overdue =
            overdue |
            (parent.accountId.isIn(microsoftAccounts) &
                (earlierDay(parent.microsoftDueDateTime) |
                    due.isSmallerThanValue(before.microsecondsSinceEpoch)));
      }
      lookup.where(overdue);
    }
    return task.accountId.isIn([...googleAccounts, ...microsoftAccounts]) &
        task.parent.isNotNull() &
        task.parent.equals('').not() &
        existsQuery(lookup);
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
      capabilities:
          row.readTableOrNull(_database.accounts)?.authState == 'retired'
          ? ScheduleItemCapabilities.readOnly
          : _taskScheduleCapabilities(davCollection),
    );
  }

  // Resolve each generation in bulk. A list can use either provider IDs or
  // iCalendar UIDs, and the same identifier can exist in unrelated lists.
  Future<List<TypedResult>> _ancestorRows(
    Set<_TaskRef> needed,
    List<String> accountIds,
    ScheduleFilters filters, {
    bool includeUnselected = false,
  }) async {
    final tasks = _database.tasks;
    final visited = <_TaskRef>{};
    final result = <TypedResult>[];
    while (needed.isNotEmpty) {
      visited.addAll(needed);
      final next = <_TaskRef>{};
      for (final batch in needed.toList().slices(300)) {
        final ids = batch.map((ref) => ref.id).toSet();
        final query = _visibleTasks(
          accountIds,
          filters,
          includeUnselected: includeUnselected,
        )..where(tasks.id.isIn(ids) | tasks.icalUid.isIn(ids));
        for (final row in await query.get()) {
          final task = row.readTable(tasks);
          if (!isVisibleTaskProjection(task) ||
              !_references(task).any(needed.contains)) {
            continue;
          }
          result.add(row);
          next.addAll(_parentRefs(task).where((ref) => !visited.contains(ref)));
        }
      }
      needed = next;
    }
    return result;
  }

  Future<_TaskHierarchyContext> _taskHierarchy(
    List<TypedResult> visibleRows, {
    bool ancestorsLoaded = false,
  }) async {
    if (visibleRows.isEmpty) return _TaskHierarchyContext.empty;
    final tasks = _database.tasks;
    final visible = [for (final row in visibleRows) row.readTable(tasks)];
    final refs = visible.expand(_references).toSet();
    final accounts = visible.map((task) => task.accountId).toSet().toList();
    final missing = visible
        .expand(_parentRefs)
        .where((ref) => !refs.contains(ref))
        .toSet();
    final parents = ancestorsLoaded
        ? const <TypedResult>[]
        : await _ancestorRows(
            missing,
            accounts,
            const ScheduleFilters(),
            includeUnselected: true,
          );
    final hierarchy = _TaskHierarchyContext([
      ...visible,
      for (final row in parents) row.readTable(tasks),
    ]);
    // Only the presence of children is needed for the disclosure control.
    // Do not pull bodies, attachments or entire sibling lists into the page.
    for (final ids in refs.map((ref) => ref.id).toSet().toList().slices(300)) {
      final children = _database.selectOnly(tasks, distinct: true)
        ..addColumns([
          tasks.accountId,
          tasks.taskListId,
          tasks.parent,
          tasks.parentUid,
        ])
        ..where(
          tasks.accountId.isIn(accounts) &
              (tasks.parent.isIn(ids) | tasks.parentUid.isIn(ids)) &
              _visibleTaskRow(tasks),
        );
      for (final row in await children.get()) {
        hierarchy.markParent(
          row.read(tasks.accountId)!,
          row.read(tasks.taskListId)!,
          row.read(tasks.parent),
          row.read(tasks.parentUid),
        );
      }
    }
    return hierarchy;
  }

  Expression<bool> _visibleTaskRow(
    $TasksTable tasks, [
    ScheduleTaskCompletion completion = ScheduleTaskCompletion.all,
  ]) {
    final visible =
        tasks.pendingDelete.equals(false) &
        tasks.serverMissing.equals(false) &
        (tasks.deleted.isNull() | tasks.deleted.equals(false)) &
        (tasks.hidden.isNull() | tasks.hidden.equals(false));
    return switch (completion) {
      ScheduleTaskCompletion.all => visible,
      ScheduleTaskCompletion.completed =>
        visible & tasks.status.equals('completed'),
      ScheduleTaskCompletion.open =>
        visible &
            (tasks.status.isNull() |
                (tasks.status.equals('completed').not() &
                    tasks.status.lower().equals('cancelled').not())),
    };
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

  Expression<bool> _taskNoDate($TasksTable tasks) =>
      tasks.dueUtc.isNull() &
      tasks.microsoftStartDateTime.isNull() &
      tasks.microsoftDueDateTime.isNull();

  // A native DTSTART can differ from the legacy due_utc column. Leave
  // those rows and resolved instants to the iCalendar projection. Plain
  // date-only deadlines and genuinely undated tasks can stay in SQLite.
  Expression<bool> _nativeDavDate() {
    final tasks = _database.tasks;
    final metadata = coalesce([tasks.providerMetadataJson, const Constant('')]);
    return tasks.davCollectionId.isNotNull() &
        ((tasks.dueUtc.isNotNull() & tasks.dueUtc.length.equals(10).not()) |
            metadata.contains('"nativeStart"') |
            metadata.contains('"dueUtc"') |
            (tasks.dueUtc.isNull() & metadata.contains('"nativeDue"')));
  }

  // Written Microsoft times may be on a different day in the local zone.
  // Include the two adjacent days on either side of the date line, then
  // evaluate the exact instant using the original provider zone in Dart.
  String _providerDay(DateTime date, int days) =>
      _dateKey(DateTime(date.year, date.month, date.day + days));

  Expression<bool> _taskDeadlineBefore(DateTime before) {
    return _textBefore(_database.tasks.dueUtc, _dateKey(before)) |
        _textBefore(
          _database.tasks.microsoftDueDateTime,
          _providerDay(before, 2),
        );
  }

  Expression<bool> _taskScheduledInRange(ScheduleRange range) {
    final startKey = _providerDay(range.start, -2);
    final endKey = _providerDay(range.end, 2);
    return _textInRange(
          _database.tasks.dueUtc,
          _dateKey(range.start),
          _dateKey(range.end),
        ) |
        _textInRange(_database.tasks.microsoftStartDateTime, startKey, endKey) |
        _textInRange(_database.tasks.microsoftDueDateTime, startKey, endKey);
  }
}

/// Sort Microsoft UTC and explicit-offset values by instant. SQLite rounds
/// fractions to milliseconds, so parse whole seconds separately and retain
/// the same six fractional digits as Dart. A null key selects Dart projection.
Expression<int> _microsoftAgendaInstant(
  GeneratedColumn<String> timestamp,
  GeneratedColumn<String> timeZone,
) {
  final value = timestamp.name;
  final zone = timeZone.name;
  final offset = "substr($value, -6) GLOB '[+-][0-9][0-9]:[0-9][0-9]'";
  final suffix = "CASE WHEN $offset THEN substr($value, -6) ELSE 'Z' END";
  final wall =
      'CASE WHEN $offset THEN substr($value, 1, length($value) - 6) '
      "ELSE rtrim($value, 'Zz') END";
  return CustomExpression<int>("""
    (CASE WHEN $value GLOB '????-??-??T??:??:??*'
        AND ($offset OR $value LIKE '%Z' OR
             (substr($value, 20) NOT GLOB '*[+-]*'
              AND lower(trim($zone)) IN ('utc', 'etc/utc', 'gmt', 'etc/gmt')))
      THEN CAST(strftime('%s', substr($value, 1, 19) || $suffix) AS INTEGER) * 1000000
         + CAST(substr(substr($wall, 21) || '000000', 1, 6) AS INTEGER)
    END)
  """);
}

typedef _AgendaRun = ({Expression<bool> filter, List<OrderingTerm>? order});

typedef _AgendaCandidate = ({
  Task task,
  TaskScheduleItem item,
  bool hasChildren,
});

/// The worst retained match is at the front, so a projected batch can
/// replace it without sorting or retaining all other candidates.
final class _AgendaPrefix {
  _AgendaPrefix(this.limit);
  final int limit;
  final _items = HeapPriorityQueue<_AgendaCandidate>(
    (a, b) => compareScheduleItems(b.item, a.item),
  );
  bool get isFull => _items.length == limit;
  List<_AgendaCandidate> get ordered => _items.toList().reversed.toList();

  void add(_AgendaCandidate value) {
    if (isFull && compareScheduleItems(value.item, _items.first.item) >= 0) {
      return;
    }
    _items.add(value);
    if (_items.length > limit) _items.removeFirst();
  }
}

typedef _TaskRef = ({String account, String list, String id});

Iterable<_TaskRef> _references(Task task) sync* {
  yield (account: task.accountId, list: task.taskListId, id: task.id);
  if (task.icalUid?.isNotEmpty == true) {
    yield (account: task.accountId, list: task.taskListId, id: task.icalUid!);
  }
}

Iterable<_TaskRef> _parentRefs(Task task) sync* {
  for (final id in [task.parent, task.parentUid]) {
    if (id != null && id.isNotEmpty) {
      yield (account: task.accountId, list: task.taskListId, id: id);
    }
  }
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
    return _parents[key] = _resolveParent(
      task.accountId,
      task.taskListId,
      task.parent,
      task.parentUid,
    );
  }

  Task? _resolveParent(
    String account,
    String list,
    String? parentId,
    String? parentUid,
  ) {
    if (parentId != null && parentId.isNotEmpty) {
      final lookup = _taskKey(account, list, parentId);
      final match = _byId[lookup] ?? _byUid[lookup];
      if (match != null) return match;
    }
    if (parentUid == null || parentUid.isEmpty) return null;
    final lookup = _taskKey(account, list, parentUid);
    return _byUid[lookup] ?? _byId[lookup];
  }

  void markParent(
    String account,
    String list,
    String? parentId,
    String? parentUid,
  ) {
    final parent = _resolveParent(account, list, parentId, parentUid);
    if (parent != null) {
      _parentsWithChildren.add(_taskKey(account, list, parent.id));
    }
  }

  bool inCycle(Task task) {
    final visited = <String>{};
    Task? current = task;
    while (current != null) {
      if (!visited.add(current.id)) return true;
      current = parentOf(current);
    }
    return false;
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
