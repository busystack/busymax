import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The fixture owns an explicitly supplied database. Otherwise each provider
/// scope owns a lazy, isolated SQLite database for its entire lifetime.
Override testDatabaseOverride([AppDatabase? database]) {
  if (database != null) return databaseProvider.overrideWithValue(database);
  return databaseProvider.overrideWith((ref) {
    final memory = AppDatabase.memoryForTests();
    ref.onDispose(memory.close);
    return memory;
  });
}
