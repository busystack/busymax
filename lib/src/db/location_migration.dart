part of 'app_database.dart';

Future<void> migrateLocationData(Migrator migrator, AppDatabase db) async {
  // Older migrations may already rebuild a table using today's definition.
  for (final table in ['calendar_events', 'tasks']) {
    final columns = await db.customSelect('PRAGMA table_info($table)').get();
    if (columns.isEmpty) continue;
    for (final name in ['location_latitude', 'location_longitude']) {
      if (!columns.any((row) => row.read<String>('name') == name)) {
        await db.customStatement(
          'ALTER TABLE $table ADD COLUMN $name REAL NULL',
        );
      }
    }
  }
  await migrator.createTable(db.locationResolutions);
  // WebCal snapshots may contain many UIDs. Keep only one parsed feed or
  // a bounded page of DAV resources in memory, never all account documents.
  final events = db.calendarEvents;
  final tasks = db.tasks;
  final feeds = db.webCalSubscriptions;
  final subscriptions = await (db.selectOnly(
    feeds,
  )..addColumns([feeds.calendarSourceId])).get();
  for (final subscription in subscriptions) {
    final id = subscription.read(feeds.calendarSourceId)!;
    final feed =
        await (db.selectOnly(feeds)
              ..addColumns([feeds.snapshotIcsBody])
              ..where(feeds.calendarSourceId.equals(id)))
            .getSingle();
    final index = _locationIndex(feed.read(feeds.snapshotIcsBody)!);
    final rows =
        await (db.select(events)..where(
              (e) => e.calendarSourceId.equals(id) & e.davObjectId.isNull(),
            ))
            .get();
    for (final row in rows) {
      await _writeEventPoint(
        db,
        row.id,
        _icalPoint(
          index[('VEVENT', row.icalUid)],
          row.recurrenceIdKey,
          row.occurrenceKey,
        ),
      );
    }
  }

  final hasTasks = await _hasTable(db, 'tasks');
  final objects = db.davObjects;
  String? after;
  while (true) {
    final query = db.selectOnly(objects)
      ..addColumns([objects.id, objects.rawIcsBody])
      ..orderBy([OrderingTerm.asc(objects.id)])
      ..limit(100);
    if (after != null) query.where(objects.id.isBiggerThanValue(after));
    final page = await query.get();
    if (page.isEmpty) break;
    after = page.last.read(objects.id)!;
    final documents = {
      for (final row in page)
        row.read(objects.id)!: row.read(objects.rawIcsBody)!,
    };
    final parsed = <String, _LocationIndex>{};
    _LocationIndex index(String id) =>
        parsed.putIfAbsent(id, () => _locationIndex(documents[id]!));
    final eventRows = await (db.select(
      events,
    )..where((e) => e.davObjectId.isIn(documents.keys))).get();
    for (final row in eventRows) {
      await _writeEventPoint(
        db,
        row.id,
        _icalPoint(
          index(row.davObjectId!)[('VEVENT', row.icalUid)],
          row.recurrenceIdKey,
          row.occurrenceKey,
        ),
      );
    }
    if (!hasTasks) continue;
    final taskRows = await (db.select(
      tasks,
    )..where((t) => t.davObjectId.isIn(documents.keys))).get();
    for (final row in taskRows) {
      final point = _icalPoint(
        index(row.davObjectId!)[('VTODO', row.icalUid)],
        row.recurrenceIdKey,
        row.recurrenceIdKey,
      );
      if (point == null) continue;
      await (db.update(tasks)..where(
            (t) =>
                t.accountId.equals(row.accountId) &
                t.taskListId.equals(row.taskListId) &
                t.id.equals(row.id),
          ))
          .write(
            TasksCompanion(
              locationLatitude: Value(point.latitude),
              locationLongitude: Value(point.longitude),
            ),
          );
    }
  }

  after = null;
  while (true) {
    final query = db.selectOnly(events)
      ..addColumns([events.id, events.rawJson])
      ..where(events.provider.equals('microsoft') & events.rawJson.isNotNull())
      ..orderBy([OrderingTerm.asc(events.id)])
      ..limit(100);
    if (after != null) query.where(events.id.isBiggerThanValue(after));
    final page = await query.get();
    if (page.isEmpty) break;
    after = page.last.read(events.id)!;
    for (final row in page) {
      GeographicPoint? point;
      try {
        final raw = jsonDecode(row.read(events.rawJson)!);
        if (raw is Map && raw['location'] is Map) {
          point = GeographicPoint.fromJson(
            (raw['location'] as Map)['coordinates'],
          );
        }
      } on FormatException {
        // Preserve the event even if its provider metadata is malformed.
        continue;
      }
      await _writeEventPoint(db, row.read(events.id)!, point);
    }
  }
}

Future<void> _writeEventPoint(
  AppDatabase db,
  String id,
  GeographicPoint? point,
) async {
  if (point == null) return;
  await (db.update(db.calendarEvents)..where((e) => e.id.equals(id))).write(
    CalendarEventsCompanion(
      locationLatitude: Value(point.latitude),
      locationLongitude: Value(point.longitude),
    ),
  );
}

typedef _LocationIndex = Map<(String, String?), List<IcalSemanticComponent>>;

_LocationIndex _locationIndex(String raw) {
  final index = <(String, String?), List<IcalSemanticComponent>>{};
  try {
    final document = IcalDocument.parse(raw);
    for (final component in document.calendarComponents) {
      if (component.name != 'VEVENT' && component.name != 'VTODO') continue;
      try {
        final item = IcalSemanticComponent.fromDocumentComponent(component);
        if (item.uid != null) {
          (index[(item.componentType, item.uid)] ??= []).add(item);
        }
      } on Object {
        // A malformed sibling must not hide the other UIDs in the snapshot.
      }
    }
  } on Object {
    // This upgrade only recovers optional native coordinates.
  }
  return index;
}

GeographicPoint? _icalPoint(
  List<IcalSemanticComponent>? components,
  String? recurrence,
  String? occurrence,
) {
  if (components == null) return null;
  IcalSemanticComponent? master, exact, inherited;
  for (final c in components) {
    if (c.recurrenceIdKey == null) master = c;
    if (recurrence != null && c.recurrenceIdKey == recurrence) exact = c;
    if (occurrence != null &&
        c.recurrenceRange == 'THISANDFUTURE' &&
        c.recurrenceIdKey != null &&
        c.recurrenceIdKey!.compareTo(occurrence) <= 0 &&
        (inherited == null ||
            c.recurrenceIdKey!.compareTo(inherited.recurrenceIdKey!) > 0)) {
      inherited = c;
    }
  }
  return effectiveIcalLocationPoint([exact, inherited, master]);
}

/// SQLite guards all update paths, including sync and account/list deletion.
/// Reprojection and replacement flows explicitly transfer valid associations.
Future<void> createLocationLifecycleTriggers(AppDatabase db) async {
  for (final (kind, table, source, location, deleted) in [
    (
      'event',
      'calendar_events',
      'calendar_source_id',
      'location',
      'is_deleted',
    ),
    ('task', 'tasks', 'task_list_id', 'task_location', 'pending_delete'),
  ]) {
    if ((await db.customSelect('PRAGMA table_info($table)').get()).isEmpty) {
      continue;
    }
    final owner =
        "kind = '$kind' AND account_id = OLD.account_id AND source_id = OLD.$source AND item_id = OLD.id";
    await db.customStatement(
      'CREATE TRIGGER IF NOT EXISTS location_${kind}_delete AFTER DELETE ON $table BEGIN DELETE FROM location_resolutions WHERE $owner; END',
    );
    await db.customStatement(
      'CREATE TRIGGER IF NOT EXISTS location_${kind}_invalidate AFTER UPDATE OF $location, $deleted ON $table WHEN NEW.$location IS NOT OLD.$location OR NEW.$deleted = 1 BEGIN DELETE FROM location_resolutions WHERE $owner; END',
    );
    await db.customStatement(
      'CREATE TRIGGER IF NOT EXISTS location_${kind}_identity AFTER UPDATE OF id, account_id, $source ON $table BEGIN UPDATE OR REPLACE location_resolutions SET account_id = NEW.account_id, source_id = NEW.$source, item_id = NEW.id WHERE $owner; END',
    );
  }
}
