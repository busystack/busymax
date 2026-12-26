import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../db/app_database.dart';

typedef JournalDraftSnapshot = ({String? collectionId, String content});

/// Serializes saves for one open draft. Only the newest unsaved edit is needed.
final class JournalDraftWriter extends ChangeNotifier
    with WidgetsBindingObserver {
  JournalDraftWriter({
    required this.snapshot,
    required this.persist,
    required this.id,
    required this.baselineDigest,
  }) {
    WidgetsBinding.instance.addObserver(this);
  }

  final JournalDraftSnapshot Function() snapshot;
  final Future<DavJournalDraft> Function({
    required String id,
    required String collectionId,
    required String? baselineDigest,
    required String contentJson,
    required DavJournalDraft? previous,
  })
  persist;
  final String id;
  final String? baselineDigest;

  DavJournalDraft? _persisted;
  DavJournalDraft? get persisted => _persisted;
  bool _hasDraft = false;
  bool get hasDraft => _hasDraft;
  bool _failed = false;
  bool get failed => _failed;

  Timer? _timer;
  Future<void> _write = Future.value();
  bool _writing = false;
  JournalDraftSnapshot? _last;
  JournalDraftSnapshot Function()? _pending;
  bool _disposed = false;

  void initialize(DavJournalDraft? existing) {
    _persisted = existing;
    _hasDraft = existing != null;
    _last = snapshot();
  }

  void changed({bool retry = false}) {
    if (_disposed) return;
    if (_writing) {
      // Defer serializing attachments until storage can accept the next edit.
      _pending = snapshot;
    } else if (_hasDraft && !retry) {
      _timer ??= Timer(const Duration(milliseconds: 200), _commitScheduled);
    } else {
      _start(retry: retry);
    }
  }

  void _commitScheduled() {
    if (_timer != null) _start();
  }

  void _start({bool retry = false}) {
    _timer?.cancel();
    _timer = null;
    final draft = snapshot();
    if (!retry && draft == _last) return;
    final first = !_hasDraft;
    _hasDraft = true;
    _writing = true;
    _write = _drain(draft);
    if (first && !_disposed) notifyListeners();
  }

  Future<void> _drain(JournalDraftSnapshot draft) async {
    try {
      while (true) {
        _last = draft;
        final collectionId = draft.collectionId;
        var failed = collectionId == null;
        if (collectionId != null) {
          try {
            _persisted = await persist(
              id: id,
              collectionId: collectionId,
              baselineDigest: baselineDigest,
              contentJson: draft.content,
              previous: _persisted,
            );
          } on Object {
            failed = true;
          }
        }
        final next = _pending?.call();
        _pending = null;
        if (next == null || next == draft) {
          if (_failed != failed) {
            _failed = failed;
            if (!_disposed) notifyListeners();
          }
          return;
        }
        draft = next;
      }
    } finally {
      _writing = false;
    }
  }

  Future<bool> flush() async {
    Future<void> pending;
    do {
      _commitScheduled();
      pending = _write;
      await pending;
    } while (_timer != null || !identical(pending, _write));
    return !_failed;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _commitScheduled();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposed = true;
    _commitScheduled();
    // A route can disappear while the previous write is in flight. Read the
    // final edit before the form disposes its controllers.
    if (_pending != null) {
      final last = snapshot();
      _pending = () => last;
    }
    super.dispose();
  }
}
