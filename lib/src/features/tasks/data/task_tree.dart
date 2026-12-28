import '../../../db/app_database.dart';
import 'task_entity.dart';

bool matchesTaskFilter(Task row, TaskViewFilter filter, {TaskList? taskList}) {
  if (!isVisibleTaskProjection(row)) return false;
  if (!filter.showCompleted && row.status == 'completed') {
    return false;
  }
  if (!filter.showDeleted && row.deleted == true) {
    return false;
  }
  if (!filter.showHidden && row.hidden == true) {
    return false;
  }
  if (!filter.showAssigned && row.assignmentInfoJson != null) {
    return false;
  }
  return _matchesSearch(row, filter.searchQuery, taskList: taskList);
}

bool _matchesSearch(Task row, String query, {TaskList? taskList}) {
  final normalizedQuery = query.trim().toLowerCase();
  if (normalizedQuery.isEmpty) {
    return true;
  }

  return [
    row.title,
    row.notes,
    row.bodyContent,
    row.categoriesJson,
    taskList?.title,
  ].whereType<String>().any(
    (value) => value.toLowerCase().contains(normalizedQuery),
  );
}

List<TaskTreeNode> buildTaskTree(List<TaskEntity> tasks) {
  final byId = {for (final task in tasks) task.id: task};
  final byUid = {
    for (final task in tasks)
      if (task.icalUid != null && task.icalUid!.isNotEmpty) task.icalUid!: task,
  };
  TaskEntity? parentOf(TaskEntity task) {
    final parentId = task.parent;
    final parentUid = task.parentUid;
    return (parentId == null ? null : byId[parentId] ?? byUid[parentId]) ??
        (parentUid == null ? null : byUid[parentUid] ?? byId[parentUid]);
  }

  final byParent = <String, List<TaskEntity>>{};
  final roots = <TaskEntity>[];
  for (final task in tasks) {
    final parent = parentOf(task);
    if (parent == null || parent.id == task.id) {
      roots.add(task);
    } else {
      byParent.putIfAbsent(parent.id, () => []).add(task);
    }
  }
  roots.sort(compareTaskOrder);
  for (final children in byParent.values) {
    children.sort(compareTaskOrder);
  }

  final emitted = <String>{};
  TaskTreeNode buildNode(TaskEntity task, Set<String> ancestors) {
    emitted.add(task.id);
    if (!ancestors.add(task.id)) {
      return TaskTreeNode(task: task, children: const []);
    }
    final children = <TaskTreeNode>[];
    for (final child in byParent[task.id] ?? const <TaskEntity>[]) {
      if (!ancestors.contains(child.id)) {
        children.add(buildNode(child, ancestors));
      }
    }
    ancestors.remove(task.id);
    return TaskTreeNode(task: task, children: children);
  }

  final nodes = [for (final root in roots) buildNode(root, <String>{})];
  for (final task in tasks..sort(compareTaskOrder)) {
    if (!emitted.contains(task.id)) {
      nodes.add(buildNode(task, <String>{}));
    }
  }
  return nodes;
}

int compareTaskOrder(TaskEntity left, TaskEntity right) {
  if (left.sortOrder != null && right.sortOrder != null) {
    final sortOrderCompare = left.sortOrder!.compareTo(right.sortOrder!);
    if (sortOrderCompare != 0) return sortOrderCompare;
  }
  final positionCompare = (left.position ?? '').compareTo(right.position ?? '');
  if (positionCompare != 0) {
    return positionCompare;
  }
  return left.title.compareTo(right.title);
}
