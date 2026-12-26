import 'dart:async';

import 'package:busymax/src/features/tasks/data/tasks_repository.dart';
import 'package:busymax/src/features/tasks/domain/task_mutation_result.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/schedule/schedule_item.dart';
import 'package:busymax/src/schedule/schedule_task_mutations.dart';
import 'package:busymax/src/schedule/task_list_mutation_intent.dart';
import 'package:flutter_test/flutter_test.dart';

final class _Tasks extends Fake implements TasksRepository {
  final writes = <(String, String, TaskPatchInput, Completer<void>)>[];

  @override
  Future<void> patchTask(String list, String id, TaskPatchInput patch) {
    final done = Completer<void>();
    writes.add((list, id, patch, done));
    return done.future;
  }
}

TaskScheduleItem _row(String list, {bool editable = true}) => TaskScheduleItem(
  id: 'same-id',
  accountId: 'account',
  sourceId: list,
  provider: BusyProvider.google,
  title: 'Title',
  completed: false,
  allDay: true,
  occurrenceKey: 'occurrence-1',
  capabilities: editable
      ? ScheduleItemCapabilities.editable
      : ScheduleItemCapabilities.readOnly,
);

void main() {
  for (final includeTimestamp in [true, false]) {
    test(
      'completion isolates lists and preserves newer feedback (timestamp $includeTimestamp)',
      () async {
        final tasks = _Tasks();
        final mutations = ScheduleTaskMutations(
          repositoryFor: (id) {
            expect(id, 'account');
            return tasks;
          },
          includeCompletedTimestamp: includeTimestamp,
          onChanged: () {},
        );
        expect(
          await mutations.setCompleted(_row('a', editable: false), true),
          isFalse,
        );
        final old = mutations.setCompleted(_row('a'), true);
        expect(await mutations.setCompleted(_row('a'), true), isFalse);
        final first = mutations.current!;
        final latest = mutations.setCompleted(_row('b'), true);
        expect(tasks.writes.map((w) => w.$1), ['a', 'b']);
        final patch = tasks.writes.first.$3;
        expect(patch.observedOccurrenceKey, 'occurrence-1');
        expect(patch.completionIntent, isTrue);
        expect(patch.fields.containsKey('completed'), includeTimestamp);
        final failed = expectLater(old, throwsStateError);
        tasks.writes.first.$4.completeError(StateError('offline'));
        await failed;
        mutations.consume(first);
        expect(mutations.current?.taskListId, 'b');
        expect(mutations.pending, {mutations.current!.taskKey});
        tasks.writes.last.$4.complete();
        expect(await latest, isTrue);
        expect(mutations.pending, isEmpty);
        mutations.consume(mutations.current!);
        expect(mutations.current, isNull);
      },
    );
  }

  test(
    'the editor reports one insertion for a duplicate across start and commit',
    () {
      int changes = 0;
      final mutations = ScheduleTaskMutations(
        repositoryFor: (_) => _Tasks(),
        onChanged: () => changes++,
      );
      const result = TaskMutationResult(
        kind: TaskMutationKind.duplicated,
        accountId: 'a',
        taskListId: 'list',
        taskId: 'old',
        createdTaskId: 'new',
      );
      mutations.fromEditor(result);
      mutations.fromEditor(result);
      expect(changes, 1);
      expect(
        mutations.current?.presentation,
        TaskListMutationPresentation.insertion,
      );
      expect(mutations.current?.taskId, 'new');
    },
  );
}
