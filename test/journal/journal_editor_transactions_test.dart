import 'package:busymax/src/dav/dav_errors.dart';
import 'package:busymax/src/dav/mutation/dav_mutation_patch.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/journal/journal_editor_transactions.dart';
import 'package:busymax/src/journal/journal_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/local_journal_fixture.dart';

void main() {
  const edit = JournalEdit(
    title: 'Notes',
    start: null,
    status: null,
    descriptions: [
      DavRawPropertyValue(value: 'First'),
      DavRawPropertyValue(value: 'Second'),
    ],
    attachments: [
      DavRawPropertyValue(value: 'https://example.invalid/document'),
    ],
    frequency: null,
    details: [],
    children: [],
  );

  test(
    'only the editor holding the latest draft can commit or discard it',
    () async {
      final database = AppDatabase.memoryForTests();
      addTearDown(database.close);
      final source = await seedLocalJournalCollection(database);
      final repository = JournalRepository(database);
      final id = JournalRepository.newDraftId(source.id);
      Future<DavJournalDraft> write(
        String content,
        DavJournalDraft? previous,
      ) => repository.writeEditorDraft(
        id: id,
        collectionId: source.id,
        baselineDigest: null,
        contentJson: content,
        previous: previous,
      );
      Future<void> save(DavJournalDraft previous) => repository.saveFromEditor(
        draftId: id,
        previous: previous,
        values: edit,
        destination: source,
        current: null,
        occurrence: null,
      );
      final original = await write('{}', null);
      final latest = await write('{"changed":true}', original);
      await expectLater(
        save(original),
        throwsA(
          isA<DavException>().having(
            (e) => e.code,
            'code',
            'DavJournalDraftChanged',
          ),
        ),
      );
      await repository.discardIfUnchanged(id, original);
      expect(await repository.readDraft(id), latest);
      expect(await database.select(database.davJournalEntries).get(), isEmpty);

      await save(latest);
      expect(await repository.readDraft(id), isNull);
      final entry = await database
          .select(database.davJournalEntries)
          .getSingle();
      final snapshot = await repository.read(entry);
      expect(edit.operationsFor(snapshot.component), isEmpty);

      final entryId = JournalRepository.entryDraftId(entry.componentId);
      await repository.saveDraft(
        id: entryId,
        collectionId: source.id,
        baselineDigest: null,
        contentJson: '{}',
      );
      expect(await repository.deleteNeedsDraftReview(snapshot), isTrue);
      await expectLater(
        repository.deleteFromEditor(snapshot, entryId, null),
        throwsA(isA<DavException>()),
      );
      expect(await repository.readDraft(entryId), isNotNull);
      expect(
        await database.select(database.davJournalEntries).getSingle(),
        entry,
      );
    },
  );
}
