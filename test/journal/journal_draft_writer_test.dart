import 'dart:async';

import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/journal/presentation/journal_draft_writer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late JournalDraftWriter writer;
  late List<DavJournalDraft> attempts;
  late List<DavJournalDraft?> previousVersions;
  late String content;
  late String collection;
  late int reads;
  late bool disposed;
  Completer<void>? delay;
  bool fail = false;

  setUp(() {
    attempts = [];
    previousVersions = [];
    content = '';
    collection = 'one';
    reads = 0;
    disposed = false;
    delay = null;
    fail = false;
    writer = JournalDraftWriter(
      id: 'draft',
      baselineDigest: 'original',
      snapshot: () {
        expect(disposed, isFalse);
        reads++;
        return (content: content, collectionId: collection);
      },
      persist:
          ({
            required id,
            required collectionId,
            required baselineDigest,
            required contentJson,
            required previous,
          }) async {
            final draft = DavJournalDraft(
              id: id,
              collectionId: collectionId,
              baselineDigest: baselineDigest,
              contentJson: contentJson,
            );
            attempts.add(draft);
            previousVersions.add(previous);
            if (delay case final gate?) await gate.future;
            if (fail) throw StateError('Write failed');
            return draft;
          },
    )..initialize(null);
  });

  tearDown(() {
    if (!disposed) writer.dispose();
  });

  test(
    'flush waits for the newest edit and compares the last stored version',
    () async {
      delay = Completer<void>();
      content = 'first';
      writer.changed();
      final closing = writer.flush();
      for (var i = 0; i < 100; i++) {
        content = 'edit $i';
        writer.changed();
      }
      collection = 'two';
      writer.changed();
      expect(reads, 2); // Initial form and first edit.
      expect(attempts, hasLength(1));
      delay!.complete();
      expect(await closing, isTrue);
      expect(reads, 3);
      expect(attempts.map((draft) => draft.contentJson), ['first', 'edit 99']);
      expect(attempts.last.collectionId, 'two');
      expect(attempts.last.baselineDigest, 'original');
      expect(previousVersions, [null, attempts.first]);
      expect(writer.persisted, attempts.last);
    },
  );

  test(
    'removing the editor freezes the pending edit before controllers go away',
    () async {
      delay = Completer<void>();
      content = 'first';
      writer.changed();
      content = 'last';
      writer.changed();
      final closing = writer.flush();
      writer.dispose();
      disposed = true;
      content = 'gone';
      delay!.complete();
      expect(await closing, isTrue);
      expect(attempts.map((draft) => draft.contentJson), ['first', 'last']);
    },
  );

  testWidgets(
    'backgrounding commits scheduled edits and retry preserves the baseline',
    (tester) async {
      content = 'saved';
      writer.changed();
      await writer.flush();
      fail = true;
      content = 'next';
      writer.changed();
      expect(attempts, hasLength(1));
      writer.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(attempts, hasLength(2));
      expect(await writer.flush(), isFalse);
      expect(writer.persisted, attempts.first);
      fail = false;
      writer.changed(retry: true);
      expect(await writer.flush(), isTrue);
      expect(writer.persisted?.contentJson, 'next');
      expect(previousVersions, [null, attempts.first, attempts.first]);
      await tester.pump(const Duration(milliseconds: 300));
      expect(attempts, hasLength(3));
    },
  );
}
