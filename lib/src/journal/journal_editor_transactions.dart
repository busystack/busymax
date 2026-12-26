import '../db/app_database.dart';
import 'journal_repository.dart';

/// The draft comparison, resource mutation and cleanup must commit together.
extension JournalEditorTransactions on JournalRepository {
  Future<void> saveFromEditor({
    required String draftId,
    required DavJournalDraft? previous,
    required JournalEdit values,
    required DavCollection? destination,
    required JournalSnapshot? current,
    required JournalOccurrenceDraft? occurrence,
  }) => database.transaction(() async {
    await checkEditorDraft(draftId, previous);
    if (occurrence != null) {
      await editOccurrence(
        occurrence,
        values.operationsFor(occurrence.component.component),
      );
    } else if (current != null) {
      await edit(current, values.operationsFor(current.component));
    } else {
      await create(
        destination!,
        title: values.title,
        start: values.start,
        status: values.status,
        descriptions: values.descriptions,
        attachments: values.attachments,
        frequency: values.frequency,
        details: values.details,
        children: values.children,
      );
    }
    await discardDraft(draftId);
  });

  Future<void> deleteFromEditor(
    JournalSnapshot current,
    String draftId,
    DavJournalDraft? previous,
  ) => database.transaction(() async {
    await checkEditorDraft(draftId, previous);
    await deleteResource(current);
    await discardDraft(draftId);
  });

  Future<void> discardIfUnchanged(String draftId, DavJournalDraft? previous) =>
      database.transaction(() async {
        if (await readDraft(draftId) == previous) await discardDraft(draftId);
      });

  /// Schedule must open the editor for review if a draft already exists.
  Future<bool> deleteNeedsDraftReview(JournalSnapshot current) =>
      database.transaction(() async {
        if (await readDraft(
              JournalRepository.entryDraftId(current.entry.componentId),
            ) !=
            null) {
          return true;
        }
        await deleteResource(current);
        return false;
      });
}
