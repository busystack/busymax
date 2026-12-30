import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:busymax/src/l10n/time_format_scope.dart';
import 'package:busymax/src/dav/ical/ical_task_alarm.dart';
import 'package:busymax/src/features/recurrence/domain/recurrence_rule.dart';

import 'package:intl/intl.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// The file_selector package does not re-export its platform test seam.
// ignore: depend_on_referenced_packages
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/app/busymax_design.dart';
import 'package:busymax/src/app/busymax_yaru_theme.dart';
import 'package:busymax/src/core/auth/oauth_models.dart';
import 'package:busymax/src/core/http/request_dispatch_exception.dart';
import 'package:busymax/src/core/time/time_zone_catalog.dart';
import 'package:busymax/src/features/accounts/data/accounts_repository.dart';
import 'package:busymax/src/features/auth/data/auth_repository.dart';
import 'package:busymax/src/features/task_lists/data/task_lists_repository.dart';
import 'package:busymax/src/features/tasks/data/tasks_repository.dart';
import 'package:busymax/src/features/tasks/presentation/ical_task_fields_editor.dart';
import 'package:busymax/src/features/tasks/presentation/task_details_draft.dart';
import 'package:busymax/src/features/tasks/presentation/desktop_date_time_fields.dart';
import 'package:busymax/src/features/tasks/presentation/task_details_editor.dart';
import 'package:busymax/src/features/schedule/application/attachment_upload_coordinator.dart';
import 'package:busymax/src/features/tasks/presentation/task_details_pane.dart';
import 'package:busymax/src/features/maps/domain/geographic_point.dart';
import 'package:busymax/src/features/maps/domain/location_result.dart';
import 'package:busymax/src/features/maps/data/location_resolution_repository.dart';
import 'package:busymax/src/features/maps/application/external_location_launcher.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:busymax/src/platform/native_dialog_service.dart';
import 'package:busymax/src/platform/native_menu_service.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/google_tasks/oauth/oauth_service.dart';
import 'package:busymax/src/microsoft_todo/api/microsoft_todo_api_client.dart';
import 'package:busymax/src/microsoft_todo/api/microsoft_todo_api_models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:busymax/src/features/tasks/domain/task_capabilities.dart';
import 'package:busymax/src/features/tasks/domain/task_checklist_item.dart';
import 'package:yaru/yaru.dart';

import '../../../support/test_database.dart';
import '../../../test_localized_app.dart';

const _nativePickerChannel = MethodChannel(nativeDateTimePickerChannelName);
const _nativeDialogChannel = MethodChannel(nativeDialogChannelName);
const _nativeMenuChannel = MethodChannel(nativeMenuChannelName);
final _vancouverTimeZoneCode = BusyMaxTimeZoneCatalog.location(
  'America/Vancouver',
).code;

String _withVancouverTimeZone(String time) {
  return '$time ($_vancouverTimeZoneCode)';
}

String _testAuthority(BusyProvider provider) => switch (provider) {
  BusyProvider.google => 'https://accounts.google.com',
  BusyProvider.microsoft => 'https://login.microsoftonline.com/common',
  BusyProvider.appleICloud => 'https://caldav.icloud.com',
  BusyProvider.nextcloud => 'https://cloud.example.test',
  BusyProvider.deviceCalendars => throw UnsupportedError(
    'Use a device fixture',
  ),
  BusyProvider.webCal => 'https://calendar.example.test',
  BusyProvider.caldav => 'https://dav.example.test/',
};

class _AttachmentTestFileSelector extends FileSelectorPlatform {
  _AttachmentTestFileSelector([this.file]);

  final XFile? file;

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async =>
      file ??
      XFile.fromData(
        Uint8List.fromList(const [1, 2, 3]),
        path: 'agenda.txt',
        mimeType: 'text/plain',
      );
}

class _DelayedAttachmentTestFile extends XFile {
  _DelayedAttachmentTestFile() : super('agenda.txt', mimeType: 'text/plain');

  final lengthRequested = Completer<void>();
  final releaseLength = Completer<int>();

  @override
  Future<int> length() {
    lengthRequested.complete();
    return releaseLength.future;
  }

  @override
  Future<Uint8List> readAsBytes() async => Uint8List.fromList(const [1, 2, 3]);
}

final class _ImmediateTodoAttachmentsClient
    implements MicrosoftTodoApiClient, MicrosoftTodoAttachmentsApiClient {
  @override
  Future<MicrosoftTodoAttachmentsPageDto> listTaskAttachmentsPage({
    required String taskListId,
    required String taskId,
    String? nextLink,
  }) async => const MicrosoftTodoAttachmentsPageDto(attachments: []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final provider in [BusyProvider.google, BusyProvider.microsoft]) {
    testWidgets('F04 Linux Save protects observed title for ${provider.name}', (
      tester,
    ) async {
      final database = await _lifecycleEditorDatabase(provider);
      addTearDown(database.close);
      final accountId = provider == BusyProvider.google
          ? 'google:g'
          : 'microsoft:m';
      final repository = TasksRepository(
        database: database,
        accountId: accountId,
      );
      var closed = false;
      await _pumpDetails(
        tester,
        provider == BusyProvider.google
            ? googleTaskCollectionCapabilities
            : microsoftTaskCollectionCapabilities,
        database: database,
        repository: repository,
        onClose: () => closed = true,
      );
      final title = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Title',
      );
      await tester.enterText(title, 'C');
      await tester.runAsync(() async {
        await (database.update(
          database.tasks,
        )..where((row) => row.id.equals('task-1'))).write(
          const TasksCompanion(
            title: Value('B'),
            updatedUtc: Value('2026-08-01T01:00:00Z'),
            rawJson: Value(
              '{"id":"task-1","title":"B","notes":"N","updated":"2026-08-01T01:00:00Z"}',
            ),
          ),
        );
      });
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(title).controller!.text, 'C');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(closed, isFalse);
      expect(tester.widget<TextField>(title).controller!.text, 'C');
      expect(
        find.text(
          'This task changed since you opened it. Your edits are retained. Review the latest task before retrying.',
        ),
        findsOneWidget,
      );
      await tester.runAsync(() async {
        expect((await database.select(database.tasks).getSingle()).title, 'B');
        expect(await database.select(database.pendingOps).get(), isEmpty);
      });
    });
  }

  testWidgets(
    'U04 initial task stream error shows Retry and later cached error preserves draft',
    (tester) async {
      final repository = _SwitchingTasksRepository();
      addTearDown(repository.dispose);
      await _pumpSwitchingDetails(tester, repository, taskId: 'task-1');
      for (
        var frame = 0;
        frame < 10 && !repository.isWatching('task-1');
        frame++
      ) {
        await tester.pump();
      }
      expect(repository.isWatching('task-1'), isTrue);
      repository.fail('task-1');
      await tester.pumpAndSettle();
      expect(find.text('Operation failed'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.byType(TaskDetailsEditor), findsNothing);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      repository.emit(_switchTask('task-1', 'Loaded'));
      await tester.pumpAndSettle();
      final title = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Title',
      );
      await tester.enterText(title, 'Exact dirty draft');
      repository.fail('task-1');
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(title).controller!.text,
        'Exact dirty draft',
      );
      expect(find.text('Retry'), findsOneWidget);
      repository.missing('task-1');
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(title).controller!.text,
        'Exact dirty draft',
      );
      expect(_headerButtonOnPressed(tester, 'Save'), isNull);
      expect(
        find.text(
          'This task is unavailable. Your unsaved changes are retained.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'F11 combined patch and move reports partial success and retries only move',
    (tester) async {
      final database = await _lifecycleEditorDatabase(BusyProvider.google);
      addTearDown(database.close);
      await database.taskListsDao.upsertTaskList(
        TaskListsCompanion.insert(
          accountId: 'google:g',
          id: 'list-2',
          title: 'Other',
          rawJson: '{}',
          createdLocalAtUtc: '',
          updatedLocalAtUtc: '',
        ),
      );
      final repository = _PartialEditorRepository(database);
      await _pumpDetails(
        tester,
        googleTaskCollectionCapabilities,
        database: database,
        repository: repository,
      );
      final title = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Title',
      );
      await tester.enterText(title, 'Committed title');
      await tester.pump();
      final list = tester.widget<BusyMaxComboRow<String>>(
        find.byWidgetPredicate(
          (w) => w is BusyMaxComboRow<String> && w.title == 'List',
        ),
      );
      list.onSelected('list-2');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Your edits were saved, but the task could not be moved. Retry the move.',
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(title).controller!.text,
        'Committed title',
      );
      await tester.runAsync(() async {
        final task = await database.select(database.tasks).getSingle();
        expect(task.title, 'Committed title');
        expect(task.taskListId, 'list-1');
        expect(await database.select(database.pendingOps).get(), hasLength(1));
      });
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final task = await database.select(database.tasks).getSingle();
        expect(task.taskListId, 'list-2');
        final operations = await database.select(database.pendingOps).get();
        expect(operations.map((op) => op.operation), [
          'patch_task',
          'move_task',
        ]);
      });
      expect(repository.patchCalls, 1);
      expect(repository.moveCalls, 2);
    },
  );

  testWidgets(
    'F08 Linux inputs lock after persistence receives args and exact retry succeeds',
    (tester) async {
      final database = await _lifecycleEditorDatabase(BusyProvider.google);
      addTearDown(database.close);
      final repository = _GatedEditorRepository(database);
      await _pumpDetails(
        tester,
        googleTaskCollectionCapabilities,
        database: database,
        repository: repository,
      );
      final title = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Title',
      );
      final notes = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Notes',
      );
      await tester.enterText(title, 'Exact submitted title');
      await tester.enterText(notes, 'Exact submitted notes');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(repository.received.isCompleted, isTrue);
      expect(tester.widget<TextField>(title).enabled, isFalse);
      expect(tester.widget<TextField>(notes).enabled, isFalse);
      repository.failure = StateError('synthetic precommit failure');
      repository.release.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(title).enabled, isTrue);
      expect(
        tester.widget<TextField>(title).controller!.text,
        'Exact submitted title',
      );
      expect(
        tester.widget<TextField>(notes).controller!.text,
        'Exact submitted notes',
      );
      expect(find.text('Operation failed'), findsOneWidget);
      repository.failure = null;
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final task = await database.select(database.tasks).getSingle();
        expect(task.title, 'Exact submitted title');
        expect(task.notes, 'Exact submitted notes');
        expect(await database.select(database.pendingOps).get(), hasLength(1));
      });
      expect(repository.calls, 2);
    },
  );

  testWidgets(
    'task attachment upload retains its target across selection changes',
    (tester) async {
      final previousSelector = FileSelectorPlatform.instance;
      final file = _DelayedAttachmentTestFile();
      FileSelectorPlatform.instance = _AttachmentTestFileSelector(file);
      addTearDown(() => FileSelectorPlatform.instance = previousSelector);
      final selection = ValueNotifier<TaskEntity?>(
        _switchTask('task-1', 'First task'),
      );
      addTearDown(selection.dispose);
      final posts = <String>[];
      var secondTaskLists = 0;
      final client = MicrosoftTodoRestApiClient(
        httpClient: MockClient((request) async {
          if (request.method == 'GET') {
            final isSecondTask = request.url.path.contains('/task-2/');
            if (isSecondTask) secondTaskLists++;
            return http.Response(
              jsonEncode({
                'value': [
                  if (isSecondTask || posts.isNotEmpty)
                    {
                      'id': isSecondTask ? 'attachment-b' : 'attachment-a',
                      'name': isSecondTask ? 'second.txt' : 'agenda.txt',
                      'size': 3,
                      '@odata.type': '#microsoft.graph.taskFileAttachment',
                    },
                ],
              }),
              200,
            );
          }
          posts.add(request.url.path);
          return http.Response(
            jsonEncode({
              'id': 'attachment-a',
              'name': 'agenda.txt',
              'size': 3,
              '@odata.type': '#microsoft.graph.taskFileAttachment',
            }),
            201,
          );
        }),
        baseUri: Uri.parse('https://graph.microsoft.com/v1.0'),
        authorizationHeaderProvider: () async => 'Bearer token',
      );
      final coordinator = AttachmentUploadCoordinator();
      await tester.pumpWidget(
        _switchingAttachmentEditor(selection, client, coordinator),
      );
      await tester.pumpAndSettle();
      final add = find.widgetWithText(FilledButton, 'Attachments').last;
      await tester.ensureVisible(add);
      await tester.runAsync(() async {
        await tester.tap(add);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(file.lengthRequested.isCompleted, isTrue);

      selection.value = _switchTask('task-2', 'Second task');
      await tester.pump();
      expect(tester.widget<FilledButton>(add).onPressed, isNotNull);
      await tester.ensureVisible(
        find.byKey(const Key('task-attachments-load')),
      );
      await tester.tap(find.byKey(const Key('task-attachments-load')));
      await _pumpAndSettleGraphIo(tester);
      expect(find.text('second.txt'), findsOneWidget);

      await tester.runAsync(() async {
        file.releaseLength.complete(3);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(posts, ['/v1.0/me/todo/lists/list-1/tasks/task-1/attachments']);
      expect(secondTaskLists, 1);
      expect(find.text('second.txt'), findsOneWidget);
      expect(find.text('agenda.txt'), findsNothing);
      expect(
        coordinator.status(
          AttachmentUploadCoordinator.taskKey(
            'microsoft:m',
            'list-1',
            'task-1',
          ),
        ),
        AttachmentUploadStatus.committed,
      );
    },
  );

  testWidgets('task attachment completion safely outlives its editor', (
    tester,
  ) async {
    final previousSelector = FileSelectorPlatform.instance;
    FileSelectorPlatform.instance = _AttachmentTestFileSelector();
    addTearDown(() => FileSelectorPlatform.instance = previousSelector);
    final selection = ValueNotifier<TaskEntity?>(
      _switchTask('task-1', 'First task'),
    );
    addTearDown(selection.dispose);
    final response = Completer<http.Response>();
    var posted = false;
    final client = MicrosoftTodoRestApiClient(
      httpClient: MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(jsonEncode({'value': []}), 200);
        }
        posted = true;
        return response.future;
      }),
      baseUri: Uri.parse('https://graph.microsoft.com/v1.0'),
      authorizationHeaderProvider: () async => 'Bearer token',
    );
    final coordinator = AttachmentUploadCoordinator();
    await tester.pumpWidget(
      _switchingAttachmentEditor(selection, client, coordinator),
    );
    await tester.pumpAndSettle();
    final add = find.widgetWithText(FilledButton, 'Attachments').last;
    await tester.ensureVisible(add);
    await tester.runAsync(() async {
      await tester.tap(add);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    expect(posted, isTrue);
    selection.value = null;
    await tester.pump();
    await tester.runAsync(() async {
      response.complete(
        http.Response(
          jsonEncode({
            'id': 'attachment-a',
            'name': 'agenda.txt',
            'size': 3,
            '@odata.type': '#microsoft.graph.taskFileAttachment',
          }),
          201,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      coordinator.status(
        AttachmentUploadCoordinator.taskKey('microsoft:m', 'list-1', 'task-1'),
      ),
      AttachmentUploadStatus.committed,
    );
  });

  testWidgets('Linux task Add releases after confirmed upload', (tester) async {
    final previousSelector = FileSelectorPlatform.instance;
    FileSelectorPlatform.instance = _AttachmentTestFileSelector();
    addTearDown(() => FileSelectorPlatform.instance = previousSelector);

    final heldRefresh = Completer<http.Response>();
    var uploads = 0;
    var held = false;
    final client = MicrosoftTodoRestApiClient(
      httpClient: MockClient((request) async {
        if (request.method == 'GET' &&
            request.url.path.endsWith('/attachments')) {
          if (uploads == 1 && !held) {
            held = true;
            return heldRefresh.future;
          }
          return http.Response(jsonEncode({'value': []}), 200);
        }
        if (request.method == 'POST' &&
            request.url.path.endsWith('/attachments')) {
          uploads++;
          return http.Response(
            jsonEncode({
              'id': 'task-attachment-a',
              'name': 'agenda.txt',
              'size': 3,
              '@odata.type': '#microsoft.graph.taskFileAttachment',
            }),
            201,
          );
        }
        return http.Response('{}', 404);
      }),
      baseUri: Uri.parse('https://graph.microsoft.com/v1.0'),
      authorizationHeaderProvider: () async => 'Bearer token',
    );
    final coordinator = AttachmentUploadCoordinator();
    final key = AttachmentUploadCoordinator.taskKey(
      'microsoft:m',
      'list-1',
      'task-1',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          testDatabaseOverride(),
          attachmentUploadCoordinatorProvider.overrideWith(
            (ref) => coordinator,
          ),
          microsoftTodoApiClientForAccountProvider('microsoft:m')
              .overrideWithValue(client),
          microsoftMasterCategoriesProvider('microsoft:m')
              .overrideWith((ref) async => []),
        ],
        child: localizedTestApp(
          child: Scaffold(
            body: TaskDetailsEditor(
              task: _switchTask('task-1', 'Task'),
              provider: BusyProvider.microsoft,
              taskLists: const [
                TaskListEntity(
                  accountId: 'microsoft:m',
                  id: 'list-1',
                  title: 'Tasks',
                  localDirty: false,
                  pendingDelete: false,
                  rawJson: '{}',
                ),
              ],
              capabilities: microsoftTaskCollectionCapabilities,
              localTimeZone: 'UTC',
              accountLabel: 'Account',
              onRefresh: () {},
              onSave: (_, _) async {},
              onCreateSubtask: (_) async {},
              onMoveToTop: () {},
              onDelete: () async {},
              onCancel: () {},
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    final add = find.widgetWithText(FilledButton, 'Attachments').last;
    await tester.ensureVisible(add);
    await tester.runAsync(() async {
      await tester.tap(add);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    try {
      expect(held, isTrue);
      expect(coordinator.status(key), AttachmentUploadStatus.committed);
      for (var i = 0; i < 3; i++) {
        await tester.pump();
      }
      expect(tester.widget<FilledButton>(add).onPressed, isNot(equals(null)));
      expect(uploads, 1);
    } finally {
      await tester.runAsync(() async {
        heldRefresh.complete(http.Response(jsonEncode({'value': []}), 200));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
    }
    await _disposeProviderTree(tester);
  });

  testWidgets(
    'Linux task detail permits another upload after confirmed refresh failure',
    (tester) async {
      var posts = 0;
      var gets = 0;
      final client = MicrosoftTodoRestApiClient(
        httpClient: MockClient((request) async {
          if (request.method == 'GET') {
            gets++;
            if (gets.isEven) {
              throw http.ClientException('attachment list unavailable');
            }
            return http.Response(jsonEncode({'value': []}), 200);
          }
          posts++;
          return http.Response(
            jsonEncode({
              'id': 'attachment-a',
              'name': 'a.txt',
              'size': 1,
              '@odata.type': '#microsoft.graph.taskFileAttachment',
            }),
            201,
          );
        }),
        baseUri: Uri.parse('https://graph.microsoft.com/v1.0'),
        authorizationHeaderProvider: () async => 'Bearer token',
      );
      final coordinator = AttachmentUploadCoordinator();
      final key = AttachmentUploadCoordinator.taskKey(
        'microsoft:m',
        'list-1',
        'task-1',
      );
      await tester.runAsync(
        () => coordinator.uploadTask(
          client: client,
          accountId: 'microsoft:m',
          taskListId: 'list-1',
          taskId: 'task-1',
          name: 'a.txt',
          contentType: 'text/plain',
          bytes: const [1],
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            testDatabaseOverride(),
            attachmentUploadCoordinatorProvider.overrideWith(
              (ref) => coordinator,
            ),
            microsoftTodoApiClientForAccountProvider('microsoft:m')
                .overrideWithValue(client),
            microsoftMasterCategoriesProvider('microsoft:m')
                .overrideWith((ref) async => []),
          ],
          child: localizedTestApp(
            child: Scaffold(
              body: TaskDetailsEditor(
                task: _switchTask('task-1', 'Task'),
                provider: BusyProvider.microsoft,
                taskLists: const [
                  TaskListEntity(
                    accountId: 'microsoft:m',
                    id: 'list-1',
                    title: 'Tasks',
                    localDirty: false,
                    pendingDelete: false,
                    rawJson: '{}',
                  ),
                ],
                capabilities: microsoftTaskCollectionCapabilities,
                localTimeZone: 'UTC',
                accountLabel: 'Account',
                onRefresh: () {},
                onSave: (_, _) async {},
                onCreateSubtask: (_) async {},
                onMoveToTop: () {},
                onDelete: () async {},
                onCancel: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final attachmentButtons = tester
          .widgetList<FilledButton>(
            find.widgetWithText(FilledButton, 'Attachments'),
          )
          .toList();
      expect(attachmentButtons, hasLength(2));
      expect(
        attachmentButtons.every((button) => button.onPressed != null),
        isTrue,
      );
      expect(coordinator.canSubmit(key), isTrue);
      await tester.runAsync(
        () => coordinator.uploadTask(
          client: client,
          accountId: 'microsoft:m',
          taskListId: 'list-1',
          taskId: 'task-1',
          name: 'b.txt',
          contentType: 'text/plain',
          bytes: const [2],
        ),
      );
      expect(posts, 2);
    },
  );

  testWidgets(
    'R3 Linux task attachment Add waits for direct-upload retry eligibility',
    (tester) async {
      final previousSelector = FileSelectorPlatform.instance;
      FileSelectorPlatform.instance = _AttachmentTestFileSelector();
      addTearDown(() => FileSelectorPlatform.instance = previousSelector);
      var now = DateTime.utc(2026, 10, 1);
      var posts = 0;
      final client = MicrosoftTodoRestApiClient(
        httpClient: MockClient((request) async {
          if (request.method == 'GET') {
            return http.Response(jsonEncode({'value': []}), 200);
          }
          posts++;
          if (posts == 1) {
            return http.Response(
              jsonEncode({
                'error': {'code': 'TooManyRequests', 'message': 'Throttled'},
              }),
              429,
              headers: {'retry-after': '1'},
            );
          }
          return http.Response(
            jsonEncode({
              'id': 'task-attachment-a',
              'name': 'agenda.txt',
              'size': 3,
              '@odata.type': '#microsoft.graph.taskFileAttachment',
            }),
            201,
          );
        }),
        baseUri: Uri.parse('https://graph.microsoft.com/v1.0'),
        authorizationHeaderProvider: () async => 'Bearer token',
      );
      final coordinator = AttachmentUploadCoordinator(now: () => now);
      final key = AttachmentUploadCoordinator.taskKey(
        'microsoft:m',
        'list-1',
        'task-1',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            testDatabaseOverride(),
            attachmentUploadCoordinatorProvider.overrideWith(
              (ref) => coordinator,
            ),
            microsoftTodoApiClientForAccountProvider('microsoft:m')
                .overrideWithValue(client),
            microsoftMasterCategoriesProvider('microsoft:m')
                .overrideWith((ref) async => []),
          ],
          child: localizedTestApp(
            child: Scaffold(
              body: TaskDetailsEditor(
                task: _switchTask('task-1', 'Task'),
                provider: BusyProvider.microsoft,
                taskLists: const [
                  TaskListEntity(
                    accountId: 'microsoft:m',
                    id: 'list-1',
                    title: 'Tasks',
                    localDirty: false,
                    pendingDelete: false,
                    rawJson: '{}',
                  ),
                ],
                capabilities: microsoftTaskCollectionCapabilities,
                localTimeZone: 'UTC',
                accountLabel: 'Account',
                onRefresh: () {},
                onSave: (_, _) async {},
                onCreateSubtask: (_) async {},
                onMoveToTop: () {},
                onDelete: () async {},
                onCancel: () {},
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      final add = find.widgetWithText(FilledButton, 'Attachments').last;
      await tester.ensureVisible(add);
      await tester.runAsync(() async {
        await tester.tap(add);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      for (var i = 0; i < 3; i++) {
        await tester.pump();
      }
      expect(posts, 1);
      expect(coordinator.needsReconciliation(key), isFalse);
      expect(tester.widget<FilledButton>(add).onPressed, equals(null));
      expect(
        find.text(
          'Attachment upload is temporarily rate-limited. Try again when the wait ends.',
        ),
        findsOneWidget,
      );
      now = now.add(const Duration(seconds: 2));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1100)),
      );
      await tester.pump();
      expect(tester.widget<FilledButton>(add).onPressed, isNot(equals(null)));
      await tester.runAsync(() async {
        await tester.tap(add);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      expect(posts, 2);
      await _disposeProviderTree(tester);
    },
  );

  testWidgets(
    'Linux task detail retains an uncertain upload until explicit review',
    (tester) async {
      var posts = 0;
      final client = MicrosoftTodoRestApiClient(
        httpClient: MockClient((request) async {
          if (request.method == 'GET') {
            return http.Response(jsonEncode({'value': []}), 200);
          }
          posts++;
          throw http.ClientException('direct response lost');
        }),
        baseUri: Uri.parse('https://graph.microsoft.com/v1.0'),
        authorizationHeaderProvider: () async => 'Bearer token',
      );
      final coordinator = AttachmentUploadCoordinator();
      final key = AttachmentUploadCoordinator.taskKey(
        'microsoft:m',
        'list-1',
        'task-1',
      );
      await tester.runAsync(
        () => expectLater(
          coordinator.uploadTask(
            client: client,
            accountId: 'microsoft:m',
            taskListId: 'list-1',
            taskId: 'task-1',
            name: 'notes.txt',
            contentType: 'text/plain',
            bytes: [1],
          ),
          throwsA(isA<AttachmentUploadUnresolvedException>()),
        ),
      );
      expect(
        await tester.runAsync(
          () => coordinator.reconcileTask(
            client: client,
            accountId: 'microsoft:m',
            taskListId: 'list-1',
            taskId: 'task-1',
          ),
        ),
        AttachmentUploadStatus.unresolved,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            testDatabaseOverride(),
            attachmentUploadCoordinatorProvider.overrideWith(
              (ref) => coordinator,
            ),
            microsoftTodoApiClientForAccountProvider('microsoft:m')
                .overrideWithValue(_ImmediateTodoAttachmentsClient()),
            microsoftMasterCategoriesProvider('microsoft:m')
                .overrideWith((ref) async => []),
          ],
          child: localizedTestApp(
            child: Scaffold(
              body: TaskDetailsEditor(
                task: _switchTask('task-1', 'Task'),
                provider: BusyProvider.microsoft,
                taskLists: [
                  TaskListEntity(
                    accountId: 'microsoft:m',
                    id: 'list-1',
                    title: 'Tasks',
                    localDirty: false,
                    pendingDelete: false,
                    rawJson: '{}',
                  ),
                ],
                capabilities: microsoftTaskCollectionCapabilities,
                localTimeZone: 'UTC',
                accountLabel: 'Account',
                onRefresh: () {},
                onSave: (_, _) async {},
                onCreateSubtask: (_) async {},
                onMoveToTop: () {},
                onDelete: () async {},
                onCancel: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(coordinator.canSubmit(key), isFalse);
      final retry = find.text('Retry');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(coordinator.canSubmit(key), isFalse);
      await tester.tap(find.text('Retry').last);
      await tester.pumpAndSettle();
      await tester.pump();
      expect(coordinator.canSubmit(key), isTrue);
      expect(posts, 1);
      await _disposeProviderTree(tester);
    },
  );
  testWidgets('Linux Microsoft task opens linked resources on demand', (
    tester,
  ) async {
    var requests = 0;
    final client = MicrosoftTodoRestApiClient(
      httpClient: MockClient((request) async {
        requests++;
        if (request.url.path.endsWith('/attachments')) {
          return http.Response(
            jsonEncode({
              'value': [
                {
                  'id': 'attachment-1',
                  'name': 'Notes.txt',
                  'size': 12,
                  '@odata.type': '#microsoft.graph.taskFileAttachment',
                },
              ],
            }),
            200,
          );
        }
        expect(
          request.url.path,
          '/v1.0/me/todo/lists/list-1/tasks/task-1/linkedResources',
        );
        return http.Response(
          jsonEncode({
            'value': [
              {
                'id': 'resource-1',
                'applicationName': 'Planner',
                'displayName': 'Launch plan',
                'webUrl': 'https://example.test/plan',
              },
            ],
          }),
          200,
        );
      }),
      baseUri: Uri.parse('https://graph.microsoft.com/v1.0'),
      authorizationHeaderProvider: () async => 'Bearer token',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          testDatabaseOverride(),
          microsoftTodoApiClientForAccountProvider('microsoft:m')
              .overrideWithValue(client),
          microsoftMasterCategoriesProvider('microsoft:m')
              .overrideWith((ref) async => []),
        ],
        child: localizedTestApp(
          child: Scaffold(
            body: TaskDetailsEditor(
              task: _switchTask('task-1', 'Task'),
              provider: BusyProvider.microsoft,
              taskLists: [
                TaskListEntity(
                  accountId: 'microsoft:m',
                  id: 'list-1',
                  title: 'Tasks',
                  localDirty: false,
                  pendingDelete: false,
                  rawJson: '{}',
                ),
              ],
              capabilities: microsoftTaskCollectionCapabilities,
              localTimeZone: 'UTC',
              accountLabel: 'Account',
              onRefresh: () {},
              onSave: (_, _) async {},
              onCreateSubtask: (_) async {},
              onMoveToTop: () {},
              onDelete: () async {},
              onCancel: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(requests, 0);
    await tester.tap(find.text('Linked resources'));
    await _pumpAndSettleGraphIo(tester);
    expect(requests, 1);
    expect(find.text('Launch plan · Planner'), findsOneWidget);
    await tester.tap(find.byKey(const Key('task-attachments-load')));
    await _pumpAndSettleGraphIo(tester);
    expect(requests, 2);
    expect(find.text('Notes.txt'), findsOneWidget);
    expect(find.text('Task'), findsWidgets);
    await _disposeProviderTree(tester);
  });

  testWidgets(
    'Docs-assigned task disables notes and child creation and warns before delete',
    (tester) async {
      var deleted = false;
      await tester.pumpWidget(
        localizedTestApp(
          child: Scaffold(
            body: TaskDetailsEditor(
              task: _switchTask(
                'assigned',
                'Assigned task',
                assignmentInfoJson: '{"surfaceType":"DOCUMENT","linkToTask":"https://docs.google.com/document/d/example"}',
              ),
              taskLists: [
                TaskListEntity(
                  accountId: 'microsoft:m',
                  id: 'list-1',
                  title: 'Tasks',
                  localDirty: false,
                  pendingDelete: false,
                  rawJson: '{}',
                ),
              ],
              capabilities: googleTaskCollectionCapabilities,
              localTimeZone: 'UTC',
              accountLabel: 'Account',
              onRefresh: () {},
              onSave: (_, _) async {},
              onCreateSubtask: (_) async {},
              onMoveToTop: () {},
              onDelete: () async => deleted = true,
              onCancel: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Notes'))
            .enabled,
        isFalse,
      );
      final create = tester.widget<BusyMaxActionRow>(
        find.byKey(const ValueKey('create-subtask-action')),
      );
      expect(create.enabled, isFalse);
      expect(find.text('Open in provider'), findsOneWidget);

      _focusEditorShortcuts(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('original task in Google Docs'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(deleted, isFalse);
    },
  );

  testWidgets('new task opens with the title field focused', (tester) async {
    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: TaskDetailsEditor(
            task: _switchTask('new-task', ''),
            taskLists: [
              TaskListEntity(
                accountId: 'microsoft:m',
                id: 'list-1',
                title: 'Tasks',
                localDirty: false,
                pendingDelete: false,
                rawJson: '{}',
              ),
            ],
            capabilities: googleTaskCollectionCapabilities,
            localTimeZone: 'UTC',
            accountLabel: 'Account',
            onRefresh: () {},
            onSave: (_, _) async {},
            onCreateSubtask: (_) async {},
            onMoveToTop: () {},
            onDelete: () async {},
            onCancel: () {},
            isCreate: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final title = find.descendant(
      of: find.byType(TextField).first,
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(title).focusNode.hasFocus, isTrue);
  });

  testWidgets(
    'clock changes preserve a timed recurring task draft and its absolute alarm',
    (tester) async {
      final alarm = IcalTaskAlarm.displayAbsolute(
        DateTime.utc(2026, 9, 13, 13, 15),
      );
      final initial = TaskDetailsDraft.forCreation(
        taskListId: 'list',
        provider: BusyProvider.nextcloud,
        timeZone: 'Europe/Berlin',
        title: 'Draft title',
        notes: 'Unsaved notes',
        due: DateTime(2026, 9, 13, 14, 30),
        start: DateTime(2026, 9, 13, 12),
        scheduledAllDay: false,
        alarms: [alarm],
        recurrence: RecurrenceRule.fromJson(
          '{"rules":["FREQ=WEEKLY;BYDAY=SU"]}',
        ),
      );
      var draft = initial;
      var changes = 0;
      Future<void> pump(bool use24) => tester.pumpWidget(
        ProviderScope(
          child: localizedTestApp(
            locale: const Locale('de'),
            child: BusyMaxTimeFormatScope(
              formatter: BusyMaxTimeFormatter(locale: 'de', use24Hour: use24),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: IcalTaskFieldsEditor(
                    draft: draft,
                    capabilities: nextcloudTaskCollectionCapabilities,
                    enabled: true,
                    onChanged: (value) {
                      changes++;
                      draft = value;
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await pump(false);
      await tester.pumpAndSettle();
      final editor = tester.state(find.byType(IcalTaskFieldsEditor));
      await pump(true);
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(IcalTaskFieldsEditor)), same(editor));
      expect(changes, 0);
      expect(draft, same(initial));
      expect(draft.dueDate, '2026-09-13');
      expect(draft.microsoftDueTime, '14:30');
      expect(draft.microsoftStartTime, '12:00');
      expect(draft.microsoftDueTimeZone, 'Europe/Berlin');
      expect(
        draft.alarms.single.absoluteUtc,
        DateTime.utc(2026, 9, 13, 13, 15),
      );
      expect(draft.creationRecurrence, initial.creationRecurrence);
      await pump(false);
      await tester.pumpAndSettle();
      expect(changes, 0);
      expect(draft, same(initial));
    },
  );
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_nativeDialogChannel, (_) async => null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          _nativeMenuChannel,
          (_) async => throw MissingPluginException(),
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_nativePickerChannel, (_) async {
          throw MissingPluginException();
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_nativeDialogChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_nativeMenuChannel, null);
  });

  testWidgets('task refresh dispatches for an eligible account', (
    tester,
  ) async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final accounts = AccountsRepository(database: database);
    await _seedRefreshAccount(accounts);
    final repository = _FakeTasksRepository(accountId: 'google:g');

    await _pumpDetails(
      tester,
      googleTaskCollectionCapabilities,
      repository: repository,
      database: database,
      authRepository: AuthRepository(
        oAuth: _TaskDetailsOAuthGateway(),
        database: database,
      ),
    );

    final refresh = tester
        .widget<TaskDetailsEditor>(find.byType(TaskDetailsEditor))
        .onRefresh;
    refresh();
    await tester.pumpAndSettle();

    expect(repository.refreshCalls, 1);
  });

  testWidgets('wrapped invalid_grant refresh requires reconnect safely', (
    tester,
  ) async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final accounts = AccountsRepository(database: database);
    await _seedRefreshAccount(accounts);
    final repository = _FakeTasksRepository(
      accountId: 'google:g',
      refreshError: const KnownUnsentRequestException(
        kind: RequestPreDispatchFailureKind.authentication,
        cause: OAuthRefreshException(
          'OAuthRefreshFailed',
          'raw provider description refresh_token=test-refresh-secret',
          statusCode: 400,
          oauthError: 'invalid_grant',
          oauthErrorDescription: 'provider description [REDACTED]',
        ),
      ),
    );

    await _pumpDetails(
      tester,
      googleTaskCollectionCapabilities,
      repository: repository,
      database: database,
      authRepository: AuthRepository(
        oAuth: _TaskDetailsOAuthGateway(),
        database: database,
      ),
    );

    final refresh = tester
        .widget<TaskDetailsEditor>(find.byType(TaskDetailsEditor))
        .onRefresh;
    refresh();
    await tester.pumpAndSettle();

    expect(repository.refreshCalls, 1);
    expect(
      (await accounts.accountById('google:g'))?.authState,
      accountAuthStateReauthRequired,
    );
    expect(
      find.text('Refresh failed: This account needs to be reconnected.'),
      findsOneWidget,
    );
    expect(find.textContaining('KnownUnsentRequestException'), findsNothing);
    expect(find.textContaining('OAuthRefreshException'), findsNothing);
    expect(find.textContaining('test-refresh-secret'), findsNothing);

    refresh();
    await tester.pumpAndSettle();
    expect(repository.refreshCalls, 1);
  });

  testWidgets('task refresh guards a reconnect-required account at runtime', (
    tester,
  ) async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final accounts = AccountsRepository(database: database);
    await _seedRefreshAccount(accounts);
    final renderedAccount = await accounts.accountById('google:g');
    final repository = _FakeTasksRepository(accountId: 'google:g');

    await _pumpDetails(
      tester,
      googleTaskCollectionCapabilities,
      repository: repository,
      database: database,
      authRepository: AuthRepository(
        oAuth: _TaskDetailsOAuthGateway(),
        database: database,
      ),
      accountsStream: Stream.value([renderedAccount!]),
    );
    final staleRefresh = tester
        .widget<TaskDetailsEditor>(find.byType(TaskDetailsEditor))
        .onRefresh;

    await accounts.markReconnectRequired('google:g');
    staleRefresh();
    await tester.pumpAndSettle();

    expect(repository.refreshCalls, 0);
    expect(
      find.text('Refresh failed: This account needs to be reconnected.'),
      findsOneWidget,
    );
    expect(repository.refreshCalls, 0);
  });

  testWidgets(
    'iCalendar task location is plain text and opens only the saved value',
    (tester) async {
      final point = GeographicPoint(latitude: 49.2827, longitude: -123.1207);
      final task = TaskEntity(
        accountId: 'nextcloud:n',
        taskListId: 'list-1',
        id: 'task-location',
        title: 'Planning',
        status: 'needsAction',
        taskLocation: 'Harbour Centre',
        locationPoint: point,
        localDirty: false,
        pendingDelete: false,
        pendingMove: false,
        rawJson: '{}',
        updatedLocalAtUtc: '2026-09-08T00:00:00Z',
      );
      var draft = TaskDetailsDraft.fromTask(task, 'UTC');
      const identity = LocationItemIdentity(
        kind: LocationItemKind.task,
        accountId: 'nextcloud:n',
        sourceId: 'list-1',
        itemId: 'task-location',
      );

      Future<void> pump({required bool saved, bool enabled = true}) {
        return tester.pumpWidget(
          localizedTestApp(
            child: Scaffold(
              body: SingleChildScrollView(
                child: IcalTaskFieldsEditor(
                  draft: draft,
                  capabilities: nextcloudTaskCollectionCapabilities,
                  enabled: enabled,
                  savedLocation: saved ? 'Harbour Centre' : null,
                  savedPoint: saved ? point : null,
                  savedIdentity: saved ? identity : null,
                  onChanged: (value) => draft = value,
                ),
              ),
            ),
          ),
        );
      }

      await pump(saved: false);
      expect(
        find.byKey(const ValueKey('ical-task-location-field')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ical-task-location-open')),
        findsNothing,
      );

      await pump(saved: true, enabled: false);
      expect(find.text('Show on map'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('ical-task-location-open')),
        findsOneWidget,
      );

      await pump(saved: true);
      await tester.enterText(
        find.byKey(const ValueKey('ical-task-location-field')),
        'Meeting room 3',
      );
      await pump(saved: true);
      expect(
        find.byKey(const ValueKey('ical-task-location-open')),
        findsNothing,
      );
      expect(draft.locationChange, const LocationChange.clear());

      await tester.enterText(
        find.byKey(const ValueKey('ical-task-location-field')),
        'Harbour Centre',
      );
      await pump(saved: true);
      expect(
        find.byKey(const ValueKey('ical-task-location-open')),
        findsOneWidget,
      );
      expect(draft.locationChange, const LocationChange.unchanged());
      expect(draft.effectiveLocationPoint, point);
    },
  );

  testWidgets(
    'read-only iCalendar task opens a supplemental-only saved point without writes',
    (tester) async {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      await database
          .into(database.accounts)
          .insert(
            AccountsCompanion.insert(
              id: 'nextcloud:n',
              provider: 'nextcloud',
              authority: 'https://cloud.example.test',
              providerAccountId: 'n',
              credentialKind: 'nextcloud_app_password',
              authState: const Value('signed_in'),
              createdAtUtc: '2026-09-08T00:00:00Z',
              updatedAtUtc: '2026-09-08T00:00:00Z',
            ),
          );
      await database.taskListsDao.upsertTaskList(
        TaskListsCompanion.insert(
          accountId: 'nextcloud:n',
          id: 'list-1',
          title: 'Tasks',
          rawJson: '{}',
          createdLocalAtUtc: '2026-09-08T00:00:00Z',
          updatedLocalAtUtc: '2026-09-08T00:00:00Z',
        ),
      );
      await database.tasksDao.upsertTask(
        TasksCompanion.insert(
          accountId: 'nextcloud:n',
          taskListId: 'list-1',
          id: 'task-location',
          title: 'Coordinate-only task',
          taskLocation: const Value(''),
          rawJson: '{}',
          createdLocalAtUtc: '2026-09-08T00:00:00Z',
          updatedLocalAtUtc: '2026-09-08T00:00:00Z',
        ),
      );
      const identity = LocationItemIdentity(
        kind: LocationItemKind.task,
        accountId: 'nextcloud:n',
        sourceId: 'list-1',
        itemId: 'task-location',
      );
      final point = GeographicPoint(latitude: 0, longitude: -123.12);
      await LocationResolutionRepository(database).apply(
        identity,
        '',
        LocationChange.replace(
          LocationResult(
            label: 'Imported point',
            point: point,
            source: 'ical',
            attribution: 'Imported iCalendar GEO',
          ),
        ),
      );
      final tasksBefore = await database.select(database.tasks).get();
      final resolutionsBefore = await database
          .select(database.locationResolutions)
          .get();
      final pendingBefore = await database.select(database.pendingOps).get();
      final launches = <Uri>[];
      final launcher = ExternalLocationLauncher(
        platform: () => ExternalLocationPlatform.linux,
        linuxLauncher: (uri, {mode = LaunchMode.platformDefault}) async {
          expect(mode, LaunchMode.externalApplication);
          launches.add(uri);
          return true;
        },
      );
      final task = TaskEntity.fromRow(tasksBefore.single);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(database)],
          child: localizedTestApp(
            child: Scaffold(
              body: SingleChildScrollView(
                child: IcalTaskFieldsEditor(
                  draft: TaskDetailsDraft.fromTask(task, 'UTC'),
                  capabilities: nextcloudTaskCollectionCapabilities
                      .asReadOnly(),
                  enabled: false,
                  savedLocation: '',
                  savedIdentity: identity,
                  externalLocationLauncher: launcher,
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Show on map'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('ical-task-location-open')));
      await tester.pumpAndSettle();
      expect(launches, [Uri.parse('geo:0.0,-123.12')]);
      expect(await database.select(database.tasks).get(), tasksBefore);
      expect(
        await database.select(database.locationResolutions).get(),
        resolutionsBefore,
      );
      expect(await database.select(database.pendingOps).get(), pendingBefore);
    },
  );

  testWidgets('Task Details header shows Cancel and Save', (tester) async {
    await _pumpDetails(tester, microsoftTaskCollectionCapabilities);

    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Edit Task'), findsOneWidget);
    expect(find.text('Task details'), findsNothing);
    expect(find.text('Save'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(TaskDetailsEditor),
        matching: find.byType(YaruScrollViewUndershoot),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'task details renders parent, task children, and checklist steps',
    (tester) async {
      final parent = _switchTask('parent-task', 'Parent task');
      final child = _switchTask('child-task', 'Child task');
      final repository = _FakeTasksRepository(
        hierarchy: TaskHierarchySnapshot(
          parent: parent,
          subtasks: [
            TaskSubtaskEntity.task(child, hasChildren: false),
            TaskSubtaskEntity.checklistItem(
              const TaskChecklistItemEntity(
                id: 'step-1',
                title: 'Checklist step',
                completed: false,
                rawJson: {
                  'id': 'step-1',
                  'displayName': 'Checklist step',
                  'isChecked': false,
                },
              ),
            ),
          ],
        ),
      );

      await _pumpDetails(
        tester,
        microsoftTaskCollectionCapabilities,
        repository: repository,
      );

      expect(find.text('Subtasks'), findsOneWidget);
      expect(find.text('Parent task'), findsOneWidget);
      expect(find.text('Child task'), findsOneWidget);
      expect(find.text('Checklist step'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('create-subtask-action')),
        findsOneWidget,
      );
      expect(find.text('Move to top'), findsNothing);
    },
  );

  testWidgets('read-only DAV task disables editing and deletion', (
    tester,
  ) async {
    await _pumpDetails(
      tester,
      nextcloudTaskCollectionCapabilities.asReadOnly(),
      providerOverride: BusyProvider.nextcloud,
      accountIdOverride: 'nextcloud:alex',
      repository: _FakeTasksRepository(accountId: 'nextcloud:alex'),
    );

    final titleField = tester.widget<TextField>(find.byType(TextField).first);
    expect(titleField.enabled, isFalse);
    expect(find.text('Delete Task'), findsNothing);
    expect(
      tester
          .widget<ElevatedButton>(
            find.ancestor(
              of: find.text('Save'),
              matching: find.byType(ElevatedButton),
            ),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('recurring DAV task occurrence remains read-only', (
    tester,
  ) async {
    await _pumpDetails(
      tester,
      nextcloudTaskCollectionCapabilities,
      providerOverride: BusyProvider.nextcloud,
      accountIdOverride: 'nextcloud:alex',
      repository: _FakeTasksRepository(
        accountId: 'nextcloud:alex',
        recurrenceIdKey: 'UTC:2026-06-06T14:30:00.000Z',
      ),
    );

    expect(
      tester.widget<TextField>(find.byType(TextField).first).enabled,
      isFalse,
    );
    expect(find.text('Delete Task'), findsNothing);
  });

  testWidgets('Cancel and Save use natural-width themed controls', (
    tester,
  ) async {
    await _pumpDetails(tester, microsoftTaskCollectionCapabilities);

    expect(
      find.ancestor(
        of: find.text('Cancel'),
        matching: find.byType(FilledButton),
      ),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.text('Save'),
        matching: find.byType(ElevatedButton),
      ),
      findsOneWidget,
    );
    final cancelButton = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Cancel'),
        matching: find.byType(FilledButton),
      ),
    );
    final saveButton = tester.widget<ElevatedButton>(
      find.ancestor(
        of: find.text('Save'),
        matching: find.byType(ElevatedButton),
      ),
    );
    expect(cancelButton.style?.fixedSize, isNull);
    expect(cancelButton.style?.minimumSize, isNull);
    expect(saveButton.style?.fixedSize, isNull);
    expect(saveButton.style?.minimumSize, isNull);
  });

  testWidgets('task editor groups use the contextual semantic card layer', (
    tester,
  ) async {
    final theme = BusyMaxYaruTheme.build(
      brightness: Brightness.dark,
      accentColor: const Color(0xFF3584E4),
    );
    final colors = theme.extension<BusyMaxSurfaceColors>()!;

    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      theme: theme,
      modalEditorSurface: true,
    );

    final groupedMaterials = tester.widgetList<Material>(
      find.descendant(
        of: find.byType(BusyMaxGroupedSurface),
        matching: find.byWidgetPredicate(
          (widget) => widget is Material && widget.color == colors.card,
        ),
      ),
    );
    expect(groupedMaterials, isNotEmpty);
    expect(colors.groupedSurface.a, lessThan(1));
    expect(colors.card.a, 1);
    expect(
      groupedMaterials.every((material) => material.color?.a == 1),
      isTrue,
    );
    expect(
      Color.alphaBlend(colors.groupedSurface, colors.window).toARGB32(),
      colors.card.toARGB32(),
    );
  });

  testWidgets('task selectors use native combo-row triggers', (tester) async {
    final theme = BusyMaxYaruTheme.build(
      brightness: Brightness.dark,
      accentColor: const Color(0xFF3584E4),
    );
    final colors = theme.extension<BusyMaxSurfaceColors>()!;
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      theme: theme,
      modalEditorSurface: true,
    );

    final comboRows = find.byType(BusyMaxComboRow<String>);
    final comboCount = comboRows.evaluate().length;
    expect(comboCount, greaterThanOrEqualTo(2));
    expect(
      find.descendant(
        of: comboRows,
        matching: find.byType(BusyMaxMenuButton<String>),
      ),
      findsNWidgets(comboCount),
    );
    expect(
      find.descendant(
        of: comboRows,
        matching: find.byWidgetPredicate(
          (widget) => widget is ButtonStyleButton && widget is! IconButton,
        ),
      ),
      findsNothing,
    );
    expect(
      find.descendant(of: comboRows, matching: find.byType(OutlinedButton)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: comboRows,
        matching: find.byType(YaruPopupMenuButton),
      ),
      findsNothing,
    );
    final triggers = find.descendant(
      of: comboRows,
      matching: find.byWidgetPredicate(
        (widget) => widget is YaruListTile && widget.focusNode != null,
      ),
    );
    expect(triggers, findsNWidgets(comboCount));
    for (var index = 0; index < comboCount; index += 1) {
      final triggerFinder = triggers.at(index);
      final trigger = tester.widget<YaruListTile>(triggerFinder);
      expect(trigger.onTap, isNotNull);
      expect(
        trigger.hoverColor,
        busyMaxRowHoverColor(tester.element(triggerFinder)),
      );
      final restingSurface = tester.widget<Material>(
        find
            .descendant(of: triggerFinder, matching: find.byType(Material))
            .first,
      );
      expect(restingSurface.type, MaterialType.canvas);
      expect(restingSurface.color, Colors.transparent);
      expect(restingSurface.color, isNot(colors.control));
    }
  });

  for (final locale in [const Locale('en'), const Locale('ar')]) {
    testWidgets('task editor actions follow the reading direction in $locale', (
      tester,
    ) async {
      await _pumpDetails(
        tester,
        microsoftTaskCollectionCapabilities,
        locale: locale,
      );
      final header = find.byType(BusyMaxEditorHeader);
      final editor = find.byType(TaskDetailsEditor);
      expect(
        tester.getSize(editor).width,
        tester.getSize(find.byType(TaskDetailsPane)).width,
      );
      final buttons = find.descendant(
        of: header,
        matching: find.byWidgetPredicate(
          (w) => w is ButtonStyleButton && w is! IconButton,
        ),
      );
      expect(buttons, findsNWidgets(2));
      final first = tester.getCenter(buttons.first).dx;
      final last = tester.getCenter(buttons.last).dx;
      expect(
        first,
        locale.languageCode == 'ar' ? greaterThan(last) : lessThan(last),
      );
    });
  }

  testWidgets('editor actions keep native height without forced width', (
    tester,
  ) async {
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      theme: BusyMaxYaruTheme.build(
        brightness: Brightness.light,
        accentColor: const Color(0xFF3584E4),
      ),
    );

    expect(
      tester.getSize(_headerButtonFinder(tester, 'Cancel')).height,
      kYaruButtonHeight,
    );
    expect(
      tester.getSize(_headerButtonFinder(tester, 'Save')).height,
      kYaruButtonHeight,
    );
  });

  testWidgets('header places Cancel before centered title and Save after', (
    tester,
  ) async {
    await _pumpDetails(tester, microsoftTaskCollectionCapabilities);

    final cancelLeft = tester.getTopLeft(find.text('Cancel')).dx;
    final titleCenter = tester.getCenter(find.text('Edit Task')).dx;
    final saveLeft = tester.getTopLeft(find.text('Save')).dx;
    final paneCenter = tester.getSize(find.byType(TaskDetailsPane)).width / 2;

    expect(cancelLeft, lessThan(titleCenter));
    expect(titleCenter, closeTo(paneCenter, 24));
    expect(saveLeft, greaterThan(titleCenter));
  });

  testWidgets('Save is disabled with unchanged valid draft', (tester) async {
    final repository = _FakeTasksRepository();
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      repository: repository,
    );

    expect(_headerButtonOnPressed(tester, 'Save'), isNull);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repository.patches, isEmpty);
  });

  testWidgets('editing title enables Save', (tester) async {
    await _pumpDetails(tester, microsoftTaskCollectionCapabilities);

    await tester.enterText(find.byType(TextField).first, 'Renamed task');
    await tester.pump();

    expect(_headerButtonOnPressed(tester, 'Save'), isNotNull);
  });

  testWidgets('Nextcloud due-before-start task explains and blocks Save', (
    tester,
  ) async {
    final repository = _FakeTasksRepository(
      accountId: 'nextcloud:alex',
      dueUtc: '2026-08-09',
      microsoftDueDateTime: '2026-08-09',
      microsoftStartDateTime: '2026-08-10',
    );
    await _pumpDetails(
      tester,
      nextcloudTaskCollectionCapabilities,
      providerOverride: BusyProvider.nextcloud,
      accountIdOverride: 'nextcloud:alex',
      repository: repository,
    );

    await tester.enterText(find.byType(TextField).first, 'Renamed task');
    await tester.pump();

    expect(find.text('Due must not be before start.'), findsOneWidget);
    expect(find.byKey(const ValueKey('task-schedule-error')), findsOneWidget);
    expect(_headerButtonOnPressed(tester, 'Save'), isNull);
  });

  testWidgets('Cancel discards draft without patching', (tester) async {
    final repository = _FakeTasksRepository();
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      repository: repository,
    );

    await tester.enterText(find.byType(TextField).first, 'Unsaved task');
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    expect(repository.patches, isEmpty);
  });

  testWidgets('Save sends patch with changed fields only', (tester) async {
    final repository = _FakeTasksRepository();
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      repository: repository,
    );

    await tester.enterText(find.byType(TextField).first, 'Renamed task');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repository.patches, hasLength(1));
    expect(repository.patches.single.fields, {'title': 'Renamed task'});
  });

  testWidgets('Ctrl+S saves a dirty task editor', (tester) async {
    final repository = _FakeTasksRepository();
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      repository: repository,
    );

    await tester.enterText(find.byType(TextField).first, 'Renamed task');
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(repository.patches, hasLength(1));
    expect(repository.patches.single.fields, {'title': 'Renamed task'});
  });

  testWidgets(
    'invalid visible due time disables Save and Ctrl+S and makes Cancel confirm',
    (tester) async {
      final repository = _FakeTasksRepository();
      var closed = false;
      await _pumpDetails(
        tester,
        microsoftTaskCollectionCapabilities,
        repository: repository,
        onClose: () => closed = true,
      );

      final dueTime = _labeledTextFormFieldFinder('Due time');
      await tester.enterText(dueTime, 'not a time');
      await tester.pump();

      expect(_headerButtonOnPressed(tester, 'Save'), isNull);
      expect(
        find.text(
          MaterialLocalizations.of(tester.element(dueTime)).invalidTimeLabel,
        ),
        findsOneWidget,
      );

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(repository.patches, isEmpty);
      expect(closed, isFalse);

      await tester.tap(_headerButtonFinder(tester, 'Cancel'));
      await tester.pumpAndSettle();

      expect(closed, isFalse);
      expect(find.text('Discard changes?'), findsOneWidget);

      await tester.tap(_confirmDialogButton('Discard'));
      await tester.pumpAndSettle();

      expect(closed, isTrue);
      expect(repository.patches, isEmpty);
    },
  );

  testWidgets('Save closes editor after successful save', (tester) async {
    final repository = _FakeTasksRepository();
    var closed = false;
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      repository: repository,
      onClose: () {
        closed = true;
      },
    );

    await tester.enterText(find.byType(TextField).first, 'Renamed task');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repository.patches, hasLength(1));
    expect(closed, isTrue);
  });

  testWidgets('after Save, edited title remains visible and Save is disabled', (
    tester,
  ) async {
    final repository = _FakeTasksRepository();
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      repository: repository,
    );

    await tester.enterText(find.byType(TextField).first, 'Renamed task');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repository.patches, hasLength(1));
    expect(_firstTextFieldText(tester), 'Renamed task');
    expect(_headerButtonOnPressed(tester, 'Save'), isNull);
  });

  testWidgets('resizing reuses the task subscription and closing releases it', (
    tester,
  ) async {
    final repository = _SwitchingTasksRepository();
    addTearDown(repository.dispose);
    await _pumpSwitchingDetails(tester, repository, taskId: 'task-1');
    repository.emit(_switchTask('task-1', 'Task to watch'));
    await tester.pumpAndSettle();
    expect(repository.isWatching('task-1'), isTrue);
    for (final width in [850.0, 1050.0, 980.0]) {
      tester.view.physicalSize = Size(width, 1400);
      await tester.pumpAndSettle();
    }
    expect(repository.taskSubscriptions, 1);
    expect(repository.categorySubscriptions, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(repository.isWatching('task-1'), isFalse);
  });

  testWidgets('same task stream update reloads editor when draft is clean', (
    tester,
  ) async {
    final repository = _SwitchingTasksRepository();
    addTearDown(repository.dispose);
    await _pumpSwitchingDetails(tester, repository, taskId: 'task-1');
    repository.emit(_switchTask('task-1', 'Old task'));
    await tester.pumpAndSettle();

    repository.emit(_switchTask('task-1', 'Updated task'));
    await tester.pumpAndSettle();

    expect(_firstTextFieldText(tester), 'Updated task');
  });

  testWidgets('same task stream update does not overwrite unsaved draft', (
    tester,
  ) async {
    final repository = _SwitchingTasksRepository();
    addTearDown(repository.dispose);
    await _pumpSwitchingDetails(tester, repository, taskId: 'task-1');
    repository.emit(_switchTask('task-1', 'Old task'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Unsaved task');
    await tester.pump();
    repository.emit(_switchTask('task-1', 'Repository update'));
    await tester.pumpAndSettle();

    expect(_firstTextFieldText(tester), 'Unsaved task');
  });

  testWidgets('dirty task switch prompts discard and cancel keeps old draft', (
    tester,
  ) async {
    final repository = _SwitchingTasksRepository();
    addTearDown(repository.dispose);
    TaskEntity? restoredTask;
    await _pumpSwitchingDetails(
      tester,
      repository,
      taskId: 'task-1',
      onTaskSwitchCancelled: (task) => restoredTask = task,
    );
    repository.emit(_switchTask('task-1', 'Old task'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Unsaved task');
    await tester.pump();

    await _pumpSwitchingDetails(
      tester,
      repository,
      taskId: 'task-2',
      onTaskSwitchCancelled: (task) => restoredTask = task,
    );
    repository.emit(_switchTask('task-2', 'New task'));
    await tester.pumpAndSettle();

    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(_confirmDialogButton('Cancel'));
    await tester.pumpAndSettle();

    expect(restoredTask?.id, 'task-1');
    expect(_firstTextFieldText(tester), 'Unsaved task');
  });

  testWidgets('dirty task switch confirms discard and loads new task', (
    tester,
  ) async {
    final repository = _SwitchingTasksRepository();
    addTearDown(repository.dispose);
    await _pumpSwitchingDetails(tester, repository, taskId: 'task-1');
    repository.emit(_switchTask('task-1', 'Old task'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Unsaved task');
    await tester.pump();

    await _pumpSwitchingDetails(tester, repository, taskId: 'task-2');
    repository.emit(_switchTask('task-2', 'New task'));
    await tester.pumpAndSettle();

    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    expect(_firstTextFieldText(tester), 'New task');
  });

  testWidgets('invalid visible due time makes a task switch confirm discard', (
    tester,
  ) async {
    final repository = _SwitchingTasksRepository();
    addTearDown(repository.dispose);
    TaskEntity? restoredTask;
    await _pumpSwitchingDetails(
      tester,
      repository,
      taskId: 'task-1',
      onTaskSwitchCancelled: (task) => restoredTask = task,
    );
    repository.emit(_switchTimedTask('task-1', 'Old task'));
    await tester.pumpAndSettle();

    await tester.enterText(
      _labeledTextFormFieldFinder('Due time'),
      'not a time',
    );
    await tester.pump();

    await _pumpSwitchingDetails(
      tester,
      repository,
      taskId: 'task-2',
      onTaskSwitchCancelled: (task) => restoredTask = task,
    );
    repository.emit(_switchTimedTask('task-2', 'New task'));
    await tester.pumpAndSettle();

    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(_confirmDialogButton('Cancel'));
    await tester.pumpAndSettle();

    expect(restoredTask?.id, 'task-1');
    expect(_labeledFieldText(tester, 'Due time'), 'not a time');
  });

  testWidgets('status controls are absent from Task Details', (tester) async {
    await _pumpDetails(tester, microsoftTaskCollectionCapabilities);

    expect(find.text('Open'), findsNothing);
    expect(find.text('Done'), findsNothing);
  });

  testWidgets(
    'shared public DAV task keeps status editable and classification locked',
    (tester) async {
      final task = TaskEntity(
        accountId: 'nextcloud:n',
        taskListId: 'list-1',
        id: 'task-1',
        title: 'Shared task',
        status: 'needsAction',
        providerStatus: 'NEEDS-ACTION',
        taskClassification: 'PUBLIC',
        localDirty: false,
        pendingDelete: false,
        pendingMove: false,
        rawJson: '{}',
        updatedLocalAtUtc: '2026-08-09T00:00:00.000Z',
      );
      await tester.pumpWidget(
        localizedTestApp(
          child: Scaffold(
            body: SingleChildScrollView(
              child: IcalTaskFieldsEditor(
                draft: TaskDetailsDraft.fromTask(task, 'UTC'),
                capabilities: nextcloudTaskCollectionCapabilities
                    .withoutClassificationEditing(),
                enabled: true,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );

      BusyMaxComboRow<String> combo(String title) =>
          tester.widget<BusyMaxComboRow<String>>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is BusyMaxComboRow<String> && widget.title == title,
            ),
          );

      expect(combo('Status').enabled, isTrue);
      expect(combo('Classification').enabled, isFalse);
    },
  );

  testWidgets('no visible timezone helper text or UTC appears', (tester) async {
    await _pumpDetails(tester, microsoftTaskCollectionCapabilities);

    expect(find.textContaining('Time zone:'), findsNothing);
    expect(find.text('UTC'), findsNothing);
    expect(find.textContaining('2026-06-04T07:00:00.0000000'), findsNothing);
  });

  testWidgets('Task Details uses BusyMax grouped rows without section blocks', (
    tester,
  ) async {
    await _pumpDetails(tester, microsoftTaskCollectionCapabilities);

    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(TaskDetailsPane), findsOneWidget);
    expect(find.byType(YaruDialogTitleBar), findsNothing);
    expect(find.byType(YaruTitleBar), findsNothing);
    expect(find.byType(YaruSection), findsNothing);
    expect(find.byType(BusyMaxGroupedList), findsWidgets);
    expect(find.byType(BusyMaxActionRow), findsWidgets);
    expect(find.byType(BusyMaxCalendarValueRow), findsWidgets);
    expect(find.byType(YaruListTile), findsWidgets);
  });

  testWidgets('Task Details section labels use shared section typography', (
    tester,
  ) async {
    await _pumpDetails(tester, microsoftTaskCollectionCapabilities);

    final dueText = tester.widget<Text>(find.text('Due'));
    final context = tester.element(find.text('Due'));

    expect(dueText.style, busyMaxSectionHeaderStyle(context));
  });

  testWidgets('missing task closes pane without placeholder flash', (
    tester,
  ) async {
    var closed = false;
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      repository: _FakeTasksRepository(missingTask: true),
      onClose: () {
        closed = true;
      },
    );

    expect(find.byType(YaruInfoBox), findsNothing);
    expect(find.byType(TaskDetailsEditor), findsNothing);
    expect(closed, isTrue);
  });

  testWidgets('stale task data is hidden while switching selection', (
    tester,
  ) async {
    final repository = _SwitchingTasksRepository();
    addTearDown(repository.dispose);
    await _pumpSwitchingDetails(tester, repository, taskId: 'task-1');
    repository.emit(
      TaskEntity(
        accountId: 'microsoft:m',
        taskListId: 'list-1',
        id: 'task-1',
        title: 'Old task',
        localDirty: false,
        pendingDelete: false,
        pendingMove: false,
        rawJson: '{}',
        updatedLocalAtUtc: '2026-06-04T00:00:00.000Z',
        status: 'needsAction',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Old task'), findsOneWidget);

    await _pumpSwitchingDetails(tester, repository, taskId: 'task-2');
    await tester.pump();

    expect(find.text('Old task'), findsNothing);
    expect(find.byType(TaskDetailsEditor), findsNothing);
  });

  testWidgets('English 24-hour setting displays localized 24-hour time', (
    tester,
  ) async {
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      alwaysUse24HourFormat: true,
    );

    expect(_labeledFieldText(tester, 'Due date'), 'Jun 6, 2026');
    expect(_labeledFieldText(tester, 'Start date'), 'Jun 4, 2026');
    expect(
      _labeledFieldText(tester, 'Due time'),
      _withVancouverTimeZone('14:30'),
    );
    expect(_labeledTextFormFieldFinder('Due date'), findsOneWidget);
    expect(_labeledTextFormFieldFinder('Due time'), findsOneWidget);
    expect(find.text('14:30:00'), findsNothing);
  });

  testWidgets('English 12-hour setting displays localized AM/PM time', (
    tester,
  ) async {
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      alwaysUse24HourFormat: false,
    );

    expect(_labeledFieldText(tester, 'Start date'), 'Jun 4, 2026');
    expect(
      _labeledFieldText(tester, 'Due time'),
      _withVancouverTimeZone('2:30 PM'),
    );
    expect(_labeledTextFormFieldFinder('Start date'), findsOneWidget);
    expect(_labeledTextFormFieldFinder('Due time'), findsOneWidget);
    expect(find.text('Jun 4, 2026 · 7:00 AM'), findsNothing);
  });

  testWidgets('German locale does not display English month names', (
    tester,
  ) async {
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      locale: const Locale('de'),
      alwaysUse24HourFormat: true,
    );

    expect(_renderedDateFieldTexts(tester), ['6. Juni 2026', '4. Juni 2026']);
    expect(find.textContaining('June'), findsNothing);
    expect(find.textContaining('Jun 4'), findsNothing);
  });

  testWidgets('French locale does not display English month names', (
    tester,
  ) async {
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      locale: const Locale('fr'),
      alwaysUse24HourFormat: true,
    );

    expect(_renderedDateFieldTexts(tester), ['6 juin 2026', '4 juin 2026']);
    expect(find.textContaining('June'), findsNothing);
    expect(find.textContaining('Jun 4'), findsNothing);
  });

  testWidgets('Spanish locale does not display English month names', (
    tester,
  ) async {
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      locale: const Locale('es'),
      alwaysUse24HourFormat: true,
    );

    expect(_renderedDateFieldTexts(tester), ['6 jun 2026', '4 jun 2026']);
    expect(find.textContaining('June'), findsNothing);
    expect(find.textContaining('Jun 4'), findsNothing);
  });

  testWidgets('dateTimeDisplay comes from localization resources', (
    tester,
  ) async {
    await tester.pumpWidget(
      localizedTestApp(
        locale: const Locale('fr'),
        alwaysUse24HourFormat: true,
        child: Builder(
          builder: (context) {
            return Text(
              formatDesktopDateTime(context, '2026-06-04T07:00:00.0000000'),
            );
          },
        ),
      ),
    );

    expect(find.text('4 juin 2026 à 07:00'), findsOneWidget);
    expect(find.text('4 juin 2026 · 07:00'), findsNothing);
  });

  testWidgets('Google keeps unsupported fields out of main editor by default', (
    tester,
  ) async {
    await _pumpDetails(tester, googleTaskCollectionCapabilities);

    expect(find.text('Due'), findsOneWidget);
    expect(_dateRowFinder('Due date'), findsOneWidget);
    expect(find.text('All day'), findsNothing);
    expect(find.text('Time slot'), findsNothing);
    expect(_timeRowFinder('Due time'), findsNothing);
    expect(find.text('Start'), findsNothing);
    expect(_dateRowFinder('Start date'), findsNothing);
    expect(find.text('Reminder'), findsNothing);
    expect(find.text('Repeat'), findsNothing);
    expect(find.text('Organization'), findsNothing);
    expect(find.text('Provider features'), findsNothing);
    expect(
      find.text('Some fields are not supported by this provider.'),
      findsNothing,
    );
  });

  testWidgets('Google generated account id is not shown in editor', (
    tester,
  ) async {
    await _pumpDetails(
      tester,
      googleTaskCollectionCapabilities,
      accountIdOverride: 'google-generated-local-id',
      includeAccountIdentity: false,
    );

    expect(find.textContaining('google-'), findsNothing);
    expect(find.text('Google Tasks'), findsWidgets);
  });

  testWidgets(
    'opaque Microsoft account id waits for and preserves stored provider',
    (tester) async {
      final accounts = StreamController<List<AccountEntity>>();
      addTearDown(accounts.close);
      const accountId = 'opaque-account-id';

      await _pumpDetails(
        tester,
        microsoftTaskCollectionCapabilities,
        accountIdOverride: accountId,
        accountsStream: accounts.stream,
      );

      expect(find.byType(TaskDetailsEditor), findsNothing);

      accounts.add([
        const AccountEntity(
          id: accountId,
          provider: BusyProvider.microsoft,
          authority: 'https://login.microsoftonline.com/common',
          providerAccountId: accountId,
          authState: 'signed_in',
          displayName: 'Microsoft User',
          email: 'microsoft@example.com',
        ),
      ]);
      await tester.pumpAndSettle();

      expect(find.text('Start'), findsOneWidget);
      expect(find.text('Reminder'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'Unsaved task');
      await tester.pump();
      accounts.add(const []);
      await tester.pumpAndSettle();

      expect(find.text('Unsaved task'), findsOneWidget);
      expect(find.text('Start'), findsOneWidget);
      expect(find.text('Reminder'), findsOneWidget);
    },
  );

  testWidgets(
    'account stream errors preserve the pane and definitive removal closes it',
    (tester) async {
      final accounts = StreamController<List<AccountEntity>>();
      addTearDown(accounts.close);
      const accountId = 'opaque-account-id';
      var closeCalls = 0;

      await _pumpDetails(
        tester,
        microsoftTaskCollectionCapabilities,
        accountIdOverride: accountId,
        accountsStream: accounts.stream,
        onClose: () => closeCalls += 1,
      );

      expect(closeCalls, 0);
      accounts.add([
        const AccountEntity(
          id: accountId,
          provider: BusyProvider.microsoft,
          authority: 'https://login.microsoftonline.com/common',
          providerAccountId: accountId,
          authState: 'signed_in',
          displayName: 'Microsoft User',
          email: 'microsoft@example.com',
        ),
      ]);
      await tester.pumpAndSettle();
      expect(find.byType(TaskDetailsEditor), findsOneWidget);

      accounts.addError(StateError('temporary account stream failure'));
      await tester.pumpAndSettle();
      expect(find.byType(TaskDetailsEditor), findsOneWidget);
      expect(closeCalls, 0);

      accounts.add(const []);
      await tester.pumpAndSettle();
      expect(closeCalls, 1);
      expect(find.byType(TaskDetailsEditor), findsNothing);
    },
  );

  testWidgets('unsupported provider text is not rendered for Google', (
    tester,
  ) async {
    await _pumpDetails(tester, googleTaskCollectionCapabilities);

    expect(find.text('Provider features'), findsNothing);
    expect(find.text('Not supported by Google Tasks.'), findsNothing);
    expect(_dateRowFinder('Start date'), findsNothing);
    expect(_timeRowFinder('Start time'), findsNothing);
    expect(find.text('Add Reminder'), findsNothing);
    expect(find.text('Importance'), findsNothing);
    expect(find.text('Categories'), findsNothing);
  });

  testWidgets(
    'Microsoft shows Due, Start, Reminder, Repeat, and Organization',
    (tester) async {
      await _pumpDetails(tester, microsoftTaskCollectionCapabilities);

      expect(find.text('Due'), findsOneWidget);
      expect(find.text('Start'), findsOneWidget);
      expect(find.text('Reminder'), findsOneWidget);
      expect(find.text('Repeat'), findsOneWidget);
      expect(find.text('Organization'), findsOneWidget);
      expect(find.text('Provider features'), findsNothing);
    },
  );

  testWidgets('Microsoft categories can be added and removed as tags', (
    tester,
  ) async {
    final repository = _FakeTasksRepository();
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      repository: repository,
    );

    expect(find.widgetWithText(InputChip, 'Home'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Add category'), findsOneWidget);

    await tester.tap(find.text('Add category'));
    await tester.pump();
    expect(find.byType(YaruAutocomplete<String>), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('task-category-input')),
      'Work',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(find.text('Work'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete Home'));
    await tester.pump();

    expect(find.text('Home'), findsNothing);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repository.patches, hasLength(1));
    expect(repository.patches.single.fields['categories'], ['Work']);
  });

  testWidgets('Microsoft category suggestions use Yaru autocomplete', (
    tester,
  ) async {
    final repository = _FakeTasksRepository(
      categorySuggestions: const ['Home', 'Work', 'Workshop'],
    );
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      repository: repository,
    );

    await tester.tap(find.text('Add category'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('task-category-input')), 'wo');
    await tester.pumpAndSettle();
    final input = find.byKey(const Key('task-category-input'));
    final field = tester.widget<TextField>(input);
    expect(find.byType(YaruAutocomplete<String>), findsOneWidget);
    expect(field.decoration?.border, isNull);
    expect(field.decoration?.focusedBorder, isNull);
    expect(
      tester.getTopLeft(find.text('Work').last).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(input).dy - 1),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repository.patches.single.fields['categories'], [
      'Home',
      'Workshop',
    ]);
  });

  testWidgets('Due group appears before separate Start group', (tester) async {
    await _pumpDetails(tester, microsoftTaskCollectionCapabilities);

    final dueTop = tester.getTopLeft(find.text('Due')).dy;
    final startTop = tester.getTopLeft(find.text('Start')).dy;
    final dueDateTop = tester.getTopLeft(_dateRowFinder('Due date')).dy;
    final startDateTop = tester.getTopLeft(_dateRowFinder('Start date')).dy;

    expect(dueTop, lessThan(dueDateTop));
    expect(dueDateTop, lessThan(startTop));
    expect(startTop, lessThan(startDateTop));
  });

  testWidgets('Reminder absent state shows centered Add Reminder', (
    tester,
  ) async {
    await _pumpDetails(tester, microsoftTaskCollectionCapabilities);

    expect(find.text('Add Reminder'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('Add Reminder'),
        matching: find.byType(Center),
      ),
      findsOneWidget,
    );
    expect(find.byType(YaruSwitch), findsNothing);
  });

  testWidgets('reminder uses date and time rows when enabled', (tester) async {
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      reminderOn: true,
      alwaysUse24HourFormat: true,
    );

    expect(_dateRowFinder('Reminder date'), findsOneWidget);
    expect(_timeRowFinder('Reminder time'), findsOneWidget);
    expect(_labeledFieldText(tester, 'Reminder date'), 'Jun 5, 2026');
    expect(
      _labeledFieldText(tester, 'Reminder time'),
      _withVancouverTimeZone('09:15'),
    );
    expect(_labeledTextFormFieldFinder('Reminder date'), findsOneWidget);
    expect(_labeledTextFormFieldFinder('Reminder time'), findsOneWidget);
    expect(find.textContaining('Time zone:'), findsNothing);
    expect(find.text('UTC'), findsNothing);
  });

  testWidgets('delete action is separated and destructive', (tester) async {
    await _pumpDetails(tester, microsoftTaskCollectionCapabilities);

    await tester.scrollUntilVisible(
      find.text('Delete Task'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    final deleteRow = tester.widget<BusyMaxActionRow>(
      find
          .ancestor(
            of: find.text('Delete Task'),
            matching: find.byType(BusyMaxActionRow),
          )
          .first,
    );
    expect(deleteRow.onTap, isNotNull);
  });

  testWidgets('Delete prompts and deletes the current task', (tester) async {
    final repository = _FakeTasksRepository();
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      repository: repository,
    );

    _focusEditorShortcuts(tester);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();

    expect(find.byType(BusyMaxConfirmDialog), findsOneWidget);
    await tester.tap(_confirmDialogButton('Delete'));
    await tester.pumpAndSettle();

    expect(repository.deleteCalls, 1);
  });

  testWidgets('Backspace in a task text field does not prompt delete', (
    tester,
  ) async {
    final repository = _FakeTasksRepository();
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      repository: repository,
    );

    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pumpAndSettle();

    expect(find.byType(BusyMaxConfirmDialog), findsNothing);
    expect(repository.deleteCalls, 0);
  });

  testWidgets('metadata is not shown in Edit Task', (tester) async {
    await _pumpDetails(tester, microsoftTaskCollectionCapabilities);

    expect(find.text('Metadata'), findsNothing);
    expect(find.text('task-1'), findsNothing);
    expect(find.text('etag'), findsNothing);
  });

  testWidgets('list move unsupported explanation is not rendered', (
    tester,
  ) async {
    await _pumpDetails(tester, microsoftTaskCollectionCapabilities);

    expect(
      find.text(
        'Moving between lists is not supported for Microsoft To Do accounts in this version.',
      ),
      findsNothing,
    );

    final listRow = find
        .ancestor(
          of: find.text('List'),
          matching: find.byType(BusyMaxActionRow),
        )
        .first;
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer();
    addTearDown(gesture.removePointer);
    await gesture.moveTo(tester.getCenter(listRow));
    await tester.pump(const Duration(seconds: 1));

    expect(
      find.text(
        'Moving between lists is not supported for Microsoft To Do accounts in this version.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('due date opens in-window date picker', (tester) async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_nativePickerChannel, (call) async {
          calls.add(call);
          return null;
        });
    await _pumpDetails(tester, microsoftTaskCollectionCapabilities);

    await _openDatePicker(tester, 'Due date');

    expect(tester.takeException(), isNull);
    expect(calls, isEmpty);
    expect(find.byType(BusyMaxContentPopoverSurface), findsOneWidget);
    expect(find.byType(CalendarDatePicker), findsNothing);
    expect(find.text('June'), findsOneWidget);
    expect(_labeledFieldText(tester, 'Due date'), 'Jun 6, 2026');
  });

  testWidgets('date value row can use in-window picker', (tester) async {
    String? changed;

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: DesktopDateValueRow(
            label: 'Due date',
            date: '2026-06-06',
            onChanged: (date) => changed = date,
          ),
        ),
      ),
    );

    await _openDatePicker(tester, 'Due date');

    expect(find.byType(BusyMaxContentPopoverSurface), findsOneWidget);
    expect(find.byType(CalendarDatePicker), findsNothing);
    expect(_labeledFieldText(tester, 'Due date'), 'Jun 6, 2026');

    await tester.tap(
      find
          .descendant(
            of: find.byType(BusyMaxContentPopoverSurface),
            matching: find.text('6'),
          )
          .first,
    );
    await tester.pumpAndSettle();

    expect(changed, '2026-06-06');
    expect(tester.takeException(), isNull);
  });

  testWidgets('in-window date picker opens empty date on today', (
    tester,
  ) async {
    String? changed;
    final now = DateTime.now();
    final today =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';

    await tester.pumpWidget(
      localizedTestApp(
        child: Scaffold(
          body: DesktopDateValueRow(
            label: 'Due date',
            date: null,
            onChanged: (date) => changed = date,
          ),
        ),
      ),
    );

    await _openDatePicker(tester, 'Due date');
    final todayTooltip = DateFormat('EEEE, MMMM d, yyyy').format(now);
    await tester.tap(find.byTooltip(todayTooltip));
    await tester.pumpAndSettle();

    expect(changed, today);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'due time uses an inline labeled field without a picker channel',
    (tester) async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_nativePickerChannel, (call) async {
            calls.add(call);
            return null;
          });
      await _pumpDetails(
        tester,
        microsoftTaskCollectionCapabilities,
        alwaysUse24HourFormat: false,
      );

      expect(_labeledTextFormFieldFinder('Due time'), findsOneWidget);
      expect(
        _labeledFieldText(tester, 'Due time'),
        _withVancouverTimeZone('2:30 PM'),
      );
      expect(find.byType(BusyMaxContentPopoverSurface), findsNothing);

      expect(tester.takeException(), isNull);
      expect(calls, isEmpty);
    },
  );

  testWidgets('Microsoft task scheduled mode can be switched to all-day', (
    tester,
  ) async {
    final repository = _FakeTasksRepository();
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      repository: repository,
    );

    expect(find.byType(BusyMaxTimeModeRow), findsOneWidget);
    expect(find.text('All day'), findsOneWidget);
    expect(find.text('Time slot'), findsOneWidget);
    expect(_timeRowFinder('Due time'), findsOneWidget);
    expect(_timeRowFinder('Start time'), findsOneWidget);

    await tester.tap(find.text('All day'));
    await tester.pumpAndSettle();

    expect(_timeRowFinder('Due time'), findsNothing);
    expect(_timeRowFinder('Start time'), findsNothing);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repository.patches, hasLength(1));
    final fields = repository.patches.single.fields;
    expect(fields.containsKey('due'), isFalse);
    expect(fields['microsoftDueDateTime'], {
      'dateTime': '2026-06-06',
      'timeZone': 'America/Vancouver',
    });
    expect(fields['microsoftStartDateTime'], {
      'dateTime': '2026-06-04',
      'timeZone': 'UTC',
    });
  });

  testWidgets('all-day mode clears stale invalid scheduled-time state', (
    tester,
  ) async {
    final repository = _FakeTasksRepository();
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      repository: repository,
    );

    await tester.enterText(
      _labeledTextFormFieldFinder('Due time'),
      'not a time',
    );
    await tester.pump();
    expect(_headerButtonOnPressed(tester, 'Save'), isNull);

    await tester.tap(find.text('All day'));
    await tester.pumpAndSettle();

    expect(_timeRowFinder('Due time'), findsNothing);
    expect(_timeRowFinder('Start time'), findsNothing);
    expect(_headerButtonOnPressed(tester, 'Save'), isNotNull);

    await tester.tap(_headerButtonFinder(tester, 'Save'));
    await tester.pumpAndSettle();

    expect(repository.patches, hasLength(1));
  });

  testWidgets(
    'Microsoft all-day scheduled tasks can be switched to time slot',
    (tester) async {
      final repository = _FakeTasksRepository(
        microsoftDueDateTime: '2026-06-06',
        microsoftStartDateTime: '2026-06-04',
      );
      await _pumpDetails(
        tester,
        microsoftTaskCollectionCapabilities,
        repository: repository,
      );

      expect(find.byType(BusyMaxTimeModeRow), findsOneWidget);
      expect(_timeRowFinder('Due time'), findsNothing);
      expect(_timeRowFinder('Start time'), findsNothing);

      await tester.tap(find.text('Time slot'));
      await tester.pumpAndSettle();

      expect(_timeRowFinder('Due time'), findsOneWidget);
      expect(_timeRowFinder('Start time'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(repository.patches, hasLength(1));
      expect(repository.patches.single.fields['microsoftDueDateTime'], {
        'dateTime': '2026-06-06T09:00:00',
        'timeZone': 'America/Vancouver',
      });
      expect(repository.patches.single.fields['microsoftStartDateTime'], {
        'dateTime': '2026-06-04T09:00:00',
        'timeZone': 'UTC',
      });
    },
  );

  testWidgets('Microsoft midnight task stays in time slot mode', (
    tester,
  ) async {
    final repository = _FakeTasksRepository(
      microsoftDueDateTime: '2026-06-06T00:00:00',
      microsoftStartDateTime: '2026-06-04T00:00:00',
    );
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      repository: repository,
    );

    expect(find.byType(BusyMaxTimeModeRow), findsOneWidget);
    expect(_timeRowFinder('Due time'), findsOneWidget);
    expect(_timeRowFinder('Start time'), findsOneWidget);
    expect(find.text('All day'), findsOneWidget);
    expect(find.text('Time slot'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repository.patches, isEmpty);
  });

  testWidgets('populated time field renders its floating label and value', (
    tester,
  ) async {
    await _pumpDetails(tester, microsoftTaskCollectionCapabilities);
    final field = _labeledTextFormFieldFinder('Due time');
    final label = find.text('Due time');

    expect(field, findsOneWidget);
    expect(label, findsOneWidget);
    expect(
      _labeledFieldText(tester, 'Due time'),
      _withVancouverTimeZone('2:30 PM'),
    );
    expect(tester.getCenter(label).dy, lessThan(tester.getCenter(field).dy));
  });

  testWidgets(
    'empty time field stays empty and floats its label when focused',
    (tester) async {
      await tester.pumpWidget(
        localizedTestApp(
          alwaysUse24HourFormat: true,
          child: Scaffold(
            body: DesktopTimeField(
              label: 'Due time',
              time: null,
              onChanged: (_) {},
            ),
          ),
        ),
      );

      expect(find.byType(DesktopTimeField), findsOneWidget);
      expect(find.text('None'), findsNothing);
      final field = _labeledTextFormFieldFinder('Due time');
      final label = find.text('Due time');
      final restingLabelTop = tester.getTopLeft(label).dy;

      expect(_labeledFieldText(tester, 'Due time'), isEmpty);

      await tester.tap(field);
      await tester.pumpAndSettle();

      expect(_labeledFieldText(tester, 'Due time'), isEmpty);
      expect(tester.getTopLeft(label).dy, lessThan(restingLabelTop));
    },
  );

  testWidgets('time field accepts midnight input', (tester) async {
    String? changed;
    await tester.pumpWidget(
      localizedTestApp(
        alwaysUse24HourFormat: true,
        child: Scaffold(
          body: _ControlledTimeField(
            label: 'Due time',
            initialTime: '09:30',
            onChanged: (time) => changed = time,
          ),
        ),
      ),
    );

    await _enterTime(tester, label: 'Due time', value: '00:00');

    expect(changed, '00:00');
    expect(_labeledFieldText(tester, 'Due time'), '00:00');
    expect(tester.takeException(), isNull);
  });

  testWidgets('time field accepts a complete localized time value', (
    tester,
  ) async {
    String? changed;
    await tester.pumpWidget(
      localizedTestApp(
        alwaysUse24HourFormat: true,
        child: Scaffold(
          body: _ControlledTimeField(
            label: 'Due time',
            initialTime: null,
            onChanged: (time) => changed = time,
          ),
        ),
      ),
    );

    await _enterTime(tester, label: 'Due time', value: '05:17');

    expect(changed, '05:17');
    expect(_labeledFieldText(tester, 'Due time'), '05:17');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Microsoft payload still includes time zone on Save', (
    tester,
  ) async {
    final repository = _FakeTasksRepository();
    await _pumpDetails(
      tester,
      microsoftTaskCollectionCapabilities,
      alwaysUse24HourFormat: true,
      repository: repository,
    );

    await _openDatePicker(tester, 'Due date');
    await tester.tap(
      find
          .descendant(
            of: find.byType(BusyMaxContentPopoverSurface),
            matching: find.text('15'),
          )
          .first,
    );
    await tester.pumpAndSettle();

    expect(repository.patches, isEmpty);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repository.patches, hasLength(1));
    expect(
      repository.patches.single.fields['microsoftDueTimeZone'],
      'America/Vancouver',
    );
  });

  testWidgets('date field does not render a Flutter calendar grid', (
    tester,
  ) async {
    await _pumpDetails(tester, microsoftTaskCollectionCapabilities);

    await _openDatePicker(tester, 'Due date');

    expect(find.byType(CalendarDatePicker), findsNothing);
    expect(find.text('June 2026'), findsNothing);
    expect(find.byType(BusyMaxContentPopoverSurface), findsOneWidget);
  });
}

Finder _confirmDialogButton(String label) {
  return find.descendant(
    of: find.byType(BusyMaxConfirmDialog),
    matching: find.text(label),
  );
}

Future<void> _pumpDetails(
  WidgetTester tester,
  TaskCollectionCapabilities capabilities, {
  Locale locale = const Locale('en'),
  bool? alwaysUse24HourFormat,
  bool reminderOn = false,
  TasksRepository? repository,
  VoidCallback? onClose,
  String? accountIdOverride,
  bool includeAccountIdentity = true,
  String? displayName,
  String? email,
  Stream<List<AccountEntity>>? accountsStream,
  ThemeData? theme,
  bool modalEditorSurface = false,
  BusyProvider? providerOverride,
  AppDatabase? database,
  AuthRepository? authRepository,
}) async {
  final accountId =
      accountIdOverride ??
      (capabilities.supportsDueTime ? 'microsoft:m' : 'google:g');
  final provider =
      providerOverride ??
      (capabilities.supportsDueTime
          ? BusyProvider.microsoft
          : BusyProvider.google);
  final accountDisplayName = includeAccountIdentity
      ? displayName ??
            (capabilities.supportsDueTime ? 'Microsoft User' : 'Google User')
      : displayName;
  final accountEmail = includeAccountIdentity
      ? email ??
            (capabilities.supportsDueTime
                ? 'microsoft@example.com'
                : 'google@example.com')
      : email;
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (database == null)
          authorizationGenerationReaderProvider.overrideWithValue(
            (_) async => 0,
          ),
        testDatabaseOverride(database),
        if (authRepository != null)
          authRepositoryProvider.overrideWithValue(authRepository),
        selectedAccountProvider.overrideWithValue(
          AccountEntity(
            id: accountId,
            provider: provider,
            authority: _testAuthority(provider),
            providerAccountId: accountId,
            authState: 'signed_in',
            displayName: accountDisplayName,
            email: accountEmail,
          ),
        ),
        selectedAccountCapabilitiesProvider.overrideWithValue(capabilities),
        davTaskCollectionCapabilitiesProvider.overrideWith(
          (ref, key) => Stream.value(capabilities),
        ),
        davCollectionsStreamProvider.overrideWith(
          (ref) => Stream.value(const []),
        ),
        localTimeZoneProvider.overrideWithValue('UTC'),
        accountsStreamProvider.overrideWith((ref) {
          return accountsStream ??
              Stream.value([
                AccountEntity(
                  id: accountId,
                  provider: provider,
                  authority: _testAuthority(provider),
                  providerAccountId: accountId,
                  authState: 'signed_in',
                  displayName: accountDisplayName,
                  email: accountEmail,
                ),
              ]);
        }),
        tasksRepositoryForAccountProvider.overrideWith((ref, requestedId) {
          expect(requestedId, accountId);
          return repository ??
              _FakeTasksRepository(
                accountId: requestedId,
                reminderOn: reminderOn,
              );
        }),
        taskListsRepositoryForAccountProvider.overrideWith((ref, requestedId) {
          expect(requestedId, accountId);
          return _FakeTaskListsRepository(accountId: requestedId);
        }),
      ],
      child: localizedTestApp(
        locale: locale,
        alwaysUse24HourFormat: alwaysUse24HourFormat,
        theme: theme,
        child: Scaffold(
          body: modalEditorSurface
              ? BusyMaxModalEditorSurface(
                  maxWidth: 640,
                  maxHeight: 1000,
                  child: TaskDetailsPane(
                    accountId: accountId,
                    taskListId: 'list-1',
                    taskId: 'task-1',
                    onClose: onClose,
                  ),
                )
              : TaskDetailsPane(
                  accountId: accountId,
                  taskListId: 'list-1',
                  taskId: 'task-1',
                  onClose: onClose,
                ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpSwitchingDetails(
  WidgetTester tester,
  _SwitchingTasksRepository repository, {
  required String taskId,
  ValueChanged<TaskEntity>? onTaskSwitchCancelled,
}) async {
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        testDatabaseOverride(),
        localTimeZoneProvider.overrideWithValue('UTC'),
        davCollectionsStreamProvider.overrideWith(
          (ref) => Stream.value(const []),
        ),
        accountsStreamProvider.overrideWith((ref) {
          return Stream.value([
            const AccountEntity(
              id: 'microsoft:m',
              provider: BusyProvider.microsoft,
              authority: 'https://login.microsoftonline.com/common',
              providerAccountId: 'm',
              authState: 'signed_in',
              displayName: 'Microsoft User',
              email: 'microsoft@example.com',
            ),
          ]);
        }),
        tasksRepositoryForAccountProvider.overrideWith((ref, requestedId) {
          expect(requestedId, 'microsoft:m');
          return repository;
        }),
        taskListsRepositoryForAccountProvider.overrideWith((ref, requestedId) {
          expect(requestedId, 'microsoft:m');
          return const _FakeTaskListsRepository(accountId: 'microsoft:m');
        }),
      ],
      child: localizedTestApp(
        child: Scaffold(
          body: TaskDetailsPane(
            accountId: 'microsoft:m',
            taskListId: 'list-1',
            taskId: taskId,
            onTaskSwitchCancelled: onTaskSwitchCancelled,
          ),
        ),
      ),
    ),
  );
}

Object? _headerButtonOnPressed(WidgetTester tester, String label) {
  final button = tester.widget<ButtonStyleButton>(
    _headerButtonFinder(tester, label),
  );
  return button.onPressed;
}

Finder _headerButtonFinder(WidgetTester tester, String label) {
  return find
      .ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate(
          (widget) => widget is ButtonStyleButton,
        ),
      )
      .first;
}

String? _firstTextFieldText(WidgetTester tester) {
  return tester
      .widget<TextField>(find.byType(TextField).first)
      .controller
      ?.text;
}

void _focusEditorShortcuts(WidgetTester tester) {
  final focusFinder = find.descendant(
    of: find.byType(TaskDetailsEditor),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Focus &&
          widget.focusNode?.debugLabel == 'Task editor shortcuts',
    ),
  );
  final focusWidget = tester.widget<Focus>(focusFinder);
  focusWidget.focusNode!.requestFocus();
}

Finder _dateRowFinder(String label) {
  return find.byWidgetPredicate(
    (widget) => widget is DesktopDateValueRow && widget.label == label,
  );
}

Finder _timeRowFinder(String label) {
  return find.byWidgetPredicate(
    (widget) => widget is DesktopTimeValueRow && widget.label == label,
  );
}

Finder _labeledTextFormFieldFinder(String label) {
  return find.ancestor(
    of: find.text(label),
    matching: find.byType(TextFormField),
  );
}

String _labeledFieldText(WidgetTester tester, String label) {
  return tester
          .widget<TextFormField>(_labeledTextFormFieldFinder(label).first)
          .controller
          ?.text ??
      '';
}

List<String> _renderedDateFieldTexts(WidgetTester tester) {
  final fields = find.descendant(
    of: find.byType(DesktopDateField),
    matching: find.byType(TextFormField),
  );
  return [
    for (final field in tester.widgetList<TextFormField>(fields))
      field.controller?.text ?? '',
  ];
}

Future<void> _openDatePicker(WidgetTester tester, String label) async {
  final row = _dateRowFinder(label);
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  final calendarIcon = find.descendant(
    of: row,
    matching: find.byIcon(YaruIcons.calendar),
  );
  final button = tester.widget<YaruIconButton>(
    find.ancestor(of: calendarIcon, matching: find.byType(YaruIconButton)),
  );
  button.onPressed?.call();
  await tester.pumpAndSettle();
}

Future<void> _enterTime(
  WidgetTester tester, {
  required String label,
  required String value,
}) async {
  final field = _labeledTextFormFieldFinder(label);
  await tester.tap(field);
  await tester.enterText(field, value);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pump();
}

class _ControlledTimeField extends StatefulWidget {
  const _ControlledTimeField({
    required this.label,
    required this.initialTime,
    required this.onChanged,
  });

  final String label;
  final String? initialTime;
  final ValueChanged<String?> onChanged;

  @override
  State<_ControlledTimeField> createState() => _ControlledTimeFieldState();
}

class _ControlledTimeFieldState extends State<_ControlledTimeField> {
  late String? _time = widget.initialTime;

  @override
  Widget build(BuildContext context) {
    return DesktopTimeField(
      label: widget.label,
      time: _time,
      onChanged: (value) {
        setState(() => _time = value);
        widget.onChanged(value);
      },
    );
  }
}

class _FakeTasksRepository implements TasksRepository {
  _FakeTasksRepository({
    this.accountId = 'microsoft:m',
    this.reminderOn = false,
    this.missingTask = false,
    this.dueUtc = '2026-06-06',
    this.microsoftDueDateTime = '2026-06-06T14:30:00',
    this.microsoftStartDateTime = '2026-06-04T07:00:00.0000000',
    this.categorySuggestions = const [],
    this.recurrenceIdKey,
    this.hierarchy = const TaskHierarchySnapshot(parent: null, subtasks: []),
    this.refreshError,
  });

  final String accountId;
  final bool reminderOn;
  final bool missingTask;
  final String dueUtc;
  final String microsoftDueDateTime;
  final String? microsoftStartDateTime;
  final List<String> categorySuggestions;
  final String? recurrenceIdKey;
  final TaskHierarchySnapshot hierarchy;
  final Object? refreshError;
  final List<TaskPatchInput> patches = [];
  final List<TaskMoveInput> moves = [];
  var deleteCalls = 0;
  var refreshCalls = 0;

  @override
  Future<void> refreshTask(String taskListId, String taskId) async {
    refreshCalls += 1;
    if (refreshError case final error?) {
      throw error;
    }
  }

  @override
  Stream<TaskEntity?> watchTask(String taskListId, String taskId) {
    if (missingTask) {
      return Stream.value(null);
    }
    return Stream.value(
      TaskEntity(
        accountId: accountId,
        taskListId: 'list-1',
        id: 'task-1',
        title: 'Task',
        localDirty: false,
        pendingDelete: false,
        pendingMove: false,
        rawJson: '{}',
        updatedLocalAtUtc: '2026-06-04T00:00:00.000Z',
        recurrenceIdKey: recurrenceIdKey,
        status: 'needsAction',
        dueUtc: dueUtc,
        microsoftDueDateTime: microsoftDueDateTime,
        microsoftDueTimeZone: 'America/Vancouver',
        microsoftStartDateTime: microsoftStartDateTime,
        microsoftStartTimeZone: 'UTC',
        microsoftIsReminderOn: reminderOn,
        microsoftReminderDateTime: reminderOn ? '2026-06-05T09:15:00' : null,
        microsoftReminderTimeZone: 'America/Vancouver',
        importance: 'high',
        categoriesJson: '["Home"]',
      ),
    );
  }

  @override
  Stream<List<String>> watchCategorySuggestions() {
    return Stream.value(categorySuggestions);
  }

  @override
  Stream<TaskHierarchySnapshot> watchTaskHierarchy(
    String taskListId,
    String taskId,
  ) {
    return Stream.value(hierarchy);
  }

  @override
  Future<void> patchTask(
    String taskListId,
    String taskId,
    TaskPatchInput input,
  ) async {
    patches.add(input);
  }

  @override
  Future<void> moveTask(TaskMoveInput input) async {
    moves.add(input);
  }

  @override
  Future<void> deleteTask(
    String taskListId,
    String taskId, {
    bool confirmedAssignedSourceDeletion = false,
  }) async {
    deleteCalls += 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _seedRefreshAccount(AccountsRepository repository) {
  return repository.upsertSignedInAccount(
    id: 'google:g',
    provider: BusyProvider.google,
    grantedScopes: 'tasks calendar',
  );
}

final class _TaskDetailsOAuthGateway implements OAuthGateway {
  @override
  Future<String?> get activeAccountId async => 'google:g';

  @override
  Future<void> cancelSignIn() async {}

  @override
  Future<void> clearLocalSession({String? accountId}) async {}

  @override
  Future<GoogleUserInfo?> fetchUserInfo(OAuthTokenSet tokenSet) async => null;

  @override
  Future<OAuthTokenSet?> readActiveTokenSet() async => null;

  @override
  Future<OAuthTokenSet> refreshActiveToken() {
    throw UnimplementedError();
  }

  @override
  Future<void> revokeAndSignOutAccount(String accountId) async {}

  @override
  Future<void> revokeAuthorization(String accountId) async {}

  @override
  Future<OAuthSignInResult> signIn({String? loginHint}) {
    throw UnimplementedError();
  }
}

class _SwitchingTasksRepository implements TasksRepository {
  int taskSubscriptions = 0;
  int categorySubscriptions = 0;
  final _controllers = <String, StreamController<TaskEntity?>>{};
  final _latest = <String, TaskEntity>{};

  void emit(TaskEntity task) {
    _latest[task.id] = task;
    _controllers
        .putIfAbsent(task.id, () => StreamController<TaskEntity?>.broadcast())
        .add(task);
  }

  bool isWatching(String id) => _controllers[id]?.hasListener ?? false;

  void fail(String id) => _controllers
      .putIfAbsent(id, () => StreamController<TaskEntity?>.broadcast())
      .addError(StateError('synthetic stream failure'));

  void missing(String id) {
    _latest.remove(id);
    _controllers
        .putIfAbsent(id, () => StreamController<TaskEntity?>.broadcast())
        .add(null);
  }

  void dispose() {
    for (final controller in _controllers.values) {
      unawaited(controller.close());
    }
  }

  @override
  Stream<TaskEntity?> watchTask(String taskListId, String taskId) async* {
    taskSubscriptions++;
    final latest = _latest[taskId];
    if (latest != null) {
      yield latest;
    }
    yield* _controllers
        .putIfAbsent(taskId, () => StreamController<TaskEntity?>.broadcast())
        .stream;
  }

  @override
  Stream<TaskHierarchySnapshot> watchTaskHierarchy(
    String taskListId,
    String taskId,
  ) {
    return Stream.value(
      const TaskHierarchySnapshot(parent: null, subtasks: []),
    );
  }

  @override
  Stream<List<String>> watchCategorySuggestions() {
    categorySubscriptions++;
    return Stream.value(const []);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _switchingAttachmentEditor(
  ValueNotifier<TaskEntity?> selection,
  MicrosoftTodoRestApiClient client,
  AttachmentUploadCoordinator coordinator,
) => ProviderScope(
  overrides: [
    testDatabaseOverride(),
    attachmentUploadCoordinatorProvider.overrideWith((ref) => coordinator),
    microsoftTodoApiClientForAccountProvider('microsoft:m')
        .overrideWithValue(client),
    microsoftMasterCategoriesProvider('microsoft:m')
        .overrideWith((ref) async => []),
  ],
  child: localizedTestApp(
    child: Scaffold(
      body: ValueListenableBuilder<TaskEntity?>(
        valueListenable: selection,
        builder: (context, task, _) => task == null
            ? const SizedBox()
            : TaskDetailsEditor(
                task: task,
                provider: BusyProvider.microsoft,
                taskLists: const [
                  TaskListEntity(
                    accountId: 'microsoft:m',
                    id: 'list-1',
                    title: 'Tasks',
                    localDirty: false,
                    pendingDelete: false,
                    rawJson: '{}',
                  ),
                ],
                capabilities: microsoftTaskCollectionCapabilities,
                localTimeZone: 'UTC',
                accountLabel: 'Account',
                onRefresh: () {},
                onSave: (_, _) async {},
                onCreateSubtask: (_) async {},
                onMoveToTop: () {},
                onDelete: () async {},
                onCancel: () {},
              ),
      ),
    ),
  ),
);

TaskEntity _switchTask(String id, String title, {String? assignmentInfoJson}) {
  return TaskEntity(
    accountId: 'microsoft:m',
    taskListId: 'list-1',
    id: id,
    title: title,
    localDirty: false,
    pendingDelete: false,
    pendingMove: false,
    rawJson: '{}',
    updatedLocalAtUtc: '2026-06-04T00:00:00.000Z',
    status: 'needsAction',
    assignmentInfoJson: assignmentInfoJson,
  );
}

Future<void> _drainGraphIo(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
}

Future<void> _pumpAndSettleGraphIo(WidgetTester tester) async {
  await _drainGraphIo(tester);
  await tester.pumpAndSettle();
}

Future<void> _disposeProviderTree(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

TaskEntity _switchTimedTask(String id, String title) {
  return TaskEntity(
    accountId: 'microsoft:m',
    taskListId: 'list-1',
    id: id,
    title: title,
    localDirty: false,
    pendingDelete: false,
    pendingMove: false,
    rawJson: '{}',
    updatedLocalAtUtc: '2026-06-04T00:00:00.000Z',
    status: 'needsAction',
    dueUtc: '2026-06-06',
    microsoftDueDateTime: '2026-06-06T14:30:00',
    microsoftDueTimeZone: 'America/Vancouver',
    microsoftStartDateTime: '2026-06-04T07:00:00',
    microsoftStartTimeZone: 'UTC',
  );
}

class _FakeTaskListsRepository implements TaskListsRepository {
  const _FakeTaskListsRepository({this.accountId = 'microsoft:m'});

  final String accountId;

  @override
  Stream<List<TaskListEntity>> watchTaskLists() {
    return Stream.value([
      TaskListEntity(
        accountId: accountId,
        id: 'list-1',
        title: 'Tasks',
        localDirty: false,
        pendingDelete: false,
        rawJson: '{}',
      ),
      TaskListEntity(
        accountId: 'microsoft:m',
        id: 'list-2',
        title: 'Other',
        localDirty: false,
        pendingDelete: false,
        rawJson: '{}',
      ),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<AppDatabase> _lifecycleEditorDatabase(BusyProvider provider) async {
  final db = AppDatabase.memoryForTests();
  final id = provider == BusyProvider.google ? 'google:g' : 'microsoft:m';
  await db
      .into(db.accounts)
      .insert(
        AccountsCompanion.insert(
          id: id,
          provider: provider.storageValue,
          authority: _testAuthority(provider),
          providerAccountId: 'synthetic',
          credentialKind: 'oauth',
          authState: const Value('signed_in'),
          createdAtUtc: '',
          updatedAtUtc: '',
        ),
      );
  await db.taskListsDao.upsertTaskList(
    TaskListsCompanion.insert(
      accountId: id,
      id: 'list-1',
      title: 'Inbox',
      rawJson: '{}',
      createdLocalAtUtc: '',
      updatedLocalAtUtc: '',
    ),
  );
  await db.tasksDao.upsertTask(
    TasksCompanion.insert(
      accountId: id,
      taskListId: 'list-1',
      id: 'task-1',
      title: 'A',
      notes: const Value('N'),
      updatedUtc: const Value('2026-08-01T00:00:00Z'),
      rawJson: '{"id":"task-1","title":"A","notes":"N","updated":"2026-08-01T00:00:00Z"}',
      createdLocalAtUtc: '',
      updatedLocalAtUtc: '',
    ),
  );
  return db;
}

class _GatedEditorRepository extends TasksRepository {
  _GatedEditorRepository(AppDatabase database)
    : super(database: database, accountId: 'google:g');
  final received = Completer<void>();
  final release = Completer<void>();
  Object? failure;
  var calls = 0;
  @override
  Future<void> patchTask(
    String listId,
    String taskId,
    TaskPatchInput input,
  ) async {
    calls++;
    if (!received.isCompleted) received.complete();
    await release.future;
    if (failure != null) throw failure!;
    await super.patchTask(listId, taskId, input);
  }
}

class _PartialEditorRepository extends TasksRepository {
  _PartialEditorRepository(AppDatabase database)
    : super(database: database, accountId: 'google:g');
  var patchCalls = 0;
  var moveCalls = 0;
  @override
  Future<void> patchTask(String listId, String id, TaskPatchInput input) async {
    patchCalls++;
    await super.patchTask(listId, id, input);
  }

  @override
  Future<void> moveTask(TaskMoveInput input) async {
    if (++moveCalls == 1) throw StateError('synthetic move failure');
    await super.moveTask(input);
  }
}
