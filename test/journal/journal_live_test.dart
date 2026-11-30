import 'dart:convert';
import 'dart:io';

import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/calendar_providers/calendar_mutation.dart';
import 'package:busymax/src/core/http/request_dispatch_exception.dart';
import 'package:busymax/src/core/secrets/secret_store.dart';
import 'package:busymax/src/dav/dav_provider_profile.dart';
import 'package:busymax/src/dav/dav_errors.dart';
import 'package:busymax/src/dav/discovery/dav_discovery_repository.dart';
import 'package:busymax/src/dav/discovery/dav_discovery_service.dart';
import 'package:busymax/src/dav/http/dav_http_transport.dart';
import 'package:busymax/src/dav/ical/dav_native_export.dart';
import 'package:busymax/src/dav/ical/dav_native_import.dart';
import 'package:busymax/src/dav/ical/ical_document.dart';
import 'package:busymax/src/dav/ical/ical_semantics.dart';
import 'package:busymax/src/dav/mutation/dav_conditional_mutation_service.dart';
import 'package:busymax/src/dav/mutation/dav_collection_administration.dart';
import 'package:busymax/src/dav/nextcloud/nextcloud_collection_service.dart';
import 'package:busymax/src/dav/nextcloud/nextcloud_dav_context.dart';
import 'package:busymax/src/dav/xml/dav_xml.dart';
import 'package:xml/xml.dart';
import 'package:busymax/src/dav/mutation/dav_conflict_repository.dart';
import 'package:busymax/src/dav/mutation/dav_mutation_patch.dart';
import 'package:busymax/src/dav/mutation/dav_pending_operations.dart';
import 'package:busymax/src/dav/storage/dav_object_repository.dart';
import 'package:busymax/src/dav/sync/dav_collection_remote_client.dart';
import 'package:busymax/src/dav/sync/dav_sync_engine.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/features/accounts/domain/account_connection_state.dart';
import 'package:busymax/src/features/calendar/data/calendar_repository.dart';
import 'package:busymax/src/features/connectivity/network_connectivity_service.dart';
import 'package:busymax/src/features/notifications/notification_reconciler.dart';
import 'package:busymax/src/features/sync/sync_auth_error.dart';
import 'package:busymax/src/features/tasks/data/tasks_repository.dart';
import 'package:busymax/src/features/tasks/domain/dav_task_assignment_draft.dart';
import 'package:busymax/src/dav/nextcloud/nextcloud_scheduling_policy.dart';
import 'package:busymax/src/journal/journal_component.dart';
import 'package:busymax/src/journal/journal_repository.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:drift/drift.dart' show BooleanExpressionOperators, Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:uuid/uuid.dart';

import '../support/journal_http_trace.dart';

void main() {
  final fixture = Platform.environment['BUSYMAX_JOURNAL_LIVE_FIXTURE'];
  final cases = [
    for (final provider in [BusyProvider.caldav, BusyProvider.nextcloud])
      for (final workflow in [
        'CRUD',
        'recovery',
        'move',
        'attachment-conflict',
        'task-assignment',
        if (provider == BusyProvider.nextcloud) 'event-delivery',
        'task-delivery',
        'structured-event',
        'structured-task',
        'structured-journal',
      ])
        (provider, workflow),
  ];
  for (final (provider, workflow) in cases) {
    final recurrenceRecovery = workflow == 'recovery';
    final moveWorkflow = workflow == 'move';
    final deliveryWorkflow = workflow.endsWith('-delivery');
    final structuredType = switch (workflow) {
      'structured-event' => 'VEVENT',
      'structured-task' => 'VTODO',
      'structured-journal' => 'VJOURNAL',
      _ => null,
    };
    test(
      switch (workflow) {
        'recovery' =>
          'journal range and historical queue recovery with independent HTTPS readback on ${provider.name}',
        'task-assignment' =>
          'task assignments use discovered permissions and authenticated readback on ${provider.name}',
        'task-delivery' =>
          'independent task assignment delivery and reply on ${provider.name}',
        'event-delivery' =>
          'independent event invitation delivery and reply on ${provider.name}',
        'structured-event' || 'structured-task' || 'structured-journal' =>
          'structured $structuredType participant readback on ${provider.name}',
        'attachment-conflict' =>
          'journal attachment reapply preserves peer deletion on ${provider.name}',
        'move' =>
          'journal MOVE, conflict, and restart reconciliation with independent HTTPS readback on ${provider.name}',
        _ =>
          'journal durable CRUD with independent HTTPS readback on ${provider.name}',
      },
      () async {
        final specs = jsonDecode(File(fixture!).readAsStringSync()) as Map;
        final spec = specs[provider.storageValue] as Map;
        final authority = Uri.parse(spec['authority'] as String);
        expect(authority.scheme, 'https');
        final principal = spec['username'] as String;
        final password = spec['password'] as String;
        final ca = spec['caFile'] as String;
        final SecretRecord secret = provider == BusyProvider.caldav
            ? CalDavSecretRecord(
                serviceAuthority: authority,
                username: principal,
                password: password,
              )
            : NextcloudSecretRecord(
                canonicalServer: authority,
                loginName: principal,
                appPassword: password,
              );
        final credentialAuthority =
            (secret as DavCertificateCredential).certificateAuthority;
        http.Client client() => IOClient(
          HttpClient(
            context: SecurityContext(withTrustedRoots: true)
              ..setTrustedCertificates(ca),
          ),
        );
        final mutations = <(String, Uri, Map<String, String>)>[];
        final accountClient = _JournalMutationClient(client(), mutations);
        final peer = client();
        addTearDown(accountClient.close);
        addTearDown(peer.close);
        final auth = base64Encode(utf8.encode('$principal:$password'));
        Future<http.Response> request(
          String method,
          Uri target, {
          String? body,
          Map<String, String> headers = const {},
          String? asIdentity,
        }) async {
          expect(target.origin, authority.origin);
          final message = http.Request(method, target)
            ..followRedirects = false
            ..headers.addAll({
              'Authorization': 'Basic ${asIdentity ?? auth}',
              ...headers,
            });
          if (body != null) message.body = body;
          return http.Response.fromStream(await peer.send(message));
        }

        const accountId = 'live-journal-test';
        final directory = await Directory.systemTemp.createTemp(
          'journal-live-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final file = File('${directory.path}/app.db');
        var database = AppDatabase(NativeDatabase(file));
        addTearDown(() => database.close());
        await database
            .into(database.accounts)
            .insert(
              AccountsCompanion.insert(
                id: accountId,
                provider: provider.storageValue,
                authority: credentialAuthority.toString(),
                providerAccountId: principal,
                credentialKind: provider == BusyProvider.caldav
                    ? 'caldav_password'
                    : 'nextcloud_app_password',
                authState: Value(AccountConnectionState.connected.storageValue),
                calendarsEnabled: Value(workflow == 'CRUD' || deliveryWorkflow),
                tasksEnabled: Value(
                  workflow == 'CRUD' || workflow.startsWith('task-'),
                ),
                createdAtUtc: '2026-11-26T00:00:00Z',
                updatedAtUtc: '2026-11-26T00:00:00Z',
              ),
            );
        final profile = davProviderProfile(
          provider,
          caldavServer: authority,
          nextcloudServer: authority,
        );
        final credential = DavBasicCredential(
          username: principal,
          password: password,
        );
        final transport = DavHttpTransport(
          client: accountClient,
          profile: profile,
          accountAuthority: authority,
        );
        final discovery = DavDiscoveryService(
          transport: transport,
          profile: profile,
          accountAuthority: authority,
          accountId: accountId,
          credential: credential,
        );
        final home = (await discovery.discover(correlationId: 'journal-home'))
            .service
            .calendarHomeHref;
        final homeUri = Uri.parse(
          home.toString().endsWith('/') ? '$home' : '$home/',
        );
        final recipient = spec['recipient'] as Map?;
        if (deliveryWorkflow && recipient == null) {
          final options = await request('OPTIONS', homeUri);
          final schedules =
              options.headers['dav']
                  ?.split(',')
                  .map((value) => value.trim())
                  .contains('calendar-auto-schedule') ??
              false;
          stdout.writeln(
            '${provider.name} OPTIONS ${options.statusCode}, calendar-auto-schedule=$schedules',
          );
          markTestSkipped(
            schedules
                ? 'A second independently authenticated scheduling principal is required.'
                : 'The candidate does not advertise CalDAV implicit scheduling.',
          );
          return;
        }
        Future<Uri> createCollection(List<String> types) async {
          final uri = homeUri.resolve('journal-qa-${const Uuid().v4()}/');
          final components = types
              .map((type) => '<c:comp name="$type"/>')
              .join();
          final created = await request(
            'MKCALENDAR',
            uri,
            headers: {'Content-Type': 'application/xml; charset=utf-8'},
            body:
                '''
        <c:mkcalendar xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
          <d:set><d:prop><d:displayname>Journal QA</d:displayname>
          <c:supported-calendar-component-set>$components</c:supported-calendar-component-set>
          </d:prop></d:set>
        </c:mkcalendar>''',
          );
          expect(created.statusCode, 201);
          addTearDown(() async {
            final deleted = await request('DELETE', uri);
            expect(deleted.statusCode, anyOf(200, 204));
          });
          return uri;
        }

        final collectionUri = await createCollection([
          structuredType ??
              switch (workflow) {
                'event-delivery' => 'VEVENT',
                'task-delivery' || 'task-assignment' => 'VTODO',
                _ => 'VJOURNAL',
              },
        ]);
        final destinationUri = moveWorkflow
            ? await createCollection([
                'VJOURNAL',
                if (provider == BusyProvider.nextcloud) ...['VEVENT', 'VTODO'],
              ])
            : null;
        await DavDiscoveryRepository(database: database)
            .commitSuccessfulInventory(
              await discovery.discover(correlationId: 'journal-inventory'),
            );
        final collection =
            (await database.select(database.davCollections).get()).singleWhere(
              (row) => Uri.parse(row.requestUri).path == collectionUri.path,
            );
        Future<void> pull([DavCollection? source]) async {
          final target = source ?? collection;
          await DavSyncEngine(
            database: database,
            objectRepository: DavObjectRepository(database: database),
            remoteClient: DavCollectionHttpClient(
              transport: transport,
              profile: profile,
              accountAuthority: authority,
              accountId: accountId,
              collectionId: target.id,
              collectionUri: Uri.parse(target.requestUri),
              credential: credential,
            ),
            accountId: accountId,
            collectionId: target.id,
            provider: provider,
          ).synchronize(correlationId: 'journal-pull');
        }

        Future<DavReplaySummary> replay({DateTime? now}) =>
            DavPendingOperationsReplayer(
              database: database,
              accountId: accountId,
              nowUtc: now == null ? null : () => now,
              serviceFactory: ({required account, required collection}) async =>
                  DavConditionalMutationService(
                    remoteClient: DavMutationHttpClient(
                      transport: transport,
                      accountId: account.id,
                      collectionId: collection.id,
                      credential: credential,
                    ),
                  ),
            ).replayDueOperations();
        await pull();
        if (structuredType != null) {
          final raw = [
            'BEGIN:VCALENDAR',
            'VERSION:2.0',
            'PRODID:-//BusyMax//QA//EN',
            'BEGIN:$structuredType',
            'UID:participants@example.invalid',
            'DTSTAMP:20261129T130000Z',
            'DTSTART:20261201T120000Z',
            if (structuredType == 'VEVENT') 'DTEND:20261201T130000Z',
            if (structuredType == 'VTODO') 'DUE:20261201T130000Z',
            'SUMMARY:Participant fixture',
            'ORGANIZER;CN=Organizer;SCHEDULE-AGENT=NONE:mailto:organizer@example.invalid',
            'ATTENDEE;CN=Guest;SCHEDULE-AGENT=NONE:mailto:guest@example.invalid',
            'BEGIN:PARTICIPANT',
            'UID:person-1@example.invalid',
            'PARTICIPANT-TYPE:SPEAKER',
            'SUMMARY:Name-only speaker',
            r'DESCRIPTION:Selected talk\, outdoors',
            'URL:https://example.invalid/talk',
            'END:PARTICIPANT',
            for (final (id, role) in [
              ('2', 'CONTACT'),
              ('3', 'PLANNER-CONTACT'),
            ]) ...[
              'BEGIN:PARTICIPANT',
              'UID:person-$id@example.invalid',
              'PARTICIPANT-TYPE:$role',
              'CALENDAR-ADDRESS:mailto:shared@example.invalid',
              'END:PARTICIPANT',
            ],
            'END:$structuredType',
            'END:VCALENDAR',
            '',
          ].join('\r\n');
          final member = collectionUri.resolve('participants.ics');
          final written = await request(
            'PUT',
            member,
            body: raw,
            headers: {'Content-Type': 'text/calendar', 'If-None-Match': '*'},
          );
          final stored = await request('GET', member);
          stdout.writeln(
            '${provider.name} $structuredType structured people PUT ${written.statusCode}, GET ${stored.statusCode}',
          );
          if (written.statusCode >= 400 && written.statusCode < 500) {
            expect(stored.statusCode, 404);
            stdout.writeln(raw);
            stdout.writeln(written.body);
            markTestSkipped(
              'The provider rejected the unchanged RFC 9073 fixture.',
            );
            return;
          }
          expect(written.statusCode, 201);
          expect(stored.statusCode, 200);
          List<String> inventory(String body) =>
              IcalDocument.parse(body).calendarComponents.single
                  .componentsNamed('PARTICIPANT')
                  .map(semanticComponentHash)
                  .toList();
          expect(inventory(stored.body), inventory(raw));
          final updated = await request(
            'PUT',
            member,
            body: stored.body.replaceFirst(
              'SUMMARY:Participant fixture',
              'SUMMARY:Revised fixture',
            ),
            headers: {
              'Content-Type': 'text/calendar',
              'If-Match': stored.headers['etag']!,
            },
          );
          final readback = await request('GET', member);
          expect(updated.statusCode, anyOf(200, 204));
          expect(readback.statusCode, 200);
          expect(inventory(readback.body), inventory(raw));
          stdout.writeln(
            '${provider.name} $structuredType conditional PUT ${updated.statusCode}, GET ${readback.statusCode}, three participant records preserved',
          );
          return;
        }
        if (deliveryWorkflow) {
          final second = recipient!;
          expect(second['authority'], authority.toString());
          expect(second['username'], isNot(principal));
          const recipientId = 'live-assignment-recipient';
          final recipientProfile = davProviderProfile(
            BusyProvider.caldav,
            caldavServer: authority,
          );
          final recipientWrites = <(String, Uri, Map<String, String>)>[];
          final recipientClient = _JournalMutationClient(
            client(),
            recipientWrites,
          );
          addTearDown(recipientClient.close);
          final recipientTransport = DavHttpTransport(
            client: recipientClient,
            profile: recipientProfile,
            accountAuthority: authority,
          );
          final recipientCredential = DavBasicCredential(
            username: second['username'] as String,
            password: second['password'] as String,
          );
          final received = await DavDiscoveryService(
            transport: recipientTransport,
            profile: recipientProfile,
            accountAuthority: authority,
            accountId: recipientId,
            credential: recipientCredential,
          ).discover(correlationId: 'assignment-recipient');
          final verified = await discovery.discover(
            correlationId: 'assignment-organizer',
          );
          expect(
            received.service.principalHref,
            isNot(verified.service.principalHref),
          );
          String mailAddress(Iterable<Uri> values) => values
              .singleWhere((address) => address.scheme == 'mailto')
              .toString();
          final organizerAddress = mailAddress(
            verified.service.calendarUserAddresses,
          );
          final recipientAddress = mailAddress(
            received.service.calendarUserAddresses,
          );
          expect(organizerAddress, isNot(recipientAddress));
          final inbox = received.service.scheduleInboxHref;
          expect(inbox, isNotNull);
          final recipientAuth = base64Encode(
            utf8.encode('${second['username']}:${second['password']}'),
          );
          Future<Map<Uri, http.Response>> copies(
            String uid,
            Iterable<Uri> locations,
          ) async {
            final matches = <Uri, http.Response>{};
            for (final location in locations) {
              final listing = await request(
                'PROPFIND',
                location,
                asIdentity: recipientAuth,
                headers: {'Depth': '1', 'Content-Type': 'application/xml'},
                body: '<d:propfind xmlns:d="DAV:"><d:prop><d:getetag/></d:prop></d:propfind>',
              );
              expect(listing.statusCode, 207);
              for (final href in XmlDocument.parse(
                listing.body,
              ).findAllElements('href', namespaceUri: 'DAV:')) {
                final target = location.resolve(href.innerText);
                if (target.path == location.path || target.path.endsWith('/')) {
                  continue;
                }
                final result = await request(
                  'GET',
                  target,
                  asIdentity: recipientAuth,
                );
                if (result.statusCode == 200 &&
                    result.body.contains('UID:$uid')) {
                  matches[target] = result;
                }
              }
            }
            return matches;
          }

          final now = DateTime.now().toUtc();
          final time = DateTime.utc(now.year, now.month, now.day + 1, 13);
          String wire(DateTime value) => value
              .toIso8601String()
              .replaceAll(RegExp('[-:]'), '')
              .replaceFirst('.000', '');
          final due = wire(time.add(const Duration(hours: 1)));
          final organizerPolicy =
              await NextcloudSchedulingPolicy.loadForProvider(
                database,
                collection,
                provider,
              );
          for (final type in [
            workflow == 'event-delivery' ? 'VEVENT' : 'VTODO',
          ]) {
            final uid = '${const Uuid().v4()}@example.invalid';
            final raw = [
              'BEGIN:VCALENDAR',
              'VERSION:2.0',
              'PRODID:-//BusyMax//QA//EN',
              'BEGIN:$type',
              'UID:$uid',
              'DTSTAMP:${wire(now).split('.').first.replaceFirst(RegExp(r'Z$'), '')}Z',
              'DTSTART:${wire(time)}',
              '${type == 'VEVENT' ? 'DTEND' : 'DUE'}:$due',
              'SEQUENCE:0',
              'SUMMARY:BusyMax scheduling QA',
              'ORGANIZER:$organizerAddress',
              'ATTENDEE;RSVP=TRUE;PARTSTAT=NEEDS-ACTION:$recipientAddress',
              'END:$type',
              'END:VCALENDAR',
              '',
            ].join('\r\n');
            final member = collectionUri.resolve('$uid.ics');
            final written = await request(
              'PUT',
              member,
              body: raw,
              headers: {'Content-Type': 'text/calendar', 'If-None-Match': '*'},
            );
            final stored = await request('GET', member);
            stdout.writeln(
              '${provider.name} $type organizer PUT ${written.statusCode}, GET ${stored.statusCode}, BusyMax invite privilege=${organizerPolicy?.canInvite}',
            );
            expect(written.statusCode, 201);
            expect(stored.statusCode, 200);
            expect(
              IcalDocument.parse(stored.body).calendarComponents.single
                  .firstProperty('ATTENDEE')
                  ?.rawValue,
              recipientAddress,
            );
            final requests = await copies(uid, [inbox!]);
            final receivedItems = await copies(uid, [
              for (final calendar in received.collections)
                if (calendar.eventProjectionEnabled ||
                    calendar.taskProjectionEnabled)
                  calendar.requestUri,
            ]);
            stdout.writeln(
              '${provider.name} $type recipient requests=${requests.length}, calendar copies=${receivedItems.length}',
            );
            if (type == 'VTODO' && requests.isEmpty && receivedItems.isEmpty) {
              markTestSkipped(
                'VTODO was stored, but the independent recipient received no REQUEST or task copy.',
              );
              return;
            }
            expect(
              requests.values.any(
                (value) => value.body.contains('METHOD:REQUEST'),
              ),
              isTrue,
            );
            final result = receivedItems.entries.single;
            final tag = result.value.headers['etag'];
            expect(tag, isNotNull);
            addTearDown(() async {
              final remaining = await copies(uid, [inbox]);
              for (final uri in {...remaining.keys, ...receivedItems.keys}) {
                await request('DELETE', uri, asIdentity: recipientAuth);
              }
            });

            await database
                .into(database.accounts)
                .insert(
                  AccountsCompanion.insert(
                    id: recipientId,
                    provider: BusyProvider.caldav.storageValue,
                    authority: authority.toString(),
                    providerAccountId: recipientCredential.username,
                    credentialKind: 'caldav_password',
                    authState: Value(
                      AccountConnectionState.connected.storageValue,
                    ),
                    calendarsEnabled: const Value(true),
                    tasksEnabled: const Value(true),
                    createdAtUtc: now.toIso8601String(),
                    updatedAtUtc: now.toIso8601String(),
                  ),
                );
            await DavDiscoveryRepository(database: database)
                .commitSuccessfulInventory(received);
            final destinations = await (database.select(
              database.davCollections,
            )..where((row) => row.accountId.equals(recipientId))).get();
            final destination = destinations.singleWhere(
              (row) =>
                  result.key.path.startsWith(Uri.parse(row.requestUri).path),
            );
            final recipientPolicy =
                await NextcloudSchedulingPolicy.loadForProvider(
                  database,
                  destination,
                  BusyProvider.caldav,
                );
            expect(recipientPolicy?.canReply, isTrue);
            await DavSyncEngine(
              database: database,
              objectRepository: DavObjectRepository(database: database),
              remoteClient: DavCollectionHttpClient(
                transport: recipientTransport,
                profile: recipientProfile,
                accountAuthority: authority,
                accountId: recipientId,
                collectionId: destination.id,
                collectionUri: Uri.parse(destination.requestUri),
                credential: recipientCredential,
              ),
              accountId: recipientId,
              collectionId: destination.id,
              provider: BusyProvider.caldav,
            ).synchronize(correlationId: 'assignment-recipient-pull');
            if (type == 'VEVENT') {
              final event =
                  await (database.select(database.calendarEvents)..where(
                        (row) =>
                            row.accountId.equals(recipientId) &
                            row.icalUid.equals(uid),
                      ))
                      .getSingle();
              await CalendarRepository(database: database).respondToLocalEvent(
                event.id,
                CalendarInvitationResponse.accept,
              );
            } else {
              final task =
                  await (database.select(database.tasks)..where(
                        (row) =>
                            row.accountId.equals(recipientId) &
                            row.icalUid.equals(uid),
                      ))
                      .getSingle();
              await TasksRepository(
                database: database,
                accountId: recipientId,
              ).respondToDavTask(
                task.taskListId,
                task.id,
                attendeeAddress: recipientAddress,
                response: DavTaskAssignmentResponse.accept,
                observedRecurrenceIdKey: task.recurrenceIdKey,
              );
            }
            final reply = await DavPendingOperationsReplayer(
              database: database,
              accountId: recipientId,
              serviceFactory: ({required account, required collection}) async =>
                  DavConditionalMutationService(
                    remoteClient: DavMutationHttpClient(
                      transport: recipientTransport,
                      accountId: account.id,
                      collectionId: collection.id,
                      credential: recipientCredential,
                    ),
                  ),
            ).replayDueOperations();
            expect(reply.appliedCount, 1);
            expect(recipientWrites.single.$1, 'PUT');
            expect(recipientWrites.single.$2, result.key);
            expect(recipientWrites.single.$3['if-match'], tag);
            final updated = await request('GET', member);
            expect(updated.statusCode, 200);
            final row = IcalDocument.parse(updated.body)
                .calendarComponents
                .single
                .firstProperty('ATTENDEE');
            expect(row?.parameterValue('PARTSTAT'), 'ACCEPTED');
            stdout.writeln(
              '${provider.name} $type BusyMax generic CalDAV recipient replay applied, organizer GET ${updated.statusCode} observed ACCEPTED',
            );
          }
          return;
        }
        if (workflow == 'task-assignment') {
          final policy = await NextcloudSchedulingPolicy.loadForProvider(
            database,
            collection,
            provider,
          );
          final list = (await database.select(database.taskLists).get())
              .singleWhere((list) => list.davCollectionId == collection.id);
          final tasks = TasksRepository(
            database: database,
            accountId: accountId,
          );
          const assignee = 'mailto:busymax-qa-assignee@example.invalid';
          const draft = TaskCreateInput(
            title: 'Task assignment QA',
            fields: {
              'taskAssignment': {
                'attendees': [
                  {'value': assignee},
                ],
              },
            },
          );
          if (policy?.canInvite != true || policy?.organizerAddress == null) {
            await expectLater(
              tasks.createTask(list.id, draft),
              throwsA(
                isA<DavException>().having(
                  (error) => error.code,
                  'code',
                  'DavTaskAssignmentDenied',
                ),
              ),
            );
            expect(await database.select(database.pendingOps).get(), isEmpty);
            // The isolated provider did not authorize this principal to send
            // assignments. Storage admission is independently tested below.
            const uid = 'task-assignment-fixture@example.invalid';
            final raw = [
              'BEGIN:VCALENDAR',
              'VERSION:2.0',
              'PRODID:-//BusyMax//QA//EN',
              'BEGIN:VTODO',
              'UID:$uid',
              'DTSTAMP:20261129T000000Z',
              'SUMMARY:Task assignment storage',
              'ORGANIZER;SCHEDULE-AGENT=NONE:mailto:busymax-qa-owner@example.invalid',
              'ATTENDEE;ROLE=REQ-PARTICIPANT;SCHEDULE-AGENT=NONE:$assignee',
              'END:VTODO',
              'END:VCALENDAR',
              '',
            ].join('\r\n');
            final member = collectionUri.resolve('assignment-storage.ics');
            final admitted = await request(
              'PUT',
              member,
              body: raw,
              headers: {'Content-Type': 'text/calendar', 'If-None-Match': '*'},
            );
            expect(admitted.statusCode, 201);
            final visible = await request('GET', member);
            expect(visible.statusCode, 200);
            expect(
              IcalDocument.parse(visible.body).calendarComponents.single
                  .firstProperty('ATTENDEE')
                  ?.rawValue,
              assignee,
            );
            stdout.writeln(
              'VTODO attendees stored, assignment authority unavailable on ${provider.name}',
            );
            return;
          }
          await tasks.createTask(list.id, draft);
          expect((await replay()).appliedCount, 1);
          final object = (await database.select(database.davObjects).get())
              .singleWhere((object) => object.collectionId == collection.id);
          final readback = await request('GET', Uri.parse(object.requestUri));
          expect(readback.statusCode, 200);
          final item = IcalDocument.parse(readback.body)
              .calendarComponents
              .single;
          expect(
            item.firstProperty('ORGANIZER')?.rawValue,
            policy!.organizerAddress,
          );
          expect(item.firstProperty('ATTENDEE')?.rawValue, assignee);
          stdout.writeln(
            'VTODO assignment persisted through authenticated DAV replay on ${provider.name}',
          );
          return;
        }
        if (workflow == 'attachment-conflict') {
          final repository = JournalRepository(database);
          const first = 'https://example.invalid/first';
          const second = 'https://example.invalid/second';
          const third = 'https://example.invalid/third';
          const edited = 'https://example.invalid/edited';
          List<DavRawPropertyValue> attachments(List<String> urls) => [
            for (final url in urls) DavRawPropertyValue(value: url),
          ];
          await repository.create(
            collection,
            title: 'Attachment conflict',
            attachments: attachments([first, second, third]),
          );
          expect((await replay()).appliedCount, 1);
          final entry = (await repository.watchEntries().first).singleWhere(
            (entry) => entry.collectionId == collection.id,
          );
          final stored = (await database.select(database.davObjects).get())
              .singleWhere((object) => object.id == entry.davObjectId);
          final uri = Uri.parse(stored.requestUri);
          final baseline = await request('GET', uri);
          expect(baseline.statusCode, 200);
          await repository.edit(await repository.read(entry), [
            DavPatchOperation.replaceRepeatedRaw(
              'ATTACH',
              attachments([edited, second, third]),
            ),
          ]);
          final peerDocument = IcalDocument.parse(baseline.body);
          IcalDocumentPatcher(peerDocument).replaceRepeatedRaw(
            (await repository.read(entry)).key,
            'ATTACH',
            [(value: third, parameters: const <IcalParameter>[])],
          );
          Iterable<String> urls(String raw) =>
              IcalDocument.parse(raw).calendarComponents.single
                  .propertiesNamed('ATTACH')
                  .map((item) => item.rawValue);
          final peerEdit = await request(
            'PUT',
            uri,
            body: peerDocument.serialize(),
            headers: {
              'Content-Type': 'text/calendar',
              'If-Match': baseline.headers['etag']!,
            },
          );
          expect(peerEdit.statusCode, anyOf(201, 204));
          final remote = await request('GET', uri);
          expect(remote.statusCode, 200);
          expect(urls(remote.body), [third]);
          expect(remote.headers['etag'], isNot(baseline.headers['etag']));
          expect((await replay()).conflictCount, 1);
          final conflict = (await DavConflictRepository(
            database: database,
          ).watchUnresolved().first).single;
          await DavConflictResolutionService(database: database)
              .resolve(conflict.id, DavConflictResolution.reapplyLocal);
          await database.close();
          database = AppDatabase(NativeDatabase(file));
          final queued =
              (await database.select(database.pendingOps).get()).single;
          final candidate = DavMutationPatch.fromJsonString(
            queued.mutationPatchJson!,
          ).applyTo(queued.baselineRawIcs!, nowUtc: DateTime.now().toUtc());
          expect(urls(candidate), [edited, third]);
          expect((await replay()).appliedCount, 1);
          final verified = await request('GET', uri);
          expect(verified.statusCode, 200);
          expect(urls(verified.body), [edited, third]);
          return;
        }
        if (workflow == 'CRUD') {
          const color = '#3584e4';
          final changes = {
            const DavPropertyName(appleIcalNamespace, 'calendar-color'): color,
          };
          final secrets = InMemorySecretStore();
          await secrets.saveCredential(accountId, secret);
          Future<void> refreshMetadata() async {
            await DavDiscoveryRepository(database: database)
                .commitSuccessfulInventory(
                  await discovery.discover(correlationId: 'journal-color'),
                );
          }

          if (provider == BusyProvider.nextcloud) {
            final service = NextcloudCollectionService(
              database: database,
              secrets: secrets,
              client: accountClient,
              accountId: accountId,
              requireNetwork: () async {},
              refresh: refreshMetadata,
            );
            expect(
              await service.update(collection.id, changes),
              NextcloudMutationOutcome.committed,
            );
          } else {
            final service = DavCollectionAdministration(
              database: database,
              secrets: secrets,
              client: accountClient,
              accountId: accountId,
              requireNetwork: () async {},
              refresh: refreshMetadata,
            );
            expect(
              await service.update(collection.id, changes),
              DavCollectionAdministrationOutcome.committed,
            );
          }
          final response = await request(
            'PROPFIND',
            collectionUri,
            headers: const {'Depth': '0', 'Content-Type': 'application/xml'},
            body:
                '<d:propfind xmlns:d="DAV:" xmlns:a="$appleIcalNamespace">'
                '<d:prop><a:calendar-color/></d:prop></d:propfind>',
          );
          expect(response.statusCode, 207);
          final remoteColor = XmlDocument.parse(response.body)
              .findAllElements(
                'calendar-color',
                namespaceUri: appleIcalNamespace,
              )
              .single
              .innerText;
          expect(remoteColor.toLowerCase().substring(0, 7), color);
          expect(
            (await JournalRepository(database).listSources())
                .singleWhere((source) => source.id == collection.id)
                .color
                ?.toLowerCase()
                .substring(0, 7),
            color,
          );
        }
        var journals = JournalRepository(database);
        if (destinationUri != null) {
          final destination = (await journals.watchSources().first).singleWhere(
            (row) => Uri.parse(row.requestUri).path == destinationUri.path,
          );
          await pull(destination);
          await _exerciseJournalMoves(
            source: collection,
            destination: destination,
            repository: () => journals,
            database: () => database,
            restart: () async {
              await database.close();
              database = AppDatabase(NativeDatabase(file));
              journals = JournalRepository(database);
            },
            pull: () => pull(),
            replay: replay,
            peer: request,
            client: accountClient,
          );
          return;
        }
        if (recurrenceRecovery) {
          final legacyFile = File('${directory.path}/legacy.db');
          await legacyFile.writeAsBytes(
            gzip.decode(
              File('test/journal/fixtures/legacy-range-v28.sqlite.gz')
                  .readAsBytesSync(),
            ),
          );
          final legacyDatabase = AppDatabase(NativeDatabase(legacyFile));
          final PendingOp legacy;
          try {
            legacy = await legacyDatabase
                .select(legacyDatabase.pendingOps)
                .getSingle();
          } finally {
            await legacyDatabase.close();
          }
          final legacyHref = collectionUri.resolve('legacy-recovery.ics');
          expect(
            (await request(
              'PUT',
              legacyHref,
              body: legacy.baselineRawIcs,
              headers: {'Content-Type': 'text/calendar', 'If-None-Match': '*'},
            )).statusCode,
            201,
          );
          final beforeRecovery = await request('GET', legacyHref);
          expect(beforeRecovery.statusCode, 200);
          await pull();
          final replayedObject =
              await (database.select(database.davObjects)..where(
                    (row) => row.requestUri.equals(legacyHref.toString()),
                  ))
                  .getSingle();
          expect(replayedObject.etag, beforeRecovery.headers['etag']);
          expect(
            replayedObject.rawIcsBody.replaceAll('\r\n', '\n'),
            beforeRecovery.body.replaceAll('\r\n', '\n'),
            reason: 'GET and REPORT must agree apart from XML line endings.',
          );
          await database
              .into(database.pendingOps)
              .insert(
                legacy.copyWith(
                  accountId: accountId,
                  provider: Value(provider.storageValue),
                  davObjectId: Value(replayedObject.id),
                  davCollectionId: Value(collection.id),
                  davCollectionHref: Value(collection.hrefKey),
                  davMemberHref: Value(replayedObject.hrefKey),
                  baselineRawIcs: Value(replayedObject.rawIcsBody),
                  baselineEtag: Value(replayedObject.etag),
                ),
              );
          expect((await replay()).appliedCount, 0);
          final afterBlocked = await request('GET', legacyHref);
          expect(afterBlocked.bodyBytes, beforeRecovery.bodyBytes);
          expect(afterBlocked.headers['etag'], beforeRecovery.headers['etag']);
          // Model a durable failure from a previous attempt whose outcome
          // had been unknown. Diagnostics must use real DAV readback.
          await (database.update(
            database.pendingOps,
          )..where((row) => row.id.equals(legacy.id))).write(
            const PendingOpsCompanion(
              attemptCount: Value(1),
              retryClassification: Value('permanent'),
              lastErrorCode: Value(duplicateJournalPositionCode),
            ),
          );
          await database.close();
          database = AppDatabase(NativeDatabase(file));
          journals = JournalRepository(database);
          final legacyEntry = (await journals.watchEntries().first).singleWhere(
            (row) => row.uid == 'legacy' && row.recurrenceIdKey == null,
          );
          final secrets = InMemorySecretStore();
          await secrets.saveCredential(accountId, secret);
          Future<void> retryInDiagnostics({bool disabled = false}) async {
            final container = ProviderContainer(
              overrides: [
                databaseProvider.overrideWithValue(database),
                secretStoreProvider.overrideWithValue(secrets),
                davAccountHttpClientProvider(accountId)
                    .overrideWithValue(accountClient),
                networkConnectivityMonitorProvider.overrideWith((ref) {
                  final monitor =
                      NetworkConnectivityMonitor.withoutPlatformObservation();
                  ref.onDispose(monitor.dispose);
                  return monitor;
                }),
                notificationReconcilerProvider.overrideWithValue(
                  CallbackNotificationReconciler(() async {}),
                ),
              ],
            );
            try {
              await container
                  .read(pendingOpResolutionServiceForAccountProvider(accountId))
                  .retryNow(legacy.id);
            } on AuthorizationScopedFailure catch (error) {
              fail(
                'Diagnostics retry failed with ${syncFailureDiagnostic(error)}. '
                'DAV requests ${accountClient.trace}.',
              );
            } on StateError {
              if (disabled) rethrow;
              final pending = await database.pendingOpsDao.getOp(legacy.id);
              fail(
                'Diagnostics retry did not finish. Queue state '
                '${pending?.state}, ${pending?.retryClassification}, '
                '${pending?.lastErrorCode}. DAV requests '
                '${accountClient.trace}.',
              );
            } finally {
              container.dispose();
            }
          }

          final source = database.update(database.davCollections)
            ..where((row) => row.id.equals(collection.id));
          mutations.clear();
          accountClient.trace.clear();
          await source.write(
            const DavCollectionsCompanion(journalsSelected: Value(false)),
          );
          await expectLater(
            retryInDiagnostics(disabled: true),
            throwsA(
              isA<StateError>().having(
                (error) => error.message,
                'message',
                'The journal retry did not complete.',
              ),
            ),
          );
          expect(accountClient.trace.toString(), isEmpty);
          expect(await database.pendingOpsDao.getOp(legacy.id), isNotNull);

          await source.write(
            const DavCollectionsCompanion(journalsSelected: Value(true)),
          );
          await retryInDiagnostics();
          final recovery = (await journals.read(legacyEntry)).pendingRecovery!;
          expect(recovery.canReplace, isTrue);
          expect(mutations, isEmpty);
          final reconciled = await request('GET', legacyHref);
          expect(reconciled.bodyBytes, beforeRecovery.bodyBytes);
          expect(reconciled.headers['etag'], beforeRecovery.headers['etag']);
          expect(recovery.operation.state, 'failed');
          expect(
            recovery.operation.mutationPatchJson,
            legacy.mutationPatchJson,
          );
          final groups = DavJournalPendingRecovery.competingComponents(
            IcalSemanticDocument.parse(recovery.invalidCandidate),
          );
          final group = groups.entries.single;
          expect(
            group.value.map((item) => item.summary),
            containsAll(['Original detached entry', 'Offline future edit']),
          );
          await journals.repairPendingUpdate(recovery, {
            group.key: group.value.indexWhere(
              (item) => item.recurrenceRange == 'THISANDFUTURE',
            ),
          });
          await retryInDiagnostics();
          expect(mutations.single.$1, 'PUT');
          expect(mutations.single.$2, legacyHref);
          expect(
            mutations.single.$3['if-match'],
            beforeRecovery.headers['etag'],
          );
          expect(await database.pendingOpsDao.getOp(legacy.id), isNull);
          final corrected = await request('GET', legacyHref);
          expect(corrected.statusCode, 200);
          expect(
            corrected.headers['etag'],
            isNot(beforeRecovery.headers['etag']),
          );
          expect(corrected.body, contains('SUMMARY:Offline future edit'));
          expect(
            corrected.body,
            isNot(contains('SUMMARY:Original detached entry')),
          );
          expect(
            RegExp(
              r'^RECURRENCE-ID;',
              multiLine: true,
            ).allMatches(corrected.body),
            hasLength(1),
          );

          final queuedCreateFile = File('${directory.path}/legacy-create.db');
          await queuedCreateFile.writeAsBytes(
            gzip.decode(
              File('test/journal/fixtures/legacy-create-range-v28.sqlite.gz')
                  .readAsBytesSync(),
            ),
          );
          final queuedCreateDb = AppDatabase(NativeDatabase(queuedCreateFile));
          final PendingOp legacyCreate;
          final DavObject legacyCreateObject;
          try {
            legacyCreate = await queuedCreateDb
                .select(queuedCreateDb.pendingOps)
                .getSingle();
            legacyCreateObject =
                await (queuedCreateDb.select(
                      queuedCreateDb.davObjects,
                    )..where((row) => row.id.equals(legacyCreate.davObjectId!)))
                    .getSingle();
          } finally {
            await queuedCreateDb.close();
          }
          final recordedCreate = jsonDecode(legacyCreate.requestJson) as Map;
          final createHref = collectionUri.resolve(
            recordedCreate['initialMemberName'] as String,
          );
          final localId = await DavObjectRepository(database: database)
              .projectPendingImport(
                accountId: accountId,
                collectionId: collection.id,
                nowUtc: DateTime.utc(2026, 11, 27),
                object: DavPreparedObject.parse(
                  hrefKey: createHref.path,
                  requestUri: createHref,
                  etag: null,
                  contentType: 'text/calendar',
                  rawIcsBody: legacyCreateObject.rawIcsBody,
                ),
              );
          await database
              .into(database.pendingOps)
              .insert(
                legacyCreate.copyWith(
                  accountId: accountId,
                  provider: Value(provider.storageValue),
                  davObjectId: Value(localId),
                  davCollectionId: Value(collection.id),
                  davCollectionHref: Value(collection.hrefKey),
                  davMemberHref: Value(createHref.path),
                ),
              );
          mutations.clear();
          expect((await replay()).appliedCount, 0);
          expect(mutations, isEmpty);
          expect((await request('GET', createHref)).statusCode, 404);
          await database.close();
          database = AppDatabase(NativeDatabase(file));
          journals = JournalRepository(database);
          final newEntry = (await journals.watchEntries().first).singleWhere(
            (row) =>
                row.uid == recordedCreate['uid'] && row.recurrenceIdKey == null,
          );
          final oldCreate = (await journals.read(newEntry)).pendingRecovery!;
          expect(oldCreate.toJson()['requestJson'], legacyCreate.requestJson);
          expect(oldCreate.invalidCandidate, recordedCreate['rawIcs']);
          final snapshot = await DavNativeExportService(database)
              .collectionForReview(accountId, collection.id);
          expect(snapshot.excludedJournalCount, 1);
          expect(
            snapshot.pendingJournalRecoveries.single.toJson(),
            oldCreate.toJson(),
          );
          final oldCompeting = DavJournalPendingRecovery.competingComponents(
            IcalSemanticDocument.parse(oldCreate.invalidCandidate),
          ).entries.single;
          await journals.repairPendingUpdate(oldCreate, {
            oldCompeting.key: oldCompeting.value.indexWhere(
              (item) => item.recurrenceRange == 'THISANDFUTURE',
            ),
          });
          expect(
            (await database.select(database.pendingOps).getSingle()).id,
            legacyCreate.id,
          );
          expect((await replay()).appliedCount, 1);
          expect(mutations.single.$1, 'PUT');
          expect(mutations.single.$2, createHref);
          expect(mutations.single.$3['if-none-match'], '*');
          final created = await request('GET', createHref);
          expect(created.statusCode, 200);
          expect(created.body, contains('SUMMARY:Offline future edit'));
          expect(
            created.body,
            isNot(contains('SUMMARY:Original detached entry')),
          );
          expect(
            RegExp(
              r'^RECURRENCE-ID;',
              multiLine: true,
            ).allMatches(created.body),
            hasLength(1),
          );

          final revisionHref = collectionUri.resolve('series-revision.ics');
          const organizer = 'mailto:journal-author@example.invalid';
          const oldStamp = '20261125T080000Z';
          const seriesUid = 'series-revision-probe';
          final rawSeries = [
            'BEGIN:VCALENDAR',
            'VERSION:2.0',
            'PRODID:-//BusyMax//Test//EN',
            for (final (id, start, sequence) in [
              (null, '20261126T090000Z', 1),
              ('20261127T090000Z', '20261127T110000Z', 3),
              ('20261128T090000Z', '20261128T120000Z', 5),
            ]) ...[
              'BEGIN:VJOURNAL',
              'UID:$seriesUid',
              'DTSTAMP:$oldStamp',
              'LAST-MODIFIED:$oldStamp',
              'SEQUENCE:$sequence',
              if (sequence != 3) 'ORGANIZER:$organizer',
              'DTSTART:$start',
              if (id == null)
                'RRULE:FREQ=DAILY;COUNT=5'
              else
                'RECURRENCE-ID:$id',
              'END:VJOURNAL',
            ],
            'END:VCALENDAR',
            '',
          ].join('\r\n');
          expect(
            (await request(
              'PUT',
              revisionHref,
              body: rawSeries,
              headers: {'Content-Type': 'text/calendar', 'If-None-Match': '*'},
            )).statusCode,
            201,
          );
          await pull();
          final baseline = await request('GET', revisionHref);
          expect(baseline.statusCode, 200);
          await (database.update(
            database.davAccountServices,
          )..where((row) => row.accountId.equals(accountId))).write(
            DavAccountServicesCompanion(
              calendarUserAddressesJson: Value(jsonEncode([organizer])),
            ),
          );
          final master = (await journals.watchEntries().first).singleWhere(
            (entry) => entry.uid == seriesUid && entry.recurrenceIdKey == null,
          );
          journals = JournalRepository(
            database,
            nowUtc: () => DateTime.utc(2026, 11, 28, 9, 10, 11),
          );
          await journals.edit(await journals.read(master), [
            DavPatchOperation.setRaw('DTSTART', '20261126T090000'),
          ]);
          void assertConvertedRevisions(String raw) {
            final components = raw
                .split('BEGIN:VJOURNAL')
                .skip(1)
                .map(
                  (part) => part
                      .split('END:VJOURNAL')
                      .first
                      .split(RegExp(r'\r?\n'))
                      .toSet(),
                )
                .toList();
            expect(components, hasLength(3));
            for (final (id, start, sequence) in [
              (null, '20261126T090000', 2),
              ('20261127T090000', '20261127T110000', 4),
              ('20261128T090000', '20261128T120000', 6),
            ]) {
              final component = components.singleWhere(
                (part) => id == null
                    ? !part.any((line) => line.startsWith('RECURRENCE-ID'))
                    : part.contains('RECURRENCE-ID:$id'),
              );
              expect(
                component,
                containsAll([
                  'DTSTART:$start',
                  'SEQUENCE:$sequence',
                  'DTSTAMP:20261128T091011Z',
                  'LAST-MODIFIED:20261128T091011Z',
                ]),
              );
              expect(component, isNot(contains('DTSTAMP:$oldStamp')));
            }
          }

          final revision = (await journals.read(master)).effectiveRawIcs;
          assertConvertedRevisions(revision);
          await database.close();
          database = AppDatabase(NativeDatabase(file));
          journals = JournalRepository(database);
          expect((await journals.read(master)).effectiveRawIcs, revision);
          mutations.clear();
          expect((await replay()).appliedCount, 1);
          expect(mutations.single.$3['if-match'], baseline.headers['etag']);
          final revisionReadback = await request('GET', revisionHref);
          expect(revisionReadback.statusCode, 200);
          expect(
            revisionReadback.headers['etag'],
            isNot(baseline.headers['etag']),
          );
          assertConvertedRevisions(revisionReadback.body);

          const zone =
              'BEGIN:VTIMEZONE\r\nTZID:QA/Transitions\r\n'
              'BEGIN:STANDARD\r\nDTSTART:20251102T020000\r\n'
              'TZOFFSETFROM:-0700\r\nTZOFFSETTO:-0800\r\nEND:STANDARD\r\n'
              'BEGIN:DAYLIGHT\r\nDTSTART:20260308T020000\r\n'
              'TZOFFSETFROM:-0800\r\nTZOFFSETTO:-0700\r\nEND:DAYLIGHT\r\n'
              'END:VTIMEZONE\r\n';
          for (final (
                mode,
                params,
                zones,
                master,
                anchor,
                moved,
                successor,
                successorStart,
              )
              in [
                (
                  'utc',
                  '',
                  '',
                  '20261126T090000Z',
                  '20261127T090000Z',
                  '20261127T110000Z',
                  '20261128T090000Z',
                  '20261128T110000Z',
                ),
                (
                  'date',
                  ';VALUE=DATE',
                  '',
                  '20261126',
                  '20261127',
                  '20261128',
                  '20261128',
                  '20261129',
                ),
                (
                  'floating',
                  '',
                  '',
                  '20260306T013000',
                  '20260307T013000',
                  '20260307T023000',
                  '20260308T013000',
                  '20260308T023000',
                ),
                (
                  'tzid',
                  ';TZID=QA/Transitions',
                  zone,
                  '20260306T013000',
                  '20260307T013000',
                  '20260307T023000',
                  '20260308T013000',
                  '20260308T023000',
                ),
              ]) {
            final uid = 'single-at-range-$mode';
            final rangeHref = collectionUri.resolve('$uid.ics');
            final rangeBaseline =
                'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//BusyMax//Live range fixture//EN\r\n'
                '${zones}BEGIN:VJOURNAL\r\nUID:$uid\r\nDTSTAMP:20261125T000000Z\r\n'
                'ORGANIZER:mailto:range@example.invalid\r\nSEQUENCE:0\r\n'
                'DTSTART$params:$master\r\nRRULE:FREQ=DAILY;COUNT=5\r\n'
                'DESCRIPTION:Master\r\nEND:VJOURNAL\r\n'
                'BEGIN:VJOURNAL\r\nUID:$uid\r\nDTSTAMP:20261126T000000Z\r\n'
                'ORGANIZER:mailto:range@example.invalid\r\nSEQUENCE:1\r\n'
                'RECURRENCE-ID$params;RANGE=THISANDFUTURE:$anchor\r\n'
                'DTSTART$params:$moved\r\nDESCRIPTION:Future body\r\n'
                'X-QA:range metadata\r\nEND:VJOURNAL\r\nEND:VCALENDAR\r\n';
            final cancellation =
                'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//BusyMax//Live range fixture//EN\r\n'
                'METHOD:CANCEL\r\n${zones}BEGIN:VJOURNAL\r\nUID:$uid\r\n'
                'DTSTAMP:20261127T120000Z\r\nORGANIZER:mailto:range@example.invalid\r\n'
                'SEQUENCE:2\r\nRECURRENCE-ID$params:$anchor\r\n'
                'STATUS:CANCELLED\r\nEND:VJOURNAL\r\nEND:VCALENDAR\r\n';
            final seededRange = await request(
              'PUT',
              rangeHref,
              body: rangeBaseline,
              headers: {'If-None-Match': '*', 'Content-Type': 'text/calendar'},
            );
            expect(seededRange.statusCode, 201, reason: 'seed $mode range');
            await pull();
            final preview = NextcloudNativeImportPreview.parse(
              IcalDocument.parse(cancellation),
            );
            Future<NativeImportItemResult> importCancellation() async =>
                (await DavNativeImportService(database).import(
                  accountId: accountId,
                  collectionId: collection.id,
                  preview: preview,
                )).single;
            expect(
              (await importCancellation()).status,
              NativeImportItemStatus.queued,
            );
            Future<String> exportRange() async =>
                (await DavNativeExportService(database).collection(
                  accountId,
                  collection.id,
                )).singleWhere((item) => item.uid == uid).rawIcs;
            final cancelledRange = await exportRange();
            expect(cancelledRange, isNot(contains('METHOD:')));
            await database.close();
            database = AppDatabase(NativeDatabase(file));
            journals = JournalRepository(database);
            expect(await exportRange(), cancelledRange);
            expect(
              (await importCancellation()).status,
              NativeImportItemStatus.duplicate,
            );
            expect((await replay()).appliedCount, 1);
            final rangeReadback = await request('GET', rangeHref);
            expect(rangeReadback.statusCode, 200);
            final series = rangeReadback.body
                .replaceAll(RegExp(r'\r?\n[ \t]'), '')
                .split('BEGIN:VJOURNAL')
                .skip(1)
                .map(
                  (part) => part
                      .split('END:VJOURNAL')
                      .first
                      .split(RegExp(r'\r?\n'))
                      .toSet(),
                )
                .toList();
            expect(series, hasLength(3), reason: mode);
            bool recurrenceId(
              Set<String> component,
              String value, {
              required bool range,
            }) => component.any(
              (line) =>
                  line.startsWith('RECURRENCE-ID') &&
                  line.endsWith(':$value') &&
                  line.contains(';RANGE=THISANDFUTURE') == range &&
                  (params.isEmpty || line.contains(params)),
            );
            expect(
              series.singleWhere(
                (part) => recurrenceId(part, anchor, range: false),
              ),
              containsAll([
                'STATUS:CANCELLED',
                'DTSTART$params:$moved',
                'SEQUENCE:2',
              ]),
            );
            expect(
              series.singleWhere(
                (part) => recurrenceId(part, successor, range: true),
              ),
              containsAll([
                'DTSTART$params:$successorStart',
                'DESCRIPTION:Future body',
                'X-QA:range metadata',
                'SEQUENCE:1',
              ]),
            );
            expect(rangeReadback.body, isNot(contains('METHOD:')));
          }

          return;
        }
        await journals.create(
          collection,
          title: 'New journal',
          status: 'DRAFT',
          descriptions: [
            const DavRawPropertyValue(value: 'First body'),
            const DavRawPropertyValue(value: 'Second body'),
          ],
        );
        expect(await database.select(database.pendingOps).get(), hasLength(1));
        await database.close();
        database = AppDatabase(NativeDatabase(file));
        journals = JournalRepository(database);
        expect(
          (await journals.watchEntries(collectionId: collection.id).first)
              .single
              .title,
          'New journal',
        );
        expect((await replay()).appliedCount, 1);
        final object = await database.select(database.davObjects).getSingle();
        final href = Uri.parse(object.requestUri);
        final original = await request('GET', href);
        expect(original.statusCode, 200);
        expect(original.headers['etag'], object.etag);
        expect(original.body, contains('BEGIN:VJOURNAL'));
        expect(original.body, contains('DESCRIPTION:First body'));
        expect(original.body, contains('DESCRIPTION:Second body'));
        final peerEdit = await request(
          'PUT',
          href,
          body: original.body
              .replaceFirst(
                'SUMMARY:New journal',
                'SUMMARY;LANGUAGE=fr;X-QA=title:',
              )
              .replaceFirst(
                'STATUS:DRAFT',
                'STATUS;X-QA=status:FINAL\r\nX-JOURNAL:preserved',
              )
              .replaceFirst(
                RegExp(r'DTSTAMP:[^\r\n]+'),
                'DTSTAMP:20261125T080000Z\r\nLAST-MODIFIED:20261125T080000Z',
              ),
          headers: {
            'Content-Type': 'text/calendar; charset=utf-8',
            'If-Match': original.headers['etag']!,
          },
        );
        expect(peerEdit.statusCode, 204);
        await pull();
        final entry =
            (await journals.watchEntries(search: 'second body').first).single;
        expect(entry.status, 'FINAL');
        journals = JournalRepository(
          database,
          nowUtc: () => DateTime.utc(2026, 11, 26, 13),
        );
        await journals.edit(await journals.read(entry), [
          DavPatchOperation.setRaw('STATUS', 'DRAFT', preserveParameters: true),
        ]);
        final emptySummary = (await journals.read(entry)).effectiveRawIcs;
        expect(emptySummary, contains('SUMMARY;LANGUAGE=fr;X-QA=title:\r\n'));
        await journals.edit(await journals.read(entry), [
          DavPatchOperation.setText('SUMMARY', 'Edited journal'),
        ]);
        const titleLine = 'SUMMARY;LANGUAGE=fr;X-QA=title:Edited journal';
        const statusLine = 'STATUS;X-QA=status:DRAFT';
        const stamp = 'DTSTAMP:20261126T130000Z';
        const modified = 'LAST-MODIFIED:20261126T130000Z';
        final pendingRevision = (await journals.read(entry)).effectiveRawIcs;
        for (final expected in [titleLine, statusLine, stamp, modified]) {
          expect(pendingRevision, contains(expected));
        }
        await database.close();
        database = AppDatabase(NativeDatabase(file));
        journals = JournalRepository(database);
        expect((await journals.read(entry)).effectiveRawIcs, pendingRevision);
        expect((await replay()).appliedCount, 1);
        final edited = await request('GET', href);
        expect(edited.statusCode, 200);
        for (final expected in [titleLine, statusLine, stamp, modified]) {
          expect(edited.body, contains(expected));
        }
        expect(edited.body, contains('X-JOURNAL:preserved'));
        expect(edited.body, contains('DESCRIPTION:Second body'));
        await journals.deleteResource(await journals.read(entry));
        expect((await replay()).appliedCount, 1);
        expect((await request('GET', href)).statusCode, 404);
        await pull();
        expect(await journals.watchEntries().first, isEmpty);
        for (final (parameters, start, id, moved, zone) in [
          (';VALUE=DATE', '20261126', '20261127', '20261128', ''),
          ('', '20261126T090000Z', '20261127T090000Z', '20261128T090000Z', ''),
          (
            ';TZID=Europe/Berlin',
            '20261126T090000',
            '20261127T090000',
            '20261128T090000',
            'BEGIN:VTIMEZONE\r\nTZID:Europe/Berlin\r\nBEGIN:STANDARD\r\n'
                'DTSTART:19700101T000000\r\nTZOFFSETFROM:+0100\r\nTZOFFSETTO:+0100\r\n'
                'END:STANDARD\r\nEND:VTIMEZONE\r\n',
          ),
        ]) {
          for (final unsent in [false, true]) {
            for (final cancel in [false, true]) {
              final uid = const Uuid().v4();
              final remote = collectionUri.resolve('range-$uid.ics');
              final raw =
                  'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//BusyMax//QA//EN\r\n$zone'
                  'BEGIN:VJOURNAL\r\nUID:$uid\r\nDTSTAMP:20261126T000000Z\r\n'
                  'DTSTART$parameters:$start\r\nRRULE:FREQ=DAILY;COUNT=5\r\n'
                  'SUMMARY:Series\r\nEND:VJOURNAL\r\n'
                  'BEGIN:VJOURNAL\r\nUID:$uid\r\nDTSTAMP:20261126T000000Z\r\n'
                  'RECURRENCE-ID$parameters:$id\r\nDTSTART$parameters:$moved\r\n'
                  'SUMMARY:Moved\r\nEND:VJOURNAL\r\nEND:VCALENDAR\r\n';
              if (unsent) {
                final result = await DavNativeImportService(database).import(
                  accountId: accountId,
                  collectionId: collection.id,
                  preview: NextcloudNativeImportPreview.parse(
                    IcalDocument.parse(raw),
                  ),
                );
                expect(result.single.status, NativeImportItemStatus.queued);
              } else {
                expect(
                  (await request(
                    'PUT',
                    remote,
                    body: raw,
                    headers: {
                      'Content-Type': 'text/calendar; charset=utf-8',
                      'If-None-Match': '*',
                    },
                  )).statusCode,
                  201,
                );
                await pull();
              }
              final master =
                  (await journals
                          .watchEntries(collectionId: collection.id)
                          .first)
                      .singleWhere(
                        (row) => row.uid == uid && row.recurrenceIdKey == null,
                      );
              final snapshot = await journals.read(master);
              final occurrence = journals
                  .occurrences(snapshot, DateTime.utc(2026, 11))
                  .singleWhere((item) => item.recurrenceId.rawValue == id);
              final promotion = journals.inspectOccurrence(
                snapshot,
                occurrence,
                thisAndFuture: true,
              );
              if (cancel) {
                await journals.cancelOccurrenceRange(promotion);
              } else {
                await journals.editOccurrence(promotion, [
                  DavPatchOperation.setText('SUMMARY', 'Promoted range'),
                ]);
              }
              void verify(String raw) {
                final lines = raw
                    .replaceAll(RegExp(r'\r?\n[ \t]'), '')
                    .split(RegExp(r'\r?\n'));
                final identity = lines
                    .where(
                      (line) =>
                          line.startsWith('RECURRENCE-ID') &&
                          line.endsWith(':$id'),
                    )
                    .single;
                expect(identity, contains('RANGE=THISANDFUTURE'));
                expect(lines, contains('DTSTART$parameters:$moved'));
                expect(
                  lines,
                  contains(
                    cancel ? 'STATUS:CANCELLED' : 'SUMMARY:Promoted range',
                  ),
                );
              }

              verify((await journals.read(master)).effectiveRawIcs);
              await database.close();
              database = AppDatabase(NativeDatabase(file));
              journals = JournalRepository(database);
              final reopened = await journals.read(master);
              verify(reopened.effectiveRawIcs);
              expect(
                journals
                    .occurrences(reopened, DateTime.utc(2026, 11))
                    .where((item) => item.recurrenceId.rawValue == id),
                hasLength(1),
              );
              accountClient.trace.clear();
              final promotedReplay = await replay();
              if (promotedReplay.appliedCount != 1) {
                final pending = await database
                    .select(database.pendingOps)
                    .get();
                final outcomes = pending
                    .map(
                      (op) =>
                          '${op.operationType}/${op.state}/${op.lastErrorCode}',
                    )
                    .join(', ');
                fail(
                  'Replay of range promotion did not apply for '
                  '${parameters.isEmpty ? 'UTC' : parameters}, '
                  'unsent=$unsent, cancel=$cancel. '
                  'Pending outcomes $outcomes. '
                  'DAV requests ${accountClient.trace}.',
                );
              }
              final persisted = await request(
                'GET',
                Uri.parse(
                  (await (database.select(database.davObjects)
                            ..where((row) => row.id.equals(master.davObjectId)))
                          .getSingle())
                      .requestUri,
                ),
              );
              expect(persisted.statusCode, 200);
              verify(persisted.body);
              await journals.deleteResource(await journals.read(master));
              expect((await replay()).appliedCount, 1);
            }
          }
        }
        if (provider == BusyProvider.caldav) {
          final nestedHref = collectionUri.resolve('nested-status.ics');
          const status =
              'BEGIN:VSTATUS\r\nSTATUS:FINAL\r\n'
              'COMMENT:Journal review\r\nEND:VSTATUS';
          const participant =
              'BEGIN:PARTICIPANT\r\nUID:journal-author\r\n'
              'PARTICIPANT-TYPE:CONTACT\r\nCALENDAR-ADDRESS:mailto:journal@example.invalid\r\n'
              'STATUS:FINAL\r\nBEGIN:VSTATUS\r\nSTATUS:FINAL\r\n'
              'COMMENT:Participant review\r\nEND:VSTATUS\r\nEND:PARTICIPANT';
          const nested =
              'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//BusyMax//Live fixture//EN\r\n'
              'BEGIN:VJOURNAL\r\nUID:journal-status-test\r\nDTSTAMP:20261125T080000Z\r\n'
              'DTSTART:20261126T090000Z\r\nRRULE:FREQ=DAILY;COUNT=2\r\n'
              'STATUS:DRAFT\r\nEND:VJOURNAL\r\n'
              'BEGIN:VJOURNAL\r\nUID:journal-status-test\r\nDTSTAMP:20261125T080000Z\r\n'
              'RECURRENCE-ID:20261127T090000Z\r\nDTSTART:20261127T100000Z\r\n'
              'STATUS:FINAL\r\n$status\r\n$participant\r\nEND:VJOURNAL\r\nEND:VCALENDAR\r\n';
          final response = await request(
            'PUT',
            nestedHref,
            body: nested,
            headers: {
              'Content-Type': 'text/calendar; charset=utf-8',
              'If-None-Match': '*',
            },
          );
          expect(response.statusCode, 201);
          await pull();
          final rows = await journals
              .watchEntries(collectionId: collection.id)
              .first;
          final master = rows.singleWhere((row) => row.recurrenceIdKey == null);
          final detached = rows.singleWhere(
            (row) => row.recurrenceIdKey != null,
          );
          await journals.edit(await journals.read(master), [
            DavPatchOperation.setText('SUMMARY', 'Master edited offline'),
          ]);
          await journals.edit(await journals.read(detached), [
            DavPatchOperation.setText('SUMMARY', 'Detached edited offline'),
          ]);
          final pending = await database
              .select(database.pendingOps)
              .getSingle();
          expect(pending.attemptCount, 0);
          expect(pending.mutationPatchJson, contains('VSTATUS'));
          final effective = (await journals.read(detached)).effectiveRawIcs;
          expect(effective, contains(status));
          expect(effective, contains(participant));
          await database.close();
          database = AppDatabase(NativeDatabase(file));
          journals = JournalRepository(database);
          expect((await journals.read(detached)).effectiveRawIcs, effective);
          expect((await replay()).appliedCount, 1);
          final persisted = await request('GET', nestedHref);
          expect(persisted.body, effective);
        }
        if (provider == BusyProvider.nextcloud) {
          final corpusPath =
              Platform.environment['BUSYMAX_JOURNAL_CORPUS'] ??
              '../caldav-server/qualification/fixtures/vjournal/admission-v1.json';
          final corpus = jsonDecode(File(corpusPath).readAsStringSync()) as Map;
          const rejectedIds = {
            'J12-link-uid',
            'J12-link-xml',
            'J12-related-uid',
            'J15-start-end',
            'J15-start-duration',
          };
          String journalBody(String uid, List<String> lines) => [
            'BEGIN:VCALENDAR',
            'VERSION:2.0',
            'PRODID:-//BusyMax//Live fixture//EN',
            'BEGIN:VJOURNAL',
            'UID:$uid',
            'DTSTAMP:20261125T080000Z',
            ...lines,
            'END:VJOURNAL',
            'END:VCALENDAR',
            '',
          ].join('\r\n');
          const calendarHeaders = {
            'Content-Type': 'text/calendar; charset=utf-8',
          };
          final targetCreated = await request(
            'PUT',
            collectionUri.resolve('link-target.ics'),
            body: journalBody('target-fixture', [
              'SUMMARY:Same collection link target',
            ]),
            headers: {...calendarHeaders, 'If-None-Match': '*'},
          );
          expect(targetCreated.statusCode, 201);
          final exercised = <String>{};
          for (final item in (corpus['cases'] as List).cast<Map>()) {
            final id = item['id'] as String;
            if (!rejectedIds.contains(id)) continue;
            final lines = (item['journal'] as List).cast<String>();
            final createUid = 'create-$id';
            final original = journalBody(createUid, lines);
            final preview = NextcloudNativeImportPreview.parse(
              IcalDocument.parse(original),
            );
            final enqueued = preview.resources.single.rawIcs;
            expect(enqueued.replaceAll(RegExp(r'\r\n[ \t]'), ''), original);
            final result = (await DavNativeImportService(database).import(
              accountId: accountId,
              collectionId: collection.id,
              preview: preview,
            )).single;
            expect(result.status, NativeImportItemStatus.queued, reason: id);
            final updateUid = 'update-$id';
            final updateHref = collectionUri.resolve('$updateUid.ics');
            expect(
              (await request(
                'PUT',
                updateHref,
                body: journalBody(updateUid, [
                  'SUMMARY:Before rejected update',
                ]),
                headers: {...calendarHeaders, 'If-None-Match': '*'},
              )).statusCode,
              201,
            );
            final previous = await request('GET', updateHref);
            expect(previous.statusCode, 200);
            await pull();
            Future<DavJournalEntry> entryWithUid(String uid) async =>
                (await journals.watchEntries(collectionId: collection.id).first)
                    .singleWhere((entry) => entry.uid == uid);
            final toUpdate = await entryWithUid(updateUid);
            await journals.edit(await journals.read(toUpdate), [
              for (final property in IcalDocument.parse(
                original,
              ).calendarComponents.single.properties)
                if (!const {'UID', 'DTSTAMP'}.contains(property.name))
                  DavPatchOperation.setRaw(
                    property.name,
                    property.rawValue,
                    parameters: property.parameters,
                  ),
            ]);
            final intendedUpdate = (await journals.read(toUpdate))
                .effectiveRawIcs;
            expect((await replay()).appliedCount, 0, reason: id);
            final create = await entryWithUid(createUid);
            for (final entry in [create, toUpdate]) {
              final pending =
                  await (database.select(database.pendingOps)
                        ..where((p) => p.davObjectId.equals(entry.davObjectId)))
                      .getSingle();
              expect(pending.entityType, 'journal');
              expect(pending.state, anyOf('retry', 'failed'), reason: id);
              expect(pending.lastErrorCode, isNotNull, reason: id);
              if (entry.uid == createUid) {
                expect(
                  (await request(
                    'GET',
                    authority.resolve(pending.davMemberHref!),
                  )).statusCode,
                  404,
                  reason: id,
                );
              }
            }
            final after = await request('GET', updateHref);
            expect(after.statusCode, 200);
            expect(after.bodyBytes, previous.bodyBytes, reason: id);
            expect(after.headers['etag'], previous.headers['etag'], reason: id);
            await database.close();
            database = AppDatabase(NativeDatabase(file));
            journals = JournalRepository(database);
            final exported = await DavNativeExportService(database)
                .collection(accountId, collection.id);
            expect(
              exported.singleWhere((item) => item.uid == createUid).rawIcs,
              enqueued,
              reason: id,
            );
            expect(
              exported.singleWhere((item) => item.uid == updateUid).rawIcs,
              intendedUpdate,
              reason: id,
            );
            expect(
              (await journals.read(await entryWithUid(updateUid)))
                  .effectiveRawIcs,
              intendedUpdate,
            );
            exercised.add(id);
          }
          expect(exercised, rejectedIds);

          final mixedUri = await createCollection([
            'VEVENT',
            'VTODO',
            'VJOURNAL',
          ]);
          await DavDiscoveryRepository(
            database: database,
          ).commitSuccessfulInventory(
            await discovery.discover(correlationId: 'journal-mixed-inventory'),
          );
          final mixed = (await journals.watchSources().first).singleWhere(
            (row) => Uri.parse(row.requestUri).path == mixedUri.path,
          );
          expect(mixed.supportedComponentMask, 11);
          for (final component in ['VEVENT', 'VTODO', 'VJOURNAL']) {
            final member = await request(
              'PUT',
              mixedUri.resolve('$component.ics'),
              body:
                  'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//BusyMax//Live fixture//EN\r\n'
                  'BEGIN:$component\r\nUID:mixed-$component\r\nDTSTAMP:20261125T080000Z\r\n'
                  'DTSTART:20261126T090000Z\r\nEND:$component\r\nEND:VCALENDAR\r\n',
              headers: {
                'Content-Type': 'text/calendar; charset=utf-8',
                'If-None-Match': '*',
              },
            );
            expect(member.statusCode, 201);
          }
          await pull(mixed);
          final members = database.select(database.davObjects)
            ..where((row) => row.collectionId.equals(mixed.id));
          expect(
            (await members.get()).map((row) => row.componentMask),
            unorderedEquals([1, 2, 8]),
          );
          expect(
            (await journals.watchEntries(collectionId: mixed.id).first)
                .single
                .uid,
            'mixed-VJOURNAL',
          );
          final collectionRow = database.select(database.davCollections)
            ..where((row) => row.id.equals(mixed.id));
          final syncToken = (await collectionRow.getSingle()).syncToken;
          expect(syncToken, isNotNull);
          await (database.update(
            database.davCollections,
          )..where((row) => row.id.equals(mixed.id))).write(
            const DavCollectionsCompanion(journalsSelected: Value(false)),
          );
          expect(
            await journals.watchEntries(collectionId: mixed.id).first,
            isEmpty,
          );
          expect(
            (await members.get()).map((row) => row.componentMask),
            unorderedEquals([1, 2, 8]),
          );
          expect((await collectionRow.getSingle()).syncToken, syncToken);
        }
      },
      skip: fixture == null
          ? 'Set BUSYMAX_JOURNAL_LIVE_FIXTURE to private HTTPS fixture configuration.'
          : false,
      timeout: const Timeout(Duration(minutes: 5)),
    );
  }
}

Future<void> _exerciseJournalMoves({
  required DavCollection source,
  required DavCollection destination,
  required JournalRepository Function() repository,
  required AppDatabase Function() database,
  required Future<void> Function() restart,
  required Future<void> Function() pull,
  required Future<DavReplaySummary> Function({DateTime? now}) replay,
  required Future<http.Response> Function(
    String method,
    Uri target, {
    String? body,
    Map<String, String> headers,
  })
  peer,
  required _JournalMutationClient client,
}) async {
  for (final scenario in ['success', 'stale', 'lost-response']) {
    final uid = 'journal-move-$scenario@example.invalid';
    final beforeUri = Uri.parse(source.requestUri).resolve('$scenario.ics');
    final afterUri = Uri.parse(destination.requestUri).resolve('$scenario.ics');
    final body = [
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//BusyMax//Journal MOVE QA//EN',
      'BEGIN:VJOURNAL',
      'UID:$uid',
      'DTSTAMP:20261126T000000Z',
      'DTSTART;VALUE=DATE:20261126',
      'RRULE:FREQ=DAILY;COUNT=3',
      'SUMMARY:Original journal',
      'DESCRIPTION;LANGUAGE=en:Original body',
      'DESCRIPTION;LANGUAGE=fr:Deuxième description',
      'X-BUSYMAX-QA:Retain this field',
      'END:VJOURNAL',
      'BEGIN:VJOURNAL',
      'UID:$uid',
      'DTSTAMP:20261126T000000Z',
      'RECURRENCE-ID;VALUE=DATE:20261127',
      'DTSTART;VALUE=DATE:20261128',
      'SUMMARY:Detached journal',
      'END:VJOURNAL',
      'END:VCALENDAR',
      '',
    ].join('\r\n');
    final put = await peer(
      'PUT',
      beforeUri,
      headers: {'Content-Type': 'text/calendar', 'If-None-Match': '*'},
      body: body,
    );
    expect(put.statusCode, 201);
    final baseline = await peer('GET', beforeUri);
    expect(baseline.statusCode, 200);
    final etag = baseline.headers['etag'];
    expect(etag, isNotNull);
    await pull();

    final entry =
        (await repository().watchEntries(collectionId: source.id).first)
            .singleWhere(
              (entry) => entry.uid == uid && entry.recurrenceIdKey == null,
            );
    await repository().move(await repository().read(entry), destination);
    final pending = (await database().select(database().pendingOps).get())
        .singleWhere((operation) => operation.davObjectId == entry.davObjectId);
    expect(pending.operationType, 'dav.move');
    expect(pending.entityType, 'journal');
    expect(pending.eventId, isNull);
    expect(pending.taskId, isNull);
    await restart();

    if (scenario == 'stale') {
      final changed = await peer(
        'PUT',
        beforeUri,
        headers: {'Content-Type': 'text/calendar', 'If-Match': etag!},
        body: body.replaceFirst('Original journal', 'Peer edited journal'),
      );
      expect(changed.statusCode, 204);
    }
    client.mutations.clear();
    if (scenario == 'lost-response') client.dropMoveResponse = true;
    var result = await replay();
    final sent = client.mutations.single;
    expect(sent.$1, 'MOVE');
    expect(sent.$2, beforeUri);
    expect(sent.$3['if-match'], etag);
    expect(sent.$3['overwrite'], 'F');
    expect(sent.$3['destination'], afterUri.toString());

    if (scenario == 'stale') {
      expect(result.conflictCount, 1, reason: client.trace.toString());
      expect(result.appliedCount, 0);
      final conflicted = await database().pendingOpsDao.getOp(pending.id);
      expect(conflicted?.state, 'conflict');
      final retained = await peer('GET', beforeUri);
      expect(retained.statusCode, 200);
      expect(retained.body, contains('SUMMARY:Peer edited journal'));
      expect((await peer('GET', afterUri)).statusCode, 404);
      final conflict = await database()
          .select(database().davConflictSnapshots)
          .getSingle();
      expect(conflict.id, conflicted?.conflictSnapshotId);
      expect(conflict.conflictCode, 'DavConflictStaleMove');
      expect(conflict.baselineEtag, etag);
      expect(
        conflict.localCandidateRawIcs,
        contains('SUMMARY:Original journal'),
      );
      expect(conflict.remoteRawIcs, retained.body);
      expect(conflict.remoteEtag, retained.headers['etag']);
      await DavConflictResolutionService(database: database())
          .resolve(conflict.id, DavConflictResolution.keepServer);
      expect(await database().pendingOpsDao.getOp(pending.id), isNull);
      final restored =
          (await repository().watchEntries(collectionId: source.id).first)
              .singleWhere(
                (entry) => entry.uid == uid && entry.recurrenceIdKey == null,
              );
      expect(restored.title, 'Peer edited journal');
      expect(client.mutations, hasLength(1));
      continue;
    }

    // This independent request bypasses the fault injected into the BusyMax
    // client's confirmation reads after the server committed the MOVE.
    expect((await peer('GET', beforeUri)).statusCode, 404);
    final moved = await peer('GET', afterUri);
    expect(moved.statusCode, 200);
    expect(moved.bodyBytes, baseline.bodyBytes);
    if (scenario == 'lost-response') {
      expect(result.retryCount, 1, reason: client.trace.toString());
      final retry = (await database().pendingOpsDao.getOp(pending.id))!;
      expect(retry.attemptCount, 1);
      expect(isDavPartiallyCompletedMove(retry), isTrue);
      await restart();
      client.blockConfirmationReads = false;
      result = await replay(
        now: DateTime.now().toUtc().add(const Duration(hours: 1)),
      );
      expect(
        client.mutations,
        hasLength(1),
        reason: 'Replay must reconcile without a second MOVE.',
      );
    }
    expect(result.appliedCount, 1, reason: client.trace.toString());
    expect(result.mutatedCollectionIds, {source.id, destination.id});
    expect(await database().pendingOpsDao.getOp(pending.id), isNull);
    expect(
      (await repository().watchEntries(collectionId: source.id).first).where(
        (row) => row.uid == uid,
      ),
      isEmpty,
    );
    final entries =
        (await repository().watchEntries(collectionId: destination.id).first)
            .where((entry) => entry.uid == uid)
            .toList();
    expect(entries, hasLength(2));
    final master = entries.singleWhere(
      (entry) => entry.recurrenceIdKey == null,
    );
    final snapshot = await repository().read(master);
    expect(snapshot.entry.davObjectId, isNot(entry.davObjectId));
    final cached = await (database().select(database().davObjects)).get();
    final stored = cached.singleWhere((row) => row.id == master.davObjectId);
    expect(stored.requestUri, afterUri.toString());
    expect(stored.etag, moved.headers['etag']);
    expect(stored.rawIcsBody, moved.body);
  }
}

final class _JournalMutationClient extends http.BaseClient {
  _JournalMutationClient(this.inner, this.mutations);

  final http.Client inner;
  final List<(String, Uri, Map<String, String>)> mutations;
  final trace = JournalHttpTrace();
  bool dropMoveResponse = false;
  bool blockConfirmationReads = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (const {'PUT', 'DELETE', 'MOVE', 'COPY'}.contains(request.method)) {
      mutations.add((
        request.method,
        request.url,
        {
          for (final name in const [
            'if-match',
            'if-none-match',
            'destination',
            'overwrite',
          ])
            if (request.headers[name] case final value?) name: value,
        },
      ));
    }
    if (blockConfirmationReads && request.method == 'GET') {
      throw http.ClientException('Injected confirmation outage', request.url);
    }
    final response = await trace.send(inner, request);
    if (dropMoveResponse &&
        request.method == 'MOVE' &&
        (response.statusCode == 201 || response.statusCode == 204)) {
      await response.stream.drain<void>();
      dropMoveResponse = false;
      blockConfirmationReads = true;
      throw http.ClientException('Injected loss of MOVE response', request.url);
    }
    return response;
  }

  @override
  void close() => inner.close();
}
