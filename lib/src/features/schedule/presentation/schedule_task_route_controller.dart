import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../schedule/schedule_repository.dart';

/// Reconciles the URL, a possibly delayed task sync and the visible editor.
/// The workspace supplies the prompts, navigation and overlay animation.
final class ScheduleTaskRouteController {
  ScheduleTaskRouteController({
    required this.watch,
    required this.confirmDiscard,
    required this.navigate,
    required this.present,
    required this.dismiss,
    required this.onChanged,
  });

  final Stream<ScheduleTaskTarget?> Function(ScheduleTaskTarget) watch;
  final Future<bool> Function() confirmDiscard;
  final ValueChanged<String> navigate;
  final VoidCallback present;
  final Future<void> Function() dismiss;
  final VoidCallback onChanged;

  ScheduleTaskTarget? _target;
  ScheduleTaskTarget? get target => _target;
  bool dirty = false;
  bool _disposed = false;
  int _routeRevision = 0;
  int _editorRevision = 0;
  ScheduleTaskTarget? _route;
  StreamSubscription<ScheduleTaskTarget?>? _subscription;
  Future<void>? _dismissing;
  bool _dismissedForAbsence = false;
  Future<bool>? _confirmation;

  void dispose() {
    _disposed = true;
    unawaited(_subscription?.cancel());
  }

  Future<bool> canClose() {
    if (!dirty) return Future.value(true);
    return _confirmation ??= confirmDiscard().whenComplete(
      () => _confirmation = null,
    );
  }

  Future<bool> open(ScheduleTaskTarget request) =>
      _open(request, _routeRevision);

  Future<bool> _open(ScheduleTaskTarget request, int routeRevision) async {
    if (_disposed) return false;
    if (_target == request) {
      // Reverse a dismissal even if the target itself did not change.
      _editorRevision++;
      _dismissing = null;
      _dismissedForAbsence = false;
      present();
      return true;
    }
    final editor = _editorRevision;
    if (_target != null && !await canClose()) return false;
    if (_disposed ||
        editor != _editorRevision ||
        routeRevision != _routeRevision) {
      return false;
    }
    _editorRevision++;
    _target = request;
    dirty = false;
    onChanged();
    present();
    return true;
  }

  Future<bool> close() async {
    // A user close takes precedence over a subsequent availability update.
    _dismissedForAbsence = false;
    final editor = _editorRevision;
    final closing = _target;
    if (!await canClose() || _disposed || closing != _target) return false;
    // The availability listener may have started the same dismissal while
    // both callers were waiting for the shared discard confirmation.
    if (editor != _editorRevision && !_dismissedForAbsence) return false;
    await _closeConfirmed();
    return !_disposed && _target == null;
  }

  Future<void> _closeConfirmed({bool unavailable = false}) {
    final pending = _dismissing;
    if (pending != null) {
      if (!unavailable) _dismissedForAbsence = false;
      return pending;
    }
    _dismissedForAbsence = unavailable;
    final operation = _finishDismissal();
    _dismissing = operation;
    return operation.whenComplete(() {
      if (identical(_dismissing, operation)) {
        _dismissing = null;
        _dismissedForAbsence = false;
      }
    });
  }

  Future<void> _finishDismissal() async {
    final closing = _target;
    if (closing == null) return;
    final editor = ++_editorRevision;
    await dismiss();
    if (_disposed || editor != _editorRevision) return;
    _target = null;
    dirty = false;
    onChanged();
    if (_route == closing) _navigateTo(closing, listOnly: true);
  }

  /// Invalidate the old subscription immediately, even when a new route must
  /// wait for the frame to finish before it can ask about unsaved edits.
  Future<void> follow(
    ScheduleTaskTarget? request, {
    required Future<void> ready,
  }) async {
    final revision = ++_routeRevision;
    _route = request;
    bool active() => !_disposed && revision == _routeRevision;
    final previous = _subscription;
    _subscription = null;
    // Cancellation stops events immediately. Waiting for database cleanup
    // here would delay the discard prompt until after the route has settled.
    unawaited(previous?.cancel());
    await ready;
    if (!active()) return;
    final visible = _target;
    if (visible != null && visible != request) {
      final discard = await canClose();
      if (!active() || _target != visible) return;
      if (!discard) {
        _navigateTo(visible);
        return;
      }
      await _closeConfirmed();
    }
    if (!active() || request == null) return;

    var opened = false;
    var opening = false;
    var missing = false;
    _subscription = watch(request).listen((resolved) async {
      if (!active()) return;
      if (resolved == null) {
        missing = true;
        if (_target == request &&
            await canClose() &&
            active() &&
            missing &&
            _target == request) {
          await _closeConfirmed(unavailable: true);
        }
        return;
      }
      if (resolved != request) return;
      missing = false;
      if (_dismissedForAbsence && _target == request) {
        await _open(request, revision);
        return;
      }
      if (opened || opening) return;
      opening = true;
      try {
        opened = await _open(request, revision);
        if (!opened && active() && _target != null) _navigateTo(_target!);
      } finally {
        opening = false;
      }
    });
  }

  void _navigateTo(ScheduleTaskTarget target, {bool listOnly = false}) {
    navigate(
      Uri(
        pathSegments: [
          '',
          'tasks',
          target.accountId,
          target.taskListId,
          if (!listOnly) target.taskId,
        ],
      ).toString(),
    );
  }
}
