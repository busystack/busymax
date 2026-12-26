import 'dart:async';

import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/features/accounts/data/accounts_repository.dart';
import 'package:busymax/src/features/task_lists/data/task_lists_repository.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:drift/drift.dart' show TableUpdate, Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final class _ObservedLists extends TaskListsRepository {
  _ObservedLists({required super.database, required super.accountId});

  var subscriptions = 0;
  var emissions = 0;

  @override
  Stream<List<TaskListEntity>> watchTaskLists() {
    subscriptions++;
    return super.watchTaskLists().map((lists) {
      emissions++;
      return lists;
    });
  }
}

void main() {
  test('schedule and account inventory share updates without reading on journal changes', () async {
    final db = AppDatabase.memoryForTests();
    addTearDown(db.close);
    const id = 'account';
    final accounts = AccountsRepository(database: db);
    await accounts.upsertSignedInAccount(
      id: id,
      provider: BusyProvider.google,
      grantedScopes: 'calendar tasks',
    );
    final lists = _ObservedLists(database: db, accountId: id);
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        taskListsRepositoryForAccountProvider(id).overrideWithValue(lists),
      ],
    );
    addTearDown(container.dispose);

    final individual = container.listen(
      scheduleTaskListsForAccountProvider(id),
      (_, _) {},
    );
    final renamed = Completer<void>();
    final aggregate = container.listen(scheduleTaskListsProvider, (_, next) {
      if (!renamed.isCompleted &&
          next.valueOrNull?.firstOrNull?.title == 'Renamed') {
        renamed.complete();
      }
    });
    expect(await container.read(scheduleTaskListsProvider.future), isEmpty);
    expect(individual.read().requireValue, isEmpty);
    await container.pump();
    final initialEmissions = lists.emissions;
    expect(initialEmissions, isPositive);
    db.notifyUpdates({TableUpdate.onTable(db.davJournalEntries)});
    await container.pump();
    expect(lists.emissions, initialEmissions);

    final now = DateTime.utc(2026).toIso8601String();
    await db.taskListsDao.upsertTaskList(
      TaskListsCompanion.insert(
        id: 'list',
        accountId: id,
        title: 'Tasks',
        rawJson: '{}',
        createdLocalAtUtc: now,
        updatedLocalAtUtc: now,
      ),
    );
    await (db.update(db.taskLists)..where((row) => row.id.equals('list')))
        .write(const TaskListsCompanion(title: Value('Renamed')));
    await renamed.future.timeout(const Duration(seconds: 5));
    expect(aggregate.read().requireValue.single.title, 'Renamed');
    expect(individual.read().requireValue.single.title, 'Renamed');
    expect(lists.subscriptions, 1);
  });
}
