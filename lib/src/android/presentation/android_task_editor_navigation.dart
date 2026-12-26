part of 'android_tasks_screen.dart';

String _taskEditorKey(String accountId, String taskListId, String taskId) =>
    '$accountId\u0000$taskListId\u0000$taskId';

String _taskCreationIntentKey(
  String accountId,
  String taskListId,
  BusyProvider provider,
  DateTime? initialDue,
) => jsonEncode([
  accountId,
  taskListId,
  provider.name,
  initialDue?.toIso8601String(),
]);

class _TaskEditorOpen {
  _TaskEditorOpen(this.order, {this.creationIntentKey});
  final int order;
  final String? creationIntentKey;
  Future<AndroidTaskEditorResult?>? result;
  TaskEntity? task;
}

class _TaskHierarchyEditors extends InheritedWidget {
  const _TaskHierarchyEditors({required this.editors, required super.child});

  final List<_AndroidTaskEditorState> editors;

  @override
  bool updateShouldNotify(_TaskHierarchyEditors oldWidget) => false;
}

/// One owner per navigator, including the interval between starting a lookup
/// and mounting the editor. A task can acquire a server ID while it is open.
final class _TaskEditorNavigator {
  static final _owners = Expando<_TaskEditorNavigator>();

  static _TaskEditorNavigator of(BuildContext context) =>
      _owners[Navigator.of(context)] ??= _TaskEditorNavigator();

  var _generation = 0;
  final _openings = <String, _TaskEditorOpen>{};
  final _editors = <_AndroidTaskEditorState>[];

  void attach(_AndroidTaskEditorState editor) => _editors.add(editor);
  void detach(_AndroidTaskEditorState editor) => _editors.remove(editor);

  bool get isActive =>
      _openings.isNotEmpty ||
      _editors.any((editor) => editor.mounted && !editor.recovery.finished);

  _AndroidTaskEditorState? get _current => _editors
      .where(
        (editor) =>
            editor.mounted && ModalRoute.of(editor.context)?.isCurrent == true,
      )
      .lastOrNull;

  Iterable<String> _keys(TaskEntity task) => task.identityIds.map(
    (id) => _taskEditorKey(task.accountId, task.taskListId, id),
  );

  void _release(_TaskEditorOpen opening) {
    _openings.removeWhere((_, owner) => identical(owner, opening));
  }

  _TaskEditorOpen? _otherOwner(TaskEntity task, _TaskEditorOpen opening) =>
      _keys(task)
          .map((key) => _openings[key])
          .nonNulls
          .where((candidate) => !identical(candidate, opening))
          .firstOrNull;

  Future<AndroidTaskEditorResult?> reserve(
    String key,
    TaskScheduleItem? task,
    String? intent,
    Future<AndroidTaskEditorResult?> Function(_TaskEditorOpen) load,
  ) {
    final active = _openings[key];
    if (active != null) return _reuse(active, task);
    final opening = _TaskEditorOpen(++_generation, creationIntentKey: intent);
    _openings[key] = opening;
    return opening.result = load(opening).whenComplete(() => _release(opening));
  }

  _TaskEditorOpen claimAliases(_TaskEditorOpen opening, TaskEntity task) {
    var owner = opening;
    for (final key in _keys(task)) {
      final existing = _openings[key];
      if (existing != null && existing.order < owner.order) owner = existing;
    }
    owner.task = task;
    for (final key in _keys(task)) {
      _openings[key] = owner;
    }
    return owner;
  }

  Future<AndroidTaskEditorResult?> _reuse(
    _TaskEditorOpen opening,
    TaskScheduleItem? task,
  ) async {
    final target = _editors.where((editor) {
      if (task == null) {
        return editor.mounted &&
            !editor.recovery.finished &&
            editor.widget.task == null &&
            editor._creationIntentKey == opening.creationIntentKey;
      }
      final existing = editor._observedTask ?? editor.widget.task;
      return opening.task != null
          ? editor._matchesTask(opening.task!) && !editor.recovery.finished
          : editor.mounted &&
                !editor.recovery.finished &&
                existing != null &&
                editor.widget.accountId == task.accountId &&
                editor._draft.taskListId == task.sourceId &&
                existing.matchesIdentity(task.id);
    }).firstOrNull;
    if (target != null) {
      await _reveal(target);
    }
    return opening.result!;
  }

  Future<void> _reveal(_AndroidTaskEditorState target) async {
    final current = _current;
    if (current != null && current._hierarchyAncestors.contains(target)) {
      await _returnTo(current, target);
    }
  }

  Future<AndroidTaskEditorResult?> _existingResult(
    _AndroidTaskEditorState active,
  ) async {
    await _reveal(active);
    if (!active.mounted) return null;
    final result = await ModalRoute.of(active.context)!.popped;
    return result is AndroidTaskEditorResult ? result : null;
  }

  Future<_AndroidTaskEditorState?> _find(TaskEntity task) async {
    final exact = _editors
        .where(
          (editor) => editor._matchesTask(task) && !editor.recovery.finished,
        )
        .firstOrNull;
    if (exact != null) {
      return exact;
    }
    for (final editor in List.of(_editors)) {
      final observed = editor._observedTask ?? editor.widget.task;
      final oldListId = editor._draft.taskListId;
      if (!editor.mounted ||
          editor.recovery.finished ||
          editor.locked ||
          observed == null ||
          editor.widget.accountId != task.accountId ||
          !task.previousTaskListIds.contains(oldListId) ||
          !(task.matchesIdentity(observed.id) ||
              observed.matchesIdentity(task.id))) {
        continue;
      }
      final repository = editor.ref.read(
        tasksRepositoryForAccountProvider(task.accountId),
      );
      final source = await repository.readTask(oldListId, observed.id);
      final current = await repository.readTask(task.taskListId, task.id);
      if (source != null ||
          current == null ||
          !current.previousTaskListIds.contains(oldListId) ||
          !current.matchesIdentity(observed.id) ||
          !editor.mounted ||
          editor.recovery.finished ||
          editor.locked) {
        continue;
      }
      editor._rebindMovedTask(current);
      return editor;
    }
    return null;
  }

  Future<AndroidTaskEditorResult?> _push(
    BuildContext context,
    AndroidTaskEditor child, {
    _AndroidTaskEditorState? parent,
  }) {
    final ancestors = parent == null
        ? const <_AndroidTaskEditorState>[]
        : [...parent._hierarchyAncestors, parent];
    return Navigator.of(context).push<AndroidTaskEditorResult>(
      MaterialPageRoute<AndroidTaskEditorResult>(
        fullscreenDialog: true,
        builder: (_) => _TaskHierarchyEditors(editors: ancestors, child: child),
      ),
    );
  }

  Future<void> _returnTo(
    _AndroidTaskEditorState current,
    _AndroidTaskEditorState target,
  ) async {
    if (!current._canNavigateHierarchy) {
      return;
    }
    final editors = [...current._hierarchyAncestors, current];
    final existingIndex = editors.indexOf(target);
    if (existingIndex < 0) {
      return;
    }
    final closing = editors.skip(existingIndex + 1).toList().reversed;
    if (closing.any((editor) => editor.locked || !editor.recovery.ready)) {
      return;
    }
    current._setNavigationPending(true);
    try {
      for (final editor in closing) {
        if (!await editor.confirmClose()) {
          return;
        }
        if (!current.mounted || !editor.mounted || !target.mounted) {
          return;
        }
      }
      for (final editor in closing) {
        if (!target.mounted || !await editor.closeAfterConfirmation()) return;
      }
    } finally {
      if (current.mounted) {
        current._setNavigationPending(false);
      }
    }
  }

  Future<void> openChild(
    _AndroidTaskEditorState current,
    TaskEntity task,
  ) async {
    if (!current._canNavigateHierarchy) {
      return;
    }
    final editors = [...current._hierarchyAncestors, current];
    final existing = editors
        .where((editor) => editor._matchesTask(task))
        .firstOrNull;
    if (existing != null) {
      await _returnTo(current, existing);
      return;
    }
    final active = await _find(task);
    if (!current.mounted || !current._canNavigateHierarchy) {
      return;
    }
    if (active != null) {
      await _reveal(active);
      return;
    }
    current._setNavigationPending(true);

    final opening = _TaskEditorOpen(++_generation)..task = task;
    for (final key in _keys(task)) {
      _openings[key] = opening;
    }
    try {
      final result = _push(
        current.context,
        AndroidTaskEditor(
          accountId: current._accountId,
          provider: current._provider,
          task: task,
          accountLabel: current.widget.accountLabel,
          listLabel: current._taskListLabel(task.taskListId),
          onMutationStarted: current.widget.onMutationStarted,
          onMutationCommitted: current.widget.onMutationCommitted,
          onMutationFailed: current.widget.onMutationFailed,
        ),
        parent: current,
      );
      opening.result = result;
      await result;
    } finally {
      _release(opening);
      if (current.mounted) current._setNavigationPending(false);
    }
  }
}

bool androidTaskEditorIsActive(BuildContext context) =>
    _TaskEditorNavigator.of(context).isActive;

Future<AndroidTaskEditorResult?> showAndroidTaskEditor(
  BuildContext context,
  WidgetRef ref, {
  TaskScheduleItem? task,
  TaskListEntity? creationList,
  BusyProvider? creationProvider,
  DateTime? initialDue,
  ValueChanged<AndroidTaskEditorResult>? onMutationStarted,
  ValueChanged<AndroidTaskEditorResult>? onMutationCommitted,
  VoidCallback? onMutationFailed,
}) {
  final sessions = _TaskEditorNavigator.of(context);
  final creationIntentKey = task == null && creationList != null
      ? _taskCreationIntentKey(
          creationList.accountId,
          creationList.id,
          creationProvider!,
          initialDue,
        )
      : null;
  final key = task == null
      ? 'new\u0000$creationIntentKey'
      : _taskEditorKey(task.accountId, task.sourceId, task.id);

  return sessions.reserve(key, task, creationIntentKey, (opening) async {
    TaskEntity? entity;
    TaskListEntity? selectedList = creationList;
    if (task != null) {
      entity = await ref
          .read(tasksRepositoryForAccountProvider(task.accountId))
          .watchTask(task.sourceId, task.id)
          .first;
      if (!context.mounted || entity == null) {
        return null;
      }

      final owner = sessions.claimAliases(opening, entity);
      if (!identical(owner, opening)) return sessions._reuse(owner, task);
      final active = await sessions._find(entity);
      if (!context.mounted) return null;
      if (active != null) return sessions._existingResult(active);
      selectedList =
          (await ref
                  .read(taskListsRepositoryForAccountProvider(task.accountId))
                  .listTaskLists())
              .where((list) => list.id == task.sourceId)
              .firstOrNull;
    }
    if (!context.mounted) return null;
    final account = await ref
        .read(accountsRepositoryProvider)
        .accountById(task?.accountId ?? creationList!.accountId);
    if (!context.mounted) {
      return null;
    }
    if (entity != null) {
      // A child route can reserve the task before the account lookup finishes.
      final owner = sessions._otherOwner(entity, opening);
      if (owner != null) return sessions._reuse(owner, task);
      final active = await sessions._find(entity);
      if (!context.mounted) return null;
      if (active != null) return sessions._existingResult(active);
      final claimed = sessions._otherOwner(entity, opening);
      if (claimed != null) return sessions._reuse(claimed, task);
    }
    return sessions._push(
      context,
      AndroidTaskEditor(
        accountId: task?.accountId ?? creationList!.accountId,
        provider: task?.provider ?? creationProvider!,
        task: entity,
        creationList: creationList,
        initialDue: initialDue,
        accountLabel: account?.displayLabel,
        listLabel: selectedList?.title,
        onMutationStarted: onMutationStarted,
        onMutationCommitted: onMutationCommitted,
        onMutationFailed: onMutationFailed,
      ),
      parent: sessions._current,
    );
  });
}
