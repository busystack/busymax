import 'package:busymax/src/providers/busy_provider.dart';
import 'package:drift/drift.dart';

import '../../../core/time/stored_temporal_projection.dart';
import '../../../db/app_database.dart';
import '../../../db/calendar_event_bounds.dart';
import '../../maps/data/location_resolution_repository.dart';
import 'calendar_identity.dart';

final class CalendarSyncStore {
  const CalendarSyncStore(this._database, this._now);
  final AppDatabase _database;
  final DateTime Function() _now;

  Future<void> saveSyncState({
    required String accountId,
    required BusyProvider provider,
    required String syncKind,
    String? calendarSourceId,
    String? rangeStart,
    String? rangeEnd,
    required String cursorKind,
    required String cursorValue,
    bool full = false,
    String? lastError,
    String? stateJson,
  }) async {
    final id = CalendarIdentity.syncStateId(
      accountId: accountId,
      provider: provider,
      syncKind: syncKind,
      calendarSourceId: calendarSourceId,
    );
    final now = _now().millisecondsSinceEpoch;
    await _database.transaction(() async {
      // Older releases keyed state by exact range bounds. Remove those rows
      // before inserting the stable scope key; the legacy unique index still
      // includes the range columns.
      await (_database.delete(_database.syncCursors)..where((row) {
            final sameSource = calendarSourceId == null
                ? row.projectionSourceId.isNull()
                : row.projectionSourceId.equals(calendarSourceId);
            return row.accountId.equals(accountId) &
                row.provider.equals(provider.storageValue) &
                row.syncScopeKind.equals(syncKind) &
                sameSource &
                row.id.equals(id).not();
          }))
          .go();
      await _database
          .into(_database.syncCursors)
          .insertOnConflictUpdate(
            SyncCursorsCompanion.insert(
              id: id,
              accountId: accountId,
              projectionSourceId: Value(calendarSourceId),
              provider: provider.storageValue,
              transport: 'rest',
              syncScopeKind: syncKind,
              cursorKind: cursorKind,
              cursorValue: cursorValue,
              rangeStart: Value(rangeStart),
              rangeEnd: Value(rangeEnd),
              baselineGeneration: Value(full ? now : 0),
              lastCompleteSyncAt: Value(now),
              lastFailureCode: Value(lastError),
              stateJson: Value(stateJson),
            ),
          );
    });
  }

  /// Publish the cursor only with the membership it describes. A delta has
  /// no membership snapshot (null), whereas an empty snapshot removes all
  /// clean events in the window. Network requests have already completed.
  Future<void> commitEventSync({
    required String accountId,
    required BusyProvider provider,
    required String providerCalendarId,
    required String syncKind,
    required DateTime rangeStart,
    required DateTime rangeEnd,
    required Set<String>? returnedLocalEventIds,
    required String cursorKind,
    required String cursorValue,
    String? stateJson,
  }) => _database.transaction(() async {
    final source = CalendarIdentity.sourceId(
      accountId: accountId,
      provider: provider,
      providerCalendarId: providerCalendarId,
    );
    if (returnedLocalEventIds != null) {
      await _markMissingEventsDeleted(
        accountId: accountId,
        source: source,
        rangeStart: rangeStart,
        rangeEnd: rangeEnd,
        returnedLocalEventIds: returnedLocalEventIds,
      );
    }
    await saveSyncState(
      accountId: accountId,
      provider: provider,
      syncKind: syncKind,
      calendarSourceId: source,
      rangeStart: rangeStart.toIso8601String(),
      rangeEnd: rangeEnd.toIso8601String(),
      cursorKind: cursorKind,
      cursorValue: cursorValue,
      full: returnedLocalEventIds != null,
      stateJson: stateJson,
    );
  });

  // The enclosing transaction keeps the eligibility check and tombstones
  // together even when the UI edits a row during synchronization.
  Future<void> _markMissingEventsDeleted({
    required String accountId,
    required String source,
    required DateTime rangeStart,
    required DateTime rangeEnd,
    required Set<String> returnedLocalEventIds,
  }) async {
    final events = _database.calendarEvents;
    final pending = _database.pendingOps;
    final mutations = _database.selectOnly(pending)
      ..addColumns([pending.eventId])
      ..where(
        pending.accountId.equals(accountId) &
            pending.entityType.equals('event') &
            pending.eventId.isNotNull(),
      );
    final rows =
        await (_database.select(events)..where(
              (row) =>
                  row.accountId.equals(accountId) &
                  row.calendarSourceId.equals(source) &
                  row.syncStatus.equals('synced') &
                  row.isDeleted.equals(false) &
                  calendarEventCandidates(rangeStart, rangeEnd) &
                  row.id.isInQuery(mutations).not(),
            ))
            .get();
    final missing = [
      for (final row in rows)
        if (!returnedLocalEventIds.contains(row.id) &&
            storedCalendarEventOverlapsUtcRange(row, rangeStart, rangeEnd))
          row.id,
    ];
    if (missing.isEmpty) return;
    final deletion = CalendarEventsCompanion(
      isDeleted: const Value(true),
      updatedAtLocal: Value(_now().millisecondsSinceEpoch),
    );
    await _database.batch((batch) {
      for (final id in missing) {
        batch.update(events, deletion, where: (row) => row.id.equals(id));
      }
    });
  }

  /// Applies a confirmed Microsoft deletion to its existing scoped identity.
  /// ID-only calendar-view markers must not create a second occurrence row.
  Future<String?> markMicrosoftRemovedEventDeleted({
    required String accountId,
    required String providerCalendarId,
    required String providerEventId,
  }) => _markRemovedEventDeleted(
    accountId: accountId,
    provider: BusyProvider.microsoft,
    providerCalendarId: providerCalendarId,
    providerEventId: providerEventId,
  );

  /// Google deleted resources may only carry an ID, without the cached
  /// occurrence's originalStartTime. Retire that scoped identity in place.
  Future<String?> markGoogleRemovedEventDeleted({
    required String accountId,
    required String providerCalendarId,
    required String providerEventId,
  }) => _markRemovedEventDeleted(
    accountId: accountId,
    provider: BusyProvider.google,
    providerCalendarId: providerCalendarId,
    providerEventId: providerEventId,
  );

  Future<String?> _markRemovedEventDeleted({
    required String accountId,
    required BusyProvider provider,
    required String providerCalendarId,
    required String providerEventId,
  }) async {
    final scopedSourceId = CalendarIdentity.sourceId(
      accountId: accountId,
      provider: provider,
      providerCalendarId: providerCalendarId,
    );
    return _database.transaction(() async {
      final matches =
          await (_database.select(_database.calendarEvents)..where(
                (row) =>
                    row.accountId.equals(accountId) &
                    row.calendarSourceId.equals(scopedSourceId) &
                    row.provider.equals(provider.storageValue) &
                    row.providerEventId.equals(providerEventId) &
                    row.isDeleted.equals(false),
              ))
              .get();
      if (matches.isEmpty) return null;
      if (matches.length != 1) {
        throw StateError(
          'Ambiguous ${provider.displayName} event removal identity.',
        );
      }
      final match = matches.single;
      if (match.syncStatus != 'synced') return null;
      final pending =
          await (_database.select(_database.pendingOps)
                ..where(
                  (row) =>
                      row.accountId.equals(accountId) &
                      row.entityType.equals('event') &
                      row.eventId.equals(match.id),
                )
                ..limit(1))
              .getSingleOrNull();
      if (pending != null) return null;
      await (_database.update(
        _database.calendarEvents,
      )..where((row) => row.id.equals(match.id))).write(
        CalendarEventsCompanion(
          isDeleted: const Value(true),
          updatedAtLocal: Value(_now().millisecondsSinceEpoch),
        ),
      );
      return match.id;
    });
  }

  Future<void> markExpandedRecurringMastersDeleted({
    required String accountId,
    required BusyProvider provider,
    required String providerCalendarId,
    required Set<String> providerRecurringEventIds,
  }) async {
    if (providerRecurringEventIds.isEmpty) {
      return;
    }
    final source = CalendarIdentity.sourceId(
      accountId: accountId,
      provider: provider,
      providerCalendarId: providerCalendarId,
    );
    await _database.transaction(() async {
      final masters =
          await (_database.select(_database.calendarEvents)..where(
                (row) =>
                    row.accountId.equals(accountId) &
                    row.calendarSourceId.equals(source) &
                    row.provider.equals(provider.storageValue) &
                    row.providerEventId.isIn(providerRecurringEventIds) &
                    row.providerRecurringEventId.isNull() &
                    row.syncStatus.equals('synced') &
                    row.isDeleted.equals(false),
              ))
              .get();
      if (masters.isEmpty) return;

      if (provider == BusyProvider.google) {
        final resolutions = LocationResolutionRepository(_database);
        for (final master in masters) {
          await resolutions.reconcileGoogleSeriesMaster(master);
        }
      }

      await (_database.update(
        _database.calendarEvents,
      )..where((row) => row.id.isIn(masters.map((master) => master.id)))).write(
        CalendarEventsCompanion(
          isDeleted: const Value(true),
          syncStatus: const Value('synced'),
          updatedAtLocal: Value(_now().millisecondsSinceEpoch),
        ),
      );
    });
  }

  Future<SyncCursor?> syncState({
    required String accountId,
    required BusyProvider provider,
    required String syncKind,
    String? calendarSourceId,
  }) {
    final id = CalendarIdentity.syncStateId(
      accountId: accountId,
      provider: provider,
      syncKind: syncKind,
      calendarSourceId: calendarSourceId,
    );
    return (_database.select(
      _database.syncCursors,
    )..where((row) => row.id.equals(id))).getSingleOrNull();
  }
}
