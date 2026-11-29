import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_bootstrap.dart';
import '../../dav/ical/ical_attachments.dart';
import '../../dav/ical/ical_document.dart';

typedef DavTaskAttachmentTarget = ({
  String accountId,
  String taskListId,
  String taskId,
});

final davEventItemLinksProvider = StreamProvider.autoDispose
    .family<IcalItemLinks, String>(_watchEventLinks);

Stream<IcalItemLinks> _watchEventLinks(Ref ref, String id) {
  final db = ref.watch(databaseProvider);
  final repository = ref.watch(calendarRepositoryProvider);
  return (db.select(
    db.calendarEvents,
  )..where((row) => row.id.equals(id))).watchSingleOrNull().asyncMap((
    event,
  ) async {
    if (event == null || event.isDeleted || event.icalUid == null) {
      return const (url: null, attachments: <IcalAttachment>[]);
    }
    final raw = await repository.nativeEventExport(event.id, forDisplay: true);
    return raw == null
        ? const (url: null, attachments: <IcalAttachment>[])
        : readIcalItemLinks(
            raw,
            IcalComponentKey(
              componentType: 'VEVENT',
              uid: event.icalUid!,
              recurrenceIdKey: event.recurrenceIdKey,
            ),
            occurrenceKey: event.occurrenceKey,
          );
  });
}

final davTaskItemLinksProvider = StreamProvider.autoDispose
    .family<IcalItemLinks, DavTaskAttachmentTarget>(_watchTaskLinks);

Stream<IcalItemLinks> _watchTaskLinks(Ref ref, DavTaskAttachmentTarget target) {
  final db = ref.watch(databaseProvider);
  final repository = ref.watch(
    tasksRepositoryForAccountProvider(target.accountId),
  );
  return (db.select(db.tasks)..where(
        (row) =>
            row.id.equals(target.taskId) &
            row.accountId.equals(target.accountId) &
            row.taskListId.equals(target.taskListId),
      ))
      .watchSingleOrNull()
      .asyncMap((task) async {
        if (task == null || task.deleted == true || task.icalUid == null) {
          return const (url: null, attachments: <IcalAttachment>[]);
        }
        final raw = await repository.nativeTaskExport(
          task.taskListId,
          task.id,
          forDisplay: true,
        );
        return raw == null
            ? const (url: null, attachments: <IcalAttachment>[])
            : readIcalItemLinks(
                raw,
                IcalComponentKey(
                  componentType: 'VTODO',
                  uid: task.icalUid!,
                  recurrenceIdKey: task.recurrenceIdKey,
                ),
              );
      });
}

final davEventAttachmentsProvider = StreamProvider.autoDispose
    .family<List<IcalAttachment>, String>(
      (ref, id) => _watchEventLinks(ref, id).map((links) => links.attachments),
    );

final davTaskAttachmentsProvider = StreamProvider.autoDispose
    .family<List<IcalAttachment>, DavTaskAttachmentTarget>(
      (ref, target) =>
          _watchTaskLinks(ref, target).map((links) => links.attachments),
    );
