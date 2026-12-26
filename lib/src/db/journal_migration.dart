part of 'app_database.dart';

/// Historical upgrades never construct a sync repository or evaluate editor
/// policies. The component index for v27 belongs to parser profile 2 even
/// after the live import profile changes.
final class _JournalMigrations {
  const _JournalMigrations(this._database);
  final AppDatabase _database;
  static const _parserProfileV27 = 2;

  /// Migrates previously opaque journal resources using only persisted bytes.
  /// The upgrade owns the transaction and leaves sync state and ETags intact.
  Future<void> backfillV27() async {
    final objects = _database.davObjects;
    String? lastId;
    while (true) {
      final query = _database.select(objects)
        ..where(
          (row) =>
              row.dominantComponentType.equals('VJOURNAL') &
              row.serverDeleted.not(),
        )
        ..orderBy([(row) => OrderingTerm.asc(row.id)])
        ..limit(100);
      if (lastId != null) {
        query.where((row) => row.id.isBiggerThanValue(lastId!));
      }
      final candidates = await query.get();
      if (candidates.isEmpty) return;
      lastId = candidates.last.id;
      for (final object in candidates) {
        try {
          final semantic = IcalSemanticDocument.parse(object.rawIcsBody);
          final keys = <String?>{};
          if (semantic.dominantComponentType != 'VJOURNAL' ||
              semantic.components.any(
                (entry) => !keys.add(entry.recurrenceIdKey),
              )) {
            throw const DavException(
              kind: DavErrorKind.invalidCalendarData,
              code: 'IcalInvalidJournalRecurrenceSet',
              safeMessage: 'The journal has ambiguous recurrence identities.',
            );
          }
          final componentIds = await _database.replaceDavComponentIndex(
            object.id,
            semantic.buildIndex(profileVersion: _parserProfileV27),
            newId: const Uuid().v4,
          );
          await _database.writeJournalProjection(
            object.accountId,
            object.collectionId,
            object.id,
            semantic,
            componentIds,
          );
          await (_database.update(
            _database.davObjects,
          )..where((row) => row.id.equals(object.id))).write(
            DavObjectsCompanion(
              componentMask: Value(semantic.componentMask),
              primaryUid: Value(semantic.primaryUid),
              semanticHash: Value(semantic.semanticHash),
              parserVersion: const Value(_parserProfileV27),
            ),
          );
        } on DavException catch (error) {
          await (_database.update(
            _database.davObjects,
          )..where((row) => row.id.equals(object.id))).write(
            DavObjectsCompanion(
              lastParseStatus: const Value('projection_failed'),
              lastParseErrorCode: Value(error.code),
            ),
          );
        }
      }
    }
  }

  /// Schema 29 adds only a recurrence hint. Leave component identities,
  /// pending projections and raw resources intact while classifying old rows.
  Future<void> backfillV29() async {
    final objects = _database.davObjects;
    final entries = _database.davJournalEntries;
    final journalIds = _database.selectOnly(entries)
      ..addColumns([entries.davObjectId]);
    String? after;
    while (true) {
      final query = _database.selectOnly(objects)
        ..addColumns([objects.id, objects.rawIcsBody])
        ..where(objects.id.isInQuery(journalIds))
        ..orderBy([OrderingTerm.asc(objects.id)])
        ..limit(100);
      if (after != null) query.where(objects.id.isBiggerThanValue(after));
      final page = await query.get();
      if (page.isEmpty) return;
      final simple = <String>[];
      for (final row in page) {
        try {
          final document = IcalSemanticDocument.parse(
            row.read(objects.rawIcsBody)!,
          );
          if (document.dominantComponentType == 'VJOURNAL' &&
              !document.isRecurring) {
            simple.add(row.read(objects.id)!);
          }
        } on DavException {
          // Retain the conservative default for malformed legacy resources.
        }
      }
      if (simple.isNotEmpty) {
        await (_database.update(entries)
              ..where((e) => e.davObjectId.isIn(simple)))
            .write(const DavJournalEntriesCompanion(recurring: Value(false)));
      }
      after = page.last.read(objects.id)!;
    }
  }
}
