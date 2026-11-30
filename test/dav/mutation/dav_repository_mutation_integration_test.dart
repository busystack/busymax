import 'dart:convert';
import 'dart:io';

import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/calendar_providers/calendar_mutation.dart';

import 'package:busymax/src/dav/dav_errors.dart';
import 'package:busymax/src/dav/dav_provider_profile.dart';
import 'package:busymax/src/dav/http/dav_http_transport.dart';
import 'package:busymax/src/dav/mutation/dav_conditional_mutation_service.dart';
import 'package:busymax/src/dav/mutation/dav_pending_operations.dart';
import 'package:busymax/src/dav/ical/ical_semantics.dart';
import 'package:busymax/src/dav/ical/ical_recurrence.dart';
import 'package:busymax/src/dav/ical/ical_document.dart';
import 'package:busymax/src/dav/ical/ical_people.dart';
import 'package:busymax/src/dav/ical/ical_attachments.dart';
import 'package:busymax/src/dav/discovery/dav_discovery_models.dart';
import 'package:busymax/src/dav/mutation/dav_mutation_patch.dart';
import 'package:busymax/src/dav/storage/dav_object_repository.dart';
import 'package:busymax/src/dav/sync/dav_collection_remote_client.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/features/attachments/dav_attachment_providers.dart';
import 'package:busymax/src/features/calendar/data/calendar_repository.dart';
import 'package:busymax/src/features/calendar/domain/event_editor_draft.dart';
import 'package:busymax/src/features/calendar/domain/event_timing_policy.dart';
import 'package:busymax/src/features/recurrence/domain/series_timing_change.dart';
import 'package:busymax/src/features/maps/domain/geographic_point.dart';
import 'package:busymax/src/features/maps/domain/location_result.dart';
import 'package:busymax/src/features/maps/data/location_resolution_repository.dart';
import 'package:busymax/src/core/time/provider_date_time.dart';
import 'package:busymax/src/core/time/stored_temporal_projection.dart';
import 'package:busymax/src/schedule/schedule_event_rescheduling.dart';
import 'package:busymax/src/schedule/schedule_item.dart';
import 'package:busymax/src/schedule/schedule_filters.dart';
import 'package:busymax/src/schedule/schedule_range.dart';
import 'package:busymax/src/schedule/schedule_repository.dart';
import 'package:busymax/src/features/tasks/data/tasks_repository.dart';
import 'package:busymax/src/features/tasks/domain/dav_task_assignment_draft.dart';
import 'package:busymax/src/features/tasks/domain/task_capabilities.dart';
import 'package:busymax/src/features/tasks/presentation/task_details_draft.dart';
import 'package:busymax/src/features/tasks/presentation/task_recurrence.dart';
import 'package:busymax/src/features/notifications/notification_schedule_service.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../support/persistence_test_directory.dart';

void main() {
  late AppDatabase database;
  late DavObjectRepository objectRepository;
  late CalendarRepository calendarRepository;
  late TasksRepository tasksRepository;
  late int notificationChanges;
  Directory? persistenceDirectory;
  late int objectSequence;

  void attachRepositories() {
    objectRepository = DavObjectRepository(
      database: database,
      idFactory: () => 'dav-object-${objectSequence += 1}',
    );
    calendarRepository = CalendarRepository(
      database: database,
      now: () => _now,
      localTimeZone: 'America/Vancouver',
      onNotificationScheduleChanged: () async => notificationChanges += 1,
    );
    tasksRepository = TasksRepository(
      database: database,
      accountId: _accountId,
      nowUtc: () => _now,
      onNotificationScheduleChanged: () async => notificationChanges += 1,
    );
  }

  Future<void> reopen() async {
    await database.close();
    database = AppDatabase(
      NativeDatabase(File('${persistenceDirectory!.path}/busymax.sqlite')),
    );
    attachRepositories();
  }

  Future<void> usePersistentFixture() async {
    persistenceDirectory = await createPersistenceTestDirectory(
      'busymax-dav-lifecycle-',
    );
    await reopen();
    await _seedDavAccount(database);
  }

  Future<void> replayResource(
    String candidate, {
    String baselineEtag = '"one"',
  }) async {
    var puts = 0;
    final transport = DavHttpTransport(
      client: MockClient((request) async {
        if (request.method == 'PUT') {
          expect(request.headers['if-match'], baselineEtag);
          expect(request.body, candidate);
          puts++;
          return http.Response('', 204, headers: {'etag': '"returned"'});
        }
        expect(request.method, 'GET');
        return http.Response(
          candidate,
          200,
          headers: {'etag': '"returned"', 'content-type': 'text/calendar'},
        );
      }),
      profile: davProviderProfile(
        BusyProvider.nextcloud,
        nextcloudServer: Uri.parse('https://cloud.example.test'),
      ),
      accountAuthority: Uri.parse('https://cloud.example.test'),
    );
    final result = await DavPendingOperationsReplayer(
      database: database,
      accountId: _accountId,
      objectRepository: objectRepository,
      nowUtc: () => _now,
      serviceFactory: ({required account, required collection}) async =>
          DavConditionalMutationService(
            remoteClient: DavMutationHttpClient(
              transport: transport,
              accountId: _accountId,
              collectionId: _collectionId,
              credential: DavBasicCredential(
                username: 'alex',
                password: 'fixture-password',
              ),
            ),
            nowUtc: () => _now,
          ),
    ).replayDueOperations();
    expect(result.appliedCount, 1);
    expect(result.conflictCount, 0);
    expect(puts, 1);
    expect(await database.select(database.pendingOps).get(), isEmpty);
  }

  Future<DavReplaySummary> replayTree(_StatefulTaskTreeRemote remote) =>
      DavPendingOperationsReplayer(
        database: database,
        accountId: _accountId,
        objectRepository: objectRepository,
        nowUtc: () => _now,
        serviceFactory: ({required account, required collection}) async =>
            DavConditionalMutationService(
              remoteClient: remote,
              nowUtc: () => _now,
            ),
      ).replayDueOperations();

  Future<
    ({
      List<Task> tasks,
      List<DavObject> objects,
      List<PendingOp> operations,
      Map<String, String> editable,
    })
  >
  sameListState() async {
    final objects = await database.select(database.davObjects).get();
    final queue = DavPendingOperationQueue(
      database: database,
      nowUtc: () => _now,
    );
    return (
      tasks: await database.select(database.tasks).get(),
      objects: objects,
      operations: await database.select(database.pendingOps).get(),
      editable: {
        for (final object in objects)
          object.id: await queue.editableRawIcsForObject(
            accountId: _accountId,
            collectionId: _collectionId,
            objectId: object.id,
          ),
      },
    );
  }

  Future<void> seedSameListOrder({
    String? privateUid,
    bool completedParent = false,
  }) async {
    await _seedScheduling(database, 'alex@example.test');
    await (database.update(
      database.davCollections,
    )..where((row) => row.id.equals(_collectionId))).write(
      const DavCollectionsCompanion(
        ownerHref: Value('/remote.php/dav/principals/users/other/'),
      ),
    );
    await _commitObjects(objectRepository, [
      if (completedParent)
        _prepared(
          href: '${_collectionHref}order-parent.ics',
          etag: '"parent"',
          body: _taskResource(
            uid: 'order-parent',
            summary: 'Parent',
            extra: const [
              'CLASS:PUBLIC',
              'STATUS:COMPLETED',
              'PERCENT-COMPLETE:100',
              'COMPLETED:20260808T110000Z',
            ],
          ),
        ),
      for (final member in [
        (uid: 'order-a', title: 'A', order: 0),
        (uid: 'order-b', title: 'B', order: 1),
        (uid: 'order-c', title: 'C', order: 3),
      ])
        _prepared(
          href: '$_collectionHref${member.uid}.ics',
          etag: '"${member.uid}"',
          body: _taskResource(
            uid: member.uid,
            summary: member.title,
            extra: [
              'CLASS:${member.uid == privateUid ? 'PRIVATE' : 'PUBLIC'}',
              'X-APPLE-SORT-ORDER:${member.order}',
              if (completedParent && member.uid != 'order-c')
                'RELATED-TO:order-parent',
              'X-KEEP:opaque-${member.uid}',
            ],
          ),
        ),
      if (completedParent)
        _prepared(
          href: '${_collectionHref}order-grandchild.ics',
          etag: '"grandchild"',
          body: _taskResource(
            uid: 'order-grandchild',
            summary: 'Grandchild',
            extra: const [
              'CLASS:PUBLIC',
              'RELATED-TO:order-c',
              'X-KEEP:opaque-grandchild',
            ],
          ),
        ),
    ]);
  }

  setUp(() async {
    persistenceDirectory = null;
    objectSequence = 0;
    notificationChanges = 0;
    database = AppDatabase(NativeDatabase.memory());
    attachRepositories();
    await _seedDavAccount(database);
  });

  tearDown(() async {
    await database.close();
    await persistenceDirectory?.delete(recursive: true);
  });

  for (final alternative in [false, true]) {
    test('D01 ordinary DAV notes save preserves the full resource (HTML $alternative)', () async {
      var raw = _taskHistoryResource(2).replaceFirst(
        'SUMMARY:Child',
        'SUMMARY:Child\r\nDESCRIPTION:Original notes\r\n${alternative ? 'X-ALT-DESC;FMTTYPE=text/html:<p>Original notes</p>\r\n' : ''}X-OPAQUE-MASTER:retained',
      );
      raw = raw.replaceFirst(
        'SUMMARY:History 0',
        'SUMMARY:History 0\r\nX-ALT-DESC;FMTTYPE=text/html:<p>History HTML</p>',
      );
      const href = '${_collectionHref}notes-preservation.ics';
      await _commitObjects(objectRepository, [
        _prepared(href: href, etag: '"notes"', body: raw),
      ]);
      final original = IcalSemanticDocument.parse(raw);
      final originalHistory = {
        for (final component in original.components.where(
          (component) => component.recurrenceIdKey != null,
        ))
          component.recurrenceIdKey: component.semanticHash,
      };
      final master = (await database.select(database.tasks).get()).singleWhere(
        (task) => task.recurrenceIdKey == null,
      );
      final remote = _StatefulTaskTreeRemote(
        await database.select(database.davObjects).get(),
      );
      await tasksRepository.patchTask(
        _taskListId,
        master.id,
        const TaskPatchInput({'title': 'Renamed task'}),
      );
      expect((await replayTree(remote)).appliedCount, 1);
      final afterRename = IcalSemanticDocument.parse(
        remote.resources[href]!.raw,
      );
      expect(
        afterRename.components
            .singleWhere((component) => component.recurrenceIdKey == null)
            .documentComponent
            .firstProperty('X-ALT-DESC')
            ?.rawValue,
        alternative ? '<p>Original notes</p>' : null,
      );
      final observed = await tasksRepository.readTask(_taskListId, master.id);
      await tasksRepository.patchTask(
        _taskListId,
        master.id,
        TaskPatchInput({
          'notes': 'New notes\nSecond line',
        }, observedTask: observed),
      );
      final operation = await database.select(database.pendingOps).getSingle();
      final candidate = DavMutationPatch.fromJsonString(
        operation.mutationPatchJson!,
      ).applyTo(operation.baselineRawIcs!, nowUtc: _now);
      final document = IcalSemanticDocument.parse(candidate);
      final changedMaster = document.components.singleWhere(
        (component) => component.recurrenceIdKey == null,
      );
      expect(changedMaster.description, 'New notes\nSecond line');
      expect(
        changedMaster.documentComponent.firstProperty('X-ALT-DESC'),
        isNull,
      );
      expect(changedMaster.uid, 'history-child');
      expect(changedMaster.parentUid, 'history-parent');
      expect(changedMaster.recurrenceRules, ['FREQ=DAILY;COUNT=3']);
      expect(candidate, contains('X-OPAQUE-MASTER:retained'));
      expect(candidate, contains('TZID:Etc/UTC'));
      expect(candidate, contains('TRIGGER;RELATED=END:-PT15M'));
      expect({
        for (final component in document.components.where(
          (component) => component.recurrenceIdKey != null,
        ))
          component.recurrenceIdKey: component.semanticHash,
      }, originalHistory);
      expect(
        (await tasksRepository.readTask(_taskListId, master.id))!.notes,
        'New notes\nSecond line',
      );
      expect((await replayTree(remote)).appliedCount, 1);
      expect(remote.mutations, hasLength(2));
      expect(
        IcalSemanticDocument.parse(remote.resources[href]!.raw).components
            .singleWhere((component) => component.recurrenceIdKey == null)
            .description,
        'New notes\nSecond line',
      );
      expect(await database.select(database.pendingOps).get(), isEmpty);
    });
  }

  for (final mutation in ['progress', 'cancel']) {
    test(
      'R01 completion timestamp protection follows actual $mutation writes',
      () async {
        String resource(String completed) => _taskResource(
          uid: 'completion-observed',
          summary: 'Completion observed',
          extra: [
            'STATUS:COMPLETED',
            'PERCENT-COMPLETE:100',
            'COMPLETED:$completed',
            'X-KEEP:completion-observed',
          ],
        );
        const href = '${_collectionHref}completion-observed.ics';
        await _commitObjects(objectRepository, [
          _prepared(
            href: href,
            etag: '"observed"',
            body: resource('20260808T090000Z'),
          ),
        ]);
        final observed = TaskEntity.fromRow(
          await database.select(database.tasks).getSingle(),
        );
        final changed = resource('20260808T100000Z');
        await _commitObjects(objectRepository, [
          _prepared(href: href, etag: '"remote"', body: changed),
        ]);
        final before = await sameListState();
        final remote = _StatefulTaskTreeRemote(before.objects);
        final input = TaskPatchInput(
          mutation == 'progress'
              ? {'percentComplete': 50}
              : {'taskStatus': 'CANCELLED'},
          observedTask: observed,
        );
        if (mutation == 'progress') {
          await expectLater(
            tasksRepository.patchTask(_taskListId, observed.id, input),
            throwsA(isA<TaskDraftConflictException>()),
          );
          final after = await sameListState();
          expect(after.tasks, before.tasks);
          expect(after.editable, before.editable);
          expect(after.operations, isEmpty);
          expect(remote.mutations, isEmpty);
        } else {
          await tasksRepository.patchTask(_taskListId, observed.id, input);
          final operation = await database
              .select(database.pendingOps)
              .getSingle();
          final candidate = DavMutationPatch.fromJsonString(
            operation.mutationPatchJson!,
          ).applyTo(operation.baselineRawIcs!, nowUtc: _now);
          expect(candidate, contains('STATUS:CANCELLED'));
          expect(candidate, contains('COMPLETED:20260808T100000Z'));
          expect(candidate, contains('PERCENT-COMPLETE:100'));
          expect((await replayTree(remote)).appliedCount, 1);
          expect(
            remote.resources[href]!.raw,
            contains('COMPLETED:20260808T100000Z'),
          );
          expect(remote.resources[href]!.raw, contains('STATUS:CANCELLED'));
        }
      },
    );
  }

  for (final privateUid in ['order-a', 'order-b']) {
    test(
      'R09 same-list reorder rejects $privateUid without partial normalization',
      () async {
        await seedSameListOrder(privateUid: privateUid);
        final before = await sameListState();
        final moving = before.tasks.singleWhere(
          (task) => task.icalUid == 'order-c',
        );
        await expectLater(
          tasksRepository.moveTask(
            TaskMoveInput(sourceTaskListId: _taskListId, taskId: moving.id),
          ),
          throwsA(isA<UnsupportedError>()),
        );
        final after = await sameListState();
        expect(after.tasks, before.tasks);
        expect(
          after.tasks.every((task) => _previousTaskLists(task).isEmpty),
          isTrue,
        );
        expect(after.objects, before.objects);
        expect(after.operations, before.operations);
        expect(after.editable, before.editable);
      },
    );
  }

  for (final completedParent in [false, true]) {
    test(
      'R09 late same-list database failure rolls back hierarchy effects ($completedParent)',
      () async {
        await seedSameListOrder(completedParent: completedParent);
        final before = await sameListState();
        final moving = before.tasks.singleWhere(
          (task) => task.icalUid == 'order-c',
        );
        final parent = before.tasks
            .where((task) => task.icalUid == 'order-parent')
            .firstOrNull;
        await database.customStatement(
          "CREATE TRIGGER reject_late_move BEFORE UPDATE OF pending_move ON tasks WHEN NEW.ical_uid = 'order-c' AND NEW.pending_move = 1 BEGIN SELECT RAISE(ABORT, 'QA late move failure'); END",
        );
        await expectLater(
          tasksRepository.moveTask(
            TaskMoveInput(
              sourceTaskListId: _taskListId,
              taskId: moving.id,
              parentTaskId: parent?.id,
            ),
          ),
          throwsA(isA<Exception>()),
        );
        final after = await sameListState();
        expect(after.tasks, before.tasks);
        expect(after.objects, before.objects);
        expect(after.operations, before.operations);
        expect(after.editable, before.editable);
      },
    );
  }

  test(
    'R09 all-public same-list normalization acknowledges once across restart',
    () async {
      await usePersistentFixture();
      await seedSameListOrder();
      final original = await sameListState();
      final moving = original.tasks.singleWhere(
        (task) => task.icalUid == 'order-c',
      );
      final remote = _StatefulTaskTreeRemote(original.objects);
      await tasksRepository.moveTask(
        TaskMoveInput(sourceTaskListId: _taskListId, taskId: moving.id),
      );
      var tree = await tasksRepository
          .watchTaskTree(_taskListId, const TaskViewFilter())
          .first;
      expect(tree.map((node) => node.task.title), ['C', 'A', 'B']);
      expect(await database.select(database.pendingOps).get(), hasLength(3));
      await reopen();
      expect((await replayTree(remote)).appliedCount, 3);
      expect(remote.mutations, hasLength(3));
      expect(await database.select(database.pendingOps).get(), isEmpty);
      await reopen();
      tree = await tasksRepository
          .watchTaskTree(_taskListId, const TaskViewFilter())
          .first;
      expect(tree.map((node) => node.task.title), ['C', 'A', 'B']);
      final rows = await database.select(database.tasks).get();
      expect(rows.every((row) => !row.pendingMove && !row.localDirty), isTrue);
      expect(rows.every((row) => _previousTaskLists(row).isEmpty), isTrue);
      expect(
        {for (final row in rows) row.title: row.sortOrder},
        {'C': 0, 'A': 1, 'B': 2},
      );
      for (final resource in remote.resources.values) {
        final component = IcalSemanticDocument.parse(resource.raw)
            .components
            .single;
        expect(
          component.documentComponent
              .propertiesNamed('X-APPLE-SORT-ORDER')
              .single
              .rawValue,
          switch (component.uid) {
            'order-c' => '0',
            'order-a' => '1',
            _ => '2',
          },
        );
        expect(resource.raw, contains('X-KEEP:opaque-${component.uid}'));
      }
    },
  );

  for (final deadline in [false, true]) {
    test(
      'pending DAV task retains explicit deadline eligibility ($deadline)',
      () async {
        await usePersistentFixture();
        await tasksRepository.createTask(
          _taskListId,
          TaskCreateInput(
            title: 'Pending task',
            fields: {
              'microsoftStartDateTime': '2026-08-10',
              if (deadline) 'microsoftDueDateTime': '2026-08-11',
            },
          ),
        );
        await reopen();
        final task = await database.select(database.tasks).getSingle();
        expect(
          taskDeadlineAsLocal(task),
          deadline ? DateTime(2026, 8, 11) : isNull,
        );
        expect(await database.select(database.pendingOps).get(), hasLength(1));
        if (deadline) {
          await tasksRepository.patchTask(
            _taskListId,
            task.id,
            const TaskPatchInput({'microsoftDueDateTime': null}),
          );
          await reopen();
          final cleared = await database.select(database.tasks).getSingle();
          expect(taskDeadlineAsLocal(cleared), isNull);
          expect(taskDueAsLocal(cleared), DateTime(2026, 8, 10));
        }
      },
    );
  }

  test('pending DAV recurring completion advances the active projection before replay', () async {
    await usePersistentFixture();
    await tasksRepository.createTask(
      _taskListId,
      const TaskCreateInput(
        title: 'Pending recurring',
        fields: {
          'microsoftDueDateTime': '2026-08-10',
          'recurrence': {
            'rules': ['FREQ=DAILY;COUNT=2'],
            'dates': <String>[],
            'excludedDates': <String>[],
          },
        },
      ),
    );
    final task = await database.select(database.tasks).getSingle();
    await tasksRepository.patchTask(
      _taskListId,
      task.id,
      const TaskPatchInput({'status': 'completed'}),
    );
    await reopen();
    final next = await database.select(database.tasks).getSingle();
    expect(next.status, 'needsAction');
    expect(taskDeadlineAsLocal(next), DateTime(2026, 8, 11));
    expect(await database.select(database.pendingOps).get(), hasLength(1));
  });

  for (final following in [false, true]) {
    test(
      'cleared ${following ? 'following' : 'detached'} occurrence alarms stay cleared through resource projection',
      () async {
        await usePersistentFixture();
        final baseline = _recurringEventResource().replaceFirst(
          'X-SERIES-KEEP:opaque',
          'X-SERIES-KEEP:opaque\r\nBEGIN:VALARM\r\nACTION:DISPLAY\r\nTRIGGER:-PT10M\r\nDESCRIPTION:Reminder\r\nEND:VALARM',
        );
        const href = '${_collectionHref}alarms.ics';
        await _commitObjects(objectRepository, [
          _prepared(href: href, etag: '"one"', body: baseline),
        ]);
        final occurrence =
            (await database.select(database.calendarEvents).get()).singleWhere(
              (row) => row.occurrenceKey!.contains('2026-08-10T09:00:00'),
            );
        await calendarRepository.updateLocalEvent(
          _draftForEvent(occurrence).copyWith(
            reminders: {'minutes': <int>[]},
            recurringMutationScope: following
                ? RecurringEventMutationScope.thisAndFuture
                : RecurringEventMutationScope.singleOccurrence,
          ),
        );
        final candidate = await _serializedPendingDavMutation(
          database,
          baseline,
        );
        final exception = IcalSemanticDocument.parse(candidate).components
            .singleWhere(
              (component) =>
                  component.recurrenceId?.rawValue == '20260810T090000Z',
            );
        expect(exception.alarms, isEmpty);
        Future<void> check() async {
          final events = await database.select(database.calendarEvents).get();
          expect(
            (jsonDecode(
              events
                  .singleWhere((row) => row.id == occurrence.id)
                  .remindersJson!,
            ) as Map)['alarms'],
            isEmpty,
          );
          await NotificationScheduleService(
            database: database,
            nowUtc: () => DateTime.utc(2026, 8, 8, 8),
          ).rebuildUpcomingEventNotifications(_accountId);
          final reminders = await database
              .select(database.notificationSchedule)
              .get();
          expect(
            reminders.where((row) => row.sourceId == occurrence.id),
            isEmpty,
          );
          expect(reminders, isNotEmpty);
        }

        await check();
        await reopen();
        await check();
        await replayResource(candidate);
        await reopen();
        await check();
      },
    );
  }

  for (final rule in [
    'FREQ=DAILY;UNTIL=20260810',
    'FREQ=DAILY;COUNT=1',
    'FREQ=DAILY;COUNT=2',
  ]) {
    test(
      'recurring task completion projects the current actionable state for $rule',
      () async {
        await usePersistentFixture();
        final baseline = _taskResource(
          uid: 'final-task',
          summary: 'Recurring',
          extra: [
            'DTSTART;VALUE=DATE:20260809',
            'DUE;VALUE=DATE:20260810',
            'RRULE:$rule',
            'STATUS:NEEDS-ACTION',
          ],
        );
        const href = '${_collectionHref}final-task.ics';
        await _commitObjects(objectRepository, [
          _prepared(href: href, etag: '"one"', body: baseline),
        ]);
        final masterId = (await database.select(database.tasks).getSingle()).id;
        await tasksRepository.patchTask(
          _taskListId,
          masterId,
          const TaskPatchInput({'status': 'completed'}),
        );
        final master = (await database.select(database.tasks).get())
            .singleWhere((row) => row.recurrenceIdKey == null);
        final exhausted = !rule.endsWith('COUNT=2');
        expect(master.status, exhausted ? 'completed' : 'needsAction');
        final candidate = await _serializedPendingDavMutation(
          database,
          baseline,
        );
        final semantic = IcalSemanticDocument.parse(candidate);
        expect(semantic.components, hasLength(2));
        if (rule.contains('UNTIL')) {
          expect(
            semantic.components
                .singleWhere((row) => row.recurrenceId == null)
                .status,
            'NEEDS-ACTION',
          );
          await tasksRepository.patchTask(
            _taskListId,
            masterId,
            const TaskPatchInput({'status': 'completed'}),
          );
        }
        await reopen();
        await replayResource(candidate);
        await reopen();
        expect(
          (await database.select(database.tasks).get())
              .singleWhere((row) => row.id == masterId)
              .status,
          exhausted ? 'completed' : 'needsAction',
        );
        if (exhausted) {
          final editedCompletion = DateTime.utc(2026, 8, 8, 7);
          await tasksRepository.patchTask(
            _taskListId,
            masterId,
            TaskPatchInput({
              'completedAtUtc': editedCompletion.toIso8601String(),
            }),
          );
          expect(
            DateTime.parse(
              (await database.select(database.tasks).get())
                  .singleWhere((row) => row.id == masterId)
                  .completedUtc!,
            ),
            editedCompletion,
          );
          await tasksRepository.patchTask(
            _taskListId,
            masterId,
            const TaskPatchInput({'status': 'needsAction'}),
          );
          expect(
            (await database.select(database.tasks).get())
                .singleWhere((row) => row.id == masterId)
                .status,
            isNot('completed'),
          );
          await reopen();
          final taskTrees = await database.tasksDao.watchAllTaskTrees([
            _accountId,
          ]).first;
          expect(
            taskTrees.where(
              (row) => !['completed', 'cancelled'].contains(row.task.status),
            ),
            hasLength(1),
          );
          final openItems = await ScheduleRepository(database).listItems(
            range: ScheduleRange(
              start: DateTime(2026, 8),
              end: DateTime(2026, 9),
            ),
            filters: const ScheduleFilters(
              taskCompletion: ScheduleTaskCompletion.open,
            ),
          );
          expect(openItems.whereType<TaskScheduleItem>(), hasLength(1));
          await tasksRepository.patchTask(
            _taskListId,
            masterId,
            const TaskPatchInput({'status': 'completed'}),
          );
          expect(
            (await database.select(database.tasks).get())
                .singleWhere((row) => row.id == masterId)
                .status,
            'completed',
          );
          expect(await database.select(database.tasks).get(), hasLength(2));
        }
      },
    );
  }

  for (final remove in [false, true]) {
    test(
      'Nextcloud ${remove ? 'removes' : 'adds'} URI ATTACH through DAV queue',
      () async {
        final baseline = _ical([
          'BEGIN:VCALENDAR',
          'VERSION:2.0',
          'BEGIN:VEVENT',
          'UID:attachment@example.test',
          'DTSTART:20260810T090000Z',
          'DTEND:20260810T100000Z',
          'SUMMARY:Attachment event',
          'X-CUSTOM;X-KEEP=one:untouched',
          'ATTACH;VALUE=BINARY;ENCODING=BASE64:YWJj',
          'ATTACH;FMTTYPE=application/pdf:https://files.example/old.pdf',
          'END:VEVENT',
          'END:VCALENDAR',
        ]);
        await _commitObjects(objectRepository, [
          _prepared(
            href: '${_collectionHref}attachment.ics',
            etag: '"attachment"',
            body: baseline,
          ),
        ]);
        final event = await database
            .select(database.calendarEvents)
            .getSingle();
        final detail = await calendarRepository
            .changeNextcloudUriAttachmentReference(
              accountId: _accountId,
              eventId: event.id,
              addUrl: remove ? null : 'https://files.example/new.pdf',
              removeUrl: remove ? 'https://files.example/old.pdf' : null,
            );
        final operation = await database
            .select(database.pendingOps)
            .getSingle();
        expect(operation.operationType, 'dav.update');
        final candidate = DavMutationPatch.fromJsonString(
          operation.mutationPatchJson!,
        ).applyTo(baseline, nowUtc: _now);
        expect(candidate, contains('ATTACH;VALUE=BINARY;ENCODING=BASE64:YWJj'));
        expect(candidate, contains('X-CUSTOM;X-KEEP=one:untouched'));
        expect(candidate.contains('https://files.example/old.pdf'), !remove);
        expect(candidate.contains('https://files.example/new.pdf'), !remove);
        expect(
          jsonEncode(detail!.attachments),
          remove ? isNot(contains('old.pdf')) : contains('new.pdf'),
        );
      },
    );
  }

  for (final form in [
    'floating',
    'UTC',
    'Vancouver',
    'Berlin',
    'custom',
    'DATE',
  ]) {
    for (final scope in [
      'single',
      'series',
      'occurrence',
      'detached',
      'reschedule',
    ]) {
      test('DAV editor preserves $form temporal identity for $scope edits', () async {
        await database
            .update(database.accounts)
            .write(
              const AccountsCompanion(
                provider: Value('caldav'),
                credentialKind: Value('caldav_password'),
              ),
            );
        await database
            .update(database.calendarSources)
            .write(const CalendarSourcesCompanion(provider: Value('caldav')));
        final dateOnly = form == 'DATE';
        final zone = switch (form) {
          'Vancouver' => 'America/Vancouver',
          'Berlin' => 'Europe/Berlin',
          'custom' => 'Custom/Office',
          _ => null,
        };
        final day = form == 'Berlin' ? 28 : 7;
        final suffix = form == 'UTC' ? 'Z' : '';
        final parameters = dateOnly
            ? ';VALUE=DATE'
            : zone == null
            ? ''
            : ';TZID=$zone';
        String temporal(int day, int hour) =>
            '202603${day.toString().padLeft(2, '0')}${dateOnly ? '' : 'T${hour.toString().padLeft(2, '0')}0000$suffix'}';
        final recurring = scope != 'single' && scope != 'reschedule';
        final baseline = _ical([
          'BEGIN:VCALENDAR',
          'VERSION:2.0',
          'PRODID:-//DAV preservation regression//EN',
          if (zone != null) ...[
            'BEGIN:VTIMEZONE',
            'TZID:$zone',
            'BEGIN:STANDARD',
            'DTSTART:20251102T020000',
            'TZOFFSETFROM:${form == 'Vancouver'
                ? '-0700'
                : form == 'Berlin'
                ? '+0200'
                : '+0230'}',
            'TZOFFSETTO:${form == 'Vancouver'
                ? '-0800'
                : form == 'Berlin'
                ? '+0100'
                : '+0230'}',
            'END:STANDARD',
            if (form == 'Vancouver' || form == 'Berlin') ...[
              'BEGIN:DAYLIGHT',
              'DTSTART:${form == 'Vancouver' ? '20260308T020000' : '20260329T020000'}',
              'TZOFFSETFROM:${form == 'Vancouver' ? '-0800' : '+0100'}',
              'TZOFFSETTO:${form == 'Vancouver' ? '-0700' : '+0200'}',
              'END:DAYLIGHT',
            ],
            'END:VTIMEZONE',
          ],
          'BEGIN:VEVENT',
          'UID:preservation',
          'DTSTAMP:20260301T000000Z',
          'DTSTART$parameters:${temporal(day, 9)}',
          'DTEND$parameters:${temporal(day + (dateOnly ? 3 : 0), 10)}',
          if (recurring) 'RRULE:FREQ=DAILY;COUNT=4',
          'SUMMARY:Original',
          'LOCATION:Original room',
          'DESCRIPTION:Original notes',
          'X-KEEP;X-PARAM=opaque:retained',
          'BEGIN:VALARM',
          'ACTION:DISPLAY',
          'TRIGGER:-PT15M',
          'DESCRIPTION:Reminder',
          'END:VALARM',
          'END:VEVENT',
          if (scope == 'series' || scope == 'detached') ...[
            'BEGIN:VEVENT',
            'UID:preservation',
            'DTSTAMP:20260301T000000Z',
            'RECURRENCE-ID$parameters:${temporal(day + 1, 9)}',
            'DTSTART$parameters:${temporal(day + 1, 11)}',
            'DTEND$parameters:${temporal(day + (dateOnly ? 4 : 1), 12)}',
            'SUMMARY:Detached',
            'X-DETACHED:preserved',
            'END:VEVENT',
          ],
          'END:VCALENDAR',
        ]);
        await _commitObjects(objectRepository, [
          _prepared(
            href: '${_collectionHref}preservation.ics',
            etag: '"one"',
            body: baseline,
          ),
        ], provider: BusyProvider.caldav);
        final events = await database.select(database.calendarEvents).get();
        final event = scope == 'detached'
            ? events.singleWhere((r) => r.recurrenceIdKey != null)
            : scope == 'occurrence'
            ? events.firstWhere(
                (r) => (r.startDate ?? r.startDateTime)!.startsWith(
                  '2026-03-${(day + 1).toString().padLeft(2, '0')}',
                ),
              )
            : events.firstWhere((r) => r.recurrenceIdKey == null);
        final detail = (await calendarRepository.loadEventDetail(event.id))!;
        final draft = EventEditorDraft.fromEventDetail(detail);
        await calendarRepository.updateLocalEvent(
          draft.copyWith(
            title: 'Edited title',
            location: 'Edited room',
            description: 'Edited notes',
            reminders: {
              'minutes': [5],
            },
            remindersChanged: true,
            start: scope == 'reschedule'
                ? draft.start!.add(
                    Duration(days: dateOnly ? 1 : 0, hours: dateOnly ? 0 : 1),
                  )
                : draft.start,
            end: scope == 'reschedule'
                ? draft.end!.add(
                    Duration(days: dateOnly ? 1 : 0, hours: dateOnly ? 0 : 1),
                  )
                : draft.end,
            recurringMutationScope: scope == 'series'
                ? RecurringEventMutationScope.entireSeries
                : recurring
                ? RecurringEventMutationScope.singleOccurrence
                : null,
          ),
        );
        final candidate = await _serializedPendingDavMutation(
          database,
          baseline,
        );
        final before = IcalSemanticDocument.parse(baseline);
        final after = IcalSemanticDocument.parse(candidate);
        List<String> times(IcalSemanticComponent c) => [
          for (final p in c.documentComponent.properties)
            if ([
              'DTSTART',
              'DTEND',
              'DURATION',
              'RECURRENCE-ID',
              'RRULE',
              'RDATE',
              'EXDATE',
            ].contains(p.name))
              p.serializeLogicalLine(),
        ];
        if (scope != 'reschedule') {
          for (final original in before.components) {
            expect(
              times(
                after.components.singleWhere(
                  (c) => c.recurrenceIdKey == original.recurrenceIdKey,
                ),
              ),
              times(original),
            );
          }
        }
        final changed = scope == 'occurrence'
            ? after.components.singleWhere((c) => c.recurrenceIdKey != null)
            : after.components.firstWhere(
                (c) => c.recurrenceIdKey == detail.recurrenceIdKey,
              );
        expect(changed.start!.kind, before.components.first.start!.kind);
        expect(changed.start!.timeZoneId, zone);
        expect(changed.end!.kind, before.components.first.end!.kind);
        expect(changed.end!.timeZoneId, zone);
        if (scope == 'occurrence') {
          expect(changed.recurrenceId!.kind, changed.start!.kind);
          expect(changed.recurrenceId!.timeZoneId, zone);
          expect(changed.recurrenceId!.localValue, changed.start!.localValue);
        }
        if (scope == 'reschedule') {
          expect(changed.start!.localValue.day, day + (dateOnly ? 1 : 0));
          expect(changed.start!.localValue.hour, dateOnly ? 0 : 10);
          expect(
            changed.end!.localValue.difference(changed.start!.localValue),
            dateOnly ? const Duration(days: 3) : const Duration(hours: 1),
          );
        }
        expect(candidate, contains('X-KEEP;X-PARAM=opaque:retained'));
        expect(candidate, contains('BEGIN:VALARM'));
      });
    }
  }

  for (final status in ['PENDING', 'FAILED']) {
    test(
      'RFC10051 undated duration $status survives unrelated edit and pending recovery',
      () async {
        await usePersistentFixture();
        final baseline = _taskResource(
          uid: 'duration-only',
          summary: 'Undated',
          extra: [
            'DURATION:PT2H',
            'STATUS:$status',
            'ESTIMATED-DURATION:PT3H',
            'X-KEEP;X-PARAM=one^nTwo:opaque',
          ],
        );
        await _commitObjects(objectRepository, [
          _prepared(
            href: '${_collectionHref}duration-only.ics',
            etag: '"one"',
            body: baseline,
          ),
        ]);
        final task = await database.select(database.tasks).getSingle();
        await tasksRepository.patchTask(
          _taskListId,
          task.id,
          const TaskPatchInput({'title': 'Unrelated title'}),
        );
        await reopen();
        final op = await database.select(database.pendingOps).getSingle();
        final candidate = DavMutationPatch.fromJsonString(op.mutationPatchJson!)
            .applyTo(op.baselineRawIcs!, nowUtc: _now);
        final projected = await database.select(database.tasks).getSingle();
        expect(projected.dueUtc, isNull);
        expect(projected.microsoftStartDateTime, isNull);
        expect(projected.microsoftDueDateTime, isNull);
        expect(projected.providerStatus, status);
        expect(candidate, contains('DURATION:PT2H'));
        expect(candidate, contains('STATUS:$status'));
        expect(candidate, contains('ESTIMATED-DURATION:PT3H'));
        expect(candidate, contains('X-KEEP;X-PARAM=one^nTwo:opaque'));
        expect(
          await tasksRepository.nativeTaskExport(_taskListId, task.id),
          candidate,
        );
        await replayResource(candidate);
        await reopen();
        expect(await database.select(database.pendingOps).get(), isEmpty);
        expect(
          (await database.select(database.davObjects).getSingle()).rawIcsBody,
          candidate,
        );
        expect(
          (await database.select(database.tasks).getSingle()).dueUtc,
          isNull,
        );
      },
    );
  }

  test('timing-only occurrence exception retains guests, alarms and opaque provider fields', () async {
    await _seedScheduling(database, 'owner@example.test');
    final baseline = _recurringEventResource().replaceFirst(
      'X-SERIES-KEEP:opaque',
      'X-SERIES-KEEP:opaque\r\nATTENDEE;CN=Guest:mailto:guest@example.test\r\n'
          'ORGANIZER:mailto:owner@example.test\r\nATTACH:https://example.test/agenda.pdf\r\n'
          'X-ALT-DESC;FMTTYPE=text/html:<p>Full HTML</p>\r\nBEGIN:VALARM\r\n'
          'ACTION:DISPLAY\r\nTRIGGER:-PT10M\r\nDESCRIPTION:Reminder\r\nEND:VALARM',
    );
    await _commitObjects(objectRepository, [
      _prepared(
        href: '${_collectionHref}timing-series.ics',
        etag: '"timing"',
        body: baseline,
      ),
    ]);
    final row = (await database.select(database.calendarEvents).get())
        .singleWhere(
          (row) => row.occurrenceKey!.contains('2026-08-10T09:00:00'),
        );
    final detail = (await calendarRepository.loadEventDetail(row.id))!;
    await calendarRepository.updateLocalEvent(
      EventEditorDraft.fromEventDetail(detail).copyWith(
        start: DateTime.utc(2026, 8, 10, 13),
        end: DateTime.utc(2026, 8, 10, 14),
        recurringMutationScope: RecurringEventMutationScope.singleOccurrence,
      ),
      timingBaseline: EventTimingBaseline.fromDetail(detail),
    );
    final operation = await database.select(database.pendingOps).getSingle();
    final candidate = DavMutationPatch.fromJsonString(
      operation.mutationPatchJson!,
    ).applyTo(baseline, nowUtc: _now);
    final exception = IcalSemanticDocument.parse(candidate).components
        .singleWhere(
          (component) => component.recurrenceId?.rawValue == '20260810T090000Z',
        );
    expect(exception.start!.rawValue, '20260810T130000Z');
    expect(exception.attendees, hasLength(1));
    expect(exception.organizers, hasLength(1));
    expect(exception.alarms, hasLength(1));
    expect(
      exception.documentComponent.firstProperty('ATTACH')!.rawValue,
      'https://example.test/agenda.pdf',
    );
    expect(
      exception.documentComponent.firstProperty('X-ALT-DESC')!.rawValue,
      '<p>Full HTML</p>',
    );
    expect(exception.documentComponent.firstProperty('RRULE'), isNull);
    expect(candidate, contains('SUMMARY:Existing exception'));
    expect(
      (await calendarRepository.loadEventDetail(row.id))!
          .providerOriginalStartKey,
      detail.providerOriginalStartKey,
    );
  });

  for (final floating in [false, true]) {
    test(
      'rescheduling preserves ${floating ? 'floating' : 'embedded custom-zone'} DAV representation',
      () async {
        final zone = floating ? '' : ';TZID=Custom/Office';
        final body = _ical([
          'BEGIN:VCALENDAR',
          'VERSION:2.0',
          'PRODID:-//BusyMax test//EN',
          if (!floating) ...[
            'BEGIN:VTIMEZONE',
            'TZID:Custom/Office',
            'BEGIN:STANDARD',
            'DTSTART:20200101T000000',
            'TZOFFSETFROM:+0545',
            'TZOFFSETTO:+0545',
            'END:STANDARD',
            'END:VTIMEZONE',
          ],
          'BEGIN:VEVENT',
          'UID:reschedule-zone',
          'DTSTAMP:20260808T080000Z',
          'DTSTART$zone:20260808T090000',
          'DTEND$zone:20260808T100000',
          'SUMMARY:Zoned',
          'X-KEEP:opaque',
          'END:VEVENT',
          'END:VCALENDAR',
        ]);
        await _commitObjects(objectRepository, [
          _prepared(
            href: '${_collectionHref}zone-event.ics',
            etag: '"zone"',
            body: body,
          ),
        ]);
        final row = await database.select(database.calendarEvents).getSingle();
        final detail = (await calendarRepository.loadEventDetail(row.id))!;
        final start = floating
            ? DateTime(2026, 8, 8, 11)
            : DateTime.utc(2026, 8, 8, 5, 15).toLocal();
        final item = CalendarScheduleItem(
          id: detail.id,
          accountId: detail.accountId,
          provider: detail.provider,
          sourceId: detail.sourceId,
          providerCalendarId: detail.providerCalendarId,
          title: detail.title,
          allDay: false,
          start: providerDateTimeAsLocal(
            detail.startDateTime,
            detail.startTimeZone,
          ),
          end: providerDateTimeAsLocal(detail.endDateTime, detail.endTimeZone),
          timingBaseline: EventTimingBaseline.fromDetail(detail),
        );
        final result =
            await ScheduleReschedulingCoordinator(
              repository: calendarRepository,
              chooseScope: (_, _) async => null,
              chooseGuestUpdates: (_) async =>
                  throw StateError('DAV organizer is nullable'),
              requestSync: (_) async {},
            ).commit(
              ScheduleRescheduleRequest(
                item: item,
                interval: ScheduleInterval(
                  start,
                  start.add(const Duration(hours: 1)),
                ),
              ),
            );
        expect(result, ScheduleRescheduleResult.saved);
        final pending = await database.select(database.pendingOps).getSingle();
        final candidate = DavMutationPatch.fromJsonString(
          pending.mutationPatchJson!,
        ).applyTo(body, nowUtc: _now);
        expect(candidate, contains('DTSTART$zone:20260808T110000'));
        expect(candidate, contains('DTEND$zone:20260808T120000'));
        expect(candidate, contains('X-KEEP:opaque'));
        expect(candidate.contains('BEGIN:VTIMEZONE'), !floating);
        final savedRow = await database
            .select(database.calendarEvents)
            .getSingle();
        final saved = (await calendarRepository.loadEventDetail(savedRow.id))!;
        expect(saved.startTimeZone, detail.startTimeZone);
        expect(saved.endTimeZone, detail.endTimeZone);
      },
    );
  }

  test(
    'serialized file expansion is checked before queuing a create',
    () async {
      await (database.update(
        database.davCollections,
      )..where((row) => row.id.equals(_collectionId))).write(
        const DavCollectionsCompanion(maximumResourceSize: Value(600)),
      );
      final values = [
        DavRawPropertyValue(
          value: base64.encode(List.filled(455, 0)),
          parameters: const [
            IcalParameter(name: 'VALUE', values: ['BINARY'], wasQuoted: false),
            IcalParameter(
              name: 'ENCODING',
              values: ['BASE64'],
              wasQuoted: false,
            ),
          ],
        ),
      ];
      final list = await database.select(database.taskLists).getSingle();
      final task = TaskDetailsDraft.forCreation(
        taskListId: list.id,
        provider: BusyProvider.nextcloud,
        timeZone: 'UTC',
        title: 'Task with a large resource',
      ).copyWith(attachments: values);
      final error = throwsA(
        isA<DavException>().having(
          (value) => value.kind,
          'kind',
          DavErrorKind.maximumResourceSize,
        ),
      );
      await expectLater(
        calendarRepository.createLocalEvent(
          _newEventDraft().copyWith(
            title: 'Event with a large resource',
            attachments: values,
          ),
        ),
        error,
      );
      await expectLater(
        tasksRepository.createTask(
          list.id,
          task.toCreateInput(
            nextcloudTaskCollectionCapabilities,
            localTimeZone: 'UTC',
          ),
        ),
        error,
      );
      expect(await database.select(database.pendingOps).get(), isEmpty);
      expect(await database.select(database.calendarEvents).get(), isEmpty);
      expect(await database.select(database.tasks).get(), isEmpty);
    },
  );

  for (final type in ['VEVENT', 'VTODO']) {
    test(
      '$type repository link drafts survive restart, conditional replay and export',
      () async {
        await usePersistentFixture();
        const associated = 'https://example.test/project';
        const grouped = DavRawPropertyValue(
          group: 'item1',
          value: 'https://example.test/report.pdf',
          parameters: [
            IcalParameter(name: 'X-USE', values: ['first'], wasQuoted: false),
          ],
        );
        const duplicate = DavRawPropertyValue(
          value: 'https://example.test/report.pdf',
        );
        const binary = DavRawPropertyValue(
          value: 'AAEC/w==',
          parameters: [
            IcalParameter(name: 'VALUE', values: ['BINARY'], wasQuoted: false),
            IcalParameter(
              name: 'ENCODING',
              values: ['BASE64'],
              wasQuoted: false,
            ),
            IcalParameter(
              name: 'FMTTYPE',
              values: ['application/octet-stream'],
              wasQuoted: false,
            ),
            IcalParameter(
              name: 'X-FILENAME',
              values: ['résumé.bin'],
              wasQuoted: true,
            ),
          ],
        );
        const attachments = [grouped, duplicate, binary];
        final event = type == 'VEVENT';
        if (event) {
          await calendarRepository.createLocalEvent(
            _newEventDraft().copyWith(
              title: 'Link fixture',
              url: associated,
              attachments: attachments,
            ),
          );
          expect(
            (await database.select(database.calendarEvents).getSingle())
                .webLink,
            associated,
          );
        } else {
          final list = await database.select(database.taskLists).getSingle();
          final draft = TaskDetailsDraft.forCreation(
            taskListId: list.id,
            provider: BusyProvider.nextcloud,
            timeZone: 'UTC',
            title: 'Link fixture',
            taskUrl: associated,
          ).copyWith(attachments: attachments);
          await tasksRepository.createTask(
            list.id,
            draft.toCreateInput(
              nextcloudTaskCollectionCapabilities,
              localTimeZone: 'UTC',
            ),
          );
          expect(
            (await database.select(database.tasks).getSingle()).taskUrl,
            associated,
          );
        }
        final pending = await database.select(database.pendingOps).getSingle();
        final raw = _createRaw(pending);
        final target = IcalComponentKey(
          componentType: type,
          uid: IcalSemanticDocument.parse(raw).primaryUid!,
        );
        final draftLinks = readIcalItemLinks(raw, target);
        expect(draftLinks.url!.rawValue, associated);
        expect(draftLinks.attachments.last.decode(), [0, 1, 2, 255]);
        await reopen();
        final remote = _StatefulTaskTreeRemote([]);
        expect((await replayTree(remote)).appliedCount, 1);
        expect(remote.resources.values.single.raw, raw);
        final edited = [
          grouped,
          const DavRawPropertyValue(value: 'https://example.test/another'),
        ];
        if (event) {
          final row = await database
              .select(database.calendarEvents)
              .getSingle();
          final detail = (await calendarRepository.loadEventDetail(row.id))!;
          expect(detail.recurrence, isA<Map>());
          expect(detail.hasRecurrenceForExport, isFalse);
          await calendarRepository.updateLocalEvent(
            EventEditorDraft.fromEventDetail(
              detail,
            ).copyWith(title: 'Edited fixture', url: '', attachments: edited),
          );
          expect(
            (await database.select(database.calendarEvents).getSingle())
                .webLink,
            isNull,
          );
        } else {
          final row = await database.select(database.tasks).getSingle();
          final entity = TaskEntity.fromRow(row);
          final draft = TaskDetailsDraft.fromTask(
            entity,
            'UTC',
          ).copyWith(title: 'Edited fixture', taskUrl: '', attachments: edited);
          await tasksRepository.patchTask(
            entity.taskListId,
            entity.id,
            TaskPatchInput(
              draft.toPatch(
                entity,
                nextcloudTaskCollectionCapabilities,
                localTimeZone: 'UTC',
              ),
            ),
          );
          expect(
            (await database.select(database.tasks).getSingle()).taskUrl,
            isNull,
          );
        }
        await reopen();
        expect((await replayTree(remote)).appliedCount, 1);
        final stored = remote.resources.values.single.raw;
        expect(readIcalItemLinks(stored, target).url, isNull);
        expect(
          readIcalItemLinks(
            stored,
            target,
          ).attachments.map((attachment) => attachment.uri),
          [grouped.value, edited.last.value],
        );
        expect(
          readIcalItemLinks(stored, target).attachments.first.property.group,
          'item1',
        );
        final String? exported;
        if (event) {
          final row = await database
              .select(database.calendarEvents)
              .getSingle();
          exported = await calendarRepository.nativeEventExport(row.id);
        } else {
          final row = await database.select(database.tasks).getSingle();
          exported = await tasksRepository.nativeTaskExport(
            row.taskListId,
            row.id,
          );
        }
        expect(exported, stored);
      },
    );
  }

  test(
    'event create, unsent update, and delete remain one local unit',
    () async {
      await calendarRepository.createLocalEvent(
        _newEventDraft().copyWith(
          title: 'Local event',
          description: 'Initial notes',
          categories: const ['Work'],
        ),
      );

      var events = await database.select(database.calendarEvents).get();
      var operations = await database.select(database.pendingOps).get();
      expect(events, hasLength(1));
      expect(events.single.id, startsWith('dav-local-event-'));
      expect(events.single.davCollectionId, _collectionId);
      expect(events.single.davObjectId, isNull);
      expect(events.single.syncStatus, 'pending');
      expect(operations, hasLength(1));
      expect(operations.single.operationType, 'dav.create');
      expect(operations.single.eventId, events.single.id);
      expect(_createRaw(operations.single), contains('SUMMARY:Local event'));
      expect(_createRaw(operations.single), contains('CATEGORIES:Work'));

      await calendarRepository.updateLocalEvent(
        _draftForEvent(events.single)
            .copyWith(title: 'Edited before upload', location: 'Room 4'),
      );

      events = await database.select(database.calendarEvents).get();
      operations = await database.select(database.pendingOps).get();
      expect(events.single.title, 'Edited before upload');
      expect(events.single.location, 'Room 4');
      expect(operations, hasLength(1));
      expect(operations.single.operationType, 'dav.create');
      expect(
        _createRaw(operations.single),
        contains('SUMMARY:Edited before upload'),
      );
      expect(_createRaw(operations.single), contains('LOCATION:Room 4'));

      await calendarRepository.deleteLocalEvent(events.single.id);

      expect(await database.select(database.calendarEvents).get(), isEmpty);
      expect(await database.select(database.pendingOps).get(), isEmpty);
      expect(notificationChanges, 3);
    },
  );

  test(
    'confirmed event update retains raw baseline and unknown data',
    () async {
      const href = '${_collectionHref}confirmed-event.ics';
      final baseline = _eventResource(
        uid: 'confirmed-event@example.test',
        summary: 'Server title',
        extra: const ['X-KEEP-EXACT;X-QUOTE="a,b":opaque'],
      );
      await _commitObjects(objectRepository, [
        _prepared(href: href, etag: 'W/"event-etag"', body: baseline),
      ]);
      var event = await database.select(database.calendarEvents).getSingle();
      expect(event.providerRecurringEventId, isNull);

      await calendarRepository.updateLocalEvent(
        _draftForEvent(event).copyWith(title: 'Local title'),
      );

      var operation = await database.select(database.pendingOps).getSingle();
      expect(operation.operationType, 'dav.update');
      expect(operation.baselineEtag, 'W/"event-etag"');
      expect(operation.baselineRawIcs, baseline);
      final patch = DavMutationPatch.fromJsonString(
        operation.mutationPatchJson!,
      );
      final candidate = patch.applyTo(operation.baselineRawIcs!, nowUtc: _now);
      expect(candidate, contains('SUMMARY:Local title'));
      expect(candidate, contains('X-KEEP-EXACT;X-QUOTE="a,b":opaque'));

      event = await database.select(database.calendarEvents).getSingle();
      expect(event.title, 'Local title');
      expect(event.syncStatus, 'pending');

      await calendarRepository.deleteLocalEvent(event.id);

      operation = await database.select(database.pendingOps).getSingle();
      expect(operation.operationType, 'dav.delete');
      expect(operation.baselineEtag, 'W/"event-etag"');
      expect(operation.baselineRawIcs, baseline);
      expect(
        (await database.select(database.calendarEvents).getSingle()).isDeleted,
        isTrue,
      );
    },
  );

  test('same-account Nextcloud event move uses WebDAV MOVE', () async {
    await _seedDestinationCalendar(database);
    const href = '${_collectionHref}move-event.ics';
    const keep = 'X-KEEP-EXACT;X-QUOTE="a,b":opaque';
    const alarm = [
      'BEGIN:VALARM',
      'ACTION:DISPLAY',
      'DESCRIPTION:Imported reminder',
      'TRIGGER:-PT17M',
      'X-ALARM-KEEP:opaque',
      'END:VALARM',
    ];
    final baseline = _eventResource(
      uid: 'move-event@example.test',
      summary: 'Server title',
      extra: const [keep, ...alarm],
    );
    await _commitObjects(objectRepository, [
      _prepared(href: href, etag: '"move-event"', body: baseline),
    ]);
    final event = await database.select(database.calendarEvents).getSingle();

    await calendarRepository.updateLocalEvent(
      _draftForEvent(event).copyWith(
        sourceId: _destinationCalendarSourceId,
        providerCalendarId: _destinationCollectionHref,
        title: 'Moved title',
      ),
    );

    final operation = await database.select(database.pendingOps).getSingle();
    expect(operation.operationType, 'dav.move');
    expect(operation.davCollectionId, _collectionId);
    expect(operation.destinationCollectionId, _destinationCollectionId);
    expect(operation.baselineRawIcs, baseline);
    final patch = DavMutationPatch.fromJsonString(operation.mutationPatchJson!);
    final movedRaw = patch.applyTo(operation.baselineRawIcs!, nowUtc: _now);
    expect(movedRaw, contains('SUMMARY:Moved title'));
    expect(movedRaw, contains(keep));
    expect(movedRaw, contains(alarm.join('\r\n')));

    final projected = await database
        .select(database.calendarEvents)
        .getSingle();
    expect(projected.calendarSourceId, _destinationCalendarSourceId);
    expect(projected.providerCalendarId, _destinationCollectionHref);
    expect(projected.davCollectionId, _destinationCollectionId);
    expect(projected.syncStatus, 'pending');
  });

  test(
    'DAV event attendee mutation is rejected without local side effects',
    () async {
      await expectLater(
        calendarRepository.createLocalEvent(
          _newEventDraft().copyWith(
            title: 'Invitation',
            attendees: const [EventAttendeeDraft(email: 'guest@example.test')],
          ),
        ),
        throwsA(isA<UnsupportedError>()),
      );

      expect(await database.select(database.calendarEvents).get(), isEmpty);
      expect(await database.select(database.pendingOps).get(), isEmpty);
    },
  );

  test(
    'Nextcloud meeting creation retains participant parameters while pending',
    () async {
      await _seedScheduling(database, 'owner@example.test');
      await calendarRepository.createLocalEvent(
        _newEventDraft().copyWith(
          title: 'Meeting',
          attendees: const [
            EventAttendeeDraft(
              email: 'guest@example.test',
              displayName: 'Guest',
              optional: true,
            ),
          ],
        ),
      );
      final event = await database.select(database.calendarEvents).getSingle();
      final detail = (await calendarRepository.loadEventDetail(event.id))!;
      final draft = EventEditorDraft.fromEventDetail(detail);
      expect(draft.attendees.single.email, 'guest@example.test');
      expect(draft.attendees.single.optional, isTrue);
      expect(draft.isOrganizer, isTrue);
      expect(event.syncStatus, 'pending');
      final operation = await database.select(database.pendingOps).getSingle();
      final request = jsonDecode(operation.requestJson) as Map;
      expect(request.toString(), contains('mailto:owner@example.test'));
      expect(request.toString(), contains('ROLE=OPT-PARTICIPANT'));
      expect(request['suppressScheduling'], isNot(true));
    },
  );

  for (final provider in [BusyProvider.caldav, BusyProvider.nextcloud]) {
    test(
      '${provider.name} occurrence reply uses Schedule details and persists only self response',
      () async {
        await _seedScheduling(database, 'guest@example.test');
        await database
            .update(database.accounts)
            .write(
              AccountsCompanion(
                provider: Value(provider.storageValue),
                credentialKind: Value(
                  provider == BusyProvider.caldav
                      ? 'caldav_password'
                      : 'nextcloud_app_password',
                ),
              ),
            );
        await database
            .update(database.calendarSources)
            .write(
              CalendarSourcesCompanion(provider: Value(provider.storageValue)),
            );
        await database
            .update(database.davCollections)
            .write(
              const DavCollectionsCompanion(
                safeDisplayMetadataJson: Value('{"canReply":true}'),
              ),
            );
        final baseline = _recurringEventResource().replaceFirst(
          'X-SERIES-KEEP:opaque',
          'X-SERIES-KEEP:opaque\r\nORGANIZER:mailto:owner@example.test\r\n'
              'ATTENDEE;CN=Guest;ROLE=OPT-PARTICIPANT;PARTSTAT=NEEDS-ACTION;X-KEEP=yes:mailto:guest@example.test',
        );
        await _commitObjects(objectRepository, [
          _prepared(
            href: '${_collectionHref}reply.ics',
            etag: '"meeting"',
            body: baseline,
          ),
        ], provider: provider);
        final event = (await database.select(database.calendarEvents).get())
            .singleWhere(
              (e) => e.occurrenceKey!.contains('2026-08-10T09:00:00'),
            );
        final items = await ScheduleRepository(database).listItems(
          range: ScheduleRange(
            start: DateTime.utc(2026, 8, 10),
            end: DateTime.utc(2026, 8, 11),
          ),
          filters: const ScheduleFilters(),
        );
        final scheduled = items.whereType<CalendarScheduleItem>().singleWhere(
          (item) => item.id == event.id,
        );
        expect(scheduled.canRespondToInvitation, isTrue);
        expect(scheduled.timingEditable, isFalse);
        await expectLater(
          calendarRepository.respondToLocalEvent(
            event.id,
            CalendarInvitationResponse.accept,
          ),
          throwsUnsupportedError,
        );
        expect(await database.select(database.pendingOps).get(), isEmpty);
        await calendarRepository.respondToLocalEvent(
          event.id,
          CalendarInvitationResponse.accept,
          recurringScope: RecurringEventMutationScope.singleOccurrence,
        );
        final operation = await database
            .select(database.pendingOps)
            .getSingle();
        final candidate = IcalSemanticDocument.parse(
          DavMutationPatch.fromJsonString(operation.mutationPatchJson!)
              .applyTo(baseline, nowUtc: _now),
        );
        final exception = candidate.components.singleWhere(
          (c) => c.recurrenceId?.rawValue == '20260810T090000Z',
        );
        expect(
          exception.documentComponent
              .firstProperty('ATTENDEE')!
              .parameterValue('PARTSTAT'),
          'ACCEPTED',
        );
        expect(
          exception.documentComponent
              .firstProperty('ATTENDEE')!
              .parameterValue('X-KEEP'),
          'yes',
        );
        expect(
          exception.documentComponent
              .firstProperty('ATTENDEE')!
              .parameterValue('ROLE'),
          'OPT-PARTICIPANT',
        );
        expect(exception.sequence, candidate.components.first.sequence);
        expect(
          candidate.components.first.documentComponent
              .firstProperty('ATTENDEE')!
              .parameterValue('PARTSTAT'),
          'NEEDS-ACTION',
        );
        expect(operation.operationType, 'dav.update');
        expect(
          (await database.select(database.calendarEvents).get()).where(
            (e) => e.syncStatus == 'pending',
          ),
          isNotEmpty,
        );
        if (provider == BusyProvider.caldav) {
          await database
              .update(database.davAccountServices)
              .write(
                const DavAccountServicesCompanion(
                  capabilitiesJson: Value('{}'),
                ),
              );
          final replayed = await DavPendingOperationsReplayer(
            database: database,
            accountId: _accountId,
            nowUtc: () => _now,
            serviceFactory: ({required account, required collection}) async =>
                throw TestFailure(
                  'Reply dispatched after scheduling was revoked',
                ),
          ).replayDueOperations();
          expect(replayed.appliedCount, 0);
          final pending = await database
              .select(database.pendingOps)
              .getSingle();
          expect(pending.id, operation.id);
          expect(pending.lastErrorCode, 'DavSchedulingIdentityUnavailable');
        }
      },
    );
  }

  test(
    'ordinary event and task creation preserve the structured draft on reopen',
    () async {
      await usePersistentFixture();
      final participant = IcalDocument.parse(
        _ical([
          'BEGIN:VCALENDAR',
          'BEGIN:PARTICIPANT',
          'UID:field-editor@example.test',
          'PARTICIPANT-TYPE:CONTACT',
          'SUMMARY:Field editor',
          r'DESCRIPTION:A name\, with punctuation',
          'URL:https://example.test/profile',
          'END:PARTICIPANT',
          'END:VCALENDAR',
        ]),
      ).calendarComponents.single;
      final draft = DavParticipantsDraft(
        baseline: '',
        participants: [participant],
      );
      await calendarRepository.createLocalEvent(
        _newEventDraft().copyWith(
          title: 'Structured event',
          participants: draft,
        ),
      );
      final taskId = await tasksRepository.createTask(
        _taskListId,
        TaskCreateInput(
          title: 'Structured task',
          fields: {'taskParticipants': draft.toJson()},
        ),
      );
      await reopen();
      final eventId =
          (await database.select(database.calendarEvents).get()).first.id;
      final event = (await calendarRepository.nativeEventExport(eventId))!;
      final task = (await tasksRepository.nativeTaskExport(
        _taskListId,
        taskId,
      ))!;
      for (final data in [event, task]) {
        final component = IcalDocument.parse(data).calendarComponents.single;
        expect(component.propertiesNamed('ATTENDEE'), isEmpty);
        final stored = component.componentsNamed('PARTICIPANT').single;
        expect(
          semanticComponentHash(stored),
          semanticComponentHash(participant),
        );
      }
      await tasksRepository.patchTask(
        _taskListId,
        taskId,
        TaskPatchInput({
          'taskParticipants': DavParticipantsDraft(
            baseline: DavParticipantsDraft.fingerprint([participant]),
            participants: const [],
          ).toJson(),
        }),
      );
      expect(
        IcalDocument.parse(
          (await tasksRepository.nativeTaskExport(_taskListId, taskId))!,
        ).calendarComponents.single.componentsNamed('PARTICIPANT'),
        isEmpty,
      );
    },
  );

  test(
    'several offline occurrence edits serialize as one resource mutation',
    () async {
      final baseline = _recurringEventResource();
      await _commitObjects(objectRepository, [
        _prepared(
          href: '${_collectionHref}offline-series.ics',
          etag: '"series"',
          body: baseline,
        ),
      ]);
      for (final (day, title) in [
        (10, 'First change'),
        (9, 'Second change'),
        (10, 'First revised'),
      ]) {
        final event = (await database.select(database.calendarEvents).get())
            .singleWhere(
              (e) => e.occurrenceKey!.contains(
                '2026-08-${day.toString().padLeft(2, '0')}T09:00:00',
              ),
            );
        final detail = (await calendarRepository.loadEventDetail(event.id))!;
        await calendarRepository.updateLocalEvent(
          EventEditorDraft.fromEventDetail(detail).copyWith(
            title: title,
            recurringMutationScope:
                RecurringEventMutationScope.singleOccurrence,
          ),
        );
      }
      final pending = await database.select(database.pendingOps).getSingle();
      expect(pending.baselineEtag, '"series"');
      final saved = IcalSemanticDocument.parse(
        DavMutationPatch.fromJsonString(pending.mutationPatchJson!)
            .applyTo(baseline, nowUtc: _now),
      );
      expect(
        saved.components
            .singleWhere((c) => c.recurrenceId?.rawValue == '20260810T090000Z')
            .summary,
        'First revised',
      );
      expect(
        saved.components
            .singleWhere((c) => c.recurrenceId?.rawValue == '20260809T090000Z')
            .summary,
        'Second change',
      );
      expect(saved.components.first.summary, 'Server series');
    },
  );

  test('one generated occurrence edit adds a detached exception', () async {
    const href = '${_collectionHref}recurring-event.ics';
    final baseline = _recurringEventResource();
    await _commitObjects(objectRepository, [
      _prepared(href: href, etag: '"series-etag"', body: baseline),
    ]);
    final occurrence = (await database.select(database.calendarEvents).get())
        .singleWhere(
          (event) => event.occurrenceKey!.contains('2026-08-10T09:00:00'),
        );

    await calendarRepository.updateLocalEvent(
      _draftForEvent(occurrence).copyWith(
        title: 'Only this occurrence',
        start: DateTime.utc(2026, 8, 10, 13),
        end: DateTime.utc(2026, 8, 10, 14),
        recurringMutationScope: RecurringEventMutationScope.singleOccurrence,
      ),
    );

    final operation = await database.select(database.pendingOps).getSingle();
    expect(operation.operationType, 'dav.update');
    expect(operation.baselineRawIcs, baseline);
    final patch = DavMutationPatch.fromJsonString(operation.mutationPatchJson!);
    expect(patch.scope, DavMutationScope.occurrence);
    final candidate = patch.applyTo(baseline, nowUtc: _now);
    final semantic = IcalSemanticDocument.parse(candidate);
    expect(semantic.components, hasLength(3));
    final exception = semantic.components.singleWhere(
      (component) => component.recurrenceId?.rawValue == '20260810T090000Z',
    );
    expect(exception.summary, 'Only this occurrence');
    expect(exception.start?.rawValue, '20260810T130000Z');
    expect(candidate, contains('X-SERIES-KEEP:opaque'));
    expect(candidate, contains('SUMMARY:Existing exception'));

    final projected = (await database.select(database.calendarEvents).get())
        .singleWhere(
          (event) => event.occurrenceKey!.contains('2026-08-10T09:00:00'),
        );
    expect(projected.title, 'Only this occurrence');
    expect(projected.startDateTime, '2026-08-10T13:00:00.000Z');
    expect(projected.syncStatus, 'pending');

    await calendarRepository.updateLocalEvent(
      _draftForEvent(projected).copyWith(
        title: 'Edited again before sync',
        start: DateTime.utc(2026, 8, 10, 15),
        end: DateTime.utc(2026, 8, 10, 16),
        recurringMutationScope: RecurringEventMutationScope.singleOccurrence,
      ),
    );

    final coalescedOperation = await database
        .select(database.pendingOps)
        .getSingle();
    final coalescedPatch = DavMutationPatch.fromJsonString(
      coalescedOperation.mutationPatchJson!,
    );
    expect(coalescedPatch.scope, DavMutationScope.occurrence);
    final coalescedCandidate = coalescedPatch.applyTo(baseline, nowUtc: _now);
    final coalescedException = IcalSemanticDocument.parse(coalescedCandidate)
        .components
        .singleWhere(
          (component) => component.recurrenceId?.rawValue == '20260810T090000Z',
        );
    expect(coalescedException.summary, 'Edited again before sync');
    expect(coalescedException.start?.rawValue, '20260810T150000Z');
    expect(
      RegExp('RECURRENCE-ID:20260810T090000Z').allMatches(coalescedCandidate),
      hasLength(1),
    );
  });

  for (final when in [
    'before editing',
    'after editing',
    'before a peer edit',
  ]) {
    test('series editor retargets occurrence links $when', () async {
      const masterUrl = 'https://example.test/master';
      const masterFile = 'https://example.test/master-file';
      const detachedUrl = 'https://example.test/detached';
      const detachedFile = 'https://example.test/detached-file';
      const newUrl = 'https://example.test/project';
      const newFile = 'https://example.test/new-file';
      const href = '${_collectionHref}series-links.ics';
      final baseline = _recurringEventResource()
          .replaceFirst(
            'SUMMARY:Server series',
            'SUMMARY:Server series\r\nURL:$masterUrl\r\nATTACH:$masterFile',
          )
          .replaceFirst(
            'SUMMARY:Existing exception',
            'SUMMARY:Existing exception\r\nURL:$detachedUrl\r\nATTACH:$detachedFile',
          );
      await _commitObjects(objectRepository, [
        _prepared(href: href, etag: '"one"', body: baseline),
      ]);
      final occurrence = (await database.select(database.calendarEvents).get())
          .singleWhere((row) => row.recurrenceIdKey != null);
      final detail = (await calendarRepository.loadEventDetail(occurrence.id))!;
      final providers = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(database),
          calendarRepositoryProvider.overrideWithValue(calendarRepository),
        ],
      );
      addTearDown(providers.dispose);
      final subscriptions = [
        for (final scope in [
          RecurringEventMutationScope.singleOccurrence,
          RecurringEventMutationScope.entireSeries,
        ])
          providers.listen(
            davEventLinksForScope(occurrence.id, scope),
            (_, _) {},
          ),
      ];
      addTearDown(() {
        for (final subscription in subscriptions) {
          subscription.close();
        }
      });
      Future<IcalItemLinks> read(RecurringEventMutationScope? scope) =>
          providers.read(davEventLinksForScope(occurrence.id, scope).future);

      final detached = await read(null);
      expect(detached.url?.rawValue, detachedUrl);
      final draft = EventEditorDraft.fromEventDetail(detail);
      EventEditorDraft edit(EventEditorDraft input, IcalItemLinks links) =>
          input.copyWith(
            url: newUrl,
            attachments: const [DavRawPropertyValue(value: newFile)],
            attachmentsBaseline: icalAttachmentInventoryFingerprint(
              editableAttachmentProperties(links),
            ),
          );

      const series = RecurringEventMutationScope.entireSeries;
      EventEditorDraft updated;
      if (when == 'after editing') {
        updated = await changeEventLinkScope(
          edit(draft, detached),
          series,
          read,
        );
        expect(updated.attachments!.map((value) => value.value), [
          masterFile,
          newFile,
        ]);
      } else {
        final retargeted = await changeEventLinkScope(draft, series, read);
        expect(retargeted.url, masterUrl);
        expect(retargeted.attachments, isNull);
        updated = edit(retargeted, await read(series));
      }
      expect(updated.observedUrl, masterUrl);
      if (when == 'before a peer edit') {
        await _commitObjects(objectRepository, [
          _prepared(
            href: href,
            etag: '"changed"',
            body: baseline.replaceFirst(masterUrl, 'https://example.test/peer'),
          ),
        ]);
        await expectLater(
          calendarRepository.updateLocalEvent(updated),
          throwsA(
            isA<DavException>().having(
              (error) => error.code,
              'code',
              'DavItemLinksChanged',
            ),
          ),
        );
        expect(await database.select(database.pendingOps).get(), isEmpty);
        return;
      }
      await calendarRepository.updateLocalEvent(updated);
      final operation = await database.select(database.pendingOps).getSingle();
      final candidate = DavMutationPatch.fromJsonString(
        operation.mutationPatchJson!,
      ).applyTo(baseline, nowUtc: _now);
      final contents = IcalDocument.parse(candidate).calendarComponents
          .where((component) => component.name == 'VEVENT')
          .toList();
      expect(contents, hasLength(2));
      expect(contents.first.firstProperty('URL')?.rawValue, newUrl);
      expect(
        contents.first.propertiesNamed('ATTACH').map((item) => item.rawValue),
        [if (when == 'after editing') masterFile, newFile],
      );
      expect(contents.last.firstProperty('URL')?.rawValue, detachedUrl);
      expect(
        contents.last.propertiesNamed('ATTACH').map((item) => item.rawValue),
        [detachedFile],
      );
    });
  }

  test(
    'generic CalDAV guests require the discovered scheduling identity',
    () async {
      await database
          .update(database.accounts)
          .write(
            const AccountsCompanion(
              provider: Value('caldav'),
              credentialKind: Value('caldav_password'),
            ),
          );
      await database
          .update(database.calendarSources)
          .write(const CalendarSourcesCompanion(provider: Value('caldav')));
      final draft = _newEventDraft().copyWith(
        title: 'Generic DAV meeting',
        attendees: const [EventAttendeeDraft(email: 'guest@example.test')],
        attendeesChanged: true,
      );
      await expectLater(
        calendarRepository.createLocalEvent(draft),
        throwsA(isA<UnsupportedError>()),
      );
      expect(await database.select(database.pendingOps).get(), isEmpty);

      await _seedScheduling(database, 'alex@example.test');
      await calendarRepository.createLocalEvent(draft);
      final operation = await database.select(database.pendingOps).getSingle();
      final component = IcalDocument.parse(_createRaw(operation))
          .calendarComponents
          .single;
      expect(
        component.firstProperty('ORGANIZER')?.rawValue,
        'mailto:alex@example.test',
      );
      expect(
        component.propertiesNamed('ATTENDEE').map((value) => value.rawValue),
        ['mailto:guest@example.test'],
      );
      final projected = await database
          .select(database.calendarEvents)
          .getSingle();
      final detail = (await calendarRepository.loadEventDetail(projected.id))!;
      expect(
        EventEditorDraft.fromEventDetail(detail).canManageAttendees,
        isTrue,
      );
    },
  );

  for (final provider in [BusyProvider.caldav, BusyProvider.nextcloud]) {
    test(
      '${provider.name} assignment requires authority and updates the pending VTODO',
      () async {
        await database
            .update(database.accounts)
            .write(
              AccountsCompanion(
                provider: Value(provider.storageValue),
                credentialKind: Value(
                  provider == BusyProvider.caldav
                      ? 'caldav_password'
                      : 'nextcloud_app_password',
                ),
              ),
            );
        const field = 'taskAssignment';
        const first = 'mailto:first@example.test';
        const second = 'mailto:second@example.test';
        const owner = 'mailto:owner@example.test';
        final draft =
            TaskDetailsDraft.forCreation(
              taskListId: _taskListId,
              provider: provider,
              timeZone: 'UTC',
              title: 'Task assignment',
            ).copyWith(
              assignment: const DavTaskAssignmentDraft(
                attendees: [
                  DavRawPropertyValue(value: first),
                  DavRawPropertyValue(value: second),
                ],
              ),
            );
        final create = draft.toCreateInput(
          provider == BusyProvider.caldav
              ? caldavTaskCollectionCapabilities
              : nextcloudTaskCollectionCapabilities,
          localTimeZone: 'UTC',
        );
        await expectLater(
          tasksRepository.createTask(_taskListId, create),
          throwsA(
            isA<DavException>().having(
              (error) => error.code,
              'code',
              'DavTaskAssignmentDenied',
            ),
          ),
        );
        expect(await database.select(database.pendingOps).get(), isEmpty);
        await _seedScheduling(database, 'owner@example.test');
        final id = await tasksRepository.createTask(_taskListId, create);
        IcalComponent read(String raw) =>
            IcalDocument.parse(raw).calendarComponents.single;
        Iterable<String> attendees(IcalComponent component) =>
            component.propertiesNamed('ATTENDEE').map((p) => p.rawValue);
        final raw = (await tasksRepository.nativeTaskExport(_taskListId, id))!;
        final component = read(raw);
        expect(component.firstProperty('ORGANIZER')?.rawValue, owner);
        expect(attendees(component), [first, second]);
        await tasksRepository.patchTask(
          _taskListId,
          id,
          TaskPatchInput({
            field: DavTaskAssignmentDraft(
              baseline: DavTaskAssignmentDraft.fingerprint(component),
              attendees: const [DavRawPropertyValue(value: second)],
            ).toJson(),
          }),
        );
        final updated = await database.select(database.pendingOps).getSingle();
        expect(attendees(read(_createRaw(updated))), [second]);
        await expectLater(
          tasksRepository.patchTask(
            _taskListId,
            id,
            TaskPatchInput({
              field: DavTaskAssignmentDraft(
                baseline: DavTaskAssignmentDraft.fingerprint(component),
                attendees: const [],
              ).toJson(),
            }),
          ),
          throwsA(
            isA<DavException>().having(
              (error) => error.code,
              'code',
              'DavTaskAssignmentsChanged',
            ),
          ),
        );
      },
    );
  }

  test('detached VTODO assignment role and assignee reply are durable and scoped', () async {
    await usePersistentFixture();
    await _seedScheduling(database, 'owner@example.test');
    const organizer = 'ORGANIZER:mailto:owner@example.test';
    const own =
        'ATTENDEE;ROLE=REQ-PARTICIPANT;PARTSTAT=NEEDS-ACTION:mailto:staff@example.test';
    const guest =
        'X-SECOND.ATTENDEE;CN=Other;PARTSTAT=ACCEPTED:mailto:other@example.test';
    final master = _taskResource(
      uid: 'assignment',
      summary: 'Organizer title',
      extra: [
        'DTSTART:20260808T110000Z',
        'RRULE:FREQ=DAILY;COUNT=3',
        'STATUS:NEEDS-ACTION',
        'PERCENT-COMPLETE:10',
        organizer,
        own,
        guest,
      ],
    );
    final baseline = master.replaceFirst(
      'END:VCALENDAR',
      [
        'BEGIN:VTODO',
        'UID:assignment',
        'RECURRENCE-ID:20260809T110000Z',
        'DTSTART:20260809T110000Z',
        'DTSTAMP:20260808T110000Z',
        'SUMMARY:Detached',
        'STATUS:NEEDS-ACTION',
        'PERCENT-COMPLETE:20',
        organizer,
        own,
        guest,
        'END:VTODO',
        'END:VCALENDAR',
      ].join('\r\n'),
    );
    await _commitObjects(objectRepository, [
      _prepared(
        href: '${_collectionHref}assignment.ics',
        etag: '"one"',
        body: baseline,
      ),
    ]);
    final task = (await database.select(database.tasks).get()).singleWhere(
      (task) => task.recurrenceIdKey != null,
    );
    final original = IcalSemanticDocument.parse(baseline)
        .components
        .last
        .documentComponent;
    await tasksRepository.patchTask(
      _taskListId,
      task.id,
      TaskPatchInput({
        'taskAssignment': DavTaskAssignmentDraft(
          baseline: DavTaskAssignmentDraft.fingerprint(original),
          attendees: [
            DavRawPropertyValue.fromProperty(
              original.propertiesNamed('ATTENDEE').first.deepCopy()
                ..parameters.firstWhere((p) => p.name == 'ROLE').values[0] =
                    'OPT-PARTICIPANT',
            ),
            DavRawPropertyValue.fromProperty(
              original.propertiesNamed('ATTENDEE').last,
            ),
          ],
        ).toJson(),
      }),
    );
    final changed = (await tasksRepository.nativeTaskExport(
      _taskListId,
      task.id,
    ))!;
    final edited = IcalSemanticDocument.parse(changed).components;
    expect(
      edited.first.documentComponent
          .firstProperty('ATTENDEE')
          ?.parameterValue('ROLE'),
      'REQ-PARTICIPANT',
    );
    expect(
      edited.last.documentComponent
          .firstProperty('ATTENDEE')
          ?.parameterValue('ROLE'),
      'OPT-PARTICIPANT',
    );
    await replayResource(changed);

    await _seedScheduling(database, 'staff@example.test');
    await expectLater(
      tasksRepository.patchTask(
        _taskListId,
        task.id,
        const TaskPatchInput({'title': 'Unauthorized'}),
      ),
      throwsUnsupportedError,
    );
    final masterTask = (await database.select(database.tasks).get())
        .singleWhere((task) => task.recurrenceIdKey == null);
    await expectLater(
      tasksRepository.patchTask(
        _taskListId,
        masterTask.id,
        const TaskPatchInput({'title': 'Unauthorized'}),
      ),
      throwsA(isA<DavException>()),
    );
    await expectLater(
      tasksRepository.respondToDavTask(
        _taskListId,
        task.id,
        attendeeAddress: 'mailto:other@example.test',
        response: DavTaskAssignmentResponse.inProgress,
        observedRecurrenceIdKey: task.recurrenceIdKey,
      ),
      throwsA(isA<DavException>()),
    );
    expect(await database.select(database.pendingOps).get(), isEmpty);
    for (final response in DavTaskAssignmentResponse.values) {
      await tasksRepository.respondToDavTask(
        _taskListId,
        task.id,
        attendeeAddress: 'mailto:staff@example.test',
        response: response,
        observedRecurrenceIdKey: task.recurrenceIdKey,
      );
    }
    await reopen();
    final raw = (await tasksRepository.nativeTaskExport(_taskListId, task.id))!;
    final components = IcalSemanticDocument.parse(raw).components;
    expect(
      components.first.documentComponent
          .firstProperty('ATTENDEE')
          ?.parameterValue('PARTSTAT'),
      'NEEDS-ACTION',
    );
    final detached = components.last;
    expect(detached.status, 'NEEDS-ACTION');
    expect(detached.percentComplete, 20);
    expect(
      detached.documentComponent
          .firstProperty('ATTENDEE')
          ?.parameterValue('PARTSTAT'),
      'COMPLETED',
    );
    expect(
      detached.documentComponent
          .propertiesNamed('ATTENDEE')
          .last
          .serializeLogicalLine(),
      guest,
    );
    for (final percent in [45, 100]) {
      await tasksRepository.respondToDavTask(
        _taskListId,
        task.id,
        attendeeAddress: 'mailto:staff@example.test',
        response: percent == 100
            ? DavTaskAssignmentResponse.complete
            : DavTaskAssignmentResponse.inProgress,
        observedRecurrenceIdKey: task.recurrenceIdKey,
        progress: percent,
      );
      final latest = IcalSemanticDocument.parse(
        (await tasksRepository.nativeTaskExport(_taskListId, task.id))!,
      ).components;
      expect(latest.first.percentComplete, 10);
      expect(latest.last.percentComplete, percent);
      expect(latest.last.status, 'NEEDS-ACTION');
      expect(latest.last.completed != null, percent == 100);
    }
    await replayResource(
      (await tasksRepository.nativeTaskExport(_taskListId, task.id))!,
      baselineEtag: '"returned"',
    );
  });

  test('existing detached exception is patched in place', () async {
    const href = '${_collectionHref}recurring-exception.ics';
    final baseline = _recurringEventResource();
    await _commitObjects(objectRepository, [
      _prepared(href: href, etag: '"series-etag"', body: baseline),
    ]);
    final occurrence = (await database.select(database.calendarEvents).get())
        .singleWhere((event) => event.recurrenceIdKey != null);

    await calendarRepository.updateLocalEvent(
      _draftForEvent(occurrence).copyWith(
        title: 'Edited exception',
        recurringMutationScope: RecurringEventMutationScope.singleOccurrence,
      ),
    );

    final operation = await database.select(database.pendingOps).getSingle();
    final patch = DavMutationPatch.fromJsonString(operation.mutationPatchJson!);
    expect(patch.scope, DavMutationScope.recurrenceException);
    final candidate = patch.applyTo(baseline, nowUtc: _now);
    expect(
      RegExp('RECURRENCE-ID:20260809T090000Z').allMatches(candidate),
      hasLength(1),
    );
    expect(candidate, contains('SUMMARY:Edited exception'));
    expect(candidate, contains('X-SERIES-KEEP:opaque'));
  });

  test(
    'clearing an existing located exception preserves an inheritance barrier',
    () async {
      final baseline = _recurringEventResource()
          .replaceFirst(
            'SUMMARY:Server series',
            'SUMMARY:Server series\r\nLOCATION:Series room\r\nGEO:49.2827;-123.1207',
          )
          .replaceFirst(
            'SUMMARY:Existing exception',
            'SUMMARY:Existing exception\r\nLOCATION:Exception room\r\nGEO:48.4284;-123.3656',
          );
      await _commitObjects(objectRepository, [
        _prepared(
          href: '${_collectionHref}located-exception.ics',
          etag: '"located"',
          body: baseline,
        ),
      ]);
      final row = (await database.select(database.calendarEvents).get())
          .singleWhere((event) => event.recurrenceIdKey != null);
      final detail = (await calendarRepository.loadEventDetail(row.id))!;

      await calendarRepository.updateLocalEvent(
        EventEditorDraft.fromEventDetail(detail).copyWith(
          clearLocation: true,
          recurringMutationScope: RecurringEventMutationScope.singleOccurrence,
        ),
      );

      final operation = await database.select(database.pendingOps).getSingle();
      final serialized = DavMutationPatch.fromJsonString(
        operation.mutationPatchJson!,
      ).applyTo(baseline, nowUtc: _now);
      final document = IcalSemanticDocument.parse(serialized);
      final exception = document.components.singleWhere(
        (component) => component.recurrenceIdKey != null,
      );
      expect(
        exception.documentComponent.firstProperty('LOCATION'),
        isA<IcalProperty>(),
      );
      expect(exception.location, '');
      expect(exception.documentComponent.firstProperty('GEO'), isNull);

      final projected = IcalRecurrenceExpander().expand(
        document,
        rangeStartUtc: DateTime.utc(2026, 8, 9),
        rangeEndUtc: DateTime.utc(2026, 8, 10),
      );
      expect(projected.single.location, '');
      expect(projected.single.locationPoint, isNull);
      expect(serialized, isNot(contains('LOCATION:Exception room')));
      expect(
        serialized.split('RECURRENCE-ID:20260809T090000Z').last,
        isNot(contains('LOCATION:Series room')),
      );
    },
  );

  test('clearing a sparse existing exception blocks inherited location', () async {
    final baseline = _recurringEventResource().replaceFirst(
      'SUMMARY:Server series',
      'SUMMARY:Server series\r\nLOCATION:Series room\r\nGEO:49.2827;-123.1207',
    );
    await _commitObjects(objectRepository, [
      _prepared(
        href: '${_collectionHref}sparse-located-exception.ics',
        etag: '"sparse-located"',
        body: baseline,
      ),
    ]);
    final row = (await database.select(database.calendarEvents).get())
        .singleWhere((event) => event.recurrenceIdKey != null);
    final detail = (await calendarRepository.loadEventDetail(row.id))!;
    expect(detail.location, 'Series room');
    expect(detail.locationPoint?.latitude, 49.2827);

    await calendarRepository.updateLocalEvent(
      EventEditorDraft.fromEventDetail(detail).copyWith(
        clearLocation: true,
        recurringMutationScope: RecurringEventMutationScope.singleOccurrence,
      ),
    );

    final serialized = await _serializedPendingDavMutation(database, baseline);
    final document = IcalSemanticDocument.parse(serialized);
    final exception = document.components.singleWhere(
      (component) => component.recurrenceIdKey != null,
    );
    expect(exception.documentComponent.firstProperty('LOCATION'), isNotNull);
    expect(exception.location, '');
    expect(exception.documentComponent.firstProperty('GEO'), isNull);
    final projected = IcalRecurrenceExpander().expand(
      document,
      rangeStartUtc: DateTime.utc(2026, 8, 9),
      rangeEndUtc: DateTime.utc(2026, 8, 10),
    );
    expect(projected.single.location, '');
    expect(projected.single.locationPoint, isNull);
  });

  test('title-only sparse exception edit keeps location inheritance live', () async {
    final baseline = _recurringEventResource().replaceFirst(
      'SUMMARY:Server series',
      'SUMMARY:Server series\r\nLOCATION:Series room\r\nGEO:49.2827;-123.1207',
    );
    await _commitObjects(objectRepository, [
      _prepared(
        href: '${_collectionHref}sparse-title-location.ics',
        etag: '"sparse-title"',
        body: baseline,
      ),
    ]);
    final row = (await database.select(database.calendarEvents).get())
        .singleWhere((event) => event.recurrenceIdKey != null);
    final detail = (await calendarRepository.loadEventDetail(row.id))!;
    expect(detail.location, 'Series room');

    await calendarRepository.updateLocalEvent(
      EventEditorDraft.fromEventDetail(detail).copyWith(
        title: 'Renamed exception',
        recurringMutationScope: RecurringEventMutationScope.singleOccurrence,
      ),
    );

    final serialized = await _serializedPendingDavMutation(database, baseline);
    final editedDocument = IcalSemanticDocument.parse(serialized);
    final exception = editedDocument.components.singleWhere(
      (component) => component.recurrenceIdKey != null,
    );
    expect(exception.summary, 'Renamed exception');
    expect(exception.documentComponent.firstProperty('LOCATION'), isNull);
    expect(exception.documentComponent.firstProperty('GEO'), isNull);

    final masterChanged = serialized.replaceFirst(
      'LOCATION:Series room\r\nGEO:49.2827;-123.1207',
      'LOCATION:New series room\r\nGEO:48.4284;-123.3656',
    );
    final projected = IcalRecurrenceExpander().expand(
      IcalSemanticDocument.parse(masterChanged),
      rangeStartUtc: DateTime.utc(2026, 8, 9),
      rangeEndUtc: DateTime.utc(2026, 8, 10),
    );
    expect(projected.single.location, 'New series room');
    expect(
      projected.single.locationPoint,
      GeographicPoint(latitude: 48.4284, longitude: -123.3656),
    );
  });

  test('new occurrence clear creates an explicit inheritance boundary', () async {
    final baseline = _recurringEventResource().replaceFirst(
      'SUMMARY:Server series',
      'SUMMARY:Server series\r\nLOCATION:Series room\r\nGEO:49.2827;-123.1207',
    );
    await _commitObjects(objectRepository, [
      _prepared(
        href: '${_collectionHref}new-clear-exception.ics',
        etag: '"new-clear"',
        body: baseline,
      ),
    ]);
    final row = (await database.select(database.calendarEvents).get())
        .singleWhere(
          (event) => event.occurrenceKey!.contains('2026-08-10T09:00:00'),
        );
    final detail = (await calendarRepository.loadEventDetail(row.id))!;

    await calendarRepository.updateLocalEvent(
      EventEditorDraft.fromEventDetail(detail).copyWith(
        clearLocation: true,
        recurringMutationScope: RecurringEventMutationScope.singleOccurrence,
      ),
    );

    final document = IcalSemanticDocument.parse(
      await _serializedPendingDavMutation(database, baseline),
    );
    final exception = document.components.singleWhere(
      (component) => component.recurrenceId?.rawValue == '20260810T090000Z',
    );
    expect(exception.location, '');
    expect(exception.documentComponent.firstProperty('LOCATION'), isNotNull);
    expect(exception.documentComponent.firstProperty('GEO'), isNull);
    final projected = IcalRecurrenceExpander().expand(
      document,
      rangeStartUtc: DateTime.utc(2026, 8, 10),
      rangeEndUtc: DateTime.utc(2026, 8, 11),
    );
    expect(projected.single.location, '');
    expect(projected.single.locationPoint, isNull);
  });

  test('this-and-future clear keeps an empty ranged LOCATION', () async {
    final baseline = _recurringEventResource().replaceFirst(
      'SUMMARY:Server series',
      'SUMMARY:Server series\r\nLOCATION:Series room\r\nGEO:49.2827;-123.1207',
    );
    await _commitObjects(objectRepository, [
      _prepared(
        href: '${_collectionHref}range-clear-location.ics',
        etag: '"range-clear"',
        body: baseline,
      ),
    ]);
    final row = (await database.select(database.calendarEvents).get())
        .singleWhere(
          (event) => event.occurrenceKey!.contains('2026-08-10T09:00:00'),
        );
    final detail = (await calendarRepository.loadEventDetail(row.id))!;

    await calendarRepository.updateLocalEvent(
      EventEditorDraft.fromEventDetail(detail).copyWith(
        clearLocation: true,
        recurringMutationScope: RecurringEventMutationScope.thisAndFuture,
      ),
    );

    final document = IcalSemanticDocument.parse(
      await _serializedPendingDavMutation(database, baseline),
    );
    final range = document.components.singleWhere(
      (component) => component.recurrenceRange == 'THISANDFUTURE',
    );
    expect(range.location, '');
    expect(range.documentComponent.firstProperty('LOCATION'), isNotNull);
    expect(range.documentComponent.firstProperty('GEO'), isNull);
  });

  test(
    'replacing an exception writes the new venue and raw GEO point',
    () async {
      final baseline = _recurringEventResource()
          .replaceFirst(
            'SUMMARY:Server series',
            'SUMMARY:Server series\r\nLOCATION:Series room\r\nGEO:49.2827;-123.1207',
          )
          .replaceFirst(
            'SUMMARY:Existing exception',
            'SUMMARY:Existing exception\r\nLOCATION:Old exception\r\nGEO:48.4284;-123.3656',
          );
      await _commitObjects(objectRepository, [
        _prepared(
          href: '${_collectionHref}replace-exception-location.ics',
          etag: '"replace-location"',
          body: baseline,
        ),
      ]);
      final row = (await database.select(database.calendarEvents).get())
          .singleWhere((event) => event.recurrenceIdKey != null);
      final detail = (await calendarRepository.loadEventDetail(row.id))!;
      final selection = LocationResult(
        label: 'New exception',
        point: GeographicPoint(latitude: 0, longitude: -77.0365),
      );

      await calendarRepository.updateLocalEvent(
        EventEditorDraft.fromEventDetail(detail).copyWith(
          location: selection.label,
          locationChange: LocationChange.replace(selection),
          recurringMutationScope: RecurringEventMutationScope.singleOccurrence,
        ),
      );

      final serialized = await _serializedPendingDavMutation(
        database,
        baseline,
      );
      final document = IcalSemanticDocument.parse(serialized);
      final exception = document.components.singleWhere(
        (component) => component.recurrenceIdKey != null,
      );
      expect(exception.location, 'New exception');
      expect(
        exception.documentComponent.firstProperty('GEO')?.rawValue,
        '0.0;-77.0365',
      );
      final projected = IcalRecurrenceExpander().expand(
        document,
        rangeStartUtc: DateTime.utc(2026, 8, 9),
        rangeEndUtc: DateTime.utc(2026, 8, 10),
      );
      expect(projected.single.location, 'New exception');
      expect(projected.single.locationPoint, selection.point);
      expect(
        await database.select(database.locationResolutions).get(),
        isEmpty,
      );
    },
  );

  test('timing-only exception edit preserves inherited location data', () async {
    final baseline = _recurringEventResource().replaceFirst(
      'SUMMARY:Server series',
      'SUMMARY:Server series\r\nLOCATION:Series room\r\nGEO:49.2827;-123.1207',
    );
    await _commitObjects(objectRepository, [
      _prepared(
        href: '${_collectionHref}timing-preserves-location.ics',
        etag: '"timing-location"',
        body: baseline,
      ),
    ]);
    final row = (await database.select(database.calendarEvents).get())
        .singleWhere(
          (event) => event.occurrenceKey!.contains('2026-08-10T09:00:00'),
        );
    final detail = (await calendarRepository.loadEventDetail(row.id))!;

    await calendarRepository.updateLocalEvent(
      EventEditorDraft.fromEventDetail(detail).copyWith(
        start: DateTime.utc(2026, 8, 10, 13),
        end: DateTime.utc(2026, 8, 10, 14),
        recurringMutationScope: RecurringEventMutationScope.singleOccurrence,
      ),
      timingBaseline: EventTimingBaseline.fromDetail(detail),
    );

    final document = IcalSemanticDocument.parse(
      await _serializedPendingDavMutation(database, baseline),
    );
    final projected = IcalRecurrenceExpander().expand(
      document,
      rangeStartUtc: DateTime.utc(2026, 8, 10),
      rangeEndUtc: DateTime.utc(2026, 8, 11),
    );
    expect(projected.single.location, 'Series room');
    expect(projected.single.locationPoint?.latitude, 49.2827);
    expect(projected.single.locationPoint?.longitude, -123.1207);
  });

  test(
    'this-and-following DAV edit projects the RFC range immediately',
    () async {
      const href = '${_collectionHref}range-edit.ics';
      final baseline = _recurringEventResource();
      await _commitObjects(objectRepository, [
        _prepared(href: href, etag: '"series-etag"', body: baseline),
      ]);
      final occurrence = (await database.select(database.calendarEvents).get())
          .singleWhere((event) => event.recurrenceIdKey != null);

      await calendarRepository.updateLocalEvent(
        _draftForEvent(occurrence).copyWith(
          title: 'Changed following events',
          start: DateTime.utc(2026, 8, 9, 13),
          end: DateTime.utc(2026, 8, 9, 14),
          recurringMutationScope: RecurringEventMutationScope.thisAndFuture,
        ),
      );

      final operation = await database.select(database.pendingOps).getSingle();
      final patch = DavMutationPatch.fromJsonString(
        operation.mutationPatchJson!,
      );
      final candidate = patch.applyTo(baseline, nowUtc: _now);
      final range = IcalSemanticDocument.parse(candidate).components
          .singleWhere((component) => component.recurrenceId != null);
      expect(range.recurrenceRange, 'THISANDFUTURE');

      final projected = await database.select(database.calendarEvents).get();
      final target = projected.singleWhere(
        (event) => event.occurrenceKey!.contains('2026-08-09T09:00:00'),
      );
      final following = projected.singleWhere(
        (event) => event.occurrenceKey!.contains('2026-08-10T09:00:00'),
      );
      expect(target.title, 'Changed following events');
      expect(target.startDateTime, '2026-08-09T13:00:00.000Z');
      expect(following.title, 'Changed following events');
      expect(following.startDateTime, '2026-08-10T13:00:00.000Z');
      expect(following.recurrenceIdKey, isNull);
    },
  );

  for (final drag in [false, true]) {
    test(
      '${drag ? 'coordinator drag' : 'ordinary weekly series edit'} preserves DAV exceptions through replay, sync and restart',
      () async {
        await usePersistentFixture();
        const href = '${_collectionHref}weekly-timing.ics';
        final baseline = _ical(const [
          'BEGIN:VCALENDAR',
          'VERSION:2.0',
          'PRODID:-//BusyMax integration test//EN',
          'BEGIN:VEVENT',
          'UID:weekly@example.test',
          'DTSTAMP:20260808T110000Z',
          'DTSTART:20260803T090000Z',
          'DTEND:20260803T100000Z',
          'RRULE:FREQ=WEEKLY;BYDAY=MO;COUNT=5',
          'SUMMARY:Weekly',
          'X-SERIES-KEEP:opaque',
          'END:VEVENT',
          'BEGIN:VEVENT',
          'UID:weekly@example.test',
          'RECURRENCE-ID:20260810T090000Z',
          'DTSTAMP:20260808T110000Z',
          'DTSTART:20260812T130000Z',
          'DTEND:20260812T150000Z',
          'SUMMARY:Moved Wednesday',
          'X-EXCEPTION-KEEP:opaque',
          'END:VEVENT',
          'BEGIN:VEVENT',
          'UID:weekly@example.test',
          'RECURRENCE-ID:20260817T090000Z',
          'DTSTAMP:20260808T110000Z',
          'DTSTART:20260817T090000Z',
          'DTEND:20260817T100000Z',
          'STATUS:CANCELLED',
          'END:VEVENT',
          'END:VCALENDAR',
        ]);
        await _commitObjects(objectRepository, [
          _prepared(href: href, etag: '"one"', body: baseline),
        ]);
        final row = (await database.select(database.calendarEvents).get())
            .singleWhere(
              (event) => event.occurrenceKey!.contains('2026-08-03T09:00:00'),
            );
        final draft = _draftForEvent(row).copyWith(
          start: DateTime.utc(2026, 8, 4, 9),
          end: DateTime.utc(2026, 8, 4, 10),
          recurringMutationScope: RecurringEventMutationScope.entireSeries,
        );
        if (drag) {
          final item =
              (await ScheduleRepository(database).listItems(
                    range: ScheduleRange(
                      start: DateTime.utc(2026, 8),
                      end: DateTime.utc(2026, 9),
                    ),
                  ))
                  .whereType<CalendarScheduleItem>()
                  .singleWhere((item) => item.id == row.id);
          expect(
            await ScheduleReschedulingCoordinator(
              repository: calendarRepository,
              chooseScope: (_, _) async =>
                  RecurringEventMutationScope.entireSeries,
              chooseGuestUpdates: (_) async => throw StateError('No guests'),
              requestSync: (_) async {},
            ).commit(
              ScheduleRescheduleRequest(
                item: item,
                interval: ScheduleInterval(draft.start!, draft.end!),
              ),
            ),
            ScheduleRescheduleResult.saved,
          );
        } else {
          await calendarRepository.updateLocalEvent(draft);
        }
        final candidate = await _serializedPendingDavMutation(
          database,
          baseline,
        );
        final semantic = IcalSemanticDocument.parse(candidate);
        expect(
          semantic.components
              .singleWhere((component) => component.recurrenceId == null)
              .recurrenceRules
              .single,
          contains('BYDAY=TU'),
        );
        final exception = semantic.components.singleWhere(
          (c) => c.summary == 'Moved Wednesday',
        );
        expect(exception.recurrenceId!.rawValue, '20260811T090000Z');
        expect(exception.start!.rawValue, '20260812T130000Z');
        expect(exception.end!.rawValue, '20260812T150000Z');
        expect(
          semantic.components
              .singleWhere((c) => c.status == 'CANCELLED')
              .recurrenceId!
              .rawValue,
          '20260818T090000Z',
        );
        expect(candidate, contains('X-EXCEPTION-KEEP:opaque'));
        Future<void> check() async {
          final events = (await database.select(database.calendarEvents).get())
              .where((event) => !event.isDeleted && !event.isCancelled)
              .toList();
          final moved = events.singleWhere(
            (event) => event.title == 'Moved Wednesday',
          );
          expect(
            DateTime.parse(moved.startDateTime!),
            DateTime.utc(2026, 8, 12, 13),
          );
          expect(
            DateTime.parse(moved.endDateTime!),
            DateTime.utc(2026, 8, 12, 15),
          );
          expect(
            events
                .where((event) => event.title != 'Moved Wednesday')
                .map((event) => DateTime.parse(event.startDateTime!).weekday),
            everyElement(DateTime.tuesday),
          );
          expect(
            events.where(
              (event) => DateTime.parse(event.startDateTime!).day == 18,
            ),
            isEmpty,
          );
          expect(
            events.where(
              (event) => DateTime.parse(event.startDateTime!).day == 11,
            ),
            isEmpty,
          );
        }

        await check();
        await reopen();
        await check();
        await replayResource(candidate);
        await _commitObjects(objectRepository, [
          _prepared(href: href, etag: '"returned"', body: candidate),
        ]);
        await reopen();
        await check();
        expect(await database.select(database.pendingOps).get(), isEmpty);
      },
    );
  }

  test('ordinary all-day series edit keeps a rescheduled exception and cancellation dates', () async {
    await usePersistentFixture();
    const href = '${_collectionHref}all-day-series.ics';
    final baseline = _ical(const [
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//BusyMax fixture//EN',
      'BEGIN:VEVENT',
      'UID:all-day-series',
      'DTSTAMP:20260101T000000Z',
      'DTSTART;VALUE=DATE:20260601',
      'DTEND;VALUE=DATE:20260602',
      'RRULE:FREQ=WEEKLY;BYDAY=MO;COUNT=3',
      'SUMMARY:Regular',
      'END:VEVENT',
      'BEGIN:VEVENT',
      'UID:all-day-series',
      'RECURRENCE-ID;VALUE=DATE:20260608',
      'DTSTAMP:20260101T000000Z',
      'DTSTART;VALUE=DATE:20260610',
      'DTEND;VALUE=DATE:20260612',
      'SUMMARY:Moved Wednesday',
      'END:VEVENT',
      'BEGIN:VEVENT',
      'UID:all-day-series',
      'RECURRENCE-ID;VALUE=DATE:20260615',
      'DTSTAMP:20260101T000000Z',
      'DTSTART;VALUE=DATE:20260615',
      'DTEND;VALUE=DATE:20260616',
      'STATUS:CANCELLED',
      'END:VEVENT',
      'END:VCALENDAR',
    ]);
    await _commitObjects(objectRepository, [
      _prepared(href: href, etag: '"one"', body: baseline),
    ]);
    final selected = (await database.select(database.calendarEvents).get())
        .singleWhere((row) => row.startDate == '2026-06-01');
    await calendarRepository.updateLocalEvent(
      _draftForEvent(selected).copyWith(
        start: DateTime.utc(2026, 6, 2),
        end: DateTime.utc(2026, 6, 3),
        recurringMutationScope: RecurringEventMutationScope.entireSeries,
      ),
    );
    final candidate = await _serializedPendingDavMutation(database, baseline);
    final parsed = IcalSemanticDocument.parse(candidate);
    expect(
      parsed.components
          .singleWhere((c) => c.summary == 'Moved Wednesday')
          .recurrenceId!
          .rawValue,
      '20260609',
    );
    expect(
      parsed.components
          .singleWhere((c) => c.status == 'CANCELLED')
          .recurrenceId!
          .rawValue,
      '20260616',
    );
    Future<void> check() async {
      final active = (await database.select(database.calendarEvents).get())
          .where((row) => !row.isDeleted && !row.isCancelled)
          .toList();
      expect(active, hasLength(2));
      expect(
        active.map((row) => row.startDate),
        unorderedEquals(['2026-06-02', '2026-06-10']),
      );
      final moved = active.singleWhere((row) => row.title == 'Moved Wednesday');
      expect(moved.endDate, '2026-06-12');
      expect(moved.allDay, isTrue);
    }

    await check();
    await replayResource(candidate);
    await reopen();
    await check();
  });

  for (final duration in ['P1D', 'PT24H']) {
    test(
      'ordinary zoned series edit preserves $duration and exception schedule across DST and restart',
      () async {
        await usePersistentFixture();
        const href = '${_collectionHref}dst-series.ics';
        final baseline = _ical([
          'BEGIN:VCALENDAR',
          'VERSION:2.0',
          'PRODID:-//BusyMax fixture//EN',
          'BEGIN:VEVENT',
          'UID:dst-series',
          'DTSTAMP:20260101T000000Z',
          'DTSTART;TZID=America/Vancouver:20260302T013000',
          'DURATION:$duration',
          'RRULE:FREQ=WEEKLY;BYDAY=MO;COUNT=3',
          'SUMMARY:Regular',
          'END:VEVENT',
          'BEGIN:VEVENT',
          'UID:dst-series',
          'RECURRENCE-ID;TZID=America/Vancouver:20260316T013000',
          'DTSTAMP:20260101T000000Z',
          'DTSTART;TZID=America/Vancouver:20260318T130000',
          'DTEND;TZID=America/Vancouver:20260318T150000',
          'SUMMARY:Moved Wednesday',
          'X-KEEP:opaque',
          'END:VEVENT',
          'END:VCALENDAR',
        ]);
        await _commitObjects(objectRepository, [
          _prepared(href: href, etag: '"one"', body: baseline),
        ]);
        final selected = (await database.select(database.calendarEvents).get())
            .singleWhere((row) => row.startDateTime == '2026-03-02T01:30:00');
        final detail = (await calendarRepository.loadEventDetail(selected.id))!;
        await calendarRepository.updateLocalEvent(
          EventEditorDraft.fromEventDetail(detail).copyWith(
            start: providerCivilDateTime(DateTime.utc(2026, 3, 1, 1, 30)),
            end: providerCivilDateTime(DateTime.utc(2026, 3, 2, 1, 30)),
            recurringMutationScope: RecurringEventMutationScope.entireSeries,
          ),
        );
        final candidate = await _serializedPendingDavMutation(
          database,
          baseline,
        );
        expect(candidate, contains('DURATION:$duration'));
        final parsed = IcalSemanticDocument.parse(candidate);
        final exception = parsed.components.singleWhere(
          (c) => c.recurrenceId != null,
        );
        expect(exception.recurrenceId!.rawValue, '20260315T013000');
        expect(exception.start!.rawValue, '20260318T130000');
        expect(exception.end!.rawValue, '20260318T150000');
        Future<void> check() async {
          final rows = await database.select(database.calendarEvents).get();
          final dst = rows.singleWhere(
            (row) => row.startDateTime == '2026-03-08T01:30:00',
          );
          expect(dst.startTimeZone, 'America/Vancouver');
          expect(
            dst.endDateTime,
            duration == 'P1D' ? '2026-03-09T01:30:00' : '2026-03-09T02:30:00',
          );
          expect(
            providerDateTimeAsUtcInstant(dst.endDateTime, dst.endTimeZone)!
                .difference(
                  providerDateTimeAsUtcInstant(
                    dst.startDateTime,
                    dst.startTimeZone,
                  )!,
                )
                .inHours,
            duration == 'P1D' ? 23 : 24,
          );
          expect(
            rows
                .singleWhere((row) => row.title == 'Moved Wednesday')
                .startDateTime,
            '2026-03-18T13:00:00',
          );
        }

        await check();
        await reopen();
        await check();
        await replayResource(candidate);
        await reopen();
        await check();
      },
    );
  }

  test('a ranged exception with varying monthly offsets requires a decision before mutation', () async {
    const href = '${_collectionHref}ranged-series.ics';
    final baseline = _ical(const [
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//BusyMax fixture//EN',
      'BEGIN:VEVENT',
      'UID:ranged-series',
      'DTSTAMP:20260101T000000Z',
      'DTSTART:20260126T090000Z',
      'DTEND:20260126T100000Z',
      'RRULE:FREQ=MONTHLY;BYDAY=-1MO;COUNT=8',
      'SUMMARY:Regular',
      'END:VEVENT',
      'BEGIN:VEVENT',
      'UID:ranged-series',
      'RECURRENCE-ID;RANGE=THISANDFUTURE:20260223T090000Z',
      'DTSTAMP:20260101T000000Z',
      'DTSTART:20260225T090000Z',
      'DTEND:20260225T100000Z',
      'SUMMARY:Following Wednesdays',
      'END:VEVENT',
      'END:VCALENDAR',
    ]);
    await _commitObjects(objectRepository, [
      _prepared(href: href, etag: '"one"', body: baseline),
    ]);
    final selected = (await database.select(database.calendarEvents).get())
        .singleWhere(
          (row) => row.occurrenceKey!.contains('2026-01-26T09:00:00'),
        );
    final draft = _draftForEvent(selected).copyWith(
      start: DateTime.utc(2026, 1, 27, 9),
      end: DateTime.utc(2026, 1, 27, 10),
      recurringMutationScope: RecurringEventMutationScope.entireSeries,
    );
    await expectLater(
      calendarRepository.prepareSeriesTimingChange(draft),
      throwsA(isA<SeriesTimingDecisionRequired>()),
    );
    await expectLater(
      calendarRepository.updateLocalEvent(draft),
      throwsA(isA<SeriesTimingDecisionRequired>()),
    );
    expect(await database.select(database.pendingOps).get(), isEmpty);
    expect(
      (await database.select(database.calendarEvents).get())
          .singleWhere((row) => row.id == selected.id)
          .startDateTime,
      '2026-01-26T09:00:00.000Z',
    );
  });

  test(
    'entire-series edit patches the master anchor and preserves exceptions',
    () async {
      const href = '${_collectionHref}whole-series.ics';
      final baseline = _recurringEventResource();
      await _commitObjects(objectRepository, [
        _prepared(href: href, etag: '"series-etag"', body: baseline),
      ]);
      final occurrence = (await database.select(database.calendarEvents).get())
          .singleWhere(
            (event) => event.occurrenceKey!.contains('2026-08-10T09:00:00'),
          );

      await calendarRepository.updateLocalEvent(
        _draftForEvent(occurrence).copyWith(
          title: 'Renamed series',
          start: DateTime.utc(2026, 8, 10, 10),
          end: DateTime.utc(2026, 8, 10, 11),
          recurringMutationScope: RecurringEventMutationScope.entireSeries,
        ),
      );

      final operation = await database.select(database.pendingOps).getSingle();
      final patch = DavMutationPatch.fromJsonString(
        operation.mutationPatchJson!,
      );
      expect(patch.scope, DavMutationScope.recurrenceMaster);
      final candidate = patch.applyTo(baseline, nowUtc: _now);
      final semantic = IcalSemanticDocument.parse(candidate);
      final master = semantic.components.singleWhere(
        (component) => component.recurrenceId == null,
      );
      expect(master.start?.rawValue, '20260808T100000Z');
      expect(master.end?.rawValue, '20260808T110000Z');
      expect(master.summary, 'Renamed series');
      final exception = semantic.components.singleWhere(
        (component) => component.recurrenceId != null,
      );
      expect(exception.recurrenceId?.rawValue, '20260809T100000Z');
      expect(exception.start?.rawValue, '20260809T110000Z');
      expect(exception.summary, 'Existing exception');
      expect(candidate, contains('X-SERIES-KEEP:opaque'));
    },
  );

  test(
    'one-occurrence delete adds a cancelled exception, not a DELETE',
    () async {
      const href = '${_collectionHref}cancel-occurrence.ics';
      final baseline = _recurringEventResource();
      await _commitObjects(objectRepository, [
        _prepared(href: href, etag: '"series-etag"', body: baseline),
      ]);
      final occurrence = (await database.select(database.calendarEvents).get())
          .singleWhere(
            (event) => event.occurrenceKey!.contains('2026-08-10T09:00:00'),
          );

      await calendarRepository.deleteLocalEvent(
        occurrence.id,
        recurringScope: RecurringEventMutationScope.singleOccurrence,
      );

      final operation = await database.select(database.pendingOps).getSingle();
      expect(operation.operationType, 'dav.update');
      final patch = DavMutationPatch.fromJsonString(
        operation.mutationPatchJson!,
      );
      final candidate = patch.applyTo(baseline, nowUtc: _now);
      final cancelled = IcalSemanticDocument.parse(candidate).components
          .singleWhere(
            (component) =>
                component.recurrenceId?.rawValue == '20260810T090000Z',
          );
      expect(cancelled.status, 'CANCELLED');
      expect(candidate, contains('SUMMARY:Existing exception'));
      final projected = (await database.select(database.calendarEvents).get())
          .singleWhere(
            (event) => event.occurrenceKey!.contains('2026-08-10T09:00:00'),
          );
      expect(projected.isCancelled, isTrue);
    },
  );

  test('this-and-following DAV delete cancels the projected range', () async {
    const href = '${_collectionHref}range-delete.ics';
    final baseline = _recurringEventResource();
    await _commitObjects(objectRepository, [
      _prepared(href: href, etag: '"series-etag"', body: baseline),
    ]);
    final occurrence = (await database.select(database.calendarEvents).get())
        .singleWhere((event) => event.recurrenceIdKey != null);

    await calendarRepository.deleteLocalEvent(
      occurrence.id,
      recurringScope: RecurringEventMutationScope.thisAndFuture,
    );

    final operation = await database.select(database.pendingOps).getSingle();
    expect(operation.operationType, 'dav.update');
    final candidate = DavMutationPatch.fromJsonString(
      operation.mutationPatchJson!,
    ).applyTo(baseline, nowUtc: _now);
    final exception = IcalSemanticDocument.parse(candidate).components
        .singleWhere((component) => component.recurrenceId != null);
    expect(exception.status, 'CANCELLED');
    expect(exception.recurrenceRange, 'THISANDFUTURE');

    final projected = await database.select(database.calendarEvents).get();
    expect(
      projected
          .where(
            (event) =>
                event.occurrenceKey!.contains('2026-08-09T09:00:00') ||
                event.occurrenceKey!.contains('2026-08-10T09:00:00'),
          )
          .every((event) => event.isCancelled),
      isTrue,
    );
  });

  test(
    'event delete removes only VEVENT when an unknown sibling is present',
    () async {
      const href = '${_collectionHref}mixed-event.ics';
      final baseline = _eventWithUnknownSibling();
      await _commitObjects(objectRepository, [
        _prepared(href: href, etag: '"mixed-event"', body: baseline),
      ]);
      final event = await database.select(database.calendarEvents).getSingle();

      await calendarRepository.deleteLocalEvent(event.id);

      final operation = await database.select(database.pendingOps).getSingle();
      expect(operation.operationType, 'dav.update');
      final candidate = DavMutationPatch.fromJsonString(
        operation.mutationPatchJson!,
      ).applyTo(baseline, nowUtc: _now);
      expect(candidate, isNot(contains('BEGIN:VEVENT')));
      expect(candidate, contains('BEGIN:X-BUSYMAX-OPAQUE'));
      expect(candidate, contains('X-KEEP:untouched'));
      expect(IcalSemanticDocument.parse(candidate).components, isEmpty);
      expect(await database.select(database.calendarEvents).get(), isEmpty);
    },
  );

  test(
    'task create can be completed, reopened, and cancelled while unsent',
    () async {
      await tasksRepository.createTask(
        _taskListId,
        const TaskCreateInput(
          title: 'Local task',
          fields: {
            'title': 'Local task',
            'microsoftDueDateTime': {
              'dateTime': '2026-08-09T09:30:00',
              'timeZone': 'America/Vancouver',
            },
            'microsoftDueTimeZone': 'America/Vancouver',
            'categories': ['Work'],
          },
        ),
      );

      var task = await database.select(database.tasks).getSingle();
      var operation = await database.select(database.pendingOps).getSingle();
      expect(task.id, startsWith('dav-local-task-'));
      expect(task.davCollectionId, _collectionId);
      expect(task.davObjectId, isNull);
      final expectedSortOrder = _now
          .difference(DateTime.utc(2001, 1, 1))
          .inSeconds;
      expect(task.sortOrder, expectedSortOrder);
      expect(task.position, '$expectedSortOrder');
      expect(operation.operationType, 'dav.create');
      expect(operation.taskId, task.id);
      expect(_createRaw(operation), contains('BEGIN:VTODO'));
      expect(_createRaw(operation), contains('DUE;TZID=America/Vancouver'));

      await tasksRepository.patchTask(
        _taskListId,
        task.id,
        const TaskPatchInput({'status': 'completed'}),
      );
      task = await database.select(database.tasks).getSingle();
      operation = await database.select(database.pendingOps).getSingle();
      expect(task.status, 'completed');
      expect(task.providerStatus, 'COMPLETED');
      expect(task.percentComplete, 100);
      expect(task.completedUtc, _now.toIso8601String());
      expect(_createRaw(operation), contains('STATUS:COMPLETED'));
      expect(_createRaw(operation), contains('PERCENT-COMPLETE:100'));
      expect(_createRaw(operation), contains('COMPLETED:20260808T120000Z'));

      await tasksRepository.patchTask(
        _taskListId,
        task.id,
        const TaskPatchInput({'status': 'needsAction'}),
      );
      task = await database.select(database.tasks).getSingle();
      operation = await database.select(database.pendingOps).getSingle();
      expect(task.completedUtc, isNull);
      expect(task.percentComplete, 99);
      expect(_createRaw(operation), contains('STATUS:NEEDS-ACTION'));
      expect(_createRaw(operation), contains('PERCENT-COMPLETE:99'));
      expect(_createRaw(operation), isNot(contains('COMPLETED:')));

      await tasksRepository.deleteTask(_taskListId, task.id);
      expect(await database.select(database.tasks).get(), isEmpty);
      expect(await database.select(database.pendingOps).get(), isEmpty);
    },
  );

  test('task create rolls back when due precedes start', () async {
    await expectLater(
      tasksRepository.createTask(
        _taskListId,
        const TaskCreateInput(
          title: 'Invalid range',
          fields: {
            'title': 'Invalid range',
            'microsoftDueDateTime': {
              'dateTime': '2026-08-09',
              'timeZone': 'America/Vancouver',
            },
            'microsoftDueTimeZone': 'America/Vancouver',
            'microsoftStartDateTime': {
              'dateTime': '2026-08-10',
              'timeZone': 'America/Vancouver',
            },
            'microsoftStartTimeZone': 'America/Vancouver',
          },
        ),
      ),
      throwsA(
        isA<DavException>().having(
          (error) => error.code,
          'code',
          'DavTaskDueBeforeStart',
        ),
      ),
    );

    expect(await database.select(database.tasks).get(), isEmpty);
    expect(await database.select(database.pendingOps).get(), isEmpty);
  });

  test('DAV task creation writes GEO natively without a supplement', () async {
    final point = GeographicPoint(latitude: 0, longitude: -123.12);

    await tasksRepository.createTask(
      _taskListId,
      TaskCreateInput(
        title: 'Located task',
        fields: const {'title': 'Located task', 'location': 'Head office'},
        locationChange: LocationChange.replace(
          LocationResult(
            label: 'Long resolved label',
            point: point,
            source: 'ical',
          ),
        ),
      ),
    );

    final task = await database.select(database.tasks).getSingle();
    final operation = await database.select(database.pendingOps).getSingle();
    expect(task.taskLocation, 'Head office');
    expect(task.locationLatitude, point.latitude);
    expect(task.locationLongitude, point.longitude);
    expect(_createRaw(operation), contains('LOCATION:Head office'));
    expect(_createRaw(operation), contains('GEO:0.0;-123.12'));
    expect(await database.select(database.locationResolutions).get(), isEmpty);
  });

  test('rejected local task create can be corrected and requeued', () async {
    await tasksRepository.createTask(
      _taskListId,
      const TaskCreateInput(
        title: 'Rejected task',
        fields: {
          'title': 'Rejected task',
          'microsoftDueDateTime': {
            'dateTime': '2026-08-10',
            'timeZone': 'America/Vancouver',
          },
          'microsoftDueTimeZone': 'America/Vancouver',
          'microsoftStartDateTime': {
            'dateTime': '2026-08-09',
            'timeZone': 'America/Vancouver',
          },
          'microsoftStartTimeZone': 'America/Vancouver',
        },
      ),
    );
    await database
        .update(database.pendingOps)
        .write(
          const PendingOpsCompanion(
            state: Value('failed'),
            retryClassification: Value('permanent'),
            nextAttemptAtUtc: Value('9999-12-31T23:59:59.999Z'),
            lastErrorCode: Value('DavMalformedResource'),
            lastErrorMessage: Value(
              'The DAV server could not update the object.',
            ),
          ),
        );
    final localTask = await database.select(database.tasks).getSingle();

    await tasksRepository.patchTask(
      _taskListId,
      localTask.id,
      const TaskPatchInput({'title': 'Corrected task'}),
    );

    final operation = await database.select(database.pendingOps).getSingle();
    expect(operation.state, 'pending');
    expect(operation.lastErrorCode, isNull);
    expect(_createRaw(operation), contains('SUMMARY:Corrected task'));
    expect(
      (await database.select(database.tasks).getSingle()).title,
      'Corrected task',
    );
  });

  test('confirmed task updates preserve extensions and exact ETag', () async {
    const href = '${_collectionHref}confirmed-task.ics';
    final baseline = _taskResource(
      uid: 'confirmed-task@example.test',
      summary: 'Server task',
      extra: const ['X-UNKNOWN-TASK;P="q,r":retain-me'],
    );
    await _commitObjects(objectRepository, [
      _prepared(href: href, etag: '"task-etag"', body: baseline),
    ]);
    var task = await database.select(database.tasks).getSingle();

    await tasksRepository.patchTask(
      _taskListId,
      task.id,
      const TaskPatchInput({'title': 'Local task', 'status': 'completed'}),
    );

    var operation = await database.select(database.pendingOps).getSingle();
    expect(operation.operationType, 'dav.update');
    expect(operation.baselineEtag, '"task-etag"');
    expect(operation.baselineRawIcs, baseline);
    var patch = DavMutationPatch.fromJsonString(operation.mutationPatchJson!);
    var candidate = patch.applyTo(operation.baselineRawIcs!, nowUtc: _later);
    expect(candidate, contains('SUMMARY:Local task'));
    expect(candidate, contains('COMPLETED:20260808T120000Z'));
    expect(candidate, contains('X-UNKNOWN-TASK;P="q,r":retain-me'));

    task = await database.select(database.tasks).getSingle();
    await tasksRepository.patchTask(
      _taskListId,
      task.id,
      const TaskPatchInput({'status': 'needsAction'}),
    );
    operation = await database.select(database.pendingOps).getSingle();
    patch = DavMutationPatch.fromJsonString(operation.mutationPatchJson!);
    candidate = patch.applyTo(operation.baselineRawIcs!, nowUtc: _later);
    expect(candidate, contains('SUMMARY:Local task'));
    expect(candidate, contains('STATUS:NEEDS-ACTION'));
    expect(candidate, isNot(contains('COMPLETED:')));
    expect(candidate, contains('X-UNKNOWN-TASK;P="q,r":retain-me'));

    task = await database.select(database.tasks).getSingle();
    await tasksRepository.deleteTask(_taskListId, task.id);
    operation = await database.select(database.pendingOps).getSingle();
    expect(operation.operationType, 'dav.delete');
    expect(operation.baselineEtag, '"task-etag"');
    expect(operation.baselineRawIcs, baseline);
  });

  test(
    'task delete removes only VTODO when an unknown sibling is present',
    () async {
      const href = '${_collectionHref}mixed-task.ics';
      final baseline = _taskWithUnknownSibling();
      await _commitObjects(objectRepository, [
        _prepared(href: href, etag: '"mixed-task"', body: baseline),
      ]);
      final task = await database.select(database.tasks).getSingle();

      await tasksRepository.deleteTask(_taskListId, task.id);

      final operation = await database.select(database.pendingOps).getSingle();
      expect(operation.operationType, 'dav.update');
      final candidate = DavMutationPatch.fromJsonString(
        operation.mutationPatchJson!,
      ).applyTo(baseline, nowUtc: _now);
      expect(candidate, isNot(contains('BEGIN:VTODO')));
      expect(candidate, contains('BEGIN:X-BUSYMAX-OPAQUE'));
      expect(candidate, contains('X-KEEP:untouched'));
      expect(IcalSemanticDocument.parse(candidate).components, isEmpty);
      expect(await database.select(database.tasks).get(), isEmpty);
    },
  );

  test('a projected start-only DAV task keeps its timed recurrence reference without inventing DUE', () async {
    await _commitObjects(objectRepository, [
      _prepared(
        href: '${_collectionHref}start-only.ics',
        etag: '"start-only"',
        body: _taskResource(
          uid: 'start-only',
          summary: 'Start only',
          extra: const [
            'DTSTART:20260808T093000Z',
            'DURATION:PT2H',
            'RRULE:FREQ=DAILY;UNTIL=20260812T093000Z',
          ],
        ),
      ),
    ]);
    final row = await database.select(database.tasks).getSingle();
    expect(
      row.dueUtc,
      isNotNull,
    ); // Scheduling projection retains its start fallback.
    final entity = TaskEntity.fromRow(row);
    final draft = TaskDetailsDraft.fromTask(entity, 'UTC');
    expect(draft.dueDate, isNull);
    expect(draft.microsoftDueTime, isNull);
    expect(draft.microsoftStartDate, '2026-08-08');
    final reference = taskDraftRecurrenceReference(
      draft,
      localTimeZone: 'UTC',
    )!;
    expect(reference.dateTime, DateTime(2026, 8, 8, 9, 30));
    expect(reference.allDay, isFalse);
    expect(reference.timeZone, 'UTC');
    expect(
      draft.toPatch(
        entity,
        nextcloudTaskCollectionCapabilities,
        localTimeZone: 'UTC',
      ),
      isEmpty,
    );
    expect(
      draft
          .copyWith(title: 'Renamed')
          .toPatch(
            entity,
            nextcloudTaskCollectionCapabilities,
            localTimeZone: 'UTC',
          ),
      {'title': 'Renamed'},
    );
    expect(await database.select(database.pendingOps).get(), isEmpty);
  });

  for (final sameField in [true, false]) {
    test(
      'DAV editor saves its observed draft baseline after remote edit (same field $sameField)',
      () async {
        final baseline = _taskResource(
          uid: 'draft-baseline',
          summary: 'A',
          extra: const ['DESCRIPTION:N', 'X-KEEP:opaque'],
        );
        const href = '${_collectionHref}draft-baseline.ics';
        await _commitObjects(objectRepository, [
          _prepared(href: href, etag: '"observed"', body: baseline),
        ]);
        final observed = TaskEntity.fromRow(
          await database.select(database.tasks).getSingle(),
        );
        final draft = TaskDetailsDraft.fromTask(
          observed,
          'UTC',
        ).copyWith(title: 'C');
        final remote = sameField
            ? baseline.replaceFirst('SUMMARY:A', 'SUMMARY:B')
            : baseline.replaceFirst('DESCRIPTION:N', 'DESCRIPTION:R');
        await _commitObjects(objectRepository, [
          _prepared(href: href, etag: '"remote"', body: remote),
        ]);
        final latest = TaskEntity.fromRow(
          await database.select(database.tasks).getSingle(),
        );
        final input = TaskPatchInput(
          draft.toPatch(
            latest,
            nextcloudTaskCollectionCapabilities,
            localTimeZone: 'UTC',
          ),
          observedTask: draft.observedTask,
        );
        expect(input.fields, {'title': 'C'});
        if (sameField) {
          await expectLater(
            tasksRepository.patchTask(_taskListId, observed.id, input),
            throwsA(isA<TaskDraftConflictException>()),
          );
          expect(
            (await database.select(database.tasks).getSingle()).title,
            'B',
          );
          expect(await database.select(database.pendingOps).get(), isEmpty);
        } else {
          await tasksRepository.patchTask(_taskListId, observed.id, input);
          final operation = await database
              .select(database.pendingOps)
              .getSingle();
          final candidate = DavMutationPatch.fromJsonString(
            operation.mutationPatchJson!,
          ).applyTo(operation.baselineRawIcs!, nowUtc: _now);
          expect(operation.baselineEtag, '"remote"');
          expect(candidate, contains('SUMMARY:C'));
          expect(candidate, contains('DESCRIPTION:R'));
          final local = await database.select(database.tasks).getSingle();
          expect(local.title, 'C');
          expect(local.notes, 'R');
          expect(local.localDirty, isTrue);
        }
        expect(draft.title, 'C');
        expect(draft.observedTask?.title, 'A');
        expect(
          (await database.select(database.davObjects).getSingle()).rawIcsBody,
          remote,
        );
      },
    );
  }

  test('checkbox completion and reopening preserve the percentage hierarchy lifecycle', () async {
    await _commitObjects(objectRepository, [
      _prepared(
        href: '${_collectionHref}checkbox-parent.ics',
        etag: '"parent"',
        body: _taskResource(uid: 'checkbox-parent', summary: 'Parent'),
      ),
      _prepared(
        href: '${_collectionHref}checkbox-child.ics',
        etag: '"child"',
        body: _taskResource(
          uid: 'checkbox-child',
          summary: 'Child',
          extra: const ['RELATED-TO:checkbox-parent'],
        ),
      ),
      _prepared(
        href: '${_collectionHref}checkbox-grandchild.ics',
        etag: '"grandchild"',
        body: _taskResource(
          uid: 'checkbox-grandchild',
          summary: 'Grandchild',
          extra: const ['RELATED-TO:checkbox-child'],
        ),
      ),
    ]);
    final remote = _StatefulTaskTreeRemote(
      await database.select(database.davObjects).get(),
    );
    final rows = await database.select(database.tasks).get();
    final parent = rows.singleWhere((row) => row.icalUid == 'checkbox-parent');
    final child = rows.singleWhere((row) => row.icalUid == 'checkbox-child');

    // An explicit status change keeps the pinned 0.18.1 old-state behavior.
    await tasksRepository.patchTask(
      _taskListId,
      parent.id,
      const TaskPatchInput({'taskStatus': 'COMPLETED'}),
    );
    expect(
      (await database.select(database.tasks).get())
          .singleWhere((row) => row.id == child.id)
          .status,
      'needsAction',
    );
    // A checkbox reopening must not cancel its still-open child.
    await tasksRepository.patchTask(
      _taskListId,
      parent.id,
      TaskPatchInput.completion(false),
    );
    expect(
      (await database.select(database.tasks).get()).every(
        (row) => row.status == 'needsAction',
      ),
      isTrue,
    );
    await tasksRepository.patchTask(
      _taskListId,
      parent.id,
      TaskPatchInput({
        ...TaskPatchInput.completion(true).fields,
        'title': 'Edited parent',
      }, completionIntent: true),
    );
    expect(
      (await database.select(database.tasks).get())
          .singleWhere((row) => row.id == parent.id)
          .title,
      'Edited parent',
    );
    expect(
      (await database.select(database.tasks).get()).every(
        (row) => row.status == 'completed' && row.percentComplete == 100,
      ),
      isTrue,
    );
    await tasksRepository.patchTask(
      _taskListId,
      child.id,
      TaskPatchInput.completion(false),
    );
    final reopened = await database.select(database.tasks).get();
    expect(
      reopened.singleWhere((row) => row.id == parent.id).status,
      'needsAction',
    );
    expect(
      reopened.singleWhere((row) => row.id == child.id).status,
      'needsAction',
    );
    expect(
      reopened
          .singleWhere((row) => row.icalUid == 'checkbox-grandchild')
          .status,
      'completed',
    );
    await tasksRepository.patchTask(
      _taskListId,
      parent.id,
      const TaskPatchInput({'taskStatus': 'CANCELLED'}),
    );
    final cancelled = await database.select(database.tasks).get();
    expect(
      cancelled.singleWhere((row) => row.id == parent.id).status,
      'cancelled',
    );
    expect(
      cancelled.singleWhere((row) => row.id == child.id).status,
      'cancelled',
    );
    expect(
      cancelled
          .singleWhere((row) => row.icalUid == 'checkbox-grandchild')
          .status,
      'completed',
    );
    expect((await replayTree(remote)).appliedCount, 3);
    final providerTasks = remote.resources.values
        .map((value) => IcalSemanticDocument.parse(value.raw).components.single)
        .toList();
    expect(
      providerTasks
          .singleWhere((component) => component.uid == 'checkbox-parent')
          .summary,
      'Edited parent',
    );
    expect(
      providerTasks
          .singleWhere((component) => component.uid == 'checkbox-child')
          .status,
      'CANCELLED',
    );
    expect(
      providerTasks
          .singleWhere((component) => component.uid == 'checkbox-grandchild')
          .status,
      'COMPLETED',
    );
    expect(await database.select(database.pendingOps).get(), isEmpty);
  });

  test('parent checkbox advances a recurring descendant only once and preserves its history', () async {
    await _commitObjects(objectRepository, [
      _prepared(
        href: '${_collectionHref}history-parent.ics',
        etag: '"parent"',
        body: _taskResource(uid: 'history-parent', summary: 'Parent'),
      ),
      _prepared(
        href: '${_collectionHref}history-child.ics',
        etag: '"child"',
        body: _taskHistoryResource(2),
      ),
      _prepared(
        href: '${_collectionHref}history-grandchild.ics',
        etag: '"grandchild"',
        body: _taskResource(
          uid: 'history-grandchild',
          summary: 'Grandchild',
          extra: const ['RELATED-TO:history-child'],
        ),
      ),
    ]);
    final remote = _StatefulTaskTreeRemote(
      await database.select(database.davObjects).get(),
    );
    final parent = (await database.select(database.tasks).get()).singleWhere(
      (row) => row.icalUid == 'history-parent',
    );
    await tasksRepository.patchTask(
      _taskListId,
      parent.id,
      TaskPatchInput.completion(true),
    );
    final operations = await database.select(database.pendingOps).get();
    expect(operations, hasLength(3));
    final childOperation = operations.singleWhere(
      (operation) =>
          operation.davMemberHref == '${_collectionHref}history-child.ics',
    );
    final candidate = DavMutationPatch.fromJsonString(
      childOperation.mutationPatchJson!,
    ).applyTo(childOperation.baselineRawIcs!, nowUtc: _now);
    final components = IcalSemanticDocument.parse(candidate).components;
    final master = components.singleWhere(
      (component) => component.recurrenceIdKey == null,
    );
    expect(master.recurrenceRules, ['FREQ=DAILY;COUNT=2']);
    expect(master.due?.localValue.day, 10);
    expect(
      components.where((component) => component.recurrenceIdKey != null),
      hasLength(3),
    );
    expect(
      components
          .where((component) => component.recurrenceIdKey != null)
          .every((component) => component.status == 'COMPLETED'),
      isTrue,
    );
    expect(candidate, contains('X-HISTORY-KEEP:opaque'));
    final tasks = await database.select(database.tasks).get();
    expect(
      tasks.singleWhere((row) => row.icalUid == 'history-grandchild').status,
      'completed',
    );
    expect(
      tasks
          .singleWhere(
            (row) =>
                row.icalUid == 'history-child' && row.recurrenceIdKey == null,
          )
          .status,
      'needsAction',
    );
    expect((await replayTree(remote)).appliedCount, 3);
    expect(remote.mutations, hasLength(3));
    final providerResource = IcalSemanticDocument.parse(
      remote.resources['${_collectionHref}history-child.ics']!.raw,
    );
    expect(providerResource.components, hasLength(4));
    expect(
      providerResource.components
          .singleWhere((component) => component.recurrenceIdKey == null)
          .recurrenceRules,
      ['FREQ=DAILY;COUNT=2'],
    );
    expect(await database.select(database.pendingOps).get(), isEmpty);
  });

  for (final selectedUid in ['history-parent', 'history-grandchild']) {
    test(
      'actionable hierarchy resolves masters with detached history ($selectedUid)',
      () async {
        await _commitObjects(objectRepository, [
          _prepared(
            href: '${_collectionHref}history-parent.ics',
            etag: '"parent"',
            body: _taskResource(uid: 'history-parent', summary: 'Parent'),
          ),
          _prepared(
            href: '${_collectionHref}history-child.ics',
            etag: '"child"',
            body: _taskHistoryResource(3)
                .replaceFirst('SUMMARY:Child', 'SUMMARY:Zulu master'),
          ),
          _prepared(
            href: '${_collectionHref}history-grandchild.ics',
            etag: '"grandchild"',
            body: _taskResource(
              uid: 'history-grandchild',
              summary: 'Grandchild',
              extra: const ['RELATED-TO:history-child'],
            ),
          ),
        ]);
        final rows = await database.select(database.tasks).get();
        final childMaster = rows.singleWhere(
          (row) =>
              row.icalUid == 'history-child' && row.recurrenceIdKey == null,
        );
        final selected = rows.singleWhere((row) => row.icalUid == selectedUid);
        final hierarchy = await tasksRepository
            .watchTaskHierarchy(_taskListId, selected.id)
            .first;
        if (selectedUid == 'history-parent') {
          expect(hierarchy.subtasks.map((task) => task.id), [childMaster.id]);
          expect(hierarchy.subtasks.single.hasChildren, isTrue);
          expect(hierarchy.subtasks.single.task!.recurrenceIdKey, isNull);
        } else {
          expect(hierarchy.parent!.id, childMaster.id);
          expect(hierarchy.parent!.recurrenceIdKey, isNull);
          expect(hierarchy.parent!.title, 'Zulu master');
        }
        // The actionable hierarchy is master-only; the persisted history and
        // the ordinary All projection continue to expose its preserved rows.
        expect(rows.where((row) => row.recurrenceIdKey != null), hasLength(3));
        final allRows = await database.tasksDao
            .watchTaskTree(_accountId, _taskListId)
            .first;
        expect(
          allRows.where((row) => row.recurrenceIdKey != null),
          hasLength(3),
        );
        expect(await database.select(database.pendingOps).get(), isEmpty);
      },
    );
  }

  test(
    'R03 same-href UID replacement cannot inherit DAV move identity',
    () async {
      await _seedDestinationTaskList(database);
      await _commitObjects(objectRepository, [
        _prepared(
          href: '${_collectionHref}replaced.ics',
          etag: '"original"',
          body: _taskResource(
            uid: 'original-moved-task',
            summary: 'Original task',
          ),
        ),
      ]);
      final original = await database.select(database.tasks).getSingle();
      final remote = _StatefulTaskTreeRemote(
        await database.select(database.davObjects).get(),
      );
      await tasksRepository.moveTask(
        TaskMoveInput(
          sourceTaskListId: _taskListId,
          taskId: original.id,
          destinationTaskListId: _destinationTaskListId,
        ),
      );
      expect((await replayTree(remote)).appliedCount, 1);
      final acknowledged = await database.select(database.tasks).getSingle();
      expect(
        TaskEntity.fromRow(acknowledged).matchesIdentity(original.id),
        isTrue,
      );
      expect(_previousTaskLists(acknowledged), {_taskListId});
      final href = remote.resources.keys.single;
      remote.resources[href] = (
        raw: _taskResource(
          uid: 'unrelated-replacement',
          summary: 'Replacement task',
        ),
        etag: '"replacement"',
      );
      await _commitObjects(objectRepository, [
        _prepared(
          href: href,
          etag: remote.resources[href]!.etag,
          body: remote.resources[href]!.raw,
        ),
      ], collectionId: _destinationCollectionId);
      final replacement = await database.select(database.tasks).getSingle();
      expect(replacement.icalUid, 'unrelated-replacement');
      expect(replacement.title, 'Replacement task');
      expect(
        TaskEntity.fromRow(replacement).matchesIdentity(original.id),
        isFalse,
      );
      expect(_previousTaskLists(replacement), isEmpty);
      expect(await database.select(database.pendingOps).get(), isEmpty);
    },
  );

  for (final historyCount in [1, 3]) {
    for (final action in ['duplicate', 'delete', 'move']) {
      test(
        'task tree $action visits masters once with $historyCount history rows',
        () async {
          if (historyCount > 1) await usePersistentFixture();
          await _seedDestinationTaskList(database);
          await _commitObjects(objectRepository, [
            _prepared(
              href: '${_collectionHref}history-parent.ics',
              etag: '"parent"',
              body: _taskResource(uid: 'history-parent', summary: 'Parent'),
            ),
            _prepared(
              href: '${_collectionHref}history-child.ics',
              etag: '"child"',
              body: _taskHistoryResource(historyCount),
            ),
            _prepared(
              href: '${_collectionHref}history-grandchild.ics',
              etag: '"grandchild"',
              body: _taskResource(
                uid: 'history-grandchild',
                summary: 'Grandchild',
                extra: const ['RELATED-TO:history-child'],
              ),
            ),
          ]);
          if (historyCount > 1) await reopen();
          final original = await database.select(database.tasks).get();
          expect(
            original.every((row) => _previousTaskLists(row).isEmpty),
            isTrue,
          );
          final remote = _StatefulTaskTreeRemote(
            await database.select(database.davObjects).get(),
          );
          final parent = original.singleWhere(
            (row) => row.icalUid == 'history-parent',
          );
          final child = original.singleWhere(
            (row) =>
                row.icalUid == 'history-child' && row.recurrenceIdKey == null,
          );
          if (action == 'duplicate') {
            final copy = await tasksRepository.duplicateTask(
              _taskListId,
              parent.id,
            );
            final operations = await database.select(database.pendingOps).get();
            expect(operations, hasLength(3));
            final rows = await database.select(database.tasks).get();
            final copiedParent = rows.singleWhere((row) => row.id == copy);
            final copiedChild = rows.singleWhere(
              (row) => row.localCreated && row.parent == copy,
            );
            final copiedGrandchild = rows.singleWhere(
              (row) => row.localCreated && row.parent == copiedChild.id,
            );
            expect(copiedGrandchild.parentUid, copiedChild.icalUid);
            final childCreate = operations.singleWhere(
              (op) => op.taskId == copiedChild.id,
            );
            final resource = IcalSemanticDocument.parse(
              _createRaw(childCreate),
            );
            expect(resource.components, hasLength(historyCount + 1));
            expect(
              resource.components.map((component) => component.uid).toSet(),
              {copiedChild.icalUid},
            );
            expect(
              resource.components.where(
                (component) => component.recurrenceIdKey != null,
              ),
              hasLength(historyCount),
            );
            expect(
              resource.components
                  .singleWhere((component) => component.recurrenceIdKey == null)
                  .parentUid,
              copiedParent.icalUid,
            );
            expect(_createRaw(childCreate), contains('X-HISTORY-KEEP:opaque'));
            expect(_createRaw(childCreate), contains('BEGIN:VALARM'));
            expect(_createRaw(childCreate), contains('BEGIN:VTIMEZONE'));
          } else {
            if (action == 'delete') {
              await tasksRepository.deleteTask(_taskListId, parent.id);
            } else {
              await tasksRepository.moveTask(
                TaskMoveInput(
                  sourceTaskListId: _taskListId,
                  taskId: parent.id,
                  destinationTaskListId: _destinationTaskListId,
                ),
              );
            }
            final operations = await database.select(database.pendingOps).get();
            expect(operations, hasLength(3));
            final parentOperation = operations.singleWhere(
              (op) =>
                  op.davMemberHref == '${_collectionHref}history-parent.ics',
            );
            final childOperation = operations.singleWhere(
              (op) => op.davMemberHref == '${_collectionHref}history-child.ics',
            );
            final grandchildOperation = operations.singleWhere(
              (op) =>
                  op.davMemberHref ==
                  '${_collectionHref}history-grandchild.ics',
            );
            expect(childOperation.dependsOnOpId, grandchildOperation.id);
            expect(parentOperation.dependsOnOpId, childOperation.id);
            expect(
              childOperation.baselineRawIcs,
              _taskHistoryResource(historyCount),
            );
            final rows = await database.select(database.tasks).get();
            expect(rows, hasLength(original.length));
            if (action == 'delete') {
              expect(rows.every((row) => row.pendingDelete), isTrue);
            } else {
              expect(
                rows.every((row) => row.taskListId == _destinationTaskListId),
                isTrue,
              );
              expect(
                rows.singleWhere((row) => row.id == child.id).parent,
                parent.id,
              );
              expect(
                rows.where(
                  (row) =>
                      row.icalUid == 'history-child' &&
                      row.recurrenceIdKey != null,
                ),
                hasLength(historyCount),
              );
              for (final row in rows) {
                expect(_previousTaskLists(row), {_taskListId});
                expect(
                  _nativeTaskMetadata(row),
                  _nativeTaskMetadata(
                    original.singleWhere((before) => before.id == row.id),
                  ),
                  reason: 'Moving a whole resource must retain each history row’s native metadata.',
                );
              }
            }
          }
          if (historyCount > 1) await reopen();
          final result = await replayTree(remote);
          expect(result.appliedCount, 3);
          expect(result.conflictCount, 0);
          expect(await database.select(database.pendingOps).get(), isEmpty);
          expect(remote.mutations, hasLength(3));
          if (action == 'delete') {
            expect(remote.resources, isEmpty);
          } else {
            final members = remote.resources.entries
                .where(
                  (entry) => action == 'duplicate'
                      ? ![
                          '${_collectionHref}history-parent.ics',
                          '${_collectionHref}history-child.ics',
                          '${_collectionHref}history-grandchild.ics',
                        ].contains(entry.key)
                      : entry.key.startsWith(_destinationCollectionHref),
                )
                .toList();
            expect(members, hasLength(3));
            final childResource = members
                .map((entry) => IcalSemanticDocument.parse(entry.value.raw))
                .singleWhere((document) => document.components.length > 1);
            expect(childResource.components, hasLength(historyCount + 1));
            expect(
              childResource.components
                  .map((component) => component.uid)
                  .toSet(),
              hasLength(1),
            );
            if (action == 'move') {
              expect(
                remote.resources.keys.every(
                  (key) => key.startsWith(_destinationCollectionHref),
                ),
                isTrue,
              );
              Future<void> expectRetainedMove(String phase) async {
                final moved = await database.select(database.tasks).get();
                expect(moved, hasLength(original.length));
                for (final row in moved) {
                  final before = original.singleWhere(
                    (before) =>
                        before.icalUid == row.icalUid &&
                        before.recurrenceIdKey == row.recurrenceIdKey,
                  );
                  expect(row.taskListId, _destinationTaskListId);
                  expect(
                    TaskEntity.fromRow(row).matchesIdentity(before.id),
                    isTrue,
                    reason:
                        '$phase retains the exact original identity of ${row.icalUid}/${row.recurrenceIdKey}.',
                  );
                  expect(_previousTaskLists(row), {_taskListId}, reason: phase);
                  expect(
                    _nativeTaskMetadata(row),
                    _nativeTaskMetadata(before),
                    reason:
                        '$phase retains each component’s own native metadata.',
                  );
                }
              }

              await expectRetainedMove('provider MOVE acknowledgment');
              await _commitObjects(objectRepository, [
                for (final member in remote.resources.entries)
                  _prepared(
                    href: member.key,
                    etag: member.value.etag,
                    body: member.value.raw,
                  ),
              ], collectionId: _destinationCollectionId);
              await expectRetainedMove('provider collection refresh');
              if (historyCount > 1) {
                await reopen();
                await expectRetainedMove('restart after refresh');
              }
            }
          }
        },
      );
    }
  }

  for (final action in ['duplicate', 'delete', 'move']) {
    test(
      'provider rejection retains the pending $action tree across restart',
      () async {
        await usePersistentFixture();
        await _seedDestinationTaskList(database);
        await _commitObjects(objectRepository, [
          _prepared(
            href: '${_collectionHref}history-parent.ics',
            etag: '"parent"',
            body: _taskResource(uid: 'history-parent', summary: 'Parent'),
          ),
          _prepared(
            href: '${_collectionHref}history-child.ics',
            etag: '"child"',
            body: _taskHistoryResource(3),
          ),
          _prepared(
            href: '${_collectionHref}history-grandchild.ics',
            etag: '"grandchild"',
            body: _taskResource(
              uid: 'history-grandchild',
              summary: 'Grandchild',
              extra: const ['RELATED-TO:history-child'],
            ),
          ),
        ]);
        final remote = _StatefulTaskTreeRemote(
          await database.select(database.davObjects).get(),
        );
        final original = await database.select(database.tasks).get();
        final parent = original.singleWhere(
          (row) => row.icalUid == 'history-parent',
        );
        String rejectedId;
        if (action == 'duplicate') {
          final copy = await tasksRepository.duplicateTask(
            _taskListId,
            parent.id,
          );
          final child = (await database.select(database.tasks).get())
              .singleWhere((row) => row.localCreated && row.parent == copy);
          remote.rejectedUid = child.icalUid;
          rejectedId = (await database.select(database.pendingOps).get())
              .singleWhere((op) => op.taskId == child.id)
              .id;
        } else {
          if (action == 'delete') {
            await tasksRepository.deleteTask(_taskListId, parent.id);
          } else {
            await tasksRepository.moveTask(
              TaskMoveInput(
                sourceTaskListId: _taskListId,
                taskId: parent.id,
                destinationTaskListId: _destinationTaskListId,
              ),
            );
          }
          remote.rejectedUid = 'history-child';
          rejectedId = (await database.select(database.pendingOps).get())
              .singleWhere(
                (op) =>
                    op.davMemberHref == '${_collectionHref}history-child.ics',
              )
              .id;
        }
        await reopen();
        final first = await replayTree(remote);
        expect(first.appliedCount, 1);
        expect(remote.mutations, hasLength(1));
        final pending = await database.select(database.pendingOps).get();
        expect(pending, hasLength(2));
        expect(
          pending.singleWhere((op) => op.id == rejectedId).state,
          'failed',
        );
        expect(
          pending.singleWhere((op) => op.id != rejectedId).dependsOnOpId,
          rejectedId,
        );
        final retained = await database.select(database.tasks).get();
        if (action == 'move') {
          expect(
            retained.every(
              (row) => _previousTaskLists(row).contains(_taskListId),
            ),
            isTrue,
          );
        }
        await reopen();
        expect(await database.select(database.tasks).get(), retained);
        expect((await replayTree(remote)).appliedCount, 0);
        expect(remote.mutations, hasLength(1));
        remote.rejectedUid = null;
        await DavPendingOperationQueue(
          database: database,
          nowUtc: () => _now,
        ).retryBlockedOperation(accountId: _accountId, operationId: rejectedId);
        expect((await replayTree(remote)).appliedCount, 2);
        expect(remote.mutations, hasLength(3));
        expect(await database.select(database.pendingOps).get(), isEmpty);
        if (action == 'move') {
          expect(
            (await database.select(database.tasks).get()).every(
              (row) => _previousTaskLists(row).contains(_taskListId),
            ),
            isTrue,
          );
        }
        if (action == 'delete') {
          expect(remote.resources, isEmpty);
        } else {
          expect(
            remote.resources.values.where(
              (value) =>
                  IcalSemanticDocument.parse(value.raw).components.length == 4,
            ),
            hasLength(action == 'duplicate' ? 2 : 1),
          );
        }
      },
    );

    test(
      'rejected child leaves task tree $action completely recoverable',
      () async {
        await _seedDestinationTaskList(database);
        await _seedScheduling(database, 'alex@example.test');
        final sharedCollection = action == 'move'
            ? _destinationCollectionId
            : _collectionId;
        await (database.update(
          database.davCollections,
        )..where((row) => row.id.equals(sharedCollection))).write(
          const DavCollectionsCompanion(
            ownerHref: Value('/remote.php/dav/principals/users/other/'),
          ),
        );
        await _commitObjects(objectRepository, [
          _prepared(
            href: '${_collectionHref}rollback-parent.ics',
            etag: '"parent"',
            body: _taskResource(uid: 'rollback-parent', summary: 'Parent'),
          ),
          _prepared(
            href: '${_collectionHref}rollback-first.ics',
            etag: '"first"',
            body: _taskResource(
              uid: 'rollback-first',
              summary: 'First',
              extra: const [
                'RELATED-TO:rollback-parent',
                'X-APPLE-SORT-ORDER:0',
              ],
            ),
          ),
          _prepared(
            href: '${_collectionHref}rollback-rejected.ics',
            etag: '"rejected"',
            body: _taskResource(
              uid: 'rollback-rejected',
              summary: 'Rejected',
              extra: const [
                'RELATED-TO:rollback-parent',
                'X-APPLE-SORT-ORDER:1',
                'CLASS:PRIVATE',
              ],
            ),
          ),
        ]);
        final before = await database.select(database.tasks).get();
        final parent = before.singleWhere(
          (row) => row.icalUid == 'rollback-parent',
        );
        await expectLater(switch (action) {
          'duplicate' => tasksRepository.duplicateTask(_taskListId, parent.id),
          'delete' => tasksRepository.deleteTask(_taskListId, parent.id),
          _ => tasksRepository.moveTask(
            TaskMoveInput(
              sourceTaskListId: _taskListId,
              taskId: parent.id,
              destinationTaskListId: _destinationTaskListId,
            ),
          ),
        }, throwsA(isA<UnsupportedError>()));
        expect(await database.select(database.tasks).get(), before);
        expect(before.every((row) => _previousTaskLists(row).isEmpty), isTrue);
        expect(await database.select(database.pendingOps).get(), isEmpty);
      },
    );
  }

  test('task timing edits retain relative alarm anchors or replace duration with due', () async {
    final baseline = _taskResource(
      uid: 'duration-task',
      summary: 'Duration task',
      extra: const [
        'DTSTART:20260808T090000Z',
        'DURATION:PT2H',
        'X-KEEP:opaque',
        'BEGIN:VALARM',
        'ACTION:DISPLAY',
        'TRIGGER:-PT15M',
        'DESCRIPTION:Reminder',
        'END:VALARM',
      ],
    );
    await _commitObjects(objectRepository, [
      _prepared(
        href: '${_collectionHref}duration.ics',
        etag: '"duration"',
        body: baseline,
      ),
    ]);
    final task = await database.select(database.tasks).getSingle();
    await expectLater(
      tasksRepository.patchTask(
        _taskListId,
        task.id,
        const TaskPatchInput({'microsoftStartDateTime': null}),
      ),
      throwsA(
        isA<DavException>().having(
          (error) => error.code,
          'code',
          'DavTaskReminderRequiresAnchor',
        ),
      ),
    );
    expect(await database.select(database.tasks).getSingle(), task);
    expect(await database.select(database.pendingOps).get(), isEmpty);
    expect(
      (await database.select(database.davObjects).getSingle()).rawIcsBody,
      baseline,
    );
    await tasksRepository.patchTask(
      _taskListId,
      task.id,
      const TaskPatchInput({'title': 'Renamed'}),
    );
    var pending = await database.select(database.pendingOps).getSingle();
    var candidate = DavMutationPatch.fromJsonString(pending.mutationPatchJson!)
        .applyTo(pending.baselineRawIcs!, nowUtc: _now);
    expect(candidate, contains('DURATION:PT2H'));
    await tasksRepository.patchTask(
      _taskListId,
      task.id,
      const TaskPatchInput({
        'microsoftDueDateTime': {
          'dateTime': '2026-08-08T12:00:00',
          'timeZone': 'UTC',
        },
        'microsoftDueTimeZone': 'UTC',
      }),
    );
    pending = await database.select(database.pendingOps).getSingle();
    candidate = DavMutationPatch.fromJsonString(pending.mutationPatchJson!)
        .applyTo(pending.baselineRawIcs!, nowUtc: _now);
    expect(candidate, isNot(contains('DURATION:')));
    final component = IcalSemanticDocument.parse(candidate).components.single;
    expect(component.start?.rawValue, '20260808T090000Z');
    expect(component.due?.rawValue, '20260808T120000Z');
    expect(candidate, contains('UID:duration-task'));
    expect(candidate, contains('X-KEEP:opaque'));
    expect(candidate, contains('BEGIN:VALARM'));
  });

  test('task hierarchy resolves IDs and prevents cycles', () async {
    const parentHref = '${_collectionHref}parent.ics';
    const childHref = '${_collectionHref}child.ics';
    await _commitObjects(objectRepository, [
      _prepared(
        href: parentHref,
        etag: '"parent"',
        body: _taskResource(uid: 'parent@example.test', summary: 'Parent'),
      ),
      _prepared(
        href: childHref,
        etag: '"child"',
        body: _taskResource(
          uid: 'child@example.test',
          summary: 'Child',
          extra: const ['RELATED-TO;RELTYPE=PARENT:parent@example.test'],
        ),
      ),
    ]);
    final rows = await database.select(database.tasks).get();
    final parent = rows.singleWhere(
      (task) => task.icalUid == 'parent@example.test',
    );
    var child = rows.singleWhere(
      (task) => task.icalUid == 'child@example.test',
    );
    expect(child.parentUid, parent.icalUid);
    expect(child.parent, parent.id);

    await expectLater(
      tasksRepository.moveTask(
        TaskMoveInput(
          sourceTaskListId: _taskListId,
          taskId: parent.id,
          parentTaskId: child.id,
        ),
      ),
      throwsA(isA<ArgumentError>()),
    );

    await tasksRepository.moveTask(
      TaskMoveInput(sourceTaskListId: _taskListId, taskId: child.id),
    );
    child =
        await (database.select(database.tasks)..where(
              (row) =>
                  row.accountId.equals(_accountId) & row.id.equals(child.id),
            ))
            .getSingle();
    expect(child.parent, isNull);
    expect(child.parentUid, isNull);
    final operations = await database.select(database.pendingOps).get();
    expect(operations, hasLength(2));
    final childOperation = operations.singleWhere(
      (operation) => operation.davMemberHref == childHref,
    );
    final childPatch = DavMutationPatch.fromJsonString(
      childOperation.mutationPatchJson!,
    );
    final childCandidate = childPatch.applyTo(
      childOperation.baselineRawIcs!,
      nowUtc: _now,
    );
    expect(childCandidate, isNot(contains('RELATED-TO;RELTYPE=PARENT')));
    expect(childCandidate, contains('X-APPLE-SORT-ORDER:0'));
    final parentOperation = operations.singleWhere(
      (operation) => operation.davMemberHref == parentHref,
    );
    final parentCandidate = DavMutationPatch.fromJsonString(
      parentOperation.mutationPatchJson!,
    ).applyTo(parentOperation.baselineRawIcs!, nowUtc: _now);
    expect(parentCandidate, contains('X-APPLE-SORT-ORDER:1'));
  });

  test('deleting a parent queues every child before the parent', () async {
    const parentHref = '${_collectionHref}delete-parent.ics';
    const childHref = '${_collectionHref}delete-child.ics';
    await _commitObjects(objectRepository, [
      _prepared(
        href: parentHref,
        etag: '"parent"',
        body: _taskResource(
          uid: 'delete-parent@example.test',
          summary: 'Parent',
        ),
      ),
      _prepared(
        href: childHref,
        etag: '"child"',
        body: _taskResource(
          uid: 'delete-child@example.test',
          summary: 'Child',
          extra: const ['RELATED-TO;RELTYPE=PARENT:delete-parent@example.test'],
        ),
      ),
    ]);
    final parent = (await database.select(database.tasks).get()).singleWhere(
      (task) => task.icalUid == 'delete-parent@example.test',
    );

    await tasksRepository.deleteTask(_taskListId, parent.id);

    final operations = await database.select(database.pendingOps).get();
    expect(operations, hasLength(2));
    final childDelete = operations.singleWhere(
      (operation) => operation.davMemberHref == childHref,
    );
    final parentDelete = operations.singleWhere(
      (operation) => operation.davMemberHref == parentHref,
    );
    expect(childDelete.dependsOnOpId, isNull);
    expect(parentDelete.dependsOnOpId, childDelete.id);
    expect(
      (await database.select(database.tasks).get()).every(
        (task) => task.pendingDelete,
      ),
      isTrue,
    );
  });

  for (final participantsOnChild in [false, true]) {
    test(
      'generic task duplication requires explicit scheduling consent for ${participantsOnChild ? 'descendants' : 'recurrence sets'} before any queued create',
      () async {
        await usePersistentFixture();
        final participantResource = _taskHistoryResource(1).replaceAll(
          'END:VTODO',
          'ORGANIZER:mailto:organizer@example.invalid\r\nATTENDEE;PARTSTAT=NEEDS-ACTION:mailto:recipient@example.invalid\r\nX-KEEP;X-PARAM=opaque:preserve\r\nEND:VTODO',
        );
        await _commitObjects(objectRepository, [
          if (participantsOnChild)
            _prepared(
              href: '${_collectionHref}parent.ics',
              etag: '"parent"',
              body: _taskResource(uid: 'history-parent', summary: 'Parent'),
            ),
          _prepared(
            href: '${_collectionHref}attendee.ics',
            etag: '"attendee"',
            body: participantResource,
          ),
        ]);
        await database
            .update(database.accounts)
            .write(
              const AccountsCompanion(
                provider: Value('caldav'),
                credentialKind: Value('caldav_password'),
              ),
            );
        final source = (await database.select(database.tasks).get())
            .singleWhere(
              (r) =>
                  r.icalUid ==
                      (participantsOnChild
                          ? 'history-parent'
                          : 'history-child') &&
                  r.recurrenceIdKey == null,
            );
        final before = (await database.select(database.tasks).get())
            .map((r) => r.toJson())
            .toList();
        expect(
          await tasksRepository.taskDuplicationRequiresSchedulingConsent(
            _taskListId,
            source.id,
          ),
          isTrue,
        );
        for (var attempt = 0; attempt < 2; attempt++) {
          await expectLater(
            tasksRepository.duplicateTask(_taskListId, source.id),
            throwsA(
              isA<DavException>().having(
                (e) => e.code,
                'code',
                'IcalSchedulingConsentRequired',
              ),
            ),
          );
          expect(await database.select(database.pendingOps).get(), isEmpty);
          expect(
            (await database.select(database.tasks).get()).map(
              (r) => r.toJson(),
            ),
            before,
          );
          await reopen();
        }
        await tasksRepository.duplicateTask(
          _taskListId,
          source.id,
          allowScheduling: true,
        );
        final queued = await database.select(database.pendingOps).get();
        expect(queued, hasLength(participantsOnChild ? 2 : 1));
        final consent = queued.singleWhere(
          (op) => _createRaw(op).contains('ATTENDEE'),
        );
        final raw = _createRaw(consent);
        expect(raw, contains('ORGANIZER:mailto:organizer@example.invalid'));
        expect(
          raw,
          contains(
            'ATTENDEE;PARTSTAT=NEEDS-ACTION:mailto:recipient@example.invalid',
          ),
        );
        expect(raw, contains('X-KEEP;X-PARAM=opaque:preserve'));
        expect(
          IcalSemanticDocument.parse(raw).components.map((c) => c.uid).toSet(),
          hasLength(1),
        );
        expect(
          (jsonDecode(consent.requestJson) as Map)['schedulingConsent'],
          isTrue,
        );
        await reopen();
        expect(
          (await database.select(database.pendingOps).get()).map(
            (r) => (r.id, r.requestJson),
          ),
          queued.map((r) => (r.id, r.requestJson)),
        );
        final remote = _StatefulTaskTreeRemote(
          await database.select(database.davObjects).get(),
        );
        expect((await replayTree(remote)).appliedCount, queued.length);
        expect(await database.select(database.pendingOps).get(), isEmpty);
        expect(
          remote.resources.values.any(
            (r) => r.raw.contains(
              'ATTENDEE;PARTSTAT=NEEDS-ACTION:mailto:recipient@example.invalid',
            ),
          ),
          isTrue,
        );
      },
    );
  }

  test(
    'duplicate recursively preserves task data and reparents children',
    () async {
      const parentHref = '${_collectionHref}duplicate-parent.ics';
      const childHref = '${_collectionHref}duplicate-child.ics';
      await _commitObjects(objectRepository, [
        _prepared(
          href: parentHref,
          etag: '"duplicate-parent"',
          body: _taskResource(
            uid: 'duplicate-parent@example.test',
            summary: 'Duplicate parent',
            extra: const [
              'CREATED:20260801T120000Z',
              'PRIORITY:3',
              'LOCATION:Room 4',
              'URL:https://cloud.example.test/tasks/parent',
              'CATEGORIES:Work,Planning',
              'X-KEEP:opaque',
            ],
          ),
        ),
        _prepared(
          href: childHref,
          etag: '"duplicate-child"',
          body: _taskResource(
            uid: 'duplicate-child@example.test',
            summary: 'Duplicate child',
            extra: const [
              'CREATED:20260801T120100Z',
              'RELATED-TO:duplicate-parent@example.test',
            ],
          ),
        ),
      ]);
      final sourceParent = (await database.select(database.tasks).get())
          .singleWhere(
            (task) => task.icalUid == 'duplicate-parent@example.test',
          );
      final rememberedPoint = GeographicPoint(
        latitude: 49.28,
        longitude: -123.12,
      );
      await LocationResolutionRepository(database).apply(
        LocationItemIdentity(
          kind: LocationItemKind.task,
          accountId: sourceParent.accountId,
          sourceId: sourceParent.taskListId,
          itemId: sourceParent.id,
        ),
        'Room 4',
        LocationChange.replace(
          LocationResult(
            label: 'Room 4, long resolved label',
            point: rememberedPoint,
            source: 'legacy-provider',
            attribution: 'Existing provenance',
          ),
        ),
      );

      final duplicateParentId = await tasksRepository.duplicateTask(
        _taskListId,
        sourceParent.id,
      );

      final tasks = await database.select(database.tasks).get();
      expect(tasks, hasLength(4));
      final duplicateParent = tasks.singleWhere(
        (task) => task.id == duplicateParentId,
      );
      final duplicateChild = tasks.singleWhere(
        (task) => task.localCreated && task.parent == duplicateParentId,
      );
      expect(duplicateChild.parentUid, duplicateParent.icalUid);
      final expectedSortOrder = _now
          .difference(DateTime.utc(2001, 1, 1))
          .inSeconds;
      expect(duplicateParent.sortOrder, expectedSortOrder);
      expect(duplicateChild.sortOrder, expectedSortOrder);
      expect(duplicateParent.taskLocation, 'Room 4');
      expect(duplicateParent.locationLatitude, rememberedPoint.latitude);
      expect(duplicateParent.locationLongitude, rememberedPoint.longitude);

      final operations = await database.select(database.pendingOps).get();
      expect(operations, hasLength(2));
      final parentCreate = operations.singleWhere(
        (operation) => operation.taskId == duplicateParent.id,
      );
      final childCreate = operations.singleWhere(
        (operation) => operation.taskId == duplicateChild.id,
      );
      expect(parentCreate.operationType, 'dav.create');
      expect(childCreate.operationType, 'dav.create');
      expect(childCreate.dependsOnOpId, parentCreate.id);
      expect(_createRaw(parentCreate), contains('PRIORITY:3'));
      expect(_createRaw(parentCreate), contains('LOCATION:Room 4'));
      expect(_createRaw(parentCreate), contains('GEO:49.28;-123.12'));
      expect(_createRaw(parentCreate), contains('X-KEEP:opaque'));
      final supplements = await database
          .select(database.locationResolutions)
          .get();
      expect(supplements, hasLength(1));
      expect(supplements.single.itemId, sourceParent.id);
      expect(
        IcalSemanticDocument.parse(_createRaw(childCreate))
            .components
            .single
            .parentUid,
        duplicateParent.icalUid,
      );
    },
  );

  test('native task export includes the current pending overlay', () async {
    const href = '${_collectionHref}export.ics';
    final baseline = _taskResource(
      uid: 'export@example.test',
      summary: 'Original title',
      extra: const ['X-KEEP:opaque'],
    );
    await _commitObjects(objectRepository, [
      _prepared(href: href, etag: '"export"', body: baseline),
    ]);
    final task = await database.select(database.tasks).getSingle();

    expect(
      await tasksRepository.nativeTaskExport(_taskListId, task.id),
      baseline,
    );

    await tasksRepository.patchTask(
      _taskListId,
      task.id,
      const TaskPatchInput({'title': 'Pending title'}),
    );
    final exported = await tasksRepository.nativeTaskExport(
      _taskListId,
      task.id,
    );
    expect(exported, contains('SUMMARY:Pending title'));
    expect(exported, contains('X-KEEP:opaque'));
  });

  test('cross-list move queues a child-first DAV subtree move', () async {
    await _seedDestinationTaskList(database);
    const parentHref = '${_collectionHref}move-parent.ics';
    const childHref = '${_collectionHref}move-child.ics';
    await _commitObjects(objectRepository, [
      _prepared(
        href: parentHref,
        etag: '"move-parent"',
        body: _taskResource(
          uid: 'move-parent@example.test',
          summary: 'Move parent',
        ),
      ),
      _prepared(
        href: childHref,
        etag: '"move-child"',
        body: _taskResource(
          uid: 'move-child@example.test',
          summary: 'Move child',
          extra: const ['RELATED-TO;RELTYPE=PARENT:move-parent@example.test'],
        ),
      ),
    ]);
    final sourceTasks = await database.select(database.tasks).get();
    final parent = sourceTasks.singleWhere(
      (task) => task.icalUid == 'move-parent@example.test',
    );
    final child = sourceTasks.singleWhere(
      (task) => task.icalUid == 'move-child@example.test',
    );

    await tasksRepository.moveTask(
      TaskMoveInput(
        sourceTaskListId: _taskListId,
        taskId: parent.id,
        destinationTaskListId: _destinationTaskListId,
      ),
    );

    final operations = await database.select(database.pendingOps).get();
    expect(operations, hasLength(2));
    final childMove = operations.singleWhere(
      (operation) => operation.taskId == child.id,
    );
    final parentMove = operations.singleWhere(
      (operation) => operation.taskId == parent.id,
    );
    expect(childMove.operationType, 'dav.move');
    expect(parentMove.operationType, 'dav.move');
    expect(childMove.destinationCollectionId, _destinationCollectionId);
    expect(parentMove.destinationCollectionId, _destinationCollectionId);
    expect(childMove.dependsOnOpId, isNull);
    expect(parentMove.dependsOnOpId, childMove.id);

    final moved = await database.select(database.tasks).get();
    expect(
      moved.every((task) => task.taskListId == _destinationTaskListId),
      isTrue,
    );
    expect(
      moved.every((task) => task.davCollectionId == _destinationCollectionId),
      isTrue,
    );
    expect(moved.singleWhere((task) => task.id == child.id).parent, parent.id);
  });

  test('clear completed queues Nextcloud closed root task trees', () async {
    const completedHref = '${_collectionHref}completed.ics';
    const statusOnlyHref = '${_collectionHref}status-only.ics';
    const completedDateOnlyHref = '${_collectionHref}completed-date-only.ics';
    const cancelledHref = '${_collectionHref}cancelled.ics';
    const percentOnlyHref = '${_collectionHref}percent-only.ics';
    const openParentHref = '${_collectionHref}open-parent.ics';
    const closedChildHref = '${_collectionHref}closed-child.ics';
    await _commitObjects(objectRepository, [
      _prepared(
        href: completedHref,
        etag: '"completed"',
        body: _taskResource(
          uid: 'completed@example.test',
          summary: 'Completed',
          extra: const [
            'STATUS:COMPLETED',
            'PERCENT-COMPLETE:100',
            'COMPLETED:20260808T110000Z',
          ],
        ),
      ),
      _prepared(
        href: statusOnlyHref,
        etag: '"status-only"',
        body: _taskResource(
          uid: 'status-only@example.test',
          summary: 'Status only',
          extra: const ['STATUS:COMPLETED', 'PERCENT-COMPLETE:50'],
        ),
      ),
      _prepared(
        href: completedDateOnlyHref,
        etag: '"completed-date-only"',
        body: _taskResource(
          uid: 'completed-date-only@example.test',
          summary: 'Completed date only',
          extra: const ['COMPLETED:20260808T120000Z'],
        ),
      ),
      _prepared(
        href: cancelledHref,
        etag: '"cancelled"',
        body: _taskResource(
          uid: 'cancelled@example.test',
          summary: 'Cancelled',
          extra: const ['STATUS:CANCELLED'],
        ),
      ),
      _prepared(
        href: percentOnlyHref,
        etag: '"percent-only"',
        body: _taskResource(
          uid: 'percent-only@example.test',
          summary: 'Percent only',
          extra: const ['PERCENT-COMPLETE:100'],
        ),
      ),
      _prepared(
        href: openParentHref,
        etag: '"open-parent"',
        body: _taskResource(
          uid: 'open-parent@example.test',
          summary: 'Open parent',
        ),
      ),
      _prepared(
        href: closedChildHref,
        etag: '"closed-child"',
        body: _taskResource(
          uid: 'closed-child@example.test',
          summary: 'Closed child',
          extra: const [
            'RELATED-TO:open-parent@example.test',
            'STATUS:COMPLETED',
          ],
        ),
      ),
    ]);

    await tasksRepository.clearCompleted(_taskListId);

    final operations = await database.select(database.pendingOps).get();
    expect(operations, hasLength(4));
    expect(
      operations.every((operation) => operation.operationType == 'dav.delete'),
      isTrue,
    );
    expect(operations.map((operation) => operation.davMemberHref).toSet(), {
      completedHref,
      statusOnlyHref,
      completedDateOnlyHref,
      cancelledHref,
    });
    final tasks = await database.select(database.tasks).get();
    bool pendingDelete(String uid) =>
        tasks.singleWhere((task) => task.icalUid == uid).pendingDelete;
    expect(pendingDelete('completed@example.test'), isTrue);
    expect(pendingDelete('status-only@example.test'), isTrue);
    expect(pendingDelete('completed-date-only@example.test'), isTrue);
    expect(pendingDelete('cancelled@example.test'), isTrue);
    expect(pendingDelete('percent-only@example.test'), isFalse);
    expect(pendingDelete('open-parent@example.test'), isFalse);
    expect(pendingDelete('closed-child@example.test'), isFalse);
  });
}

EventEditorDraft _newEventDraft() => EventEditorDraft.newEvent(
  accountId: _accountId,
  sourceId: _sourceId,
  providerCalendarId: _collectionHref,
  start: DateTime.utc(2026, 8, 8, 9),
  end: DateTime.utc(2026, 8, 8, 10),
);

EventEditorDraft _draftForEvent(CalendarEvent event) =>
    EventEditorDraft.existing(
      eventId: event.id,
      accountId: event.accountId,
      sourceId: event.calendarSourceId,
      providerCalendarId: event.providerCalendarId,
      providerRecurringEventId: event.providerRecurringEventId,
      title: event.title,
      allDay: event.allDay,
      start: event.allDay
          ? DateTime.parse(event.startDate!)
          : DateTime.parse(event.startDateTime!),
      end: event.allDay
          ? DateTime.parse(event.endDate!)
          : DateTime.parse(event.endDateTime!),
      startTimeZone: event.startTimeZone,
      endTimeZone: event.endTimeZone,
      description: event.description,
      location: event.location,
      recurrence: event.recurrenceJson == null
          ? null
          : jsonDecode(event.recurrenceJson!),
      reminders: event.remindersJson == null
          ? null
          : jsonDecode(event.remindersJson!),
      categories: event.categoriesJson == null
          ? const []
          : (jsonDecode(event.categoriesJson!) as List).cast<String>(),
      showAs: event.transparencyOrShowAs,
      visibilityOrSensitivity: event.visibility,
    );

String _createRaw(PendingOp operation) =>
    (jsonDecode(operation.requestJson) as Map)['rawIcs']! as String;

Future<String> _serializedPendingDavMutation(
  AppDatabase database,
  String baseline,
) async {
  final operation = await database.select(database.pendingOps).getSingle();
  return DavMutationPatch.fromJsonString(operation.mutationPatchJson!)
      .applyTo(baseline, nowUtc: _now);
}

DavPreparedObject _prepared({
  required String href,
  required String etag,
  required String body,
}) => DavPreparedObject.parse(
  hrefKey: href,
  requestUri: Uri.parse('https://cloud.example.test$href'),
  etag: etag,
  contentType: 'text/calendar; charset=utf-8',
  rawIcsBody: body,
);

Future<void> _commitObjects(
  DavObjectRepository repository,
  List<DavPreparedObject> objects, {
  String collectionId = _collectionId,
  BusyProvider provider = BusyProvider.nextcloud,
}) {
  return repository.commit(
    DavCollectionCommit(
      accountId: _accountId,
      collectionId: collectionId,
      provider: provider,
      objects: objects,
      deletedHrefKeys: const {},
      completeMembership: true,
      membershipHrefKeys: {for (final object in objects) object.hrefKey},
      finalCursorKind: 'dav_sync_token',
      finalCursorValue: 'sync-token-1',
      baselineGeneration: 1,
      completedAtUtc: _now,
      projectionRangeStartUtc: DateTime.utc(2025),
      projectionRangeEndUtc: DateTime.utc(2028),
    ),
  );
}

Set<String> _previousTaskLists(Task task) =>
    TaskEntity.fromRow(task).previousTaskListIds;

Map<String, Object?> _nativeTaskMetadata(Task task) =>
    (jsonDecode(task.providerMetadataJson!) as Map).cast<String, Object?>()
      ..remove('_busymaxTaskPreviousListIds')
      ..remove('_busymaxTaskIdAliases');

Future<void> _seedDavAccount(AppDatabase database) async {
  final now = _now.toIso8601String();
  await database
      .into(database.accounts)
      .insert(
        AccountsCompanion.insert(
          id: _accountId,
          provider: 'nextcloud',
          authority: 'https://cloud.example.test',
          providerAccountId: 'alex',
          credentialKind: 'nextcloud_app_password',
          authState: const Value('signed_in'),
          createdAtUtc: now,
          updatedAtUtc: now,
        ),
      );
  await database
      .into(database.davCollections)
      .insert(
        DavCollectionsCompanion.insert(
          id: _collectionId,
          accountId: _accountId,
          hrefKey: _collectionHref,
          requestUri: 'https://cloud.example.test$_collectionHref',
          displayName: 'Work',
          supportedComponentMask: const Value(3),
          supportedReportsJson: Value(
            jsonEncode([
              '{DAV:}sync-collection',
              '{urn:ietf:params:xml:ns:caldav}calendar-multiget',
              '{urn:ietf:params:xml:ns:caldav}calendar-query',
            ]),
          ),
          currentUserPrivilegesJson: Value(
            jsonEncode(['{DAV:}read', '{DAV:}write']),
          ),
          readOnly: const Value(false),
          eventProjectionEnabled: const Value(true),
          taskProjectionEnabled: const Value(true),
          createdAtUtc: now,
          updatedAtUtc: now,
        ),
      );
  await database
      .into(database.calendarSources)
      .insert(
        CalendarSourcesCompanion.insert(
          id: _sourceId,
          accountId: _accountId,
          provider: 'nextcloud',
          providerCalendarId: _collectionHref,
          davCollectionId: const Value(_collectionId),
          summary: 'Work',
          createdAtLocal: _now.millisecondsSinceEpoch,
          updatedAtLocal: _now.millisecondsSinceEpoch,
        ),
      );
  await database
      .into(database.taskLists)
      .insert(
        TaskListsCompanion.insert(
          accountId: _accountId,
          id: _taskListId,
          davCollectionId: const Value(_collectionId),
          title: 'Work',
          rawJson: '{}',
          createdLocalAtUtc: now,
          updatedLocalAtUtc: now,
        ),
      );
}

Future<void> _seedScheduling(AppDatabase database, String email) async {
  final principal = Uri.parse(
    'https://cloud.example.test/remote.php/dav/principals/users/alex/',
  );
  final home = Uri.parse(
    'https://cloud.example.test/remote.php/dav/calendars/alex/',
  );
  await database
      .into(database.davAccountServices)
      .insertOnConflictUpdate(
        DavAccountServicesCompanion.insert(
          capabilitiesSchemaVersion: const Value(davCapabilitiesSchemaVersion),
          accountId: _accountId,
          canonicalServiceUri: 'https://cloud.example.test/remote.php/dav/',
          canonicalOrigin: 'https://cloud.example.test',
          principalHref: Value(principal.toString()),
          calendarHomeHref: Value(home.toString()),
          capabilitiesJson: Value(
            jsonEncode({
              'serverFeatures': ['calendar-auto-schedule'],
              'principalContexts': [
                DavPrincipalContext(
                  principalHref: principal,
                  calendarHomeHref: home,
                  endpointCapabilities: [
                    DavEndpointCapabilities(
                      href: home,
                      serverFeatures: const {'calendar-auto-schedule'},
                    ),
                  ],
                  calendarUserAddresses: [Uri.parse('mailto:$email')],
                  scheduleOutboxHref: home.resolve('outbox/'),
                  scheduleInboxHref: home.resolve('inbox/'),
                  inboxPrivileges: const {'{DAV:}read', '{DAV:}unbind'},
                  outboxPrivileges: {
                    '{urn:ietf:params:xml:ns:caldav}schedule-send',
                  },
                ).toJson(),
              ],
            }),
          ),
          discoveredAtUtc: _now.toIso8601String(),
        ),
      );
}

Future<void> _seedDestinationTaskList(AppDatabase database) async {
  final now = _now.toIso8601String();
  await database
      .into(database.davCollections)
      .insert(
        DavCollectionsCompanion.insert(
          id: _destinationCollectionId,
          accountId: _accountId,
          hrefKey: _destinationCollectionHref,
          requestUri: 'https://cloud.example.test$_destinationCollectionHref',
          displayName: 'Home',
          supportedComponentMask: const Value(2),
          supportedReportsJson: Value(
            jsonEncode([
              '{DAV:}sync-collection',
              '{urn:ietf:params:xml:ns:caldav}calendar-multiget',
            ]),
          ),
          currentUserPrivilegesJson: Value(
            jsonEncode(['{DAV:}read', '{DAV:}write']),
          ),
          readOnly: const Value(false),
          eventProjectionEnabled: const Value(false),
          taskProjectionEnabled: const Value(true),
          createdAtUtc: now,
          updatedAtUtc: now,
        ),
      );
  await database
      .into(database.taskLists)
      .insert(
        TaskListsCompanion.insert(
          accountId: _accountId,
          id: _destinationTaskListId,
          davCollectionId: const Value(_destinationCollectionId),
          title: 'Home',
          rawJson: '{}',
          createdLocalAtUtc: now,
          updatedLocalAtUtc: now,
        ),
      );
}

Future<void> _seedDestinationCalendar(AppDatabase database) async {
  final now = _now.toIso8601String();
  await database
      .into(database.davCollections)
      .insert(
        DavCollectionsCompanion.insert(
          id: _destinationCollectionId,
          accountId: _accountId,
          hrefKey: _destinationCollectionHref,
          requestUri: 'https://cloud.example.test$_destinationCollectionHref',
          displayName: 'Home',
          supportedComponentMask: const Value(1),
          supportedReportsJson: Value(
            jsonEncode([
              '{DAV:}sync-collection',
              '{urn:ietf:params:xml:ns:caldav}calendar-multiget',
            ]),
          ),
          currentUserPrivilegesJson: Value(
            jsonEncode(['{DAV:}read', '{DAV:}write']),
          ),
          readOnly: const Value(false),
          eventProjectionEnabled: const Value(true),
          taskProjectionEnabled: const Value(false),
          createdAtUtc: now,
          updatedAtUtc: now,
        ),
      );
  await database
      .into(database.calendarSources)
      .insert(
        CalendarSourcesCompanion.insert(
          id: _destinationCalendarSourceId,
          accountId: _accountId,
          provider: 'nextcloud',
          providerCalendarId: _destinationCollectionHref,
          davCollectionId: const Value(_destinationCollectionId),
          summary: 'Home',
          createdAtLocal: _now.millisecondsSinceEpoch,
          updatedAtLocal: _now.millisecondsSinceEpoch,
        ),
      );
}

String _eventResource({
  required String uid,
  required String summary,
  List<String> extra = const [],
}) => _ical([
  'BEGIN:VCALENDAR',
  'VERSION:2.0',
  'PRODID:-//BusyMax integration test//EN',
  'BEGIN:VEVENT',
  'UID:$uid',
  'DTSTAMP:20260808T110000Z',
  'DTSTART:20260808T090000Z',
  'DTEND:20260808T100000Z',
  'SUMMARY:$summary',
  ...extra,
  'END:VEVENT',
  'END:VCALENDAR',
]);

String _recurringEventResource() => _ical(const [
  'BEGIN:VCALENDAR',
  'VERSION:2.0',
  'PRODID:-//BusyMax integration test//EN',
  'BEGIN:VEVENT',
  'UID:series@example.test',
  'DTSTAMP:20260808T110000Z',
  'DTSTART:20260808T090000Z',
  'DTEND:20260808T100000Z',
  'RRULE:FREQ=DAILY;COUNT=3',
  'SUMMARY:Server series',
  'X-SERIES-KEEP:opaque',
  'END:VEVENT',
  'BEGIN:VEVENT',
  'UID:series@example.test',
  'RECURRENCE-ID:20260809T090000Z',
  'DTSTAMP:20260808T110000Z',
  'DTSTART:20260809T110000Z',
  'DTEND:20260809T120000Z',
  'SUMMARY:Existing exception',
  'X-EXCEPTION-KEEP:opaque',
  'END:VEVENT',
  'END:VCALENDAR',
]);

String _eventWithUnknownSibling() => _ical(const [
  'BEGIN:VCALENDAR',
  'VERSION:2.0',
  'PRODID:-//BusyMax integration test//EN',
  'BEGIN:VEVENT',
  'UID:mixed-event@example.test',
  'DTSTAMP:20260808T110000Z',
  'DTSTART:20260808T090000Z',
  'DTEND:20260808T100000Z',
  'SUMMARY:Projected event',
  'END:VEVENT',
  'BEGIN:X-BUSYMAX-OPAQUE',
  'X-KEEP:untouched',
  'END:X-BUSYMAX-OPAQUE',
  'END:VCALENDAR',
]);

String _taskResource({
  required String uid,
  required String summary,
  List<String> extra = const [],
}) => _ical([
  'BEGIN:VCALENDAR',
  'VERSION:2.0',
  'PRODID:-//BusyMax integration test//EN',
  'BEGIN:VTODO',
  'UID:$uid',
  'DTSTAMP:20260808T110000Z',
  'SUMMARY:$summary',
  ...extra,
  'END:VTODO',
  'END:VCALENDAR',
]);

class _StatefulTaskTreeRemote implements DavMutationRemoteClient {
  _StatefulTaskTreeRemote(List<DavObject> objects)
    : resources = {
        for (final object in objects)
          object.hrefKey: (raw: object.rawIcsBody, etag: object.etag!),
      };

  final Map<String, ({String raw, String etag})> resources;
  final List<String> mutations = [];
  String? rejectedUid;
  var _revision = 0;

  void _checkAllowed(String raw) {
    if (rejectedUid != null &&
        IcalSemanticDocument.parse(raw).components
            .any((component) => component.uid == rejectedUid)) {
      throw const DavException(
        kind: DavErrorKind.invalidCalendarData,
        code: 'QaChildRejected',
        safeMessage: 'The QA child mutation was rejected.',
        statusCode: 400,
      );
    }
  }

  DavConditionalResponse _success([String? etag]) => DavConditionalResponse(
    status: DavConditionalStatus.success,
    statusCode: 204,
    etag: etag,
  );
  DavConditionalResponse get _precondition => const DavConditionalResponse(
    status: DavConditionalStatus.preconditionFailed,
    statusCode: 412,
    etag: null,
  );

  @override
  Future<DavConditionalResponse> conditionalPut({
    required Uri uri,
    required String rawIcs,
    required String correlationId,
    String? ifMatch,
    bool ifNoneMatch = false,
  }) async {
    final previous = resources[uri.path];
    if ((ifNoneMatch && previous != null) ||
        (!ifNoneMatch && previous?.etag != ifMatch)) {
      return _precondition;
    }
    _checkAllowed(rawIcs);
    final etag = '"qa-${_revision += 1}"';
    resources[uri.path] = (raw: rawIcs, etag: etag);
    mutations.add('PUT ${uri.path}');
    return _success(etag);
  }

  @override
  Future<DavConditionalResponse> conditionalDelete({
    required Uri uri,
    required String ifMatch,
    required String correlationId,
  }) async {
    final previous = resources[uri.path];
    if (previous?.etag != ifMatch) return _precondition;
    _checkAllowed(previous!.raw);
    resources.remove(uri.path);
    mutations.add('DELETE ${uri.path}');
    return _success();
  }

  @override
  Future<DavConditionalResponse> conditionalMove({
    required Uri sourceUri,
    required Uri destinationUri,
    required String ifMatch,
    required String correlationId,
  }) async {
    final previous = resources[sourceUri.path];
    if (previous?.etag != ifMatch ||
        resources.containsKey(destinationUri.path)) {
      return _precondition;
    }
    _checkAllowed(previous!.raw);
    resources.remove(sourceUri.path);
    final etag = '"qa-${_revision += 1}"';
    resources[destinationUri.path] = (raw: previous.raw, etag: etag);
    mutations.add('MOVE ${sourceUri.path}');
    return _success(etag);
  }

  @override
  Future<DavFetchedMember> fetch({
    required String hrefKey,
    required Uri uri,
    required String correlationId,
  }) async {
    final member = resources[hrefKey];
    return member == null
        ? DavFetchedMember.missing(hrefKey: hrefKey, requestUri: uri)
        : DavFetchedMember.live(
            hrefKey: hrefKey,
            requestUri: uri,
            etag: member.etag,
            contentType: 'text/calendar',
            rawIcsBody: member.raw,
          );
  }
}

String _taskHistoryResource(int historyCount) => _ical([
  'BEGIN:VCALENDAR',
  'VERSION:2.0',
  'PRODID:-//BusyMax integration test//EN',
  'BEGIN:VTIMEZONE',
  'TZID:Etc/UTC',
  'BEGIN:STANDARD',
  'DTSTART:19700101T000000',
  'TZOFFSETFROM:+0000',
  'TZOFFSETTO:+0000',
  'END:STANDARD',
  'END:VTIMEZONE',
  for (var index = 0; index < historyCount; index += 1) ...[
    'BEGIN:VTODO',
    'UID:history-child',
    'RECURRENCE-ID:2026080${index + 1}T090000',
    'DTSTAMP:20260808T110000Z',
    'SUMMARY:History $index',
    'DUE:2026080${index + 1}T090000',
    'STATUS:COMPLETED',
    'PERCENT-COMPLETE:100',
    'COMPLETED:20260808T110000Z',
    'X-HISTORY-KEEP:opaque',
    'END:VTODO',
  ],
  'BEGIN:VTODO',
  'UID:history-child',
  'DTSTAMP:20260808T110000Z',
  'SUMMARY:Child',
  'RELATED-TO:history-parent',
  'DUE:20260809T090000Z',
  'RRULE:FREQ=DAILY;COUNT=3',
  'BEGIN:VALARM',
  'ACTION:DISPLAY',
  'TRIGGER;RELATED=END:-PT15M',
  'DESCRIPTION:Reminder',
  'END:VALARM',
  'END:VTODO',
  'END:VCALENDAR',
]);

String _taskWithUnknownSibling() => _ical(const [
  'BEGIN:VCALENDAR',
  'VERSION:2.0',
  'PRODID:-//BusyMax integration test//EN',
  'BEGIN:VTODO',
  'UID:mixed-task@example.test',
  'DTSTAMP:20260808T110000Z',
  'SUMMARY:Projected task',
  'END:VTODO',
  'BEGIN:X-BUSYMAX-OPAQUE',
  'X-KEEP:untouched',
  'END:X-BUSYMAX-OPAQUE',
  'END:VCALENDAR',
]);

String _ical(List<String> lines) => '${lines.join('\r\n')}\r\n';

const _accountId = 'nextcloud:alex';
const _collectionId = 'collection';
const _collectionHref = '/remote.php/dav/calendars/alex/work/';
const _sourceId = 'dav-calendar-collection';
const _taskListId = 'dav-task-list-collection';
const _destinationCollectionId = 'destination-collection';
const _destinationCollectionHref = '/remote.php/dav/calendars/alex/home/';
const _destinationTaskListId = 'dav-task-list-destination-collection';
const _destinationCalendarSourceId = 'dav-calendar-destination-collection';
final _now = DateTime.utc(2026, 8, 8, 12);
final _later = DateTime.utc(2026, 8, 9, 12);
