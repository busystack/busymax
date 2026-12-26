import 'package:drift/drift.dart'
    show BooleanExpressionOperators, innerJoin, leftOuterJoin;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers/repository_providers.dart';
import '../../app/providers/runtime_providers.dart';
import '../../dav/ical/ical_attachments.dart' show validateIcalResourceSize;
import '../../dav/ical/ical_document.dart';
import '../../dav/ical/ical_people.dart';
import '../../dav/ical/ical_semantics.dart';
import '../../dav/nextcloud/nextcloud_scheduling_policy.dart';
import '../../dav/storage/dav_collection_capabilities.dart';
import '../../providers/busy_provider.dart';
import '../calendar/domain/event_editor_draft.dart';

typedef DavTaskPeopleTarget = ({
  String accountId,
  String taskListId,
  String? taskId,
});
typedef DavEventPeopleTarget = ({String id, bool master});

final davEventPeopleProvider = StreamProvider.autoDispose
    .family<IcalPeople?, DavEventPeopleTarget>((ref, target) {
      final database = ref.watch(databaseProvider);
      final repository = ref.watch(calendarRepositoryProvider);
      final events = database.calendarEvents;
      final collections = database.davCollections;
      final objects = database.davObjects;
      return (database.select(events).join([
        leftOuterJoin(
          collections,
          collections.id.equalsExp(events.davCollectionId),
          useColumns: false,
        ),
        leftOuterJoin(
          objects,
          objects.id.equalsExp(events.davObjectId),
          useColumns: false,
        ),
      ])..where(events.id.equals(target.id))).watchSingleOrNull().asyncMap((
        row,
      ) async {
        final event = row?.readTable(events);
        if (event == null || event.isDeleted || event.icalUid == null) {
          return null;
        }
        final raw = await repository.nativeEventExport(
          event.id,
          forDisplay: true,
        );
        if (raw == null) return null;
        validateIcalResourceSize(raw, null);
        final (component, _) = resolveIcalItemComponent(
          IcalDocument.parse(raw),
          IcalComponentKey(
            componentType: 'VEVENT',
            uid: event.icalUid!,
            recurrenceIdKey: target.master ? null : event.recurrenceIdKey,
          ),
          occurrenceKey: target.master ? null : event.occurrenceKey,
        );
        return IcalPeople.fromComponent(component);
      });
    });

DavEventPeopleTarget davEventPeopleTarget(
  String id,
  RecurringEventMutationScope? scope,
) => (id: id, master: scope == RecurringEventMutationScope.entireSeries);

/// Loads people only for an open task. The repository applies the same DAV
/// access and private-object policy used for the item and its attachments.
final davTaskPeopleProvider = StreamProvider.autoDispose
    .family<DavTaskPeople?, DavTaskPeopleTarget>((ref, target) {
      final database = ref.watch(databaseProvider);
      final repository = ref.watch(
        tasksRepositoryForAccountProvider(target.accountId),
      );
      final lists = database.taskLists;
      final collections = database.davCollections;
      final accounts = database.accounts;
      final services = database.davAccountServices;
      final tasks = database.tasks;
      final query =
          database.select(lists).join([
            innerJoin(
              collections,
              collections.accountId.equalsExp(lists.accountId) &
                  collections.id.equalsExp(lists.davCollectionId),
            ),
            innerJoin(accounts, accounts.id.equalsExp(lists.accountId)),
            leftOuterJoin(services, services.accountId.equalsExp(accounts.id)),
            leftOuterJoin(
              tasks,
              tasks.accountId.equalsExp(lists.accountId) &
                  tasks.taskListId.equalsExp(lists.id) &
                  tasks.id.equals(target.taskId ?? ''),
            ),
          ])..where(
            lists.accountId.equals(target.accountId) &
                lists.id.equals(target.taskListId),
          );
      return query.watchSingleOrNull().asyncMap((row) async {
        if (row == null) return null;
        final collection = row.readTable(collections);
        final profile = BusyProviderCodec.requireStorageValue(
          row.readTable(accounts).provider,
        );
        final discovery = row.readTableOrNull(services);
        final policy =
            profile == BusyProvider.nextcloud ||
                (profile == BusyProvider.caldav &&
                    davUsesImplicitScheduling(discovery))
            ? NextcloudSchedulingPolicy.fromStored(collection, discovery)
            : null;
        final capabilities = collectionCapabilitiesFromStored(collection);
        final taskId = target.taskId;
        if (taskId == null) {
          return DavTaskPeople(
            policy: policy,
            writable: capabilities.canAttemptCreateTask,
          );
        }
        final task = row.readTableOrNull(tasks);
        if (task?.icalUid == null || task!.deleted == true) return null;
        final raw = await repository.nativeTaskExport(
          target.taskListId,
          task.id,
          forDisplay: true,
        );
        if (raw == null) return null;
        validateIcalResourceSize(raw, null);
        final document = IcalDocument.parse(raw);
        final component = IcalDocumentPatcher(document).requireComponent(
          IcalComponentKey(
            componentType: 'VTODO',
            uid: task.icalUid!,
            recurrenceIdKey: task.recurrenceIdKey,
          ),
        );
        return DavTaskPeople(
          component: component,
          recurrenceIdKey: task.recurrenceIdKey,
          policy: policy,
          writable:
              capabilities.canAttemptUpdateTask &&
              (policy == null ||
                  document.root.children
                      .whereType<IcalComponent>()
                      .where((child) => child.name == 'VTODO')
                      .every(policy.canEditTaskPeople)),
          canReply:
              capabilities.canUpdateTask &&
              task.providerStatus?.toUpperCase() != 'CANCELLED' &&
              task.davObjectId != null &&
              task.pendingDelete != true &&
              task.serverMissing != true,
        );
      });
    });

final class DavTaskPeople {
  const DavTaskPeople({
    this.component,
    this.recurrenceIdKey,
    required this.policy,
    required this.writable,
    this.canReply = false,
  });

  final IcalComponent? component;
  final String? recurrenceIdKey;
  final NextcloudSchedulingPolicy? policy;
  final bool writable;
  final bool canReply;

  bool get canEditPeople => writable;

  bool get canInvite =>
      writable &&
      policy?.canInvite == true &&
      policy?.organizerAddress != null &&
      (organizer == null || policy!.ownsAddress(organizer!.rawValue));

  IcalPeople get people => component == null
      ? const IcalPeople()
      : IcalPeople.fromComponent(component!);
  IcalProperty? get organizer => component?.firstProperty('ORGANIZER');
}
