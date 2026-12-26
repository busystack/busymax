import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/repository_providers.dart';
import '../data/tasks_repository.dart';

typedef TaskEditorKey = ({String accountId, String listId, String taskId});

final editorTaskProvider = StreamProvider.autoDispose
    .family<TaskEntity?, TaskEditorKey>(
      (ref, key) => ref
          .watch(tasksRepositoryForAccountProvider(key.accountId))
          .watchTask(key.listId, key.taskId),
    );

final taskCategorySuggestionsProvider = StreamProvider.autoDispose
    .family<List<String>, String>(
      (ref, accountId) => ref
          .watch(tasksRepositoryForAccountProvider(accountId))
          .watchCategorySuggestions(),
    );

final taskHierarchyProvider = StreamProvider.autoDispose
    .family<TaskHierarchySnapshot, TaskEditorKey>(
      (ref, key) => ref
          .watch(tasksRepositoryForAccountProvider(key.accountId))
          .watchTaskHierarchy(key.listId, key.taskId),
    );
