import 'package:drift/drift.dart';

import 'app_database.dart';

enum CreationKind { event, task }

/// The external provider positively rejected the insertion.
final class ExternalEventCreationRejected implements Exception {
  const ExternalEventCreationRejected(this.cause);

  final Object cause;

  @override
  String toString() => cause.toString();
}

/// Keeps submission identity separate from an item's mutable provider identity.
final class CreationReceiptStore {
  const CreationReceiptStore(this._database);

  final AppDatabase _database;

  Future<bool> hasCommitted(CreationKind kind, String id) async =>
      (await _receipt(kind, id).getSingleOrNull())?.resultId != null;

  Future<bool> hasExternalEventAttempt(String id) async =>
      await _receipt(CreationKind.event, id).getSingleOrNull() != null;

  Future<({String resultId, bool created})> createOnce({
    required CreationKind kind,
    required String id,
    required Future<String> Function() create,
  }) => _database.transaction(() async {
    // Start with a write so two connections cannot both read an empty receipt
    // and attempt to promote their read transactions to writers.
    await _database
        .into(_database.creationReceipts)
        .insert(
          CreationReceiptsCompanion.insert(kind: kind.name, creationId: id),
          mode: InsertMode.insertOrIgnore,
        );
    final receipt = _receipt(kind, id);
    final existing = await receipt.getSingle();
    if (existing.resultId case final resultId?) {
      return (resultId: resultId, created: false);
    }

    final resultId = await create();
    await (_database.update(_database.creationReceipts)..where(
          (row) => row.kind.equals(kind.name) & row.creationId.equals(id),
        ))
        .write(CreationReceiptsCompanion(resultId: Value(resultId)));
    return (resultId: resultId, created: true);
  });

  /// Reserve before crossing a database boundary. An existing reservation
  /// without a result may already have committed in the external provider.
  Future<void> createExternalEventOnce({
    required String id,
    required String resultId,
    required Future<void> Function({required bool recoverOnly}) create,
    bool recoveryOnly = false,
  }) async {
    if (recoveryOnly && !await hasExternalEventAttempt(id)) {
      throw ExternalEventCreationRejected(
        StateError('The original attempt was rejected. Save again to retry.'),
      );
    }
    final inserted = recoveryOnly
        ? 0
        : await _database.customUpdate(
            "INSERT OR IGNORE INTO creation_receipts (kind, creation_id) VALUES ('event', ?)",
            variables: [Variable(id)],
            updates: {_database.creationReceipts},
            updateKind: UpdateKind.insert,
          );
    if (await hasCommitted(CreationKind.event, id)) return;

    try {
      await create(recoverOnly: inserted == 0);
    } on ExternalEventCreationRejected {
      // A failed lookup says nothing about the earlier insertion. Only its
      // original caller can release the reservation on a confirmed rejection.
      if (inserted != 0) {
        await (_database.delete(_database.creationReceipts)..where(
              (row) =>
                  row.kind.equals('event') &
                  row.creationId.equals(id) &
                  row.resultId.isNull(),
            ))
            .go();
      }
      rethrow;
    }
    await (_database.update(
          _database.creationReceipts,
        )..where((row) => row.kind.equals('event') & row.creationId.equals(id)))
        .write(CreationReceiptsCompanion(resultId: Value(resultId)));
  }

  SimpleSelectStatement<$CreationReceiptsTable, CreationReceipt> _receipt(
    CreationKind kind,
    String id,
  ) => _database.select(_database.creationReceipts)
    ..where((row) => row.kind.equals(kind.name) & row.creationId.equals(id));
}
