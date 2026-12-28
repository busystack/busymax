import 'dart:async';
import 'dart:convert';

import 'package:busymax/src/android/android_draft_recovery.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const storage = FlutterSecureStorage();
  late AndroidDraftStore store;
  late AndroidDraftRecovery recovery;
  late String key;
  late String title;
  late bool disposed;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    store = AndroidDraftStore(storage);
    key = 'current';
    title = '';
    disposed = false;
    recovery = AndroidDraftRecovery(
      store,
      key: () => key,
      dirty: () => title.isNotEmpty,
      snapshot: () => {'title': title},
    );
  });
  tearDown(() {
    if (!disposed) recovery.dispose();
  });

  Future<AndroidDraftChoice> unexpectedPrompt(bool _) async =>
      fail('Unexpected restore prompt');

  test(
    'a second restore cannot race a pending read or apply after disposal',
    () async {
      final read = Completer<AndroidDraftCandidate?>();
      var loads = 0;
      Future<AndroidDraftCandidate?> load(AndroidDraftReader _) {
        loads++;
        return read.future;
      }

      final first = recovery.restore(load: load, choose: unexpectedPrompt);
      await recovery.restore(load: load, choose: unexpectedPrompt);
      expect(loads, 1);
      expect(recovery.ready, isFalse);
      recovery.dispose();
      disposed = true;
      read.complete(
        DraftToRestore((key: key, raw: 'too late'), () => title = 'too late'),
      );
      await first;
      expect(title, isEmpty);
    },
  );

  test(
    'a failed read leaves the original untouched until a successful retry',
    () async {
      await storage.write(key: key, value: 'original');
      await recovery.restore(
        load: (_) async =>
            throw const FormatException('storage decoding failed'),
        choose: unexpectedPrompt,
      );
      expect(recovery.phase, AndroidDraftPhase.failed);
      title = 'never save this';
      await recovery.flush();
      expect(await store.read(key), 'original');
      await recovery.restore(
        load: (read) async {
          final previous = await read(key);
          return DraftToRestore(
            (key: key, raw: previous!),
            () => title = previous,
            conflict: true,
          );
        },
        choose: (conflict) async {
          expect(conflict, isTrue);
          expect(recovery.ready, isFalse);
          return AndroidDraftChoice.restore;
        },
      );
      expect(recovery.ready, isTrue);
      expect(title, 'original');
      await recovery.discard();
      expect(await store.read(key), isNull);
    },
  );

  test('removing obsolete data does not claim another recovery key', () async {
    await storage.write(key: key, value: 'unrelated');
    await storage.write(key: 'expired', value: 'old');
    await recovery.restore(
      load: (_) async => const ObsoleteDraft((key: 'expired', raw: 'old')),
      choose: unexpectedPrompt,
    );
    expect(await store.read('expired'), isNull);
    await recovery.commit();
    expect(await store.read(key), 'unrelated');
  });

  test(
    'a preview can be dismissed without deleting or applying its record',
    () async {
      await storage.write(key: key, value: 'unresolved');
      await recovery.restore(
        load: (_) async => DraftPreview(
          (key: key, raw: 'unresolved'),
          const {'title': 'unresolved'},
        ),
        choose: unexpectedPrompt,
      );
      expect(recovery.phase, AndroidDraftPhase.preview);
      title = 'new form';
      await recovery.flush();
      recovery.dispose();
      disposed = true;
      expect(await store.read(key), 'unresolved');
    },
  );

  test('a migrated draft releases its old key for another editor', () async {
    await storage.write(key: 'previous', value: 'original');
    await recovery.restore(
      load: (_) async => DraftToRestore((
        key: 'previous',
        raw: 'original',
      ), () => title = 'restored'),
      choose: (_) async => AndroidDraftChoice.restore,
    );
    await recovery.flush();
    expect(await store.read('previous'), isNull);
    expect(jsonDecode((await store.read(key))!)['title'], 'restored');
    await storage.write(key: 'previous', value: 'another task');
    title = 'changed';
    await recovery.flush();
    expect(await store.read('previous'), 'another task');
    await recovery.commit();
    expect(await store.read(key), isNull);
    expect(await store.read('previous'), 'another task');
  });

  for (final action in ['commit', 'discard', 'undo', 'move']) {
    test(
      '$action cannot remove a replacement snapshot at the same key',
      () async {
        await recovery.restore(
          load: (_) async => null,
          choose: unexpectedPrompt,
        );
        title = 'first';
        await recovery.flush();
        final originalKey = key;
        final replacement = AndroidDraftRecovery(
          store,
          key: () => originalKey,
          dirty: () => true,
          snapshot: () => {'title': 'newer'},
        );
        addTearDown(replacement.dispose);
        await replacement.restore(
          load: (read) async => DraftToRestore((
            key: originalKey,
            raw: (await read(originalKey))!,
          ), () {}),
          choose: (_) async => AndroidDraftChoice.restore,
        );
        // Queue cleanup before the replacement write has finished.
        final write = replacement.flush();
        switch (action) {
          case 'commit':
            await recovery.commit();
          case 'discard':
            await recovery.discard();
          case 'undo':
            title = '';
            await recovery.flush();
          case 'move':
            key = 'destination';
            await recovery.flush();
            expect(await store.read(key), contains('first'));
        }
        await write;
        expect(await store.read(originalKey), contains('newer'));
      },
    );
  }

  test('an initial discard is limited to the previewed record', () async {
    await storage.write(key: key, value: 'original');
    await recovery.restore(
      load: (read) async => DraftToRestore((
        key: key,
        raw: (await read(key))!,
      ), () => fail('Discard must not restore')),
      choose: (_) async {
        await storage.write(key: key, value: 'changed while prompting');
        return AndroidDraftChoice.discard;
      },
    );
    expect(recovery.ready, isTrue);
    expect(await store.read(key), 'changed while prompting');
  });

  test(
    'a delayed commit removes the snapshot captured during disposal',
    () async {
      await recovery.restore(load: (_) async => null, choose: unexpectedPrompt);
      title = 'last edit';
      recovery.dispose();
      disposed = true;
      title = 'disposed controller';
      expect(jsonDecode((await store.read(key))!)['title'], 'last edit');
      await recovery.commit();
      expect(await store.read(key), isNull);
    },
  );
}
