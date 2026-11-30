import 'dart:io';

import 'package:busymax/src/dav/dav_errors.dart';
import 'package:busymax/src/dav/ical/ical_attachments.dart';
import 'package:busymax/src/dav/ical/ical_document.dart';
import 'package:busymax/src/dav/ical/ical_semantics.dart';
import 'package:busymax/src/dav/mutation/dav_conflict_analyzer.dart';
import 'package:busymax/src/dav/mutation/dav_mutation_patch.dart';
import 'package:busymax/src/dav/mutation/dav_projection_mutations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/process_time_zone.dart';

void main() {
  const target = IcalComponentKey(
    componentType: 'VEVENT',
    uid: 'event@example.test',
  );

  for (final following in [false, true]) {
    test(
      'cleared occurrence links stay empty after parsing (following: $following)',
      () {
        final raw = _linkResource('VEVENT', [
          'RRULE:FREQ=DAILY;COUNT=3',
          'URL:https://example.test/master',
          'ATTACH:https://example.test/master-file',
        ]);
        final day = DateTime.utc(2026, 11, 30, 12);
        final patch = buildDavEventOccurrenceExceptionPatch(
          uid: 'linked-item',
          occurrenceKey: 'UTC:2026-11-30T12:00:00.000Z',
          baselineRawIcs: raw,
          input: DavEventMutationInput(
            title: '',
            allDay: false,
            start: day,
            end: day.add(const Duration(hours: 1)),
            urlChanged: true,
            url: '',
            attachments: const [],
          ),
          thisAndFuture: following,
        );
        const master = IcalComponentKey(
          componentType: 'VEVENT',
          uid: 'linked-item',
        );
        final result = patch.applyTo(raw, nowUtc: day);
        expect(
          readIcalItemLinks(result, master).url?.rawValue,
          'https://example.test/master',
        );
        final occurrence = IcalSemanticDocument.parse(result).components
            .singleWhere((component) => component.recurrenceId != null);
        final links = readIcalItemLinks(
          result,
          IcalComponentKey(
            componentType: 'VEVENT',
            uid: 'linked-item',
            recurrenceIdKey: occurrence.recurrenceIdKey,
          ),
        );
        expect(links.url, isNull);
        expect(links.attachments, isEmpty);
        expect(
          readIcalItemLinks(
            result,
            master,
            occurrenceKey: 'UTC:2026-12-01T12:00:00.000Z',
          ).attachments.length,
          following ? 0 : 1,
        );
      },
    );
  }

  for (final type in ['VEVENT', 'VTODO', 'VJOURNAL']) {
    test('$type persists nested participants in component patches', () {
      final baseline = _linkResource(type, const []);
      final component = IcalDocument.parse(
        _linkResource(type, const [
          'BEGIN:PARTICIPANT',
          'UID:person@example.test',
          'PARTICIPANT-TYPE:ACTIVE',
          'CALENDAR-ADDRESS:mailto:person@example.test',
          'END:PARTICIPANT',
        ]),
      ).calendarComponents.single;
      final target = IcalComponentKey(componentType: type, uid: 'linked-item');
      final patch = DavMutationPatch(
        target: target,
        scope: DavMutationScope.object,
        operations: [
          DavPatchOperation.removeComponent(componentKey: target),
          DavPatchOperation.addComponent(component),
        ],
      );
      final restored = DavMutationPatch.fromJsonString(patch.toJsonString());
      final result = restored.applyTo(baseline, nowUtc: DateTime.utc(2026));
      final stored = IcalDocument.parse(result).calendarComponents.single;
      final participant = stored.components.single;
      expect(participant.name, 'PARTICIPANT');
      expect(participant.firstProperty('UID')?.rawValue, 'person@example.test');
      expect(participant.firstProperty('PARTICIPANT-TYPE')?.rawValue, 'ACTIVE');
      expect(
        participant.firstProperty('CALENDAR-ADDRESS')?.rawValue,
        'mailto:person@example.test',
      );
    });
  }

  for (final type in ['VEVENT', 'VTODO', 'VJOURNAL']) {
    test(
      '$type link patches preserve grouped rows and edit duplicates individually',
      () {
        const duplicate = 'https://example.test/report.pdf';
        const originalUrl = 'https://example.test/project';
        final raw = _linkResource(type, [
          'URL;X-ORIGIN=server:$originalUrl',
          'kept.ATTACH;X-METADATA="one,two",three:$duplicate',
          'changed.ATTACH;X-METADATA=four:$duplicate',
          'ATTACH;VALUE=BINARY;ENCODING=BASE64;X-FILENAME="résumé^.txt":AAEC/w==',
          'ATTACH;MANAGED-ID=provider;SIZE=12:https://example.test/managed',
          if (type != 'VJOURNAL') ...[
            'BEGIN:VALARM',
            'ACTION:AUDIO',
            'TRIGGER:-PT10M',
            'ATTACH;FMTTYPE=audio/basic:https://example.test/alarm',
            'END:VALARM',
          ],
        ]);
        final target = IcalComponentKey(
          componentType: type,
          uid: 'linked-item',
        );
        final links = readIcalItemLinks(raw, target);
        final properties = editableAttachmentProperties(links);
        expect(properties, hasLength(4));
        final patch = DavMutationPatch(
          target: target,
          scope: DavMutationScope.object,
          operations: [
            DavPatchOperation.setRaw(
              'URL',
              '$originalUrl/edited',
              preserveParameters: true,
            ),
            DavPatchOperation.replaceRepeatedRaw('ATTACH', [
              DavRawPropertyValue.fromProperty(properties[0]),
              DavRawPropertyValue.fromProperty(
                properties[1]..rawValue = '$duplicate/edited',
              ),
              DavRawPropertyValue.fromProperty(properties[2]),
              DavRawPropertyValue.fromProperty(properties[3]),
            ]),
          ],
        );
        final changed = DavMutationPatch.fromJsonString(patch.toJsonString())
            .applyTo(raw, nowUtc: DateTime.utc(2026, 11, 29));
        final edited = readIcalItemLinks(changed, target);
        expect(edited.url!.rawValue, '$originalUrl/edited');
        expect(edited.url!.parameterValue('X-ORIGIN'), 'server');
        expect(
          edited.attachments.first.originalPhysicalLines,
          links.attachments.first.originalPhysicalLines,
        );
        final topLevel = editableAttachmentProperties(edited);
        expect(topLevel.map((property) => property.group), [
          'kept',
          'changed',
          null,
          null,
        ]);
        expect(topLevel[1].rawValue, '$duplicate/edited');
        expect(topLevel[1].parameterValue('X-METADATA'), 'four');
        expect(edited.attachments[2].decode(), [0, 1, 2, 255]);
        expect(edited.attachments[3].isEditable, isFalse);
        expect(
          edited.attachments.where((attachment) => attachment.fromAlarm),
          hasLength(type == 'VJOURNAL' ? 0 : 1),
        );
        final removed = DavMutationPatch(
          target: target,
          scope: DavMutationScope.object,
          operations: [
            DavPatchOperation.setRaw('URL', null),
            DavPatchOperation.replaceRepeatedRaw('ATTACH', [
              for (final property in topLevel.skip(1))
                DavRawPropertyValue.fromProperty(property),
            ]),
          ],
        ).applyTo(changed, nowUtc: DateTime.utc(2026, 11, 29));
        expect(readIcalItemLinks(removed, target).url, isNull);
        expect(
          editableAttachmentProperties(readIcalItemLinks(removed, target)),
          hasLength(3),
        );
      },
    );

    test(
      '$type derived URL and attachments cannot be removed through a patch',
      () {
        final raw = _linkResource(type, [
          'URL;DERIVED=TRUE:https://example.test/owner',
          'ATTACH;DERIVED=TRUE:https://example.test/file',
        ]);
        for (final operation in [
          DavPatchOperation.setRaw('URL', null),
          DavPatchOperation.setRaw(
            'URL',
            'https://example.test/changed',
            preserveParameters: true,
          ),
          DavPatchOperation.replaceRepeatedRaw('ATTACH', const []),
        ]) {
          final patch = DavMutationPatch(
            target: IcalComponentKey(componentType: type, uid: 'linked-item'),
            scope: DavMutationScope.object,
            operations: [operation],
          );
          expect(
            () => patch.applyTo(raw, nowUtc: DateTime.utc(2026, 11, 29)),
            throwsA(isA<DavException>()),
          );
        }
      },
    );

    test(
      '$type independently changed attachments merge and shared rows conflict',
      () {
        const first = 'ATTACH;X-SIDE=one:https://example.test/file';
        const second = 'ATTACH;X-SIDE=two:https://example.test/file';
        const url = 'URL:https://example.test/project';
        final original = _linkResource(type, [first, second, url]);
        final target = IcalComponentKey(
          componentType: type,
          uid: 'linked-item',
        );
        final properties = editableAttachmentProperties(
          readIcalItemLinks(original, target),
        );
        final patch = DavMutationPatch(
          target: target,
          scope: DavMutationScope.object,
          operations: [
            DavPatchOperation.replaceRepeatedRaw('ATTACH', [
              DavRawPropertyValue.fromProperty(
                properties.first..rawValue = 'https://example.test/local',
              ),
              DavRawPropertyValue.fromProperty(properties.last),
            ]),
          ],
        );
        DavConflictAnalysis analyze(String other) =>
            const DavConflictAnalyzer().analyzeUpdate(
              baselineRawIcs: original,
              currentRemoteRawIcs: other,
              localPatch: patch,
              nowUtc: DateTime.utc(2026, 11, 29),
            );
        final remoteSecond = second.replaceFirst('two', 'remote');
        final merged = analyze(
          _linkResource(type, [first, remoteSecond, '$url/new']),
        );
        expect(merged.outcome, DavConflictOutcome.autoMerged);
        expect(merged.mergedRawIcs, contains(remoteSecond));
        expect(
          merged.mergedRawIcs,
          contains('ATTACH;X-SIDE=one:https://example.test/local'),
        );
        expect(merged.mergedRawIcs, contains('$url/new'));
        final competing = _linkResource(type, [
          first.replaceFirst('/file', '/other'),
          remoteSecond,
          url,
        ]);
        expect(analyze(competing).outcome, DavConflictOutcome.conflict);
        final retained = const DavConflictAnalyzer()
            .reapplyLocal(
              baselineRawIcs: original,
              remoteRawIcs: competing,
              localPatch: patch,
            )
            .applyTo(competing, nowUtc: DateTime.utc(2026, 11, 29));
        expect(retained, contains(remoteSecond));
      },
    );
  }

  test(
    'attachment reapply leaves an inseparable peer replacement unresolved',
    () {
      const target = IcalComponentKey(
        componentType: 'VEVENT',
        uid: 'linked-item',
      );
      const first = 'https://example.test/one';
      const second = 'https://example.test/two';
      const third = 'https://example.test/three';
      const local = 'https://example.test/local';
      const peer = 'https://example.test/peer';
      String resource(List<String> urls) =>
          _linkResource('VEVENT', [for (final url in urls) 'ATTACH:$url']);
      final patch = DavMutationPatch(
        target: target,
        scope: DavMutationScope.object,
        operations: [
          DavPatchOperation.replaceRepeatedRaw('ATTACH', [
            for (final url in [local, second, third])
              DavRawPropertyValue(value: url),
          ]),
        ],
      );
      expect(
        () => const DavConflictAnalyzer().reapplyLocal(
          baselineRawIcs: resource([first, second, third]),
          remoteRawIcs: resource([peer, third]),
          localPatch: patch,
        ),
        throwsA(
          isA<DavException>().having(
            (error) => error.code,
            'code',
            'DavConflictAmbiguousAttachmentEdit',
          ),
        ),
      );
    },
  );

  test(
    'patch codec is versioned and narrow edits preserve unknown content',
    () {
      final patch = DavMutationPatch(
        target: target,
        scope: DavMutationScope.recurrenceMaster,
        operations: [
          DavPatchOperation.setText('SUMMARY', 'Updated, title'),
          DavPatchOperation.replaceRepeatedRaw('CATEGORIES', const [
            DavRawPropertyValue(value: r'One\, retained'),
            DavRawPropertyValue(value: 'Two'),
          ]),
        ],
      );
      final decoded = DavMutationPatch.fromJsonString(patch.toJsonString());
      final result = decoded.applyTo(
        _baselineEvent,
        nowUtc: DateTime.utc(2026, 8, 8, 12),
      );
      final semantic = IcalSemanticDocument.parse(result);
      final master = semantic.components.first;

      expect(decoded.schemaVersion, davMutationPatchSchemaVersion);
      expect(master.summary, 'Updated, title');
      expect(master.categories, ['One, retained', 'Two']);
      expect(result, contains('X-UNKNOWN;X-PARAM="a,b":keep-me'));
      expect(result, contains('BEGIN:VTIMEZONE'));
      expect('BEGIN:VALARM'.allMatches(result), hasLength(2));
      expect(result, contains('RECURRENCE-ID;TZID=America/Vancouver'));
    },
  );

  test(
    'task progress patch writes coherent complete, reopen, and partial states',
    () {
      const taskTarget = IcalComponentKey(
        componentType: 'VTODO',
        uid: 'task@example.test',
      );
      String apply(int percent) => DavMutationPatch(
        target: taskTarget,
        scope: DavMutationScope.object,
        operations: [DavPatchOperation.setTaskProgress(percent)],
      ).applyTo(_task, nowUtc: DateTime.utc(2026, 8, 8, 12, 34, 56));

      final completed = IcalSemanticDocument.parse(apply(100))
          .components
          .single;
      expect(completed.status, 'COMPLETED');
      expect(completed.percentComplete, 100);
      expect(completed.completed?.rawValue, '20260808T123456Z');

      final reopened = IcalSemanticDocument.parse(apply(0)).components.single;
      expect(reopened.status, 'NEEDS-ACTION');
      expect(reopened.percentComplete, isNull);
      expect(reopened.completed, isNull);

      final partial = IcalSemanticDocument.parse(apply(55)).components.single;
      expect(partial.status, 'IN-PROCESS');
      expect(partial.percentComplete, 55);
      expect(partial.completed, isNull);
    },
  );

  test(
    'an explicit task deadline replaces duration while retaining the resource',
    () {
      final baseline = _task
          .replaceFirst(
            'END:VTODO',
            'DTSTART:20260808T090000Z\r\nDURATION:PT2H\r\nRRULE:FREQ=DAILY;COUNT=3\r\nEND:VTODO',
          )
          .replaceFirst(
            'END:VCALENDAR',
            [
              'BEGIN:VTIMEZONE',
              'TZID:Etc/UTC',
              'BEGIN:STANDARD',
              'DTSTART:19700101T000000',
              'TZOFFSETFROM:+0000',
              'TZOFFSETTO:+0000',
              'END:STANDARD',
              'END:VTIMEZONE',
              'BEGIN:VTODO',
              'UID:task@example.test',
              'RECURRENCE-ID:20260807T090000Z',
              'DTSTAMP:20260808T000000Z',
              'DUE:20260807T110000Z',
              'STATUS:COMPLETED',
              'X-HISTORY:retained',
              'END:VTODO',
              'END:VCALENDAR',
            ].join('\r\n'),
          );
      final patch = buildDavTaskUpdatePatch(
        target: const IcalComponentKey(
          componentType: 'VTODO',
          uid: 'task@example.test',
        ),
        baselineRawIcs: baseline,
        fields: const {
          'microsoftDueDateTime': {
            'dateTime': '2026-08-08T12:00:00',
            'timeZone': 'UTC',
          },
          'microsoftDueTimeZone': 'UTC',
        },
      )!;
      final candidate = patch.applyTo(
        baseline,
        nowUtc: DateTime.utc(2026, 8, 8),
      );
      final document = IcalSemanticDocument.parse(candidate);
      final component = document.components.singleWhere(
        (component) => component.recurrenceIdKey == null,
      );
      expect(component.duration, isNull);
      expect(component.due?.rawValue, '20260808T120000Z');
      expect(component.start?.rawValue, '20260808T090000Z');
      expect(component.uid, 'task@example.test');
      expect(candidate, contains('RELATED-TO;RELTYPE=CHILD:child-uid'));
      expect(document.timeZones, hasLength(1));
      expect(component.recurrenceRules, ['FREQ=DAILY;COUNT=3']);
      final history = document.components.singleWhere(
        (component) => component.recurrenceIdKey != null,
      );
      expect(history.recurrenceId?.rawValue, '20260807T090000Z');
      expect(
        history.semanticHash,
        IcalSemanticDocument.parse(baseline).components
            .singleWhere((component) => component.recurrenceIdKey != null)
            .semanticHash,
      );
      expect(candidate, contains('X-HISTORY:retained'));
    },
  );

  test('parent patch preserves non-parent relationships', () {
    const taskTarget = IcalComponentKey(
      componentType: 'VTODO',
      uid: 'task@example.test',
    );
    final result = DavMutationPatch(
      target: taskTarget,
      scope: DavMutationScope.object,
      operations: [DavPatchOperation.setTaskParent('new-parent')],
    ).applyTo(_task, nowUtc: DateTime.utc(2026, 8, 8));
    final component = IcalSemanticDocument.parse(result).components.single;

    expect(component.parentUid, 'new-parent');
    expect(result, contains('RELATED-TO;RELTYPE=CHILD:child-uid'));
    expect(result, contains('RELATED-TO;RELTYPE=SIBLING:sibling-uid'));
    expect(result, isNot(contains('RELATED-TO:old-parent')));
  });

  test('editing one alarm preserves unsupported sibling alarms', () {
    final replacement = IcalComponent(
      name: 'VALARM',
      children: [
        _property('ACTION', 'DISPLAY'),
        _property('TRIGGER', '-PT45M'),
        _property('DESCRIPTION', 'Changed'),
      ],
      originalBeginLine: 'BEGIN:VALARM',
      originalEndLine: 'END:VALARM',
      structurallyDirty: true,
    );
    final result = DavMutationPatch(
      target: target,
      scope: DavMutationScope.recurrenceMaster,
      operations: [
        DavPatchOperation.replaceAlarm(alarmIndex: 0, alarm: replacement),
      ],
    ).applyTo(_baselineEvent, nowUtc: DateTime.utc(2026, 8, 8));

    expect('BEGIN:VALARM'.allMatches(result), hasLength(2));
    expect(result, contains('TRIGGER:-PT45M'));
    expect(result, contains('ACTION:AUDIO'));
    expect(result, contains('X-ALARM-UNKNOWN:keep'));
  });

  test('new DAV event restores a projected alarm without losing fields', () {
    final object = buildDavEventObject(
      DavEventMutationInput(
        title: 'Copied event',
        allDay: false,
        start: DateTime.utc(2026, 8, 8, 9),
        end: DateTime.utc(2026, 8, 8, 10),
        reminders: const {
          'minutes': [17],
          'alarms': [
            {
              'properties': [
                {'name': 'ACTION', 'value': 'DISPLAY'},
                {'name': 'DESCRIPTION', 'value': 'Imported reminder'},
                {'name': 'TRIGGER', 'value': '-PT17M'},
                {'name': 'X-ALARM-KEEP', 'value': 'opaque'},
              ],
            },
          ],
        },
      ),
      idFactory: () => 'copied-event',
      nowUtc: () => DateTime.utc(2026, 8, 8, 12),
    );

    expect(object.rawIcs, contains('DESCRIPTION:Imported reminder'));
    expect(object.rawIcs, contains('TRIGGER:-PT17M'));
    expect(object.rawIcs, contains('X-ALARM-KEEP:opaque'));
    expect(
      IcalSemanticDocument.parse(object.rawIcs).components.single.alarms,
      hasLength(1),
    );
  });

  test('event reminder edit replaces editable alarms and keeps siblings', () {
    final baseline = _baselineEvent.replaceFirst(
      'BEGIN:VALARM\r\nACTION:AUDIO',
      'BEGIN:VALARM\r\n'
          'ACTION:DISPLAY\r\n'
          'TRIGGER:-PT30M\r\n'
          'DESCRIPTION:Second reminder\r\n'
          'END:VALARM\r\n'
          'BEGIN:VALARM\r\n'
          'ACTION:AUDIO',
    );
    final patch = buildDavEventUpdatePatch(
      target: target,
      baselineRawIcs: baseline,
      input: DavEventMutationInput(
        title: 'Baseline',
        allDay: false,
        start: DateTime(2026, 8, 3, 9),
        end: DateTime(2026, 8, 3, 10),
        startTimeZone: 'America/Vancouver',
        endTimeZone: 'America/Vancouver',
        description: 'Baseline details',
        location: 'Room one',
        reminders: const {
          'overrides': [
            {'minutes': 45},
          ],
        },
        remindersChanged: true,
      ),
    );
    final result = patch!.applyTo(baseline, nowUtc: DateTime.utc(2026, 8, 8));

    expect('ACTION:DISPLAY'.allMatches(result), hasLength(1));
    expect(result, contains('TRIGGER:-PT45M'));
    expect(result, isNot(contains('TRIGGER:-PT15M')));
    expect(result, isNot(contains('TRIGGER:-PT30M')));
    expect(result, contains('ACTION:AUDIO'));
    expect(result, contains('X-ALARM-UNKNOWN:keep'));
  });

  test('editing one DAV reminder preserves the other editable alarm verbatim', () {
    final baseline = _baselineEvent.replaceFirst(
      'BEGIN:VALARM\r\nACTION:AUDIO',
      'BEGIN:VALARM\r\nACTION:DISPLAY\r\nTRIGGER:-PT30M\r\n'
          'DESCRIPTION:Second reminder\r\nX-ALARM-KEEP:second\r\nEND:VALARM\r\n'
          'BEGIN:VALARM\r\nACTION:AUDIO',
    );
    final patch = buildDavEventUpdatePatch(
      target: target,
      baselineRawIcs: baseline,
      input: DavEventMutationInput(
        title: 'Baseline',
        allDay: false,
        start: DateTime(2026, 8, 3, 9),
        end: DateTime(2026, 8, 3, 10),
        startTimeZone: 'America/Vancouver',
        endTimeZone: 'America/Vancouver',
        description: 'Baseline details',
        location: 'Room one',
        reminders: const {
          'davEditableRows': [
            {'originalIndex': 0, 'minutes': 15},
            {'originalIndex': 1, 'minutes': 45},
          ],
        },
        remindersChanged: true,
      ),
    );
    final result = patch!.applyTo(baseline, nowUtc: DateTime.utc(2026, 8, 8));
    expect(result, contains('TRIGGER:-PT15M'));
    expect(result, contains('X-ALARM-UNKNOWN:keep'));
    expect(result, contains('TRIGGER:-PT45M'));
    expect(result, contains('ACTION:AUDIO'));
  });

  test('DAV reminder removal and addition preserve unrelated alarms', () {
    final baseline = _baselineEvent.replaceFirst(
      'BEGIN:VALARM\r\nACTION:AUDIO',
      'BEGIN:VALARM\r\nACTION:DISPLAY\r\nTRIGGER:-PT30M\r\n'
          'DESCRIPTION:Second reminder\r\nX-ALARM-KEEP:second\r\nEND:VALARM\r\n'
          'BEGIN:VALARM\r\nACTION:AUDIO',
    );
    String apply(List<Map<String, Object?>> rows) => buildDavEventUpdatePatch(
      target: target,
      baselineRawIcs: baseline,
      input: DavEventMutationInput(
        title: 'Baseline',
        allDay: false,
        start: DateTime(2026, 8, 3, 9),
        end: DateTime(2026, 8, 3, 10),
        startTimeZone: 'America/Vancouver',
        endTimeZone: 'America/Vancouver',
        description: 'Baseline details',
        location: 'Room one',
        reminders: {'davEditableRows': rows},
        remindersChanged: true,
      ),
    )!.applyTo(baseline, nowUtc: DateTime.utc(2026, 8, 8));
    final removed = apply(const [
      {'originalIndex': 1, 'minutes': 30},
    ]);
    expect(removed, isNot(contains('TRIGGER:-PT15M')));
    expect(removed, contains('X-ALARM-KEEP:second'));
    expect(removed, contains('ACTION:AUDIO'));
    final added = apply(const [
      {'originalIndex': 0, 'minutes': 15},
      {'originalIndex': 1, 'minutes': 30},
      {'minutes': 0},
    ]);
    expect(added, contains('X-ALARM-UNKNOWN:keep'));
    expect(added, contains('X-ALARM-KEEP:second'));
    expect(added, contains('TRIGGER:-PT0M'));
    expect(added, contains('ACTION:AUDIO'));
  });

  for (final minutes in [
    <int>[0, 15, 30],
    <int>[30],
    <int>[30, 45],
  ]) {
    test('legacy minute edits $minutes preserve retained alarm metadata', () {
      const secondAlarm =
          'BEGIN:VALARM\r\nACTION:DISPLAY\r\nTRIGGER:-PT30M\r\nDESCRIPTION:Second\r\nX-KEEP:second\r\nEND:VALARM\r\n';
      final baseline = _baselineEvent
          .replaceFirst(
            'DESCRIPTION:Reminder',
            'DESCRIPTION:Custom first\r\nX-KEEP:first',
          )
          .replaceFirst(
            'BEGIN:VALARM\r\nACTION:AUDIO',
            '${secondAlarm}BEGIN:VALARM\r\nACTION:AUDIO',
          );
      final patch = buildDavEventUpdatePatch(
        target: target,
        baselineRawIcs: baseline,
        input: DavEventMutationInput(
          title: 'Baseline',
          allDay: false,
          start: DateTime(2026, 8, 3, 9),
          end: DateTime(2026, 8, 3, 10),
          startTimeZone: 'America/Vancouver',
          endTimeZone: 'America/Vancouver',
          description: 'Baseline details',
          location: 'Room one',
          reminders: {'minutes': minutes},
          remindersChanged: true,
        ),
      );
      final result = patch!.applyTo(baseline, nowUtc: DateTime.utc(2026, 8, 8));
      expect(result, contains(secondAlarm));
      expect(result, contains('X-ALARM-UNKNOWN:keep'));
      if (minutes.length > 1) {
        expect(result, contains('DESCRIPTION:Custom first\r\nX-KEEP:first'));
      } else {
        expect(result, isNot(contains('X-KEEP:first')));
      }
    });
  }

  test('UTC task dates preserve the entered wall-clock value', () {
    final object = buildDavTaskObject(
      const {
        'title': 'UTC task',
        'microsoftDueDateTime': {
          'dateTime': '2026-08-09T09:30:00',
          'timeZone': 'UTC',
        },
        'microsoftDueTimeZone': 'UTC',
      },
      idFactory: () => 'utc-task',
      nowUtc: () => DateTime.utc(2026, 8, 8),
    );

    final task = IcalSemanticDocument.parse(object.rawIcs).components.single;
    expect(task.due?.rawValue, '20260809T093000Z');
    expect(task.due?.kind, IcalTemporalKind.utcDateTime);
  });

  test('task category edits retain multiple property parameters', () {
    const baseline = '''BEGIN:VCALENDAR\r
VERSION:2.0\r
BEGIN:VTODO\r
UID:categories@example.test\r
SUMMARY:Categories\r
CATEGORIES;LANGUAGE=en:One,Two\r
CATEGORIES;X-KEEP=yes:Three\r
END:VTODO\r
END:VCALENDAR\r
''';
    final patch = buildDavTaskUpdatePatch(
      target: const IcalComponentKey(
        componentType: 'VTODO',
        uid: 'categories@example.test',
      ),
      baselineRawIcs: baseline,
      fields: const {
        'categories': ['Two', 'Three', 'Four'],
      },
    );

    final result = patch!.applyTo(baseline, nowUtc: DateTime.utc(2026, 8, 8));
    expect(result, contains('CATEGORIES;LANGUAGE=en:Two,Four'));
    expect(result, contains('CATEGORIES;X-KEEP=yes:Three'));
    expect(IcalSemanticDocument.parse(result).components.single.categories, [
      'Two',
      'Four',
      'Three',
    ]);
  });

  test('task reminder update replaces DISPLAY and preserves AUDIO sibling', () {
    const baseline = '''BEGIN:VCALENDAR\r
VERSION:2.0\r
BEGIN:VTODO\r
UID:task-alarm@example.test\r
DTSTART:20260809T090000Z\r
DUE:20260809T100000Z\r
SUMMARY:Task with alarms\r
BEGIN:VALARM\r
ACTION:DISPLAY\r
DESCRIPTION:Imported reminder\r
TRIGGER;VALUE=DATE-TIME:20260809T080000Z\r
END:VALARM\r
BEGIN:VALARM\r
ACTION:AUDIO\r
TRIGGER:-PT5M\r
ATTACH:Glass\r
X-ALARM-KEEP:opaque\r
END:VALARM\r
END:VTODO\r
END:VCALENDAR\r
''';
    final patch = buildDavTaskUpdatePatch(
      target: const IcalComponentKey(
        componentType: 'VTODO',
        uid: 'task-alarm@example.test',
      ),
      baselineRawIcs: baseline,
      fields: const {
        'microsoftIsReminderOn': true,
        'microsoftReminderDateTime': {
          'dateTime': '2026-08-09T07:30:00Z',
          'timeZone': 'UTC',
        },
      },
    );

    final result = patch!.applyTo(baseline, nowUtc: DateTime.utc(2026, 8, 8));
    expect('BEGIN:VALARM'.allMatches(result), hasLength(2));
    expect(result, contains('TRIGGER;VALUE=DATE-TIME:20260809T073000Z'));
    expect(result, isNot(contains('20260809T080000Z')));
    expect(result, contains('ACTION:AUDIO'));
    expect(result, contains('ATTACH:Glass'));
    expect(result, contains('X-ALARM-KEEP:opaque'));
  });

  test(
    'recurring task completion records an exception and advances the master',
    () {
      final patch = buildDavRecurringTaskCompletionPatch(
        target: const IcalComponentKey(
          componentType: 'VTODO',
          uid: 'recurring-task@example.test',
        ),
        baselineRawIcs: _recurringTask,
        completedAtUtc: DateTime.utc(2026, 8, 9, 17, 30),
        nowUtc: () => DateTime.utc(2026, 8, 9, 18),
      );
      final result = patch.applyTo(
        _recurringTask,
        nowUtc: DateTime.utc(2026, 8, 9, 18),
      );
      final semantic = IcalSemanticDocument.parse(result);
      final master = semantic.components.singleWhere(
        (component) => component.recurrenceId == null,
      );
      final exception = semantic.components.singleWhere(
        (component) => component.recurrenceId != null,
      );

      expect(master.start?.rawValue, '20260810');
      expect(master.due?.rawValue, '20260811');
      expect(master.recurrenceRules, ['FREQ=DAILY;COUNT=2']);
      expect(master.status, isNull);
      expect(master.percentComplete, isNull);
      expect(master.completed, isNull);
      expect(master.lastModified?.rawValue, '20260809T180000Z');
      expect(master.dtstamp?.rawValue, '20260809T180000Z');

      expect(exception.recurrenceIdKey, 'VALUE=DATE:20260810');
      expect(exception.start?.rawValue, '20260809');
      expect(exception.due?.rawValue, '20260810');
      expect(exception.summary, 'Recurring task');
      expect(exception.description, 'Retained details');
      expect(exception.location, 'Vancouver');
      expect(exception.url, 'https://cloud.example.test/task/1');
      expect(exception.priority, 4);
      expect(exception.classification, 'PUBLIC');
      expect(exception.status, 'COMPLETED');
      expect(exception.percentComplete, 100);
      expect(exception.completed?.rawValue, '20260809T173000Z');
      expect(result, contains('X-UNKNOWN:keep-me'));
      expect(result, contains('BEGIN:VALARM'));
    },
  );

  for (final device in [
    (zone: 'UTC', advancedDue: '20260811T090000Z'),
    (zone: 'America/Vancouver', advancedDue: '20260811T160000Z'),
  ]) {
    test(
      'Nextcloud 0.18.1 floating history and device-local advancement parity ${device.zone}',
      () {
        final zone = ProcessTimeZone();
        addTearDown(zone.restore);
        zone.set(device.zone);
        final baseline = _recurringTask
            .replaceFirst(
              'DTSTART;VALUE=DATE:20260809',
              'DTSTART;TZID=America/New_York:20260809T090000',
            )
            .replaceFirst(
              'DUE;VALUE=DATE:20260810',
              'DUE;TZID=America/New_York:20260810T090000',
            );
        final completed = buildDavRecurringTaskCompletionPatch(
          target: const IcalComponentKey(
            componentType: 'VTODO',
            uid: 'recurring-task@example.test',
          ),
          baselineRawIcs: baseline,
          nowUtc: () => DateTime.utc(2026, 8, 10, 18),
        ).applyTo(baseline, nowUtc: DateTime.utc(2026, 8, 10, 18));
        final components = IcalSemanticDocument.parse(completed).components;
        final master = components.singleWhere(
          (component) => component.recurrenceIdKey == null,
        );
        final history = components.singleWhere(
          (component) => component.recurrenceIdKey != null,
        );
        expect(master.due?.rawValue, device.advancedDue);
        expect(master.due?.kind, IcalTemporalKind.utcDateTime);
        expect(master.recurrenceRules, ['FREQ=DAILY;COUNT=2']);
        expect(history.recurrenceId?.rawValue, '20260810T090000');
        expect(history.recurrenceId?.kind, IcalTemporalKind.floatingDateTime);
        expect(history.due?.rawValue, '20260810T090000');
        expect(history.due?.kind, IcalTemporalKind.floatingDateTime);
      },
      skip: !Platform.isLinux,
    );
  }

  test('last COUNT occurrence completes both exception and master', () {
    final baseline = _recurringTask.replaceFirst('COUNT=3', 'COUNT=1');
    final result = buildDavRecurringTaskCompletionPatch(
      target: const IcalComponentKey(
        componentType: 'VTODO',
        uid: 'recurring-task@example.test',
      ),
      baselineRawIcs: baseline,
      nowUtc: () => DateTime.utc(2026, 8, 9, 18),
    ).applyTo(baseline, nowUtc: DateTime.utc(2026, 8, 9, 18));
    final components = IcalSemanticDocument.parse(result).components;
    final master = components.singleWhere(
      (component) => component.recurrenceId == null,
    );

    expect(components, hasLength(2));
    expect(master.due?.rawValue, '20260810');
    expect(master.recurrenceRules, ['FREQ=DAILY;COUNT=1']);
    expect(master.status, 'COMPLETED');
    expect(master.percentComplete, 100);
    expect(master.completed?.rawValue, '20260809T180000Z');
  });

  test('an exhausted UNTIL rule retains the master and records history', () {
    final baseline = _recurringTask.replaceFirst(
      'FREQ=DAILY;COUNT=3',
      'FREQ=DAILY;UNTIL=20260810',
    );
    final result = buildDavRecurringTaskCompletionPatch(
      target: const IcalComponentKey(
        componentType: 'VTODO',
        uid: 'recurring-task@example.test',
      ),
      baselineRawIcs: baseline,
      nowUtc: () => DateTime.utc(2026, 8, 9, 18),
    ).applyTo(baseline, nowUtc: DateTime.utc(2026, 8, 9, 18));
    final components = IcalSemanticDocument.parse(result).components;
    final master = components.singleWhere(
      (component) => component.recurrenceId == null,
    );

    expect(components, hasLength(2));
    expect(master.due?.rawValue, '20260810');
    expect(master.start?.rawValue, '20260809');
    expect(master.status, isNull);
    expect(master.recurrenceRules, ['FREQ=DAILY;UNTIL=20260810']);
  });

  test(
    'component add and remove round-trip without replacing the resource',
    () {
      final exception = IcalComponent(
        name: 'VEVENT',
        children: [
          _property('UID', 'event@example.test'),
          _property('DTSTAMP', '20260808T120000Z'),
          _property('RECURRENCE-ID', '20260817T090000'),
          _property('DTSTART', '20260817T130000'),
          _property('DTEND', '20260817T140000'),
          _property('SUMMARY', 'Added exception'),
        ],
        originalBeginLine: 'BEGIN:VEVENT',
        originalEndLine: 'END:VEVENT',
        structurallyDirty: true,
      );
      final add = DavMutationPatch(
        target: const IcalComponentKey(
          componentType: 'VEVENT',
          uid: 'event@example.test',
          recurrenceIdKey: '20260817T090000',
        ),
        scope: DavMutationScope.occurrence,
        operations: [DavPatchOperation.addComponent(exception)],
      );
      final decoded = DavMutationPatch.fromJsonString(add.toJsonString());
      final added = decoded.applyTo(
        _baselineEvent,
        nowUtc: DateTime.utc(2026, 8, 8),
      );

      expect('BEGIN:VEVENT'.allMatches(added), hasLength(3));
      expect(added, contains('SUMMARY:Added exception'));
      expect(added, contains('X-UNKNOWN;X-PARAM="a,b":keep-me'));
      expect(decoded.changedProperties, {'COMPONENT-SET'});

      final removed = DavMutationPatch(
        target: const IcalComponentKey(
          componentType: 'VEVENT',
          uid: 'event@example.test',
          recurrenceIdKey: 'TZID=America/Vancouver:20260810T090000',
        ),
        scope: DavMutationScope.recurrenceException,
        operations: [DavPatchOperation.removeComponent()],
      ).applyTo(_baselineEvent, nowUtc: DateTime.utc(2026, 8, 8));
      expect('BEGIN:VEVENT'.allMatches(removed), hasLength(1));
      expect(removed, contains('BEGIN:VTIMEZONE'));
      expect(removed, contains('X-UNKNOWN;X-PARAM="a,b":keep-me'));
    },
  );

  test('component-set mutation conflicts with any semantic remote edit', () {
    final patch = DavMutationPatch(
      target: const IcalComponentKey(
        componentType: 'VEVENT',
        uid: 'event@example.test',
        recurrenceIdKey: '20260817T090000',
      ),
      scope: DavMutationScope.occurrence,
      operations: [
        DavPatchOperation.addComponent(
          IcalComponent(
            name: 'VEVENT',
            children: [
              _property('UID', 'event@example.test'),
              _property('RECURRENCE-ID', '20260817T090000'),
              _property('DTSTART', '20260817T090000'),
              _property('DTEND', '20260817T100000'),
            ],
            originalBeginLine: 'BEGIN:VEVENT',
            originalEndLine: 'END:VEVENT',
            structurallyDirty: true,
          ),
        ),
      ],
    );

    final result = const DavConflictAnalyzer().analyzeUpdate(
      baselineRawIcs: _baselineEvent,
      currentRemoteRawIcs: _baselineEvent.replaceFirst(
        'LOCATION:Room one',
        'LOCATION:Remote room',
      ),
      localPatch: patch,
      nowUtc: DateTime.utc(2026, 8, 8),
    );
    expect(result.outcome, DavConflictOutcome.conflict);
    expect(result.conflictCode, 'DavConflictBroadRecurrenceChange');
  });

  test('one-occurrence edit adds an in-resource detached exception', () {
    final baseline = _baselineEvent.replaceFirst('COUNT=2', 'COUNT=3');
    final patch = buildDavEventOccurrenceExceptionPatch(
      uid: 'event@example.test',
      occurrenceKey: 'TZID=America/Vancouver:20260817T090000',
      baselineRawIcs: baseline,
      input: DavEventMutationInput(
        title: 'Only this occurrence',
        allDay: false,
        start: DateTime(2026, 8, 17, 14),
        end: DateTime(2026, 8, 17, 15),
        startTimeZone: 'America/Vancouver',
        endTimeZone: 'America/Vancouver',
        remindersChanged: true,
        reminders: const {
          'overrides': [
            {'minutes': 15},
            {'minutes': 45},
          ],
        },
      ),
      nowUtc: () => DateTime.utc(2026, 8, 8, 12),
    );
    final candidate = patch.applyTo(
      baseline,
      nowUtc: DateTime.utc(2026, 8, 8, 12),
    );
    final semantic = IcalSemanticDocument.parse(candidate);
    final added = semantic.components.singleWhere(
      (component) =>
          component.recurrenceIdKey == 'TZID=America/Vancouver:20260817T090000',
    );

    expect(patch.scope, DavMutationScope.occurrence);
    expect(added.summary, 'Only this occurrence');
    expect(added.start?.rawValue, '20260817T140000');
    // Two edited display reminders plus the preserved opaque audio alarm.
    expect(added.alarms, hasLength(3));
    expect(candidate, contains('X-ALARM-UNKNOWN:keep'));
    expect(candidate, contains('RRULE:FREQ=WEEKLY;COUNT=3'));
    expect(candidate, contains('X-UNKNOWN;X-PARAM="a,b":keep-me'));
  });

  test('this-and-following edit writes an RFC 5545 range exception', () {
    final baseline = _baselineEvent.replaceFirst('COUNT=2', 'COUNT=3');
    final patch = buildDavEventOccurrenceExceptionPatch(
      uid: 'event@example.test',
      occurrenceKey: 'TZID=America/Vancouver:20260817T090000',
      baselineRawIcs: baseline,
      input: DavEventMutationInput(
        title: 'Following occurrences',
        allDay: false,
        start: DateTime(2026, 8, 17, 11),
        end: DateTime(2026, 8, 17, 12, 30),
        startTimeZone: 'America/Vancouver',
        endTimeZone: 'America/Vancouver',
      ),
      thisAndFuture: true,
      nowUtc: () => DateTime.utc(2026, 8, 8, 12),
    );
    final candidate = patch.applyTo(
      baseline,
      nowUtc: DateTime.utc(2026, 8, 8, 12),
    );
    final range = IcalSemanticDocument.parse(candidate).components
        .singleWhere((component) => component.recurrenceRange != null);

    expect(range.recurrenceRange, 'THISANDFUTURE');
    expect(range.recurrenceId?.rawValue, '20260817T090000');
    expect(range.start?.rawValue, '20260817T110000');
    expect(range.end?.rawValue, '20260817T123000');
    expect(candidate, contains('RANGE=THISANDFUTURE'));
  });

  test('this-and-following edit promotes an existing exception to a range', () {
    final patch = buildDavEventOccurrenceExceptionPatch(
      uid: 'event@example.test',
      occurrenceKey: 'TZID=America/Vancouver:20260810T090000',
      baselineRawIcs: _baselineEvent,
      input: DavEventMutationInput(
        title: 'Promoted exception',
        allDay: false,
        start: DateTime(2026, 8, 10, 13),
        end: DateTime(2026, 8, 10, 14),
        startTimeZone: 'America/Vancouver',
        endTimeZone: 'America/Vancouver',
      ),
      thisAndFuture: true,
    );
    final candidate = patch.applyTo(
      _baselineEvent,
      nowUtc: DateTime.utc(2026, 8, 8, 12),
    );
    final semantic = IcalSemanticDocument.parse(candidate);
    final exception = semantic.components.singleWhere(
      (component) => component.recurrenceId != null,
    );

    expect(semantic.components, hasLength(2));
    expect(exception.recurrenceRange, 'THISANDFUTURE');
    expect(exception.summary, 'Promoted exception');
  });

  test('one-occurrence delete creates or updates a cancelled exception', () {
    final generated = buildDavEventOccurrenceCancellationPatch(
      uid: 'event@example.test',
      occurrenceKey: 'TZID=America/Vancouver:20260817T090000',
      baselineRawIcs: _baselineEvent,
      nowUtc: () => DateTime.utc(2026, 8, 8, 12),
    ).applyTo(_baselineEvent, nowUtc: DateTime.utc(2026, 8, 8, 12));
    expect(generated, contains('STATUS:CANCELLED'));
    expect('BEGIN:VEVENT'.allMatches(generated), hasLength(3));

    final existing = buildDavEventOccurrenceCancellationPatch(
      uid: 'event@example.test',
      occurrenceKey: 'TZID=America/Vancouver:20260810T090000',
      baselineRawIcs: _baselineEvent,
    ).applyTo(_baselineEvent, nowUtc: DateTime.utc(2026, 8, 8, 12));
    final exception = IcalSemanticDocument.parse(existing).components
        .singleWhere((component) => component.recurrenceIdKey != null);
    expect(exception.status, 'CANCELLED');
    expect('BEGIN:VEVENT'.allMatches(existing), hasLength(2));
  });

  test('this-and-following delete writes a cancelled range exception', () {
    final candidate = buildDavEventOccurrenceCancellationPatch(
      uid: 'event@example.test',
      occurrenceKey: 'TZID=America/Vancouver:20260817T090000',
      baselineRawIcs: _baselineEvent,
      thisAndFuture: true,
      nowUtc: () => DateTime.utc(2026, 8, 8, 12),
    ).applyTo(_baselineEvent, nowUtc: DateTime.utc(2026, 8, 8, 12));
    final exception = IcalSemanticDocument.parse(candidate).components
        .singleWhere(
          (component) => component.recurrenceRange == 'THISANDFUTURE',
        );

    expect(exception.status, 'CANCELLED');
    expect(exception.recurrenceRange, 'THISANDFUTURE');
  });

  test(
    'three-way merge applies disjoint local change to current server body',
    () {
      final remote = _baselineEvent.replaceFirst(
        'LOCATION:Room one',
        'LOCATION:Room two',
      );
      final patch = DavMutationPatch(
        target: target,
        scope: DavMutationScope.recurrenceMaster,
        operations: [DavPatchOperation.setText('SUMMARY', 'Local summary')],
      );

      final result = const DavConflictAnalyzer().analyzeUpdate(
        baselineRawIcs: _baselineEvent,
        currentRemoteRawIcs: remote,
        localPatch: patch,
        nowUtc: DateTime.utc(2026, 8, 8),
      );

      expect(result.outcome, DavConflictOutcome.autoMerged);
      expect(result.remoteChangedProperties, {'LOCATION'});
      expect(result.mergedRawIcs, contains('SUMMARY:Local summary'));
      expect(result.mergedRawIcs, contains('LOCATION:Room two'));
      expect(result.mergedRawIcs, contains('X-UNKNOWN'));
    },
  );

  test(
    'same-property and broad recurrence edits become explicit conflicts',
    () {
      final summaryPatch = DavMutationPatch(
        target: target,
        scope: DavMutationScope.recurrenceMaster,
        operations: [DavPatchOperation.setText('SUMMARY', 'Local')],
      );
      final sameProperty = const DavConflictAnalyzer().analyzeUpdate(
        baselineRawIcs: _baselineEvent,
        currentRemoteRawIcs: _baselineEvent.replaceFirst(
          'SUMMARY:Baseline',
          'SUMMARY:Remote',
        ),
        localPatch: summaryPatch,
        nowUtc: DateTime.utc(2026, 8, 8),
      );
      expect(sameProperty.outcome, DavConflictOutcome.conflict);
      expect(sameProperty.conflictCode, 'DavConflictOverlappingProperties');

      final recurrencePatch = DavMutationPatch(
        target: target,
        scope: DavMutationScope.recurrenceMaster,
        operations: [DavPatchOperation.setRaw('RRULE', 'FREQ=DAILY;COUNT=5')],
      );
      final broad = const DavConflictAnalyzer().analyzeUpdate(
        baselineRawIcs: _baselineEvent,
        currentRemoteRawIcs: _baselineEvent.replaceFirst(
          'DESCRIPTION:Baseline details',
          'DESCRIPTION:Remote details',
        ),
        localPatch: recurrencePatch,
        nowUtc: DateTime.utc(2026, 8, 8),
      );
      expect(broad.outcome, DavConflictOutcome.conflict);
      expect(broad.conflictCode, 'DavConflictBroadRecurrenceChange');
    },
  );

  test(
    'exception-set change and stale delete cannot be silently overwritten',
    () {
      final local = DavMutationPatch(
        target: target,
        scope: DavMutationScope.recurrenceMaster,
        operations: [DavPatchOperation.setText('SUMMARY', 'Local')],
      );
      final addedException = _baselineEvent.replaceFirst(
        'END:VCALENDAR',
        '''BEGIN:VEVENT\r
UID:event@example.test\r
RECURRENCE-ID;TZID=America/Vancouver:20260817T090000\r
DTSTART;TZID=America/Vancouver:20260817T120000\r
DTEND;TZID=America/Vancouver:20260817T130000\r
SUMMARY:New exception\r
END:VEVENT\r
END:VCALENDAR''',
      );
      final recurrenceSet = const DavConflictAnalyzer().analyzeUpdate(
        baselineRawIcs: _baselineEvent,
        currentRemoteRawIcs: addedException,
        localPatch: local,
        nowUtc: DateTime.utc(2026, 8, 8),
      );
      expect(recurrenceSet.outcome, DavConflictOutcome.conflict);
      expect(recurrenceSet.remoteChangedProperties, {'RECURRENCE-SET'});

      final staleDelete = const DavConflictAnalyzer().analyzeDelete(
        baselineRawIcs: _baselineEvent,
        currentRemoteRawIcs: _baselineEvent.replaceFirst(
          'LOCATION:Room one',
          'LOCATION:Remote room',
        ),
      );
      expect(staleDelete.outcome, DavConflictOutcome.conflict);
      expect(staleDelete.conflictCode, 'DavConflictStaleDelete');
    },
  );

  test('server folding canonicalization is not treated as a conflict', () {
    final folded = _baselineEvent.replaceFirst(
      'DESCRIPTION:Baseline details',
      'DESCRIPTION:Baseline\r\n  details',
    );
    final patch = DavMutationPatch(
      target: target,
      scope: DavMutationScope.recurrenceMaster,
      operations: [DavPatchOperation.setText('SUMMARY', 'Local')],
    );
    final result = const DavConflictAnalyzer().analyzeUpdate(
      baselineRawIcs: _baselineEvent,
      currentRemoteRawIcs: folded,
      localPatch: patch,
      nowUtc: DateTime.utc(2026, 8, 8),
    );

    expect(result.outcome, DavConflictOutcome.remoteUnchanged);
    expect(result.mergedRawIcs, contains('SUMMARY:Local'));
  });
}

IcalProperty _property(String name, String value) => IcalProperty(
  group: null,
  name: name,
  parameters: const [],
  rawValue: value,
  originalPhysicalLines: const [],
  isDirty: true,
);

const _baselineEvent = '''BEGIN:VCALENDAR\r
VERSION:2.0\r
PRODID:-//BusyMax Test//EN\r
BEGIN:VTIMEZONE\r
TZID:America/Vancouver\r
X-LIC-LOCATION:America/Vancouver\r
BEGIN:STANDARD\r
DTSTART:19701101T020000\r
TZOFFSETFROM:-0700\r
TZOFFSETTO:-0800\r
RRULE:FREQ=YEARLY;BYMONTH=11;BYDAY=1SU\r
END:STANDARD\r
BEGIN:DAYLIGHT\r
DTSTART:19700308T020000\r
TZOFFSETFROM:-0800\r
TZOFFSETTO:-0700\r
RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=2SU\r
END:DAYLIGHT\r
END:VTIMEZONE\r
BEGIN:VEVENT\r
UID:event@example.test\r
DTSTART;TZID=America/Vancouver:20260803T090000\r
DTEND;TZID=America/Vancouver:20260803T100000\r
RRULE:FREQ=WEEKLY;COUNT=2\r
SUMMARY:Baseline\r
DESCRIPTION:Baseline details\r
LOCATION:Room one\r
CATEGORIES:One\r
X-UNKNOWN;X-PARAM="a,b":keep-me\r
BEGIN:VALARM\r
ACTION:DISPLAY\r
TRIGGER:-PT15M\r
DESCRIPTION:Reminder\r
END:VALARM\r
BEGIN:VALARM\r
ACTION:AUDIO\r
TRIGGER:-PT5M\r
X-ALARM-UNKNOWN:keep\r
END:VALARM\r
END:VEVENT\r
BEGIN:VEVENT\r
UID:event@example.test\r
RECURRENCE-ID;TZID=America/Vancouver:20260810T090000\r
DTSTART;TZID=America/Vancouver:20260810T110000\r
DTEND;TZID=America/Vancouver:20260810T120000\r
SUMMARY:Moved\r
END:VEVENT\r
END:VCALENDAR\r
''';

const _task = '''BEGIN:VCALENDAR\r
VERSION:2.0\r
PRODID:-//Nextcloud Tasks//EN\r
BEGIN:VTODO\r
UID:task@example.test\r
SUMMARY:Task\r
STATUS:IN-PROCESS\r
PERCENT-COMPLETE:25\r
COMPLETED:20260801T120000Z\r
RELATED-TO:old-parent\r
RELATED-TO;RELTYPE=CHILD:child-uid\r
RELATED-TO;RELTYPE=SIBLING:sibling-uid\r
X-PINNED:1\r
END:VTODO\r
END:VCALENDAR\r
''';

const _recurringTask = '''BEGIN:VCALENDAR\r
VERSION:2.0\r
PRODID:-//Nextcloud Tasks//EN\r
BEGIN:VTODO\r
UID:recurring-task@example.test\r
DTSTAMP:20260801T120000Z\r
DTSTART;VALUE=DATE:20260809\r
DUE;VALUE=DATE:20260810\r
RRULE:FREQ=DAILY;COUNT=3\r
SUMMARY:Recurring task\r
DESCRIPTION:Retained details\r
LOCATION:Vancouver\r
URL:https://cloud.example.test/task/1\r
PRIORITY:4\r
X-UNKNOWN:keep-me\r
BEGIN:VALARM\r
ACTION:DISPLAY\r
DESCRIPTION:This is a todo reminder.\r
TRIGGER;RELATED=END:-PT1H\r
END:VALARM\r
END:VTODO\r
END:VCALENDAR\r
''';

String _linkResource(String type, List<String> properties) => [
  'BEGIN:VCALENDAR',
  'VERSION:2.0',
  'PRODID:-//BusyMax//Link QA//EN',
  'BEGIN:$type',
  'UID:linked-item',
  'DTSTAMP:20261129T100000Z',
  'DTSTART:20261129T120000Z',
  if (type == 'VEVENT') 'DTEND:20261129T130000Z',
  ...properties,
  'END:$type',
  'END:VCALENDAR',
  '',
].join('\r\n');
