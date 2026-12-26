import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../app/app_bootstrap.dart';

final androidDraftStoreProvider = Provider(
  (ref) => AndroidDraftStore(ref.watch(secureStorageProvider)),
);

/// Serialize draft I/O across editor lifetimes. A reopened editor must see
/// the last write from the route that just closed, even on slow storage.
final class AndroidDraftStore {
  AndroidDraftStore(this._storage);
  final FlutterSecureStorage _storage;
  final _pending = <String, Future<void>>{};

  Future<String?> read(String key) async {
    await _pending[key];
    return _storage.read(key: key);
  }

  Future<void> _enqueue(
    Set<String> keys,
    Future<void> Function(FlutterSecureStorage) operation, {
    bool reportFailure = false,
  }) {
    // Independent editors proceed concurrently. A move must drain earlier
    // operations on both the source and destination before writing.
    final ready = Future.wait(
      keys.map((k) => _pending[k]).whereType<Future<void>>(),
    );
    final result = ready.then((_) => operation(_storage));
    late final Future<void> tail;
    tail = result
        .catchError((Object error) {
          // Never log the draft, its key or storage error contents.
          debugPrint('Android draft storage failed (${error.runtimeType})');
        })
        .whenComplete(() {
          for (final k in keys) {
            if (identical(_pending[k], tail)) _pending.remove(k);
          }
        });
    for (final k in keys) {
      _pending[k] = tail;
    }
    return reportFailure ? result : tail;
  }
}

typedef AndroidDraftReader = Future<String?> Function(String key);

/// The editor validates and decodes its own record before offering it.
/// Only the session may adopt or remove the identified storage key.
sealed class AndroidDraftCandidate {
  const AndroidDraftCandidate(this.key);
  final String key;
}

final class ObsoleteDraft extends AndroidDraftCandidate {
  const ObsoleteDraft(super.key);
}

final class DraftPreview extends AndroidDraftCandidate {
  const DraftPreview(super.key, this.values);
  final Map<String, Object?> values;
}

final class DraftToRestore extends AndroidDraftCandidate {
  const DraftToRestore(super.key, this.apply, {this.conflict = false});
  final VoidCallback apply;
  final bool conflict;
}

/// Only decode errors can leave the form at its initial values. A failed
/// storage read must reach the session so it can offer Retry instead.
Future<AndroidDraftCandidate?> decodeAndroidDraft(
  Future<AndroidDraftCandidate> Function() decode,
) async {
  try {
    return await decode();
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}

enum AndroidDraftChoice { restore, discard, cancel }

enum AndroidDraftPhase {
  initial,
  loading,
  failed,
  preview,
  editing,
  closing,
  finished,
}

/// One session per editor. Only an accepted recovery or a snapshot captured
/// by this session may be removed on undo, discard or a successful commit.
final class AndroidDraftRecovery extends ChangeNotifier {
  AndroidDraftRecovery(
    this._store, {
    required String Function() key,
    required bool Function() dirty,
    required Map<String, Object?> Function() snapshot,
  }) : _key = key,
       _dirty = dirty,
       _snapshot = snapshot {
    void persist() => unawaited(flush());
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => persist());
    _listener = AppLifecycleListener(onInactive: persist, onPause: persist);
  }

  final AndroidDraftStore _store;
  final String Function() _key;
  final bool Function() _dirty;
  final Map<String, Object?> Function() _snapshot;
  late final Timer _timer;
  late final AppLifecycleListener _listener;
  bool _disposed = false;
  AndroidDraftPhase _phase = AndroidDraftPhase.initial;
  AndroidDraftPhase get phase => _phase;
  bool get ready => _phase == AndroidDraftPhase.editing;
  bool get finished => _phase == AndroidDraftPhase.finished;
  bool get locked => _phase == AndroidDraftPhase.closing || finished;
  bool get needsCleanup => ready && (_dirty() || _owned.isNotEmpty);
  DraftPreview? _preview;
  DraftPreview? get preview => _preview;

  // Keep all sources until the destination is durable. A moved task can
  // acquire another provider identity before a pending write has started.
  final _owned = <String>{};
  Future<void>? _removing;
  ({String key, Map<String, Object?> values, Future<void> done})? _latest;

  void _transition(AndroidDraftPhase next) {
    _phase = next;
    if (!_disposed) notifyListeners();
  }

  Future<void> restore({
    required Future<AndroidDraftCandidate?> Function(AndroidDraftReader) load,
    required Future<AndroidDraftChoice> Function(bool conflict) choose,
  }) async {
    if (_disposed ||
        (_phase != AndroidDraftPhase.initial &&
            _phase != AndroidDraftPhase.failed)) {
      return;
    }
    _transition(AndroidDraftPhase.loading);
    try {
      final candidate = await load(_read);
      if (_disposed || locked) return;
      switch (candidate) {
        case null:
          break;
        case ObsoleteDraft(:final key):
          // Expiry and creation receipts make this safe to ignore even if
          // storage cannot remove the obsolete record yet.
          await _delete({key}, reportFailure: false);
        case DraftPreview():
          _preview = candidate;
          _transition(AndroidDraftPhase.preview);
          return;
        case DraftToRestore(:final key, :final apply, :final conflict):
          final choice = await choose(conflict);
          if (_disposed || locked) return;
          switch (choice) {
            case AndroidDraftChoice.cancel:
              _transition(AndroidDraftPhase.finished);
              return;
            case AndroidDraftChoice.discard:
              await _delete({key}, reportFailure: true);
            case AndroidDraftChoice.restore:
              apply();
              _owned.add(key);
          }
      }
      if (!_disposed && !locked) _transition(AndroidDraftPhase.editing);
    } on Object {
      if (!_disposed && !locked) _transition(AndroidDraftPhase.failed);
    }
  }

  Future<String?> _read(String key) async {
    if (_disposed || locked) return null;
    return _store.read(key);
  }

  /// Timers, background notifications, explicit checkpoints and disposal
  /// all capture the same decision synchronously, before any storage I/O.
  Future<void> flush() {
    if (!ready || _disposed) return Future.value();
    if (!_dirty()) return _removeOwned(reportFailure: false);
    final key = _key();
    final values = _snapshot();
    final latest = _latest;
    if (latest != null &&
        latest.key == key &&
        const DeepCollectionEquality().equals(latest.values, values)) {
      return latest.done;
    }

    final payload = jsonEncode({
      ...values,
      'savedAt': DateTime.now().toIso8601String(),
    });
    // Detach nested mutable values (such as guest overrides) from the editor.
    final snapshot = jsonDecode(payload) as Map<String, Object?>
      ..remove('savedAt');
    _owned.add(key);
    final keys = {..._owned};
    _removing = null;
    late final Future<void> done;
    done = _store._enqueue(keys, (storage) async {
      if (!identical(_latest?.done, done)) return;
      try {
        await storage.write(key: key, value: payload);
        for (final source in keys) {
          if (source == key || !identical(_latest?.done, done)) continue;
          await storage.delete(key: source);
          if (identical(_latest?.done, done)) _owned.remove(source);
        }
      } on Object {
        if (identical(_latest?.done, done)) _latest = null;
        rethrow;
      }
    });
    _latest = (key: key, values: snapshot, done: done);
    return done;
  }

  /// A failed discard returns to the same editor so the user can retry.
  /// A committed mutation is final even when storage cleanup fails.
  Future<void> discard({bool close = true}) async {
    if (_disposed || locked) return;
    final previous = _phase;
    _transition(AndroidDraftPhase.closing);
    try {
      if (_preview case final draft? when !close) {
        await _delete({draft.key}, reportFailure: true);
        _preview = null;
      } else {
        await _removeOwned(reportFailure: true);
      }
      _transition(
        close ? AndroidDraftPhase.finished : AndroidDraftPhase.editing,
      );
    } on Object {
      _transition(previous);
      rethrow;
    }
  }

  Future<void> commit() async {
    if (finished) return;
    _transition(AndroidDraftPhase.closing);
    try {
      await _removeOwned(reportFailure: true);
    } finally {
      _transition(AndroidDraftPhase.finished);
    }
  }

  /// Undo must drain an older write. A new edit while the delete is in
  /// flight takes ownership again and queues behind the same deletion.
  Future<void> _removeOwned({required bool reportFailure}) async {
    if (_owned.isEmpty) return;
    final removal = _removing ??= _delete({..._owned}, reportFailure: true);
    try {
      await removal;
      if (identical(_removing, removal)) _owned.clear();
    } on Object {
      if (reportFailure) rethrow;
    } finally {
      if (identical(_removing, removal)) _removing = null;
    }
  }

  Future<void> _delete(Set<String> keys, {required bool reportFailure}) {
    _latest = null;
    return _store._enqueue(keys, (storage) async {
      for (final key in keys) {
        await storage.delete(key: key);
      }
    }, reportFailure: reportFailure);
  }

  @override
  void dispose() {
    _timer.cancel();
    _listener.dispose();
    unawaited(flush());
    _disposed = true;
    super.dispose();
  }
}
