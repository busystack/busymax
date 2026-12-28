import 'dart:convert';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../dav/ical/ical_document.dart';
import '../../../dav/ical/ical_semantics.dart';
import '../../../dav/ical/ical_timezone.dart';
import '../../../dav/mutation/dav_conditional_mutation_service.dart';
import '../../../dav/mutation/dav_mutation_patch.dart';
import '../../../dav/mutation/dav_pending_operations.dart';
import '../../../dav/mutation/dav_projection_mutations.dart';
import '../../../dav/nextcloud/nextcloud_meeting_mutations.dart';
import '../../../dav/nextcloud/nextcloud_scheduling_mutations.dart';
import '../../../dav/nextcloud/nextcloud_scheduling_policy.dart';
import '../../../dav/storage/dav_object_repository.dart';
import '../../../db/app_database.dart';
import '../../maps/data/location_resolution_repository.dart';
import '../../maps/domain/geographic_point.dart';
import '../../maps/domain/location_result.dart';
import '../domain/dav_task_assignment_draft.dart';
import 'dav_task_mutation.dart';
import 'task_draft_validation.dart';
import 'task_entity.dart';
import 'task_row_store.dart';

/// DAV-specific resource edits, recurrence checks and hierarchy mutations.
final class DavTaskStore {
  const DavTaskStore(
    this._rows,
    this._uuid,
    this._nowUtc, {
    required this.rebuildNotifications,
    required this.onMutationQueued,
  });

  final TaskRowStore _rows;
  final Uuid _uuid;
  final DateTime Function() _nowUtc;
  final Future<void> Function() rebuildNotifications;
  final void Function()? onMutationQueued;

  AppDatabase get _database => _rows.database;
  String get _accountId => _rows.accountId;
  String _now() => _nowUtc().toIso8601String();

  Future<bool> taskDuplicationRequiresSchedulingConsent(
    String taskListId,
    String taskId,
  ) async {
    final account = await (_database.select(
      _database.accounts,
    )..where((r) => r.id.equals(_accountId))).getSingle();
    if (account.provider != 'caldav') return false;
    final list = await _rows.requireList(taskListId);
    final visited = <String>{};
    Future<bool> inspect(Task task) async {
      if (!visited.add(task.id)) {
        throw StateError('The DAV task hierarchy contains a cycle.');
      }
      final raw = await nativeTaskExport(taskListId, task.id);
      if (raw != null && icalHasAttendees(raw)) return true;
      for (final child in await _davChildren(list.id, task)) {
        if (await inspect(child)) return true;
      }
      return false;
    }

    return inspect(await _rows.requireTask(taskListId, taskId));
  }

  Future<String> duplicateTask(
    String taskListId,
    String taskId, {
    bool allowScheduling = false,
  }) async {
    final taskList = await _rows.requireList(taskListId);
    if (taskList.davCollectionId == null) {
      throw UnsupportedError(
        'Native task duplication is only available for DAV task lists.',
      );
    }
    final source = await _rows.requireTask(taskList.id, taskId);
    if (source.recurrenceIdKey != null) {
      throw UnsupportedError(
        'An individual recurring DAV task occurrence cannot be duplicated.',
      );
    }
    final existingParent = await _davParentTask(taskList.id, source);
    final result = await _duplicateDavTaskNode(
      taskList,
      source,
      parentId: existingParent?.id,
      parentUid: existingParent?.icalUid,
      dependsOnOperationId: null,
      allowScheduling: allowScheduling,
    );
    await rebuildNotifications();
    onMutationQueued?.call();
    return result.localId;
  }

  Future<String?> nativeTaskExport(
    String taskListId,
    String taskId, {
    bool forDisplay = false,
  }) async {
    final taskList = await _rows.requireList(taskListId);
    if (taskList.davCollectionId == null) return null;
    final task = await _rows.requireTask(taskList.id, taskId);
    final objectId = task.davObjectId;
    if (objectId == null) {
      final create = await _pendingDavCreateForProjection(task.id);
      return create == null ? null : pendingDavCreateRawIcs(create);
    }
    final queue = DavPendingOperationQueue(
      database: _database,
      idFactory: _uuid.v4,
      nowUtc: _nowUtc,
    );
    final read = forDisplay
        ? queue.visibleRawIcsForObject
        : queue.exportRawIcsForObject;
    return read(
      accountId: _accountId,
      collectionId: taskList.davCollectionId!,
      objectId: objectId,
    );
  }

  Future<String?> _taskAssignmentOrganizer(
    String collectionId,
    Map<String, Object?> fields,
  ) async {
    if (!fields.containsKey('taskAssignment')) return null;
    final collection =
        await (_database.select(_database.davCollections)..where(
              (row) =>
                  row.accountId.equals(_accountId) &
                  row.id.equals(collectionId),
            ))
            .getSingle();
    final account = await (_database.select(
      _database.accounts,
    )..where((row) => row.id.equals(_accountId))).getSingle();
    final policy = await NextcloudSchedulingPolicy.loadForProvider(
      _database,
      collection,
      BusyProviderCodec.requireStorageValue(account.provider),
    );
    if (policy?.canInvite != true || policy?.organizerAddress == null) {
      throw schedulingDenied('DavTaskAssignmentDenied');
    }
    return policy!.organizerAddress;
  }

  Future<String> create(TaskList taskList, TaskCreateInput input) async {
    final collectionId = taskList.davCollectionId!;
    final fields = Map<String, Object?>.from(input.toFields());
    await _ensureDavCreateAllowed(taskList, fields);
    final parent = await _davParent(
      taskList.id,
      input.parentTaskId,
      childTaskId: null,
    );
    final assignmentOrganizer = await _taskAssignmentOrganizer(
      collectionId,
      fields,
    );
    final object = buildDavTaskObject(
      fields,
      assignmentOrganizer: assignmentOrganizer,
      parentUid: parent?.icalUid,
      idFactory: _uuid.v4,
      nowUtc: _nowUtc,
    );
    final semantic = IcalSemanticDocument.parse(object.rawIcs);
    final master = semantic.components.single;
    final sortOrder = nextcloudTaskSortOrder(master);
    final now = _now();
    final localId = 'dav-local-task-${_uuid.v4()}';
    final metadata = jsonEncode({
      'transport': 'caldav',
      'uid': object.uid,
      'localPendingCreate': true,
      ...davTaskTemporalMetadata(
        start: master.start,
        due: master.due,
        timeZoneResolver: IcalTimeZoneResolver.fromDocument(semantic),
      ),
    });
    await _database.transaction(() async {
      if (parent != null &&
          !requestsDavTaskCompletion(fields) &&
          davTaskCompleted(parent)) {
        await _updateDavTaskHierarchyNode(taskList, parent.id, const {
          'percentComplete': 0,
        }, visited: <String>{});
      }
      await _database.tasksDao.upsertTask(
        TasksCompanion.insert(
          accountId: _accountId,
          taskListId: taskList.id,
          id: localId,
          davCollectionId: Value(collectionId),
          icalUid: Value(object.uid),
          parentUid: Value(parent?.icalUid),
          sortOrder: Value(sortOrder),
          title: input.title.trim(),
          status: Value(fields['status']?.toString() ?? 'needsAction'),
          parent: Value(parent?.id),
          position: Value('$sortOrder'),
          providerMetadataJson: Value(metadata),
          rawJson: metadata,
          localDirty: const Value(true),
          localCreated: const Value(true),
          createdLocalAtUtc: now,
          updatedLocalAtUtc: now,
        ),
      );
      await _rows.patch(taskList.id, localId, fields, now);
      await DavPendingOperationQueue(
        database: _database,
        idFactory: _uuid.v4,
        nowUtc: _nowUtc,
      ).enqueueCreate(
        accountId: _accountId,
        collectionId: collectionId,
        object: object,
        allowScheduling: assignmentOrganizer != null,
        localProjectionId: localId,
      );
    });
    return localId;
  }

  Future<({String localId, String uid, String lastOperationId})>
  _duplicateDavTaskNode(
    TaskList taskList,
    Task source, {
    required String? parentId,
    required String? parentUid,
    required String? dependsOnOperationId,
    bool preflight = true,
    required bool allowScheduling,
  }) async {
    if (preflight) {
      return _database.transaction(() async {
        await _preflightDavTaskTree(taskList, source);
        return _duplicateDavTaskNode(
          taskList,
          source,
          parentId: parentId,
          parentUid: parentUid,
          dependsOnOperationId: dependsOnOperationId,
          preflight: false,
          allowScheduling: allowScheduling,
        );
      });
    }
    await _ensureDavTaskMutable(taskList, source);
    final collectionId = taskList.davCollectionId!;
    final sourceUid = source.icalUid;
    if (sourceUid == null || sourceUid.isEmpty) {
      throw StateError('The DAV task UID is unavailable.');
    }
    final queue = DavPendingOperationQueue(
      database: _database,
      idFactory: _uuid.v4,
      nowUtc: _nowUtc,
    );
    final sourceRaw = source.davObjectId == null
        ? pendingDavCreateRawIcs(
            await _pendingDavCreateForProjection(source.id) ??
                (throw StateError('The pending DAV task is unavailable.')),
          )
        : await queue.editableRawIcsForObject(
            accountId: _accountId,
            collectionId: collectionId,
            objectId: source.davObjectId!,
          );
    var copySourceRaw = sourceRaw;
    if (GeographicPoint.tryParse(
          latitude: source.locationLatitude,
          longitude: source.locationLongitude,
        ) ==
        null) {
      final remembered = await LocationResolutionRepository(_database).load(
        LocationItemIdentity(
          kind: LocationItemKind.task,
          accountId: _accountId,
          sourceId: source.taskListId,
          itemId: source.id,
        ),
        source.taskLocation ?? '',
      );
      if (remembered != null) {
        final patch = buildDavTaskUpdatePatch(
          target: IcalComponentKey(
            componentType: 'VTODO',
            uid: sourceUid,
            recurrenceIdKey: source.recurrenceIdKey,
          ),
          baselineRawIcs: sourceRaw,
          fields: {'locationPoint': remembered.point.toJson()},
          nowUtc: _nowUtc,
        );
        if (patch != null) {
          copySourceRaw = patch.applyTo(sourceRaw, nowUtc: _nowUtc());
        }
      }
    }
    final newUid = _uuid.v4();
    final duplicatedRaw = duplicateDavTaskResource(
      copySourceRaw,
      sourceUid: sourceUid,
      newUid: newUid,
      parentUid: parentUid,
      nowUtc: _nowUtc(),
    );
    final duplicatedSemantic = IcalSemanticDocument.parse(duplicatedRaw);
    final duplicatedMaster = duplicatedSemantic.components.singleWhere(
      (component) => component.recurrenceIdKey == null,
    );
    final sortOrder = nextcloudTaskSortOrder(duplicatedMaster);
    final localId = 'dav-local-task-${_uuid.v4()}';
    final metadata = jsonEncode({
      'transport': 'caldav',
      'uid': newUid,
      'localPendingCreate': true,
      'duplicatedFromUid': sourceUid,
      ...davTaskTemporalMetadata(
        start: duplicatedMaster.start,
        due: duplicatedMaster.due,
        timeZoneResolver: IcalTimeZoneResolver.fromDocument(duplicatedSemantic),
      ),
    });
    final now = _now();
    late final String operationId;
    await _database.transaction(() async {
      await _database.tasksDao.upsertTask(
        TasksCompanion.insert(
          accountId: _accountId,
          taskListId: taskList.id,
          id: localId,
          davCollectionId: Value(collectionId),
          icalUid: Value(newUid),
          icalPriority: Value(source.icalPriority),
          percentComplete: Value(source.percentComplete),
          taskLocation: Value(source.taskLocation),
          locationLatitude: Value(duplicatedMaster.locationPoint?.latitude),
          locationLongitude: Value(duplicatedMaster.locationPoint?.longitude),
          taskUrl: Value(source.taskUrl),
          taskClassification: Value(source.taskClassification),
          taskPinned: Value(source.taskPinned),
          taskHideSubtasks: Value(source.taskHideSubtasks),
          taskHideCompletedSubtasks: Value(source.taskHideCompletedSubtasks),
          taskAlarmsJson: Value(source.taskAlarmsJson),
          parentUid: Value(parentUid),
          sortOrder: Value(sortOrder),
          title: source.title,
          notes: Value(source.notes),
          status: Value(source.status),
          dueUtc: Value(source.dueUtc),
          completedUtc: Value(source.completedUtc),
          providerStatus: Value(source.providerStatus),
          microsoftDueDateTime: Value(source.microsoftDueDateTime),
          microsoftDueTimeZone: Value(source.microsoftDueTimeZone),
          microsoftStartDateTime: Value(source.microsoftStartDateTime),
          microsoftStartTimeZone: Value(source.microsoftStartTimeZone),
          recurrenceJson: Value(source.recurrenceJson),
          importance: Value(source.importance),
          categoriesJson: Value(source.categoriesJson),
          parent: Value(parentId),
          position: Value('$sortOrder'),
          providerMetadataJson: Value(metadata),
          rawJson: metadata,
          localDirty: const Value(true),
          localCreated: const Value(true),
          createdLocalAtUtc: now,
          updatedLocalAtUtc: now,
        ),
      );
      operationId = await queue.enqueueCreate(
        accountId: _accountId,
        collectionId: collectionId,
        allowScheduling: allowScheduling,
        object: DavNewObject(
          uid: newUid,
          initialMemberName: '${_uuid.v4()}.ics',
          rawIcs: duplicatedRaw,
          componentType: 'VTODO',
        ),
        localProjectionId: localId,
        dependsOnOperationId: dependsOnOperationId,
      );
    });

    var lastOperationId = operationId;
    for (final child in await _davChildren(taskList.id, source)) {
      final duplicate = await _duplicateDavTaskNode(
        taskList,
        child,
        parentId: localId,
        parentUid: newUid,
        dependsOnOperationId: lastOperationId,
        preflight: false,
        allowScheduling: allowScheduling,
      );
      lastOperationId = duplicate.lastOperationId;
    }
    return (localId: localId, uid: newUid, lastOperationId: lastOperationId);
  }

  Future<void> _updateDavTask(
    TaskList taskList,
    String taskId,
    Map<String, Object?> requestedFields, {
    bool announce = true,
  }) async {
    final task = await _rows.requireTask(taskList.id, taskId);
    await _ensureDavTaskMutable(
      taskList,
      task,
      changesClassification: requestedFields.containsKey('taskClassification'),
    );
    if (task.recurrenceIdKey != null &&
        !requestedFields.keys.every(
          const {'taskAssignment', 'taskParticipants'}.contains,
        )) {
      throw UnsupportedError(
        'Editing an individual recurring DAV task occurrence is disabled.',
      );
    }
    final collectionId = taskList.davCollectionId!;
    final uid = task.icalUid;
    if (uid == null) throw StateError('The DAV task UID is unavailable.');
    final fields = Map<String, Object?>.from(requestedFields);
    String? parentUid;
    if (fields.containsKey('parentUid')) {
      final parent = await _davParent(
        taskList.id,
        fields['parentUid']?.toString(),
        childTaskId: task.id,
      );
      parentUid = parent?.icalUid;
      fields['parentUid'] = parentUid;
    }
    final target = IcalComponentKey(
      componentType: 'VTODO',
      uid: uid,
      recurrenceIdKey: task.recurrenceIdKey,
    );
    final queue = DavPendingOperationQueue(
      database: _database,
      idFactory: _uuid.v4,
      nowUtc: _nowUtc,
    );
    final objectId = task.davObjectId;
    late final String baselineRawIcs;
    if (objectId == null) {
      final create = await _pendingDavCreateForProjection(task.id);
      if (create == null) {
        throw StateError('The pending DAV task create is unavailable.');
      }
      baselineRawIcs = pendingDavCreateRawIcs(create);
    } else {
      baselineRawIcs = await queue.editableRawIcsForObject(
        accountId: _accountId,
        collectionId: collectionId,
        objectId: objectId,
      );
    }
    final mutationNow = _nowUtc().toUtc();
    final assignmentOrganizer = await _taskAssignmentOrganizer(
      collectionId,
      fields,
    );
    final patch = buildDavTaskMutationPatch(
      target: target,
      baselineRawIcs: baselineRawIcs,
      fields: fields,
      assignmentOrganizer: assignmentOrganizer,
      parentUid: parentUid,
      mutationNowUtc: mutationNow,
    );
    if (patch == null) return;
    final durablePatch = patch.materialize(mutationNow);
    final candidate = durablePatch.applyTo(baselineRawIcs, nowUtc: mutationNow);
    final now = mutationNow.toIso8601String();
    await _database.transaction(() async {
      if (objectId == null) {
        final updated = await queue.updateUnsentCreate(
          accountId: _accountId,
          collectionId: collectionId,
          localProjectionId: task.id,
          patch: durablePatch,
          allowScheduling: assignmentOrganizer != null,
        );
        if (!updated) {
          throw StateError(
            'The pending DAV task create is no longer editable.',
          );
        }
      } else {
        await queue.enqueueUpdate(
          accountId: _accountId,
          collectionId: collectionId,
          objectId: objectId,
          patch: durablePatch,
        );
      }
      if (objectId == null) {
        await _rows.patch(taskList.id, task.id, fields, now);
        final currentCreate = await _pendingDavCreateForProjection(task.id);
        if (currentCreate == null) {
          throw StateError('The pending DAV task create is unavailable.');
        }
        final semantic = IcalSemanticDocument.parse(
          pendingDavCreateRawIcs(currentCreate),
        );
        final master = semantic.components.singleWhere(
          (component) =>
              component.componentType == 'VTODO' &&
              component.uid == uid &&
              component.recurrenceId == null,
        );
        final metadata =
            Map<String, Object?>.from(
                jsonDecode(task.providerMetadataJson!) as Map,
              )
              ..remove('nativeStart')
              ..remove('nativeDue')
              ..remove('startUtc')
              ..remove('dueUtc');
        metadata.addAll(
          davTaskTemporalMetadata(
            start: master.start,
            due: master.due,
            timeZoneResolver: IcalTimeZoneResolver.fromDocument(semantic),
          ),
        );
        final metadataJson = jsonEncode(metadata);
        final temporal = davNativeTaskFields(metadataJson);
        final history = completedDavTaskCurrentInstance(semantic, master);
        final state = history?.taskUiState ?? master.taskUiState;
        final completed = history?.completed ?? master.completed;
        await _rows.write(
          taskList.id,
          task.id,
          TasksCompanion(
            providerMetadataJson: Value(metadataJson),
            status: Value(switch (state) {
              IcalTaskUiState.open => 'needsAction',
              IcalTaskUiState.inProgress => 'inProcess',
              IcalTaskUiState.completed => 'completed',
              IcalTaskUiState.cancelled => 'cancelled',
            }),
            providerStatus: Value(
              history != null ? 'COMPLETED' : master.status,
            ),
            percentComplete: Value(
              history != null ? 100 : master.percentComplete,
            ),
            completedUtc: Value(
              completed?.localValue.toUtc().toIso8601String(),
            ),
            dueUtc: Value(temporal.dueDateTime ?? temporal.startDateTime),
            microsoftDueDateTime: Value(temporal.dueDateTime),
            microsoftDueTimeZone: Value(temporal.dueTimeZone),
            microsoftStartDateTime: Value(temporal.startDateTime),
            microsoftStartTimeZone: Value(temporal.startTimeZone),
          ),
        );
      } else {
        final account = await (_database.select(
          _database.accounts,
        )..where((row) => row.id.equals(_accountId))).getSingle();
        await DavObjectRepository(database: _database)
            .projectLocalMutationCandidate(
              accountId: _accountId,
              collectionId: collectionId,
              provider: BusyProviderCodec.requireStorageValue(account.provider),
              objectId: objectId,
              candidateRawIcs: candidate,
              projectedAtUtc: mutationNow,
            );
      }
    });
    if (announce) {
      await rebuildNotifications();
      onMutationQueued?.call();
    }
  }

  /// Replies as the selected assignee on their copy of the component.
  Future<void> respondToDavTask(
    String taskListId,
    String taskId, {
    required String attendeeAddress,
    required DavTaskAssignmentResponse response,
    required String? observedRecurrenceIdKey,
    int? progress,
  }) async {
    if (progress != null &&
        (progress < 0 ||
            progress > 100 ||
            response !=
                (progress == 100
                    ? DavTaskAssignmentResponse.complete
                    : DavTaskAssignmentResponse.inProgress))) {
      throw ArgumentError.value(progress, 'progress');
    }
    final changed = await _database.transaction(() async {
      final list = await _rows.requireList(taskListId);
      final task = await _rows.requireTask(list.id, taskId);
      final collectionId = list.davCollectionId;
      final objectId = task.davObjectId;
      final uid = task.icalUid;
      if (collectionId == null ||
          objectId == null ||
          uid == null ||
          task.pendingDelete == true ||
          task.serverMissing == true ||
          task.providerStatus?.toUpperCase() == 'CANCELLED' ||
          task.recurrenceIdKey != observedRecurrenceIdKey) {
        throw schedulingDenied('DavTaskAssignmentDenied');
      }
      await _ensureDavTaskMutable(list, task);
      final collection =
          await (_database.select(_database.davCollections)..where(
                (row) =>
                    row.accountId.equals(_accountId) &
                    row.id.equals(collectionId),
              ))
              .getSingle();
      final account = await (_database.select(
        _database.accounts,
      )..where((row) => row.id.equals(_accountId))).getSingle();
      final provider = BusyProviderCodec.requireStorageValue(account.provider);
      final policy = await NextcloudSchedulingPolicy.loadForProvider(
        _database,
        collection,
        provider,
      );
      final queue = DavPendingOperationQueue(
        database: _database,
        idFactory: _uuid.v4,
        nowUtc: _nowUtc,
      );
      final baseline = await queue.editableRawIcsForObject(
        accountId: _accountId,
        collectionId: collectionId,
        objectId: objectId,
      );
      final key = IcalComponentKey(
        componentType: 'VTODO',
        uid: uid,
        recurrenceIdKey: task.recurrenceIdKey,
      );
      final component = IcalDocumentPatcher(IcalDocument.parse(baseline))
          .requireComponent(key);
      final address = normalizeCalendarAddress(attendeeAddress);
      final matching =
          policy
              ?.replyAttendees(component)
              .where((row) => normalizeCalendarAddress(row.rawValue) == address)
              .toSet() ??
          {};
      if (matching.isEmpty) throw schedulingDenied('DavTaskAssignmentDenied');
      final percentage = component.firstProperty('PERCENT-COMPLETE');
      final completed = component.firstProperty('COMPLETED');
      if (progress != null &&
          (percentage?.isDerived == true || completed?.isDerived == true)) {
        throw schedulingDenied('DavTaskAssignmentDenied');
      }
      final progressChanged =
          progress != null &&
          (percentage?.rawValue != '$progress' ||
              (completed != null) != (progress == 100));
      if (matching.every(
            (row) => row.parameterValue('PARTSTAT') == response.status,
          ) &&
          !progressChanged) {
        return false;
      }
      final now = _nowUtc().toUtc();
      final stamp = nextcloudIcalUtc(now);
      final patch = DavMutationPatch(
        target: key,
        requiresScheduling: true,
        scope: task.recurrenceIdKey == null
            ? DavMutationScope.recurrenceMaster
            : DavMutationScope.recurrenceException,
        operations: [
          DavPatchOperation.replaceRepeatedRaw('ATTENDEE', [
            for (final row in component.propertiesNamed('ATTENDEE'))
              matching.contains(row)
                  ? davAttendeeResponse(row, response.status)
                  : DavRawPropertyValue.fromProperty(row),
          ]),
          if (progressChanged) ...[
            DavPatchOperation.setRaw(
              'PERCENT-COMPLETE',
              '$progress',
              preserveParameters: true,
            ),
            DavPatchOperation.setRaw(
              'COMPLETED',
              progress == 100 ? completed?.rawValue ?? stamp : null,
              preserveParameters: true,
            ),
          ],
          DavPatchOperation.setRaw('DTSTAMP', stamp),
          DavPatchOperation.setRaw('LAST-MODIFIED', stamp),
        ],
      );
      await queue.enqueueUpdate(
        accountId: _accountId,
        collectionId: collectionId,
        objectId: objectId,
        patch: patch,
      );
      await DavObjectRepository(database: _database)
          .projectLocalMutationCandidate(
            accountId: _accountId,
            collectionId: collectionId,
            provider: provider,
            objectId: objectId,
            candidateRawIcs: patch.applyTo(baseline, nowUtc: now),
            projectedAtUtc: now,
          );
      return true;
    });
    if (changed) onMutationQueued?.call();
  }

  Future<void> validateObserved(
    TaskEntity? observed,
    TaskEntity current,
    Map<String, Object?> fields,
  ) async {
    if (observed == null) return;
    const lifecycleFields = {
      'status',
      'completed',
      'taskStatus',
      'percentComplete',
      'completedAtUtc',
    };
    if (!fields.keys.any(lifecycleFields.contains)) {
      validateObservedTask(observed, current, fields.keys);
      return;
    }
    final objectId = current.davObjectId;
    final String baseline;
    if (objectId == null) {
      final create = await _pendingDavCreateForProjection(current.id);
      if (create == null) {
        throw StateError('The pending DAV task create is unavailable.');
      }
      baseline = pendingDavCreateRawIcs(create);
    } else {
      baseline = await DavPendingOperationQueue(database: _database)
          .editableRawIcsForObject(
            accountId: _accountId,
            collectionId: current.davCollectionId!,
            objectId: objectId,
          );
    }
    final patch = buildDavTaskMutationPatch(
      target: IcalComponentKey(
        componentType: 'VTODO',
        uid: current.icalUid!,
        recurrenceIdKey: current.recurrenceIdKey,
      ),
      baselineRawIcs: baseline,
      fields: Map.of(fields)..remove('taskAssignment'),
      mutationNowUtc: _nowUtc().toUtc(),
    );
    final properties = patch?.changedProperties ?? const <String>{};
    // A percentage/completion transition writes all three lifecycle values.
    // An explicit cancellation writes STATUS only. Derive that distinction
    // from the actual patch so an untouched timestamp remains mergeable.
    final affected = {
      for (final field in fields.keys)
        if (!lifecycleFields.contains(field)) field,
      if (properties.contains('STATUS')) 'taskStatus',
      if (properties.contains('PERCENT-COMPLETE')) 'percentComplete',
      if (properties.contains('COMPLETED')) 'completedAtUtc',
      // Recurring completion can write a detached history component while
      // leaving the advancing master's wire state open. Its effective local
      // lifecycle still belongs to the editor's observed occurrence.
      if (properties.contains('COMPONENT-SET')) ...{
        'taskStatus',
        'percentComplete',
        'completedAtUtc',
      },
    };
    validateObservedTask(observed, current, affected);
  }

  Future<void> updateWithHierarchy(
    TaskList taskList,
    String taskId,
    Map<String, Object?> fields, {
    Future<void> Function()? beforeMutation,
  }) async {
    await _database.transaction(() async {
      await beforeMutation?.call();
      await _updateDavTaskHierarchyNode(
        taskList,
        taskId,
        fields,
        visited: <String>{},
      );
    });
    await rebuildNotifications();
    onMutationQueued?.call();
  }

  Future<void> _updateDavTaskHierarchyNode(
    TaskList taskList,
    String taskId,
    Map<String, Object?> fields, {
    required Set<String> visited,
  }) async {
    if (!visited.add(taskId)) {
      throw StateError('The DAV task hierarchy contains a cycle.');
    }
    final task = await _rows.requireTask(taskList.id, taskId);
    try {
      if (fields.containsKey('percentComplete')) {
        final percent = fields['percentComplete'];
        if (percent is! int || percent < 0 || percent > 100) {
          throw ArgumentError.value(percent, 'percentComplete');
        }
        if (percent < 100) {
          final parent = await _davParentTask(taskList.id, task);
          if (parent != null && davTaskClosed(parent)) {
            await _updateDavTaskHierarchyNode(taskList, parent.id, const {
              'percentComplete': 0,
            }, visited: visited);
          }
        } else {
          for (final child in await _davChildren(taskList.id, task)) {
            if (!davTaskClosed(child)) {
              await _updateDavTaskHierarchyNode(taskList, child.id, const {
                'percentComplete': 100,
              }, visited: visited);
            }
          }
        }
      } else if (fields.containsKey('taskStatus') ||
          fields.containsKey('status')) {
        final requested = fields.containsKey('taskStatus')
            ? fields['taskStatus']
            : fields['status'];
        final status = davProviderStatus(requested);
        if (status != 'CANCELLED' && !davTaskCompleted(task)) {
          final parent = await _davParentTask(taskList.id, task);
          if (parent != null && davTaskClosed(parent)) {
            await _updateDavTaskHierarchyNode(taskList, parent.id, const {
              'taskStatus': 'IN-PROCESS',
            }, visited: visited);
          }
        } else {
          for (final child in await _davChildren(taskList.id, task)) {
            if (!davTaskClosed(child)) {
              await _updateDavTaskHierarchyNode(taskList, child.id, const {
                'taskStatus': 'CANCELLED',
              }, visited: visited);
            }
          }
        }
      }
      await _updateDavTask(taskList, task.id, fields, announce: false);
    } finally {
      visited.remove(taskId);
    }
  }

  Future<String?> delete(
    TaskList taskList,
    String taskId, {
    String? dependsOnOperationId,
    bool preflight = true,
  }) async {
    final task = await _rows.requireTask(taskList.id, taskId);
    if (preflight) {
      return _database.transaction(() async {
        await _preflightDavTaskTree(taskList, task);
        return delete(
          taskList,
          task.id,
          dependsOnOperationId: dependsOnOperationId,
          preflight: false,
        );
      });
    }
    await _ensureDavTaskMutable(taskList, task);
    if (task.recurrenceIdKey != null) {
      throw UnsupportedError(
        'Deleting an individual recurring DAV task occurrence is disabled.',
      );
    }
    final collectionId = taskList.davCollectionId!;
    final uid = task.icalUid;
    if (uid == null) throw StateError('The DAV task UID is unavailable.');
    final children = await _davChildren(taskList.id, task);
    var dependency = dependsOnOperationId;
    for (final child in children) {
      dependency = await delete(
        taskList,
        child.id,
        dependsOnOperationId: dependency,
        preflight: false,
      );
    }
    final queue = DavPendingOperationQueue(
      database: _database,
      idFactory: _uuid.v4,
      nowUtc: _nowUtc,
    );
    final objectId = task.davObjectId;
    String? operationId;
    await _database.transaction(() async {
      if (objectId == null) {
        final cancelled = await queue.cancelUnsentCreate(
          accountId: _accountId,
          collectionId: collectionId,
          localProjectionId: task.id,
        );
        if (!cancelled) {
          throw StateError(
            'The DAV task create may already be in progress and cannot be '
            'cancelled locally.',
          );
        }
        await (_database.delete(_database.tasks)..where(
              (row) =>
                  row.accountId.equals(_accountId) &
                  row.taskListId.equals(taskList.id) &
                  row.id.equals(task.id),
            ))
            .go();
      } else {
        final object = await (_database.select(
          _database.davObjects,
        )..where((row) => row.id.equals(objectId))).getSingleOrNull();
        if (object == null || object.collectionId != collectionId) {
          throw StateError('The DAV task baseline is unavailable.');
        }
        final semantic = IcalSemanticDocument.parse(object.rawIcsBody);
        final components = semantic.components
            .where(
              (component) =>
                  component.componentType == 'VTODO' && component.uid == uid,
            )
            .toList(growable: false);
        if (components.isEmpty) {
          throw StateError('The DAV task component is unavailable.');
        }
        final targets = [
          for (final component in components)
            IcalComponentKey(
              componentType: component.componentType,
              uid: uid,
              recurrenceIdKey: component.recurrenceIdKey,
            ),
        ];
        final targetDocumentComponents = {
          for (final component in components) component.documentComponent,
        };
        final hasUntargetedCalendarComponent = semantic
            .document
            .calendarComponents
            .any(
              (component) =>
                  component.name != 'VTIMEZONE' &&
                  !targetDocumentComponents.contains(component),
            );
        final scope = components.length > 1
            ? DavMutationScope.recurrenceMaster
            : DavMutationScope.object;
        if (!hasUntargetedCalendarComponent) {
          operationId = await queue.enqueueDelete(
            accountId: _accountId,
            collectionId: collectionId,
            objectId: objectId,
            target: targets.first,
            scope: scope,
            dependsOnOperationId: dependency,
          );
          await (_database.update(
            _database.tasks,
          )..where((row) => row.davObjectId.equals(objectId))).write(
            TasksCompanion(
              pendingDelete: const Value(true),
              localDirty: const Value(true),
              updatedLocalAtUtc: Value(_now()),
            ),
          );
        } else {
          final patch = buildDavComponentRemovalPatch(
            targets: targets,
            scope: scope,
          );
          final candidate = patch.applyTo(object.rawIcsBody, nowUtc: _nowUtc());
          operationId = await queue.enqueueUpdate(
            accountId: _accountId,
            collectionId: collectionId,
            objectId: objectId,
            patch: patch,
            dependsOnOperationId: dependency,
          );
          final account = await (_database.select(
            _database.accounts,
          )..where((row) => row.id.equals(_accountId))).getSingle();
          await DavObjectRepository(
            database: _database,
          ).projectLocalMutationCandidate(
            accountId: _accountId,
            collectionId: collectionId,
            provider: BusyProviderCodec.requireStorageValue(account.provider),
            objectId: objectId,
            candidateRawIcs: candidate,
            projectedAtUtc: _nowUtc(),
          );
        }
      }
    });
    return operationId ?? dependency;
  }

  Future<void> move(TaskList taskList, TaskMoveInput input) async {
    final destination = input.destinationTaskListId;
    final task = await _rows.requireTask(taskList.id, input.taskId);
    await _ensureDavTaskMutable(taskList, task);
    if (task.recurrenceIdKey != null) {
      throw UnsupportedError(
        'An individual recurring DAV task occurrence cannot be moved.',
      );
    }
    if (destination != null && destination != taskList.id) {
      final destinationList = await _rows.requireList(destination);
      if (destinationList.davCollectionId == null) {
        throw UnsupportedError(
          'Tasks cannot be moved between DAV and non-DAV task lists.',
        );
      }
      final parent = await _davParent(
        destinationList.id,
        input.parentTaskId,
        childTaskId: null,
      );
      await _ensureDavDestinationAllowsTask(destinationList, task);
      await _moveDavTaskTreeToCollection(
        sourceList: taskList,
        destinationList: destinationList,
        task: task,
        parentId: parent?.id,
        parentUid: parent?.icalUid,
        completeSubtree: parent != null && davTaskCompleted(parent),
        dependsOnOperationId: null,
      );
      return;
    }
    await _database.transaction(() async {
      final task = await _rows.requireTask(taskList.id, input.taskId);
      await _ensureDavTaskMutable(taskList, task);
      final parent = await _davParent(
        taskList.id,
        input.parentTaskId,
        childTaskId: task.id,
      );
      final ordering = await _davSortOrderForMove(
        taskList.id,
        parentId: parent?.id,
        previousSiblingTaskId: input.previousSiblingTaskId,
        movingTaskId: task.id,
      );
      for (final adjustment in ordering.adjustments) {
        await _ensureDavTaskMutable(
          taskList,
          await _rows.requireTask(taskList.id, adjustment.taskId),
        );
      }
      if (parent != null &&
          davTaskCompleted(parent) &&
          !davTaskCompleted(task)) {
        final visited = <String>{};
        Future<void> preflightCompletion(Task member) async {
          if (!visited.add(member.id)) {
            throw StateError('The DAV task hierarchy contains a cycle.');
          }
          await _ensureDavTaskMutable(taskList, member);
          for (final child in await _davChildren(taskList.id, member)) {
            if (!davTaskClosed(child)) await preflightCompletion(child);
          }
        }

        await preflightCompletion(task);
      }
      for (final adjustment in ordering.adjustments) {
        await _updateDavTask(taskList, adjustment.taskId, {
          'sortOrder': adjustment.sortOrder,
        }, announce: false);
      }
      final sortOrder = ordering.movingSortOrder;
      final fields = <String, Object?>{
        'parentUid': parent?.icalUid,
        'sortOrder': sortOrder,
      };
      await _updateDavTask(taskList, task.id, fields, announce: false);
      if (parent != null &&
          davTaskCompleted(parent) &&
          !davTaskCompleted(task)) {
        await _updateDavTaskHierarchyNode(taskList, task.id, const {
          'percentComplete': 100,
        }, visited: <String>{});
      }
      await _rows.write(
        taskList.id,
        task.id,
        TasksCompanion(
          parent: Value(parent?.id),
          parentUid: Value(parent?.icalUid),
          sortOrder: Value(sortOrder),
          position: Value('$sortOrder'),
          pendingMove: const Value(true),
          localDirty: const Value(true),
          updatedLocalAtUtc: Value(_now()),
        ),
      );
    });
  }

  Future<String> _moveDavTaskTreeToCollection({
    required TaskList sourceList,
    required TaskList destinationList,
    required Task task,
    required String? parentId,
    required String? parentUid,
    required bool completeSubtree,
    required String? dependsOnOperationId,
    bool preflight = true,
  }) async {
    if (preflight) {
      return _database.transaction(() async {
        await _preflightDavTaskTree(
          sourceList,
          task,
          destination: destinationList,
        );
        return _moveDavTaskTreeToCollection(
          sourceList: sourceList,
          destinationList: destinationList,
          task: task,
          parentId: parentId,
          parentUid: parentUid,
          completeSubtree: completeSubtree,
          dependsOnOperationId: dependsOnOperationId,
          preflight: false,
        );
      });
    }
    await _ensureDavTaskMutable(sourceList, task);
    await _ensureDavDestinationAllowsTask(destinationList, task);
    var dependency = dependsOnOperationId;
    final children = await _davChildren(sourceList.id, task);
    for (final child in children) {
      dependency = await _moveDavTaskTreeToCollection(
        sourceList: sourceList,
        destinationList: destinationList,
        task: child,
        parentId: task.id,
        parentUid: task.icalUid,
        completeSubtree: completeSubtree,
        dependsOnOperationId: dependency,
        preflight: false,
      );
    }

    final queue = DavPendingOperationQueue(
      database: _database,
      idFactory: _uuid.v4,
      nowUtc: _nowUtc,
    );
    final fields = <String, Object?>{
      if (task.parentUid != parentUid) 'parentUid': parentUid,
      if (completeSubtree && !davTaskCompleted(task)) 'percentComplete': 100,
    };
    if (GeographicPoint.tryParse(
          latitude: task.locationLatitude,
          longitude: task.locationLongitude,
        ) ==
        null) {
      final remembered = await LocationResolutionRepository(_database).load(
        LocationItemIdentity(
          kind: LocationItemKind.task,
          accountId: _accountId,
          sourceId: sourceList.id,
          itemId: task.id,
        ),
        task.taskLocation ?? '',
      );
      if (remembered != null) {
        fields['locationPoint'] = remembered.point.toJson();
      }
    }
    final uid = task.icalUid;
    if (uid == null || uid.isEmpty) {
      throw StateError('The DAV task UID is unavailable.');
    }
    final objectId = task.davObjectId;
    DavMutationPatch? postMovePatch;
    String? candidateRawIcs;
    late final String operationId;
    if (objectId == null) {
      final create = await _pendingDavCreateForProjection(task.id);
      if (create == null) {
        throw StateError('The pending DAV task create is unavailable.');
      }
      final sourceObject = pendingDavCreateObject(create);
      var movedRaw = sourceObject.rawIcs;
      if (fields.isNotEmpty) {
        final patch = buildDavTaskUpdatePatch(
          target: IcalComponentKey(componentType: 'VTODO', uid: uid),
          baselineRawIcs: movedRaw,
          fields: fields,
          parentUid: parentUid,
          nowUtc: _nowUtc,
        );
        if (patch != null) {
          movedRaw = patch.applyTo(movedRaw, nowUtc: _nowUtc().toUtc());
        }
      }
      final cancelled = await queue.cancelUnsentCreate(
        accountId: _accountId,
        collectionId: sourceList.davCollectionId!,
        localProjectionId: task.id,
      );
      if (!cancelled) {
        throw StateError(
          'The pending DAV task create can no longer be moved locally.',
        );
      }
      operationId = await queue.enqueueCreate(
        accountId: _accountId,
        collectionId: destinationList.davCollectionId!,
        object: DavNewObject(
          uid: sourceObject.uid,
          initialMemberName: sourceObject.initialMemberName,
          rawIcs: movedRaw,
          componentType: sourceObject.componentType,
        ),
        localProjectionId: task.id,
        dependsOnOperationId: dependency,
      );
    } else {
      final editableRaw = await queue.editableRawIcsForObject(
        accountId: _accountId,
        collectionId: sourceList.davCollectionId!,
        objectId: objectId,
      );
      postMovePatch = fields.isEmpty
          ? null
          : buildDavTaskUpdatePatch(
              target: IcalComponentKey(componentType: 'VTODO', uid: uid),
              baselineRawIcs: editableRaw,
              fields: fields,
              parentUid: parentUid,
              nowUtc: _nowUtc,
            );
      candidateRawIcs =
          postMovePatch?.applyTo(editableRaw, nowUtc: _nowUtc().toUtc()) ??
          editableRaw;
    }

    final now = _now();
    if (objectId == null) {
      await _rows.write(
        sourceList.id,
        task.id,
        TasksCompanion(
          taskListId: Value(destinationList.id),
          davCollectionId: Value(destinationList.davCollectionId),
          providerMetadataJson: Value(taskMetadataAfterListMove(task)),
          locationLatitude: fields.containsKey('locationPoint')
              ? Value(
                  GeographicPoint.fromJson(fields['locationPoint'])?.latitude,
                )
              : const Value.absent(),
          locationLongitude: fields.containsKey('locationPoint')
              ? Value(
                  GeographicPoint.fromJson(fields['locationPoint'])?.longitude,
                )
              : const Value.absent(),
          parent: Value(parentId),
          parentUid: Value(parentUid),
          status: completeSubtree
              ? const Value('completed')
              : const Value.absent(),
          providerStatus: completeSubtree
              ? const Value('COMPLETED')
              : const Value.absent(),
          percentComplete: completeSubtree
              ? const Value(100)
              : const Value.absent(),
          completedUtc: completeSubtree
              ? Value(task.completedUtc ?? now)
              : const Value.absent(),
          pendingMove: const Value(true),
          localDirty: const Value(true),
          updatedLocalAtUtc: Value(now),
        ),
      );
    } else {
      final account = await (_database.select(
        _database.accounts,
      )..where((row) => row.id.equals(_accountId))).getSingle();
      await _database.transaction(() async {
        operationId = await queue.enqueueMove(
          accountId: _accountId,
          sourceCollectionId: sourceList.davCollectionId!,
          destinationCollectionId: destinationList.davCollectionId!,
          objectId: objectId,
          target: IcalComponentKey(componentType: 'VTODO', uid: uid),
          localProjectionId: task.id,
          postMovePatch: postMovePatch,
          dependsOnOperationId: dependency,
        );
        await DavObjectRepository(database: _database)
            .projectLocalMutationCandidate(
              accountId: _accountId,
              collectionId: sourceList.davCollectionId!,
              provider: BusyProviderCodec.requireStorageValue(account.provider),
              objectId: objectId,
              candidateRawIcs: candidateRawIcs!,
              projectedAtUtc: _nowUtc(),
            );
        await (_database.update(_database.tasks)..where(
              (row) =>
                  row.accountId.equals(_accountId) &
                  row.davObjectId.equals(objectId),
            ))
            .write(
              TasksCompanion(
                taskListId: Value(destinationList.id),
                davCollectionId: Value(destinationList.davCollectionId),
                parent: Value(parentId),
                parentUid: Value(parentUid),
                status: completeSubtree
                    ? const Value('completed')
                    : const Value.absent(),
                providerStatus: completeSubtree
                    ? const Value('COMPLETED')
                    : const Value.absent(),
                percentComplete: completeSubtree
                    ? const Value(100)
                    : const Value.absent(),
                completedUtc: completeSubtree
                    ? Value(task.completedUtc ?? now)
                    : const Value.absent(),
                pendingMove: const Value(true),
                localDirty: const Value(true),
                updatedLocalAtUtc: Value(now),
              ),
            );
        final movedRows =
            await (_database.select(_database.tasks)..where(
                  (row) =>
                      row.accountId.equals(_accountId) &
                      row.davObjectId.equals(objectId),
                ))
                .get();
        for (final moved in movedRows) {
          // Each history projection has its own native temporal metadata.
          // Add only the established source scope to that row's metadata.
          await (_database.update(_database.tasks)..where(
                (row) =>
                    row.accountId.equals(_accountId) &
                    row.taskListId.equals(destinationList.id) &
                    row.id.equals(moved.id),
              ))
              .write(
                TasksCompanion(
                  providerMetadataJson: Value(
                    taskMetadataAfterListMove(
                      moved,
                      sourceListId: sourceList.id,
                    ),
                  ),
                ),
              );
        }
      });
    }
    return operationId;
  }

  Future<List<Task>> closedRoots(TaskList taskList) async {
    final rows =
        await (_database.select(_database.tasks)..where(
              (row) =>
                  row.accountId.equals(_accountId) &
                  row.taskListId.equals(taskList.id) &
                  row.recurrenceIdKey.isNull() &
                  row.pendingDelete.equals(false) &
                  row.serverMissing.equals(false),
            ))
            .get();
    final ids = {for (final task in rows) task.id};
    final uids = {
      for (final task in rows)
        if (task.icalUid case final uid?) uid,
    };
    return rows
        .where((task) {
          if (!davTaskClosed(task)) return false;
          final parent = task.parent;
          final parentUid = task.parentUid;
          final parentAvailable =
              (parent != null && ids.contains(parent)) ||
              (parentUid != null && uids.contains(parentUid));
          return !parentAvailable;
        })
        .toList(growable: false);
  }

  Future<void> clearCompleted(TaskList taskList) async {
    final roots = await closedRoots(taskList);
    final failures = <String>[];
    var queued = 0;
    for (final task in roots) {
      try {
        await delete(taskList, task.id);
        queued += 1;
      } on Object {
        failures.add(task.id);
      }
    }
    if (queued > 0) {
      await rebuildNotifications();
      onMutationQueued?.call();
    }
    if (failures.isNotEmpty) {
      throw DavTaskBatchMutationException(
        appliedCount: queued,
        failedCount: failures.length,
      );
    }
  }

  Future<Task?> _davParent(
    String taskListId,
    String? parentTaskId, {
    required String? childTaskId,
  }) async {
    if (parentTaskId == null || parentTaskId.isEmpty) return null;
    final rows =
        await (_database.select(_database.tasks)..where(
              (row) =>
                  row.accountId.equals(_accountId) &
                  row.taskListId.equals(taskListId) &
                  row.recurrenceIdKey.isNull() &
                  row.serverMissing.equals(false) &
                  row.pendingDelete.equals(false),
            ))
            .get();
    final parent = rows.firstWhereOrNull(
      (row) => row.id == parentTaskId || row.icalUid == parentTaskId,
    );
    if (parent == null || parent.icalUid == null) {
      throw StateError('The DAV parent task is unavailable.');
    }
    if (childTaskId != null && wouldCreateDavCycle(rows, childTaskId, parent)) {
      throw ArgumentError('A task cannot be moved beneath its own subtree.');
    }
    return parent;
  }

  Future<List<Task>> _davChildren(String taskListId, Task task) {
    return (_database.select(_database.tasks)
          ..where(
            (row) =>
                row.accountId.equals(_accountId) &
                row.taskListId.equals(taskListId) &
                row.recurrenceIdKey.isNull() &
                row.pendingDelete.equals(false) &
                row.serverMissing.equals(false) &
                (row.parent.equals(task.id) |
                    (task.icalUid == null
                        ? const Constant(false)
                        : row.parentUid.equals(task.icalUid!))),
          )
          ..orderBy([(row) => OrderingTerm.asc(row.sortOrder)]))
        .get();
  }

  Future<Task?> _davParentTask(String taskListId, Task task) async {
    final parentId = task.parent;
    final parentUid = task.parentUid;
    if ((parentId == null || parentId.isEmpty) &&
        (parentUid == null || parentUid.isEmpty)) {
      return null;
    }
    return (_database.select(_database.tasks)
          ..where(
            (row) =>
                row.accountId.equals(_accountId) &
                row.taskListId.equals(taskListId) &
                row.recurrenceIdKey.isNull() &
                row.pendingDelete.equals(false) &
                row.serverMissing.equals(false) &
                ((parentId == null
                        ? const Constant(false)
                        : row.id.equals(parentId)) |
                    (parentUid == null
                        ? const Constant(false)
                        : row.icalUid.equals(parentUid))),
          )
          ..limit(1))
        .getSingleOrNull();
  }

  /// Validate the whole actionable tree before queueing its first member.
  /// Detached history belongs to each master's complete resource and never
  /// becomes a second hierarchy action. The surrounding transaction also
  /// rolls back later queue/candidate validation failures.
  Future<void> _preflightDavTaskTree(
    TaskList taskList,
    Task root, {
    TaskList? destination,
  }) async {
    final active = <String>{};
    final visited = <String>{};
    Future<void> visit(Task task) async {
      if (!active.add(task.id)) {
        throw StateError('The DAV task hierarchy contains a cycle.');
      }
      if (!visited.add(task.id)) {
        active.remove(task.id);
        return;
      }
      if (task.recurrenceIdKey != null) {
        throw UnsupportedError(
          'An individual recurring DAV task occurrence cannot be mutated.',
        );
      }
      await _ensureDavTaskMutable(taskList, task);
      if (destination != null) {
        await _ensureDavDestinationAllowsTask(destination, task);
      }
      if (task.icalUid == null || task.icalUid!.isEmpty) {
        throw StateError('The DAV task UID is unavailable.');
      }
      if (task.davObjectId == null) {
        if (await _pendingDavCreateForProjection(task.id) == null) {
          throw StateError('The pending DAV task is unavailable.');
        }
      } else {
        final object = await (_database.select(
          _database.davObjects,
        )..where((row) => row.id.equals(task.davObjectId!))).getSingleOrNull();
        if (object == null || object.collectionId != taskList.davCollectionId) {
          throw StateError('The DAV task baseline is unavailable.');
        }
      }
      for (final child in await _davChildren(taskList.id, task)) {
        await visit(child);
      }
      active.remove(task.id);
    }

    await visit(root);
  }

  Future<void> _ensureDavCreateAllowed(
    TaskList taskList,
    Map<String, Object?> fields,
  ) async {
    if (!await _davCollectionIsShared(taskList.davCollectionId!)) return;
    final classification = davClassification(fields['taskClassification']);
    if (classification != null && classification != 'PUBLIC') {
      throw UnsupportedError(
        'Private and confidential tasks cannot be created in a calendar '
        'shared with this account.',
      );
    }
  }

  Future<void> _ensureDavTaskMutable(
    TaskList taskList,
    Task task, {
    bool changesClassification = false,
  }) async {
    if (!await _davCollectionIsShared(taskList.davCollectionId!)) return;
    final classification =
        task.taskClassification?.trim().toUpperCase() ?? 'PUBLIC';
    if (classification != 'PUBLIC') {
      throw UnsupportedError(
        'Private and confidential tasks in a shared calendar are read-only.',
      );
    }
    if (changesClassification) {
      throw UnsupportedError(
        'Task classification cannot be changed in a calendar shared with '
        'this account.',
      );
    }
  }

  Future<void> _ensureDavDestinationAllowsTask(
    TaskList destination,
    Task task,
  ) async {
    if (!await _davCollectionIsShared(destination.davCollectionId!)) return;
    final classification =
        task.taskClassification?.trim().toUpperCase() ?? 'PUBLIC';
    if (classification != 'PUBLIC') {
      throw UnsupportedError(
        'Private and confidential tasks cannot be moved into a calendar '
        'shared with this account.',
      );
    }
  }

  Future<bool> _davCollectionIsShared(String collectionId) async {
    final collection = await (_database.select(
      _database.davCollections,
    )..where((row) => row.id.equals(collectionId))).getSingle();
    final service = await (_database.select(
      _database.davAccountServices,
    )..where((row) => row.accountId.equals(_accountId))).getSingleOrNull();
    final owner = davHrefPath(collection.ownerHref);
    final principal = davHrefPath(service?.principalHref);
    return owner != null && principal != null && owner != principal;
  }

  Future<
    ({int movingSortOrder, List<({String taskId, int sortOrder})> adjustments})
  >
  _davSortOrderForMove(
    String taskListId, {
    required String? parentId,
    required String? previousSiblingTaskId,
    required String movingTaskId,
  }) async {
    final rows =
        await (_database.select(_database.tasks)..where(
              (row) =>
                  row.accountId.equals(_accountId) &
                  row.taskListId.equals(taskListId) &
                  row.id.equals(movingTaskId).not() &
                  row.recurrenceIdKey.isNull() &
                  row.pendingDelete.equals(false) &
                  row.serverMissing.equals(false),
            ))
            .get();
    final siblings = rows.where((row) => row.parent == parentId).toList()
      ..sort((left, right) {
        final order = (left.sortOrder ?? 0).compareTo(right.sortOrder ?? 0);
        return order != 0 ? order : left.id.compareTo(right.id);
      });
    if (siblings.isEmpty) {
      return (
        movingSortOrder: 0,
        adjustments: const <({String taskId, int sortOrder})>[],
      );
    }
    final insertIndex = previousSiblingTaskId == null
        ? 0
        : siblings.indexWhere((row) => row.id == previousSiblingTaskId) + 1;
    if (previousSiblingTaskId != null && insertIndex == 0) {
      throw ArgumentError('The previous DAV task sibling is unavailable.');
    }
    final previous = insertIndex == 0 ? null : siblings[insertIndex - 1];
    final next = insertIndex < siblings.length ? siblings[insertIndex] : null;
    final previousOrder = previous?.sortOrder ?? 0;
    final nextOrder = next?.sortOrder ?? 0;
    var proposedOrder =
        next != null && (previous == null || nextOrder - 1 > previousOrder)
        ? nextOrder - 1
        : previousOrder + 1;
    if (proposedOrder < 0) proposedOrder = 0;

    final adjustments = <({String taskId, int sortOrder})>[];
    int? priorOrder;
    var movingSortOrder = proposedOrder;
    for (var index = 0; index <= siblings.length; index += 1) {
      final moving = index == insertIndex;
      final sibling = moving
          ? null
          : siblings[index < insertIndex ? index : index - 1];
      final currentOrder = moving ? proposedOrder : sibling!.sortOrder ?? 0;
      final normalizedOrder = priorOrder != null && currentOrder <= priorOrder
          ? priorOrder + 1
          : currentOrder;
      if (moving) {
        movingSortOrder = normalizedOrder;
      } else if (normalizedOrder != currentOrder) {
        adjustments.add((taskId: sibling!.id, sortOrder: normalizedOrder));
      }
      priorOrder = normalizedOrder;
    }
    return (
      movingSortOrder: movingSortOrder,
      adjustments: List<({String taskId, int sortOrder})>.unmodifiable(
        adjustments,
      ),
    );
  }

  Future<PendingOp?> _pendingDavCreateForProjection(String projectionId) {
    return (_database.select(_database.pendingOps)
          ..where(
            (row) =>
                row.taskId.equals(projectionId) &
                row.operationType.equals('dav.create') &
                row.state.isIn(const ['pending', 'failed']) &
                row.attemptCount.equals(0),
          )
          ..orderBy([(row) => OrderingTerm.asc(row.createdAtUtc)]))
        .get()
        .then(
          (operations) =>
              operations.firstWhereOrNull(isDavCreateLocallyEditable),
        );
  }
}
