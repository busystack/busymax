import 'dart:convert';

import 'package:busymax/src/calendar_providers/calendar_mutation.dart';
import 'package:busymax/src/calendar_providers/calendar_sync_dto.dart';
import 'package:busymax/src/core/auth/oauth_models.dart';
import 'package:busymax/src/core/http/request_dispatch_exception.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/features/sync/calendar_sync_engine.dart';
import 'package:busymax/src/google_calendar/google_calendar_api_client.dart';
import 'package:busymax/src/google_calendar/google_calendar_errors.dart';
import 'package:busymax/src/google_calendar/google_calendar_models.dart';
import 'package:busymax/src/schedule/schedule_range.dart';
import 'package:busymax/src/schedule/schedule_repository.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  for (final token in [null, '', 'checkpoint']) {
    test('410 resets only an actual incremental cursor: $token', () async {
      var calls = 0;
      final client = _client((_) {
        calls++;
        return http.Response('{}', 410);
      });
      final sync = client.syncEvents(
        calendarId: 'selected',
        rangeStart: DateTime.utc(2026),
        rangeEnd: DateTime.utc(2027),
        syncTokenOrDeltaLink: token,
      );
      if (token?.isNotEmpty == true) {
        expect((await sync).requiresFullSync, true);
      } else {
        await expectLater(sync, throwsA(isA<GoogleCalendarApiError>()));
      }
      expect(calls, 1);
    });
  }

  for (final syncToken in [null, 'checkpoint']) {
    test(
      'event sync rejects a token cycle with syncToken=$syncToken',
      () async {
        final tokens = <String?>[];
        final client = _client((request) {
          tokens.add(request.url.queryParameters['pageToken']);
          return _json({
            'items': [],
            if (tokens.length <= 3)
              'nextPageToken': tokens.length == 2 ? 'B' : 'A',
          });
        });
        await expectLater(
          client.syncEvents(
            calendarId: 'calendar',
            rangeStart: DateTime.utc(2026),
            rangeEnd: DateTime.utc(2027),
            syncTokenOrDeltaLink: syncToken,
          ),
          throwsFormatException,
        );
        expect(tokens, [null, 'A', 'B']);
      },
    );
  }

  for (final status in [403, 429]) {
    test(
      'ACL $status quota response retains reason and retry timing',
      () async {
        var requests = 0;
        final client = GoogleCalendarApiClient(
          httpClient: MockClient((request) async {
            requests++;
            return http.Response(
              jsonEncode({
                'error': {
                  'code': status,
                  'message': 'Quota',
                  'errors': [
                    {
                      'domain': 'usageLimits',
                      'reason': 'userRateLimitExceeded',
                    },
                  ],
                },
              }),
              status,
              headers: {'retry-after': '91'},
            );
          }),
          baseUri: Uri.parse('https://www.googleapis.com'),
        );
        await expectLater(
          client.addAclUser(
            'calendar',
            email: 'friend@example.test',
            role: 'reader',
          ),
          throwsA(
            isA<GoogleCalendarApiError>()
                .having((e) => e.statusCode, 'status', status)
                .having((e) => e.isRateLimited, 'throttle', true)
                .having(
                  (e) => e.reasons,
                  'reason',
                  contains('userRateLimitExceeded'),
                )
                .having(
                  (e) => e.retryAfter,
                  'retry-after',
                  const Duration(seconds: 91),
                ),
          ),
        );
        expect(requests, 1);
      },
    );
  }

  test('ACL permission denial is not a quota response', () async {
    final client = GoogleCalendarApiClient(
      httpClient: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'error': {
              'code': 403,
              'message': 'No access',
              'errors': [
                {'domain': 'global', 'reason': 'forbidden'},
              ],
            },
          }),
          403,
        ),
      ),
      baseUri: Uri.parse('https://www.googleapis.com'),
    );
    await expectLater(
      client.addAclUser(
        'calendar',
        email: 'friend@example.test',
        role: 'reader',
      ),
      throwsA(
        isA<GoogleCalendarApiError>()
            .having((e) => e.isRateLimited, 'throttle', false)
            .having((e) => e.reasons, 'reason', contains('forbidden')),
      ),
    );
  });

  test('ACL authorization failure before dispatch retains its cause', () async {
    const failure = OAuthException('TokenUnavailable', 'Token unavailable');
    var requests = 0;
    final client = GoogleCalendarApiClient(
      httpClient: MockClient((request) async {
        requests++;
        return _json({'items': <Object>[]});
      }),
      baseUri: Uri.parse('https://www.googleapis.com'),
      authorizationHeaderProvider: () async => throw failure,
    );
    await expectLater(
      client.addAclUser(
        'calendar',
        email: 'friend@example.test',
        role: 'reader',
      ),
      throwsA(
        isA<RequestNotDispatchedException>()
            .having(
              (error) => error.kind,
              'kind',
              RequestPreDispatchFailureKind.authentication,
            )
            .having((error) => error.cause, 'cause', same(failure)),
      ),
    );
    expect(requests, 0);
  });

  test('ACL 401 followed by failed refresh is known uncommitted', () async {
    const failure = OAuthRefreshException(
      'RefreshDenied',
      'Refresh denied',
      statusCode: 400,
    );
    var recovered = false;
    var requests = 0;
    var refreshes = 0;
    final client = GoogleCalendarApiClient(
      httpClient: MockClient((request) async {
        requests++;
        if (!recovered) return http.Response('{}', 401);
        return _json({
          'id': 'grant',
          'role': 'reader',
          'scope': {'type': 'user', 'value': 'friend@example.test'},
        });
      }),
      baseUri: Uri.parse('https://www.googleapis.com'),
      authorizationHeaderProvider: () async => 'Bearer token',
      unauthorizedRefreshProvider: () async {
        refreshes++;
        throw failure;
      },
    );
    await expectLater(
      client.addAclUser(
        'calendar',
        email: 'friend@example.test',
        role: 'reader',
      ),
      throwsA(
        isA<RequestNotDispatchedException>()
            .having(
              (error) => error.kind,
              'kind',
              RequestPreDispatchFailureKind.authentication,
            )
            .having((error) => error.cause, 'cause', same(failure)),
      ),
    );
    expect(requests, 1);
    expect(refreshes, 1);
    recovered = true;
    await client.addAclUser(
      'calendar',
      email: 'friend@example.test',
      role: 'reader',
    );
    expect(requests, 2);
    expect(refreshes, 1);
  });

  test(
    'lost ACL response is not a known-unsent authentication failure',
    () async {
      var requests = 0;
      final client = GoogleCalendarApiClient(
        httpClient: MockClient((request) async {
          requests++;
          throw http.ClientException('response lost');
        }),
        baseUri: Uri.parse('https://www.googleapis.com'),
        authorizationHeaderProvider: () async => 'Bearer token',
      );
      await expectLater(
        client.addAclUser(
          'calendar',
          email: 'friend@example.test',
          role: 'reader',
        ),
        throwsA(isA<http.ClientException>()),
      );
      expect(requests, 1);
    },
  );

  test(
    'ACL management pages rules and targets only the selected calendar',
    () async {
      final requests = <http.Request>[];
      final client = _client((request) {
        requests.add(request);
        if (request.method == 'GET') {
          return _json({
            'items': [
              {
                'id': 'user:alex@example.test',
                'role': 'reader',
                'scope': {'type': 'user', 'value': 'alex@example.test'},
              },
            ],
            if (request.url.queryParameters['pageToken'] == null)
              'nextPageToken': 'second',
          });
        }
        return _json({
          'id': 'user:alex@example.test',
          'role': request.method == 'POST' ? 'writer' : 'reader',
          'scope': {'type': 'user', 'value': 'alex@example.test'},
        });
      });
      final rules = await client.listAclRules('team@example.test');
      expect(rules, hasLength(2));
      expect(
        requests.map((request) => request.url.path),
        everyElement('/calendar/v3/calendars/team%40example.test/acl'),
      );
      expect(requests.last.url.queryParameters['pageToken'], 'second');
      final added = await client.addAclUser(
        'team@example.test',
        email: 'alex@example.test',
        role: 'writer',
      );
      expect(added.role, 'writer');
      expect(jsonDecode(requests.last.body), {
        'role': 'writer',
        'scope': {'type': 'user', 'value': 'alex@example.test'},
      });
      await expectLater(
        client.addAclUser('team', email: 'alex@example.test', role: 'owner'),
        throwsArgumentError,
      );
    },
  );
  test('ACL role changes and revocation protect immutable grants', () async {
    final requests = <http.Request>[];
    final client = _client((request) {
      requests.add(request);
      if (request.method == 'DELETE') return http.Response('', 204);
      return _json({
        'id': 'user:alex@example.test',
        'role': 'writer',
        'scope': {'type': 'user', 'value': 'alex@example.test'},
      });
    });
    const user = GoogleAclRule(
      id: 'user:alex@example.test',
      role: 'reader',
      scopeType: 'user',
      scopeValue: 'alex@example.test',
    );
    final changed = await client.changeAclRole('team', user, 'writer');
    expect(changed.role, 'writer');
    expect(requests.single.method, 'PATCH');
    expect(
      requests.single.url.path,
      endsWith('/acl/user%3Aalex%40example.test'),
    );
    expect(jsonDecode(requests.single.body), {'role': 'writer'});
    await client.revokeAclUser('team', user);
    expect(requests.last.method, 'DELETE');
    const owner = GoogleAclRule(id: 'owner', role: 'owner', scopeType: 'user');
    expect(() => client.revokeAclUser('team', owner), throwsArgumentError);
    await expectLater(
      client.changeAclRole('team', owner, 'reader'),
      throwsArgumentError,
    );
    expect(requests, hasLength(2));
  });
  test('event labels are retrieved from the selected calendar only', () async {
    late http.Request captured;
    final client = _client((request) {
      captured = request;
      return _json({
        'labelProperties': {
          'eventLabels': [
            {'id': 'label-one', 'name': 'Review', 'backgroundColor': '#123abc'},
          ],
        },
      });
    });
    final labels = await client.getEventLabels('team@example.com');
    expect(captured.url.path, '/calendar/v3/calendars/team%40example.com');
    expect(labels.single.id, 'label-one');
    expect(labels.single.backgroundColor, '#123abc');
  });

  test('malformed event label metadata never appears empty', () async {
    final client = _client((_) => _json({'labelProperties': {}}));
    await expectLater(client.getEventLabels('calendar'), throwsFormatException);
  });

  test(
    'Google attachment mutation preserves fresh collection and conflict token',
    () async {
      final requests = <http.Request>[];
      final client = _client((request) {
        requests.add(request);
        if (request.method == 'GET') {
          return _json({
            'id': 'event',
            'etag': '"v2"',
            'attachments': [
              {
                'fileUrl': 'https://drive.google.com/file/old',
                'title': 'Old',
                'fileId': 'opaque',
              },
            ],
          });
        }
        return _json({
          'id': 'event',
          'etag': '"v3"',
          'attachments': jsonDecode(request.body)['attachments'],
        });
      });

      await client.changeEventAttachmentReferences(
        calendarId: 'calendar',
        eventId: 'event',
        addFileUrl: 'https://drive.google.com/file/new',
        addTitle: 'New',
      );

      expect(requests.map((request) => request.method), ['GET', 'PATCH']);
      expect(requests.last.url.queryParameters, {
        'supportsAttachments': 'true',
        'sendUpdates': 'none',
      });
      expect(requests.last.headers['If-Match'], '"v2"');
      expect(jsonDecode(requests.last.body)['attachments'], [
        {
          'fileUrl': 'https://drive.google.com/file/old',
          'title': 'Old',
          'fileId': 'opaque',
        },
        {'fileUrl': 'https://drive.google.com/file/new', 'title': 'New'},
      ]);
    },
  );

  test(
    'Google attachment mutation refuses malformed authoritative list',
    () async {
      var requests = 0;
      final client = _client((request) {
        requests++;
        return _json({
          'id': 'event',
          'etag': '"v2"',
          'attachments': {'unexpected': true},
        });
      });
      await expectLater(
        client.changeEventAttachmentReferences(
          calendarId: 'calendar',
          eventId: 'event',
          removeFileUrl: 'https://drive.google.com/file/old',
        ),
        throwsFormatException,
      );
      expect(requests, 1);
    },
  );

  test(
    'Google attachment retry accepts an already-applied reference',
    () async {
      var requests = 0;
      final client = _client((request) {
        requests++;
        return _json({
          'id': 'event',
          'etag': '"v3"',
          'attachments': [
            {'fileUrl': 'https://drive.google.com/file/new', 'title': 'New'},
          ],
        });
      });

      final event = await client.changeEventAttachmentReferences(
        calendarId: 'calendar',
        eventId: 'event',
        addFileUrl: 'https://drive.google.com/file/new',
        addTitle: 'New',
      );

      expect(requests, 1);
      expect(event.attachmentsJson, isNotEmpty);
    },
  );

  test(
    'Google attachment mutation reconciles uncertain PATCH response',
    () async {
      var requests = 0;
      var applied = false;
      final client = _client((request) {
        requests++;
        if (request.method == 'PATCH') {
          applied = true;
          return http.Response('{"error":{"message":"unknown"}}', 503);
        }
        return _json({
          'id': 'event',
          'etag': applied ? '"v3"' : '"v2"',
          'attachments': applied
              ? [
                  {'fileUrl': 'https://drive.google.com/file/new'},
                ]
              : <Object>[],
        });
      });

      final event = await client.changeEventAttachmentReferences(
        calendarId: 'calendar',
        eventId: 'event',
        addFileUrl: 'https://drive.google.com/file/new',
      );

      expect(requests, 3);
      expect(event.etagOrChangeKey, '"v3"');
    },
  );

  test(
    'ordinary Google event patch does not replace cached attachments',
    () async {
      late http.Request captured;
      final client = _client((request) {
        captured = request;
        return _json(_googleEventJson());
      });

      await client.updateEvent(
        calendarId: 'calendar@example.com',
        eventId: 'event-1',
        mutation: const CalendarEventMutation(
          title: 'Updated title',
          providerRaw: {
            'attachments': [
              {'fileUrl': 'https://drive.google.com/file/stale'},
            ],
          },
        ),
      );

      expect(captured.method, 'PATCH');
      expect(jsonDecode(captured.body), isNot(contains('attachments')));
      expect(
        captured.url.queryParameters,
        isNot(contains('supportsAttachments')),
      );
    },
  );

  test(
    'label mutations opt into version 1 without altering color-only edits',
    () async {
      final requests = <http.Request>[];
      final client = _client((request) {
        requests.add(request);
        return _json(_googleEventJson());
      });
      await client.updateEvent(
        calendarId: 'calendar@example.com',
        eventId: 'event-1',
        mutation: const CalendarEventMutation(eventLabelId: 'label-1'),
      );
      await client.updateEvent(
        calendarId: 'calendar@example.com',
        eventId: 'event-1',
        mutation: const CalendarEventMutation(eventLabelId: ''),
      );
      await client.updateEvent(
        calendarId: 'calendar@example.com',
        eventId: 'event-1',
        mutation: const CalendarEventMutation(colorId: '5'),
      );
      expect(requests[0].url.queryParameters['eventLabelVersion'], '1');
      expect(jsonDecode(requests[0].body)['eventLabelId'], 'label-1');
      expect(requests[1].url.queryParameters['eventLabelVersion'], '1');
      expect(jsonDecode(requests[1].body)['eventLabelId'], '');
      expect(
        requests[2].url.queryParameters,
        isNot(contains('eventLabelVersion')),
      );
      expect(jsonDecode(requests[2].body), {'colorId': '5'});
    },
  );

  test(
    'calendar color retry never repeats an acknowledged creation POST',
    () async {
      final requests = <http.Request>[];
      var colorAttempts = 0;
      final client = _client((request) {
        requests.add(request);
        if (request.method == 'POST') {
          return _json({'id': 'created@example.com', 'summary': 'Project'});
        }
        colorAttempts += 1;
        if (colorAttempts == 1) {
          return http.Response(
            jsonEncode({
              'error': {'code': 429, 'message': 'Rate limited'},
            }),
            429,
            headers: {'Content-Type': 'application/json'},
          );
        }
        return _json({
          'id': 'created@example.com',
          'summary': 'Project',
          'backgroundColor': '#3584e4',
          'foregroundColor': '#ffffff',
          'accessRole': 'owner',
        });
      });
      const mutation = CalendarMutation(
        summary: 'Project',
        backgroundColor: '#3584e4',
        foregroundColor: '#ffffff',
      );

      final created = await client.createCalendar(mutation);
      expect(created.providerCalendarId, 'created@example.com');
      await expectLater(
        client.updateCalendarListEntry(created.providerCalendarId, mutation),
        throwsA(
          isA<GoogleCalendarApiError>().having(
            (error) => error.statusCode,
            'statusCode',
            429,
          ),
        ),
      );
      await client.updateCalendarListEntry(
        created.providerCalendarId,
        mutation,
      );

      expect(
        requests.where((request) => request.method == 'POST'),
        hasLength(1),
      );
      expect(
        requests.where((request) => request.method == 'PATCH'),
        hasLength(2),
      );
    },
  );

  test('calendar RGB color updates the Google CalendarList entry', () async {
    late http.Request captured;
    final client = _client((request) {
      captured = request;
      return _json({
        'id': 'calendar@example.com',
        'summary': 'Work',
        'backgroundColor': '#3584e4',
        'foregroundColor': '#ffffff',
        'accessRole': 'owner',
      });
    });

    final source = await client.updateCalendar(
      'calendar@example.com',
      const CalendarMutation(
        backgroundColor: '#3584e4',
        foregroundColor: '#ffffff',
      ),
    );

    expect(captured.method, 'PATCH');
    expect(
      captured.url.path,
      '/calendar/v3/users/me/calendarList/calendar%40example.com',
    );
    expect(captured.url.queryParameters, {'colorRgbFormat': 'true'});
    expect(jsonDecode(captured.body), {
      'backgroundColor': '#3584e4',
      'foregroundColor': '#ffffff',
    });
    expect(source.backgroundColor, '#3584e4');
  });

  test('calendar rename updates the calendar resource', () async {
    final requests = <http.Request>[];
    final client = _client((request) {
      requests.add(request);
      return _json({
        'id': 'calendar@example.com',
        'summary': 'Renamed',
        'dataOwner': 'owner@example.com',
        'accessRole': 'owner',
      });
    });

    await client.updateCalendar(
      'calendar@example.com',
      const CalendarMutation(summary: 'Renamed'),
    );

    expect(requests, hasLength(2));
    expect(requests[0].method, 'PATCH');
    expect(
      requests[0].url.path,
      '/calendar/v3/calendars/calendar%40example.com',
    );
    expect(requests[0].url.queryParameters, isEmpty);
    expect(jsonDecode(requests[0].body), {'summary': 'Renamed'});
    expect(requests[1].method, 'GET');
    expect(
      requests[1].url.path,
      '/calendar/v3/users/me/calendarList/calendar%40example.com',
    );
  });

  test('personal calendar name updates summaryOverride', () async {
    late http.Request captured;
    final client = _client((request) {
      captured = request;
      return _json({
        'id': 'shared@example.com',
        'summary': 'Team',
        'summaryOverride': 'My team',
        'dataOwner': 'owner@example.com',
      });
    });

    final source = await client.updateCalendarListEntry(
      'shared@example.com',
      const CalendarMutation(summary: 'My team'),
    );

    expect(captured.method, 'PATCH');
    expect(
      captured.url.path,
      '/calendar/v3/users/me/calendarList/shared%40example.com',
    );
    expect(jsonDecode(captured.body), {'summaryOverride': 'My team'});
    expect(source.summary, 'My team');
  });

  test('shared calendar removal deletes only the CalendarList entry', () async {
    late http.Request captured;
    final client = _client((request) {
      captured = request;
      return http.Response('', 204);
    });

    await client.deleteCalendarListEntry('shared@example.com');

    expect(captured.method, 'DELETE');
    expect(
      captured.url.path,
      '/calendar/v3/users/me/calendarList/shared%40example.com',
    );
  });

  test(
    'complete recurring instance listing omits event-time bounds and paginates',
    () async {
      final requests = <http.Request>[];
      final client = _client((request) {
        requests.add(request);
        if (request.url.queryParameters['pageToken'] == null) {
          return _json({
            'items': [_instance('instance-1', 1)],
            'nextPageToken': 'page-2',
          });
        }
        return _json({
          'items': [_instance('instance-2', 8)],
        });
      });

      final instances = await client.listAllEventInstances(
        calendarId: 'calendar@example.com',
        recurringEventId: 'series-1',
      );

      expect(instances.map((event) => event.providerEventId), [
        'instance-1',
        'instance-2',
      ]);
      expect(requests, hasLength(2));
      expect(requests[0].url.queryParameters, {'showDeleted': 'true'});
      expect(requests[1].url.queryParameters, {
        'showDeleted': 'true',
        'pageToken': 'page-2',
      });
      for (final request in requests) {
        expect(request.url.queryParameters, isNot(contains('timeMin')));
        expect(request.url.queryParameters, isNot(contains('timeMax')));
      }
    },
  );

  test('event mutations always send an explicit guest update policy', () async {
    final requests = <http.Request>[];
    final client = _client((request) {
      requests.add(request);
      if (request.method == 'DELETE') return http.Response('', 204);
      return _json(_googleEventJson());
    });

    await client.createEvent(
      calendarId: 'calendar@example.com',
      mutation: const CalendarEventMutation(title: 'Planning'),
    );
    await client.updateEvent(
      calendarId: 'calendar@example.com',
      eventId: 'event-1',
      mutation: const CalendarEventMutation(title: 'Updated'),
      guestUpdatePolicy: CalendarGuestUpdatePolicy.doNotSend,
      ifMatch: '"update-version"',
    );
    await client.deleteEvent(
      calendarId: 'calendar@example.com',
      eventId: 'event-1',
      guestUpdatePolicy: CalendarGuestUpdatePolicy.doNotSend,
      ifMatch: '"delete-version"',
    );

    expect(requests[0].url.queryParameters['sendUpdates'], 'all');
    expect(requests[1].url.queryParameters['sendUpdates'], 'none');
    expect(requests[2].url.queryParameters['sendUpdates'], 'none');
    expect(requests[0].url.queryParameters['conferenceDataVersion'], '1');
    expect(requests[1].url.queryParameters['conferenceDataVersion'], '1');
    expect(jsonDecode(requests[1].body), {'summary': 'Updated'});
    expect(requests[1].headers['if-match'], '"update-version"');
    expect(requests[2].headers['if-match'], '"delete-version"');
  });

  test(
    'H import occurrence lookup targets timed and all-day original starts',
    () async {
      final requests = <http.Request>[];
      final client = _client((request) {
        requests.add(request);
        return _json({'items': <Object>[]});
      });
      await client.findImportEventInstances(
        calendarId: 'calendar@example.com',
        recurringEventId: 'series-1',
        originalStart: '2026-08-31T16:00:00.000Z',
      );
      await client.findImportEventInstances(
        calendarId: 'calendar@example.com',
        recurringEventId: 'series-1',
        originalStart: '2026-09-01',
      );
      expect(requests, hasLength(2));
      expect(
        requests.map((request) => request.url.queryParameters['originalStart']),
        ['2026-08-31T16:00:00.000Z', '2026-09-01'],
      );
      expect(
        requests.every(
          (request) => request.url.queryParameters['showDeleted'] == 'true',
        ),
        isTrue,
      );
      expect(
        requests.every(
          (request) => !request.url.queryParameters.containsKey('timeMin'),
        ),
        isTrue,
      );
    },
  );

  test('native event move sends destination and guest update policy', () async {
    late http.Request captured;
    final client = _client((request) {
      captured = request;
      return _json(_googleEventJson());
    });

    await client.moveEvent(
      sourceCalendarId: 'source@example.com',
      eventId: 'event-1',
      destinationCalendarId: 'destination@example.com',
      guestUpdatePolicy: CalendarGuestUpdatePolicy.doNotSend,
    );

    expect(captured.method, 'POST');
    expect(
      captured.url.path,
      '/calendar/v3/calendars/source%40example.com/events/event-1/move',
    );
    expect(captured.url.queryParameters, {
      'destination': 'destination@example.com',
      'sendUpdates': 'none',
    });
  });

  test('Google RSVP updates only the signed-in attendee response', () async {
    late http.Request captured;
    final client = _client((request) {
      captured = request;
      return _json(_googleEventJson());
    });

    await client.respondToEvent(
      calendarId: 'calendar@example.com',
      eventId: 'event-1',
      response: CalendarInvitationResponse.tentative,
      attendeeEmail: 'me@example.com',
    );

    expect(captured.method, 'PATCH');
    expect(captured.url.queryParameters['sendUpdates'], 'all');
    expect(jsonDecode(captured.body), {
      'attendeesOmitted': true,
      'attendees': [
        {'email': 'me@example.com', 'responseStatus': 'tentative'},
      ],
    });
  });

  test('free/busy preserves success, failure, and missing calendars', () async {
    final client = _client(
      (_) => _json({
        'calendars': {
          'free@example.com': {'busy': <Object?>[]},
          'busy@example.com': {
            'busy': [
              {'start': '2026-09-14T17:00:00Z', 'end': '2026-09-14T18:00:00Z'},
            ],
          },
          'failed@example.com': {
            'errors': [
              {'domain': 'global', 'reason': 'notFound'},
            ],
            'busy': <Object?>[],
          },
        },
      }),
    );

    final results = await client.freeBusyDetails(
      calendarIds: const [
        'free@example.com',
        'busy@example.com',
        'failed@example.com',
        'missing@example.com',
      ],
      rangeStart: DateTime.utc(2026, 9, 14, 16),
      rangeEnd: DateTime.utc(2026, 9, 14, 20),
    );

    expect(results.map((result) => result.calendarId), [
      'free@example.com',
      'busy@example.com',
      'failed@example.com',
      'missing@example.com',
    ]);
    expect(results[0].status, FreeBusyEvaluationStatus.success);
    expect(results[0].busySlots, isEmpty);
    expect(results[1].status, FreeBusyEvaluationStatus.success);
    expect(results[1].busySlots, hasLength(1));
    expect(results[2].status, FreeBusyEvaluationStatus.failed);
    expect(results[2].errors, contains('notFound'));
    expect(results[3].status, FreeBusyEvaluationStatus.missing);
  });

  test(
    'initial and token syncs request expanded recurring instances',
    () async {
      final requests = <http.Request>[];
      final client = _client((request) {
        requests.add(request);
        return _json({
          'items': <Object?>[],
          'nextSyncToken': requests.length == 1
              ? 'next-sync-token-1'
              : 'next-sync-token-2',
        });
      });
      final rangeStart = DateTime.utc(2026, 7, 1);
      final rangeEnd = DateTime.utc(2026, 8, 1);

      await client.syncEvents(
        calendarId: 'calendar@example.com',
        rangeStart: rangeStart,
        rangeEnd: rangeEnd,
      );
      await client.syncEvents(
        calendarId: 'calendar@example.com',
        rangeStart: rangeStart,
        rangeEnd: rangeEnd,
        syncTokenOrDeltaLink: 'next-sync-token-1',
      );

      expect(requests, hasLength(2));
      expect(requests[0].url.queryParameters, {
        'timeMin': '2026-07-01T00:00:00.000Z',
        'timeMax': '2026-08-01T00:00:00.000Z',
        'singleEvents': 'true',
        'showDeleted': 'true',
        'maxResults': '2500',
      });
      expect(requests[1].url.queryParameters, {
        'singleEvents': 'true',
        'showDeleted': 'true',
        'maxResults': '2500',
        'syncToken': 'next-sync-token-1',
      });
    },
  );

  test(
    'recurring instances synchronized by Google populate the schedule',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      await database
          .into(database.accounts)
          .insert(
            AccountsCompanion.insert(
              id: 'account',
              provider: 'google',
              authority: 'https://accounts.google.com',
              providerAccountId: 'google-account',
              credentialKind: 'oauth',
              authState: const Value('signed_in'),
              grantedScopes: const Value(''),
              createdAtUtc: '2026-07-01T00:00:00.000Z',
              updatedAtUtc: '2026-07-01T00:00:00.000Z',
            ),
          );
      late http.Request eventsRequest;
      final client = _client((request) {
        if (request.url.path == '/calendar/v3/users/me/calendarList') {
          return _json({
            'items': [
              {
                'id': 'calendar@example.com',
                'summary': 'Work',
                'primary': true,
                'selected': true,
                'accessRole': 'owner',
                'timeZone': 'America/Vancouver',
              },
            ],
          });
        }
        if (request.url.path.endsWith('/events/series-1')) {
          return _json(_recurringMaster());
        }
        eventsRequest = request;
        final expandsInstances =
            request.url.queryParameters['singleEvents'] == 'true';
        return _json({
          'items': expandsInstances
              ? [_instance('instance-1', 14), _instance('instance-2', 21)]
              : [_recurringMaster()],
          'nextSyncToken': 'sync-token-1',
        });
      });

      await CalendarSyncEngine(
        database: database,
        client: client,
        accountId: 'account',
        nowUtc: () => DateTime.utc(2026, 7, 10),
      ).incrementalSync();

      expect(eventsRequest.url.queryParameters['singleEvents'], 'true');
      final rows = await database.select(database.calendarEvents).get();
      expect(rows, hasLength(3));
      final instances = rows
          .where((row) => row.providerRecurringEventId != null)
          .toList();
      expect(
        instances.map((row) => row.providerRecurringEventId),
        everyElement('series-1'),
      );
      expect(instances.map((row) => row.providerOriginalStartKey).toSet(), {
        '2026-07-14T09:00:00-07:00',
        '2026-07-21T09:00:00-07:00',
      });
      expect(
        rows
            .singleWhere((row) => row.providerRecurringEventId == null)
            .isDeleted,
        isTrue,
      );

      final schedule = await ScheduleRepository(database).listItems(
        range: ScheduleRange(
          start: DateTime(2026, 7, 13),
          end: DateTime(2026, 7, 22),
        ),
      );
      expect(schedule.map((item) => item.title), [
        'Weekly planning',
        'Weekly planning',
      ]);
      expect(schedule.map((item) => item.start), [
        DateTime.parse('2026-07-14T09:00:00-07:00').toLocal(),
        DateTime.parse('2026-07-21T09:00:00-07:00').toLocal(),
      ]);
    },
  );
}

GoogleCalendarApiClient _client(
  http.Response Function(http.Request request) handler,
) {
  return GoogleCalendarApiClient(
    httpClient: MockClient((request) async => handler(request)),
    baseUri: Uri.parse('https://www.googleapis.com'),
    authorizationHeaderProvider: () async => 'Bearer token',
  );
}

http.Response _json(Map<String, Object?> body) {
  return http.Response(
    jsonEncode(body),
    200,
    headers: {'Content-Type': 'application/json'},
  );
}

Map<String, Object?> _instance(String id, int day) {
  final dayValue = day.toString().padLeft(2, '0');
  final start = '2026-07-${dayValue}T09:00:00-07:00';
  return {
    'id': id,
    'status': 'confirmed',
    'summary': 'Weekly planning',
    'recurringEventId': 'series-1',
    'originalStartTime': {'dateTime': start, 'timeZone': 'America/Vancouver'},
    'start': {'dateTime': start, 'timeZone': 'America/Vancouver'},
    'end': {
      'dateTime': '2026-07-${dayValue}T10:00:00-07:00',
      'timeZone': 'America/Vancouver',
    },
    'updated': '2026-07-10T00:00:00Z',
  };
}

Map<String, Object?> _recurringMaster() {
  return {
    'id': 'series-1',
    'status': 'confirmed',
    'summary': 'Weekly planning',
    'recurrence': ['RRULE:FREQ=WEEKLY'],
    'start': {
      'dateTime': '2026-07-14T09:00:00-07:00',
      'timeZone': 'America/Vancouver',
    },
    'end': {
      'dateTime': '2026-07-14T10:00:00-07:00',
      'timeZone': 'America/Vancouver',
    },
    'updated': '2026-07-10T00:00:00Z',
  };
}

Map<String, Object?> _googleEventJson() {
  return {
    'id': 'event-1',
    'summary': 'Planning',
    'status': 'confirmed',
    'start': {'dateTime': '2026-07-14T09:00:00Z'},
    'end': {'dateTime': '2026-07-14T10:00:00Z'},
  };
}
