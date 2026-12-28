part of 'app_database.dart';

String davComponentKey(String type, String uid, String? recurrenceIdKey) =>
    '$type\u0000$uid\u0000${recurrenceIdKey ?? ''}';

/// Persistence of pre-parsed component identities. Callers choose their parser
/// profile and supply the IDs for new components inside their own transaction.
extension DavProjectionRows on AppDatabase {
  Future<Map<String, String>> replaceDavComponentIndex(
    String objectId,
    List<IcalComponentIndexEntry> entries, {
    required String Function() newId,
  }) async {
    final existing = await (select(
      davObjectComponents,
    )..where((row) => row.davObjectId.equals(objectId))).get();
    final existingIds = {
      for (final row in existing)
        davComponentKey(row.componentType, row.uid, row.recurrenceIdKey):
            row.id,
    };
    final returnedIds = <String>{};
    final result = <String, String>{};
    for (final entry in entries) {
      final key = davComponentKey(
        entry.componentType,
        entry.uid,
        entry.recurrenceIdKey,
      );
      final id = existingIds[key] ?? newId();
      returnedIds.add(id);
      result[key] = id;
      await into(davObjectComponents).insertOnConflictUpdate(
        DavObjectComponentsCompanion.insert(
          id: id,
          davObjectId: objectId,
          componentType: entry.componentType,
          uid: entry.uid,
          recurrenceIdKey: Value(entry.recurrenceIdKey),
          sequence: Value(entry.sequence),
          dtstampUtc: Value(entry.dtstampUtc),
          lastModifiedUtc: Value(entry.lastModifiedUtc),
          semanticHash: entry.semanticHash,
          parserProfileVersion: Value(entry.parserProfileVersion),
        ),
      );
    }
    await (delete(davObjectComponents)..where(
          (row) =>
              row.davObjectId.equals(objectId) & row.id.isNotIn(returnedIds),
        ))
        .go();
    return result;
  }

  Future<void> writeJournalProjection(
    String accountId,
    String collectionId,
    String objectId,
    IcalSemanticDocument semantic,
    Map<String, String> componentIds,
  ) async {
    await batch((batch) {
      for (final component in semantic.components) {
        final journal = component.documentComponent;
        final start = component.start;
        batch.insert(
          davJournalEntries,
          DavJournalEntriesCompanion.insert(
            componentId:
                componentIds[davComponentKey(
                  component.componentType,
                  component.uid!,
                  component.recurrenceIdKey,
                )]!,
            davObjectId: objectId,
            collectionId: collectionId,
            accountId: accountId,
            uid: component.uid!,
            recurrenceIdKey: Value(component.recurrenceIdKey),
            title: Value(journal.firstProperty('SUMMARY')?.decodedTextValue),
            searchText: journalSearchText(journal),
            status: Value(journal.firstProperty('STATUS')?.rawValue),
            startKind: Value(start?.kind.name),
            startValue: Value(start?.rawValue),
            startTimeZone: Value(start?.timeZoneId),
            recurring: Value(semantic.isRecurring),
          ),
        );
      }
    });
  }
}
