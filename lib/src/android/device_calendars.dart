import 'dart:convert';

import 'package:busymax_android_platform/busymax_android_platform.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers/account_providers.dart';
import '../app/providers/runtime_providers.dart';
import '../calendar_providers/calendar_provider_capabilities.dart';
import '../core/time/provider_date_time.dart';
import '../db/app_database.dart';
import '../db/creation_receipt_store.dart';
import '../features/accounts/data/accounts_repository.dart';
import '../features/calendar/domain/event_editor_draft.dart';
import '../features/sync/account_sync_operations.dart';
import '../providers/busy_provider.dart';

typedef DeviceRow = Map<String, Object?>;

final deviceCalendarsProvider = Provider<DeviceCalendars>(
  (ref) => DeviceCalendars(
    ref.watch(databaseProvider),
    ref.watch(accountsRepositoryProvider),
    ref.watch(crossEngineAccountGateProvider),
    BusyMaxAndroidPlatform.instance,
  ),
);

String _key(List<Object?> fields) =>
    sha256.convert(utf8.encode(jsonEncode(fields))).toString();

/// Display names and e-mail comparisons never establish identity.
class DeviceCalendar {
  DeviceCalendar(this.row);
  final DeviceRow row;
  String get type => row['type'] as String;
  String get account => row['account'] as String;
  String get title => (row['title'] ?? row['name'] ?? row['id']).toString();
  bool get active => row['active'] == true;
  String get accountId => 'device:${_key([type, account])}';
  String get localId => row['id'] as String;
  String get id => '$accountId:${_key([localId, row['owner'], row['name']])}';
}

class DeviceCalendars {
  DeviceCalendars(
    this.db,
    this.accounts,
    this.gate,
    this.platform, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;
  final AppDatabase db;
  final AccountsRepository accounts;
  final CrossEngineAccountGate gate;
  final BusyMaxAndroidPlatform platform;
  final DateTime Function() _now;

  ({DateTime start, DateTime end}) get _projectionWindow {
    final utc = _now().toUtc();
    return (
      start: DateTime.utc(utc.year - 1, utc.month),
      end: DateTime.utc(utc.year + 1, utc.month),
    );
  }

  Future<List<DeviceCalendar>> discover() async =>
      (await platform.deviceCalendars()).map(DeviceCalendar.new).toList();

  Future<Set<String>> selected() async => {
    for (final source
        in await (db.select(db.calendarSources)..where(
              (s) =>
                  s.provider.equals('device_calendars') &
                  s.selected &
                  s.isDeleted.not(),
            ))
            .get())
      source.id,
  };

  Future<void> select(
    List<DeviceCalendar> choices,
    Set<String> selection,
  ) async {
    final previous = await selected();
    for (final accountId in choices.map((c) => c.accountId).toSet()) {
      final group = choices.where((c) => c.accountId == accountId);
      if (!group.any(
        (c) => selection.contains(c.id) || previous.contains(c.id),
      )) {
        continue;
      }
      await gate.run(accountId, () async {
        final first = group.first;
        await db.transaction(() async {
          if (await accounts.accountById(accountId) == null) {
            await accounts.upsertSignedInAccount(
              id: accountId,
              provider: BusyProvider.deviceCalendars,
              grantedScopes: '',
              tasksEnabled: false,
              providerAccountId: jsonEncode([first.type, first.account]),
              displayName: '${first.account} · ${first.type}',
            );
            await (db.update(db.accounts)..where((a) => a.id.equals(accountId)))
                .write(const AccountsCompanion(journalsEnabled: Value(false)));
          }
          // Saving a fresh selection replaces the visible set for this account.
          // A disappeared source keeps its cache but must not shadow a
          // replacement with a new provider-local ID.
          await (db.update(db.calendarSources)..where(
                (s) =>
                    s.accountId.equals(accountId) &
                    s.provider.equals('device_calendars') &
                    s.id.isNotIn(group.map((source) => source.id)),
              ))
              .write(
                const CalendarSourcesCompanion(
                  selected: Value(false),
                  readOnly: Value(true),
                  accessRole: Value('unavailable'),
                ),
              );
          for (final source in group) {
            if (!selection.contains(source.id)) {
              await (db.update(
                db.calendarSources,
              )..where((s) => s.id.equals(source.id))).write(
                const CalendarSourcesCompanion(
                  selected: Value(false),
                  readOnly: Value(true),
                ),
              );
            } else {
              await _store(source, false);
            }
          }
        });
        await refresh(accountId, null);
      });
    }
  }

  Future<void> _store(DeviceCalendar source, bool write) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final color = source.row['color'] as int?;
    await db
        .into(db.calendarSources)
        .insertOnConflictUpdate(
          CalendarSourcesCompanion.insert(
            id: source.id,
            accountId: source.accountId,
            provider: 'device_calendars',
            providerCalendarId: source.id,
            summary: source.title,
            selected: const Value(true),
            remindersEnabled: const Value(false),
            isDeleted: const Value(false),
            readOnly: Value(
              !write || !source.active || source.row['writable'] != true,
            ),
            accessRole: Value(source.active ? null : 'unavailable'),
            timeZone: Value(source.row['zone'] as String?),
            rawJson: Value(jsonEncode(source.row)),
            backgroundColor: Value(
              color == null
                  ? null
                  : '#${(color & 0xffffff).toRadixString(16).padLeft(6, "0")}',
            ),
            createdAtLocal: now,
            updatedAtLocal: now,
          ),
        );
  }

  /// The coordinator already holds the account gate. A null cursor, denied
  /// permission or changing inventory must never become an empty snapshot.
  Future<void> refresh(String accountId, String? sourceId) async {
    final sources =
        await (db.select(db.calendarSources)..where(
              (s) =>
                  s.accountId.equals(accountId) &
                  s.provider.equals('device_calendars') &
                  s.selected &
                  s.isDeleted.not() &
                  (sourceId == null
                      ? const Constant(true)
                      : s.id.equals(sourceId)),
            ))
            .get();
    if (sources.isEmpty) return;
    try {
      final available = {for (final c in await discover()) c.id: c};
      final write = await platform.hasCalendarPermission(write: true);
      final window = _projectionWindow;
      final start = window.start.millisecondsSinceEpoch;
      final end = window.end.millisecondsSinceEpoch;
      for (final source in sources) {
        final calendar = available[source.id];
        if (calendar == null || !calendar.active) {
          await (db.update(
            db.calendarSources,
          )..where((s) => s.id.equals(source.id))).write(
            const CalendarSourcesCompanion(
              readOnly: Value(true),
              accessRole: Value('unavailable'),
            ),
          );
          continue;
        }
        final rows = await platform.deviceOccurrences(calendar.row, start, end);
        final events = rows.map((row) => project(calendar, row)).toList();
        if (!await platform.hasCalendarPermission()) {
          throw StateError('Calendar permission lost.');
        }
        await db.transaction(() async {
          await _store(calendar, write);
          await (db.delete(
            db.calendarEvents,
          )..where((e) => e.calendarSourceId.equals(source.id))).go();
          await db.batch((batch) => batch.insertAll(db.calendarEvents, events));
        });
      }
    } on Object {
      await (db.update(db.calendarSources)..where(
            (s) =>
                s.accountId.equals(accountId) &
                s.provider.equals('device_calendars'),
          ))
          .write(
            const CalendarSourcesCompanion(
              readOnly: Value(true),
              accessRole: Value('unavailable'),
            ),
          );
      rethrow;
    }
  }

  static CalendarEventsCompanion project(DeviceCalendar source, DeviceRow row) {
    final event = row['event'] as Map;
    final allDay = event['allDay'] == 1;
    final begin = row['begin'] as int;
    final start = DateTime.fromMillisecondsSinceEpoch(
      begin,
      isUtc: true,
    ).toIso8601String();
    final end = DateTime.fromMillisecondsSinceEpoch(
      row['end'] as int,
      isUtc: true,
    ).toIso8601String();
    final id = event['_id'] as int;
    final master = event['original_id'];
    final recurring = event['rrule'] != null || event['rdate'] != null;
    final original = event['originalInstanceTime'] ?? begin;
    final key = recurring || master != null
        ? '${master ?? id}:$original'
        : '$id';
    final now = DateTime.now().millisecondsSinceEpoch;
    final attendees = [
      for (final a in (row['attendees'] as List).cast<Map>())
        {
          'email': a['attendeeEmail'],
          'displayName': a['attendeeName'],
          'optional': a['attendeeType'] == 2,
          'organizer': a['attendeeRelationship'] == 2,
          'self': a['attendeeEmail'] == source.row['owner'],
          'responseStatus': switch (a['attendeeStatus']) {
            1 => 'accepted',
            2 => 'declined',
            4 => 'tentative',
            _ => 'needsAction',
          },
        },
    ];
    final minutes = [
      for (final r in (row['reminders'] as List).cast<Map>())
        if (r['method'] == 1) r['minutes'],
    ];
    return CalendarEventsCompanion.insert(
      id: '${source.id}:$key',
      accountId: source.accountId,
      calendarSourceId: source.id,
      provider: 'device_calendars',
      providerCalendarId: source.id,
      providerEventId: key,
      providerRecurringEventId: Value(recurring ? '$id' : null),
      providerOriginalStartKey: Value(
        recurring || master != null ? '$original' : null,
      ),
      occurrenceKey: Value(key),
      icalUid: Value(event['uid2445'] as String?),
      title: event['title'] as String? ?? '',
      description: Value(event['description'] as String?),
      location: Value(event['eventLocation'] as String?),
      allDay: Value(allDay),
      startDate: Value(allDay ? start.substring(0, 10) : null),
      endDate: Value(allDay ? end.substring(0, 10) : null),
      startDateTime: Value(allDay ? null : start),
      endDateTime: Value(allDay ? null : end),
      startTimeZone: Value(event['eventTimezone'] as String?),
      endTimeZone: Value(
        (event['eventEndTimezone'] ?? event['eventTimezone']) as String?,
      ),
      recurrenceJson: Value(
        recurring
            ? jsonEncode({
                'rules': [if (event['rrule'] != null) event['rrule']],
                'dates': [if (event['rdate'] != null) event['rdate']],
              })
            : null,
      ),
      organizerJson: Value(
        jsonEncode({
          'email': event['organizer'],
          'self': event['isOrganizer'] == 1,
        }),
      ),
      attendeesJson: Value(jsonEncode(attendees)),
      remindersJson: Value(
        jsonEncode({
          'minutes': minutes,
          'overrides': [
            for (final m in minutes) {'method': 'popup', 'minutes': m},
          ],
        }),
      ),
      rawJson: Value(jsonEncode(row)),
      createdAtLocal: now,
      updatedAtLocal: now,
    );
  }

  /// Returns the UTC projection window when a newly saved event starts outside it.
  Future<({DateTime start, DateTime end})?> write(
    EventEditorDraft draft, {
    bool delete = false,
    String? creationId,
    bool recoveryOnly = false,
    int? minutes,
    required String localZone,
  }) {
    return gate.run(draft.accountId, () async {
      final source =
          await (db.select(db.calendarSources)..where(
                (s) =>
                    s.id.equals(draft.sourceId) &
                    s.accountId.equals(draft.accountId) &
                    s.provider.equals('device_calendars') &
                    s.selected &
                    s.readOnly.not() &
                    s.isDeleted.not(),
              ))
              .getSingle();
      final original = draft.originalDetail;
      final raw = original?.raw as Map?;
      final baseline = original == null
          ? null
          : EventEditorDraft.fromEventDetail(original);
      if (delete && (original == null || draft.eventId == null) ||
          original != null &&
              (original.provider != BusyProvider.deviceCalendars ||
                  original.accountId != source.accountId ||
                  original.sourceId != source.id ||
                  original.id != draft.eventId ||
                  !deviceEventAllowsMutation(
                    raw,
                    delete: delete,
                    singleOccurrence:
                        draft.recurringMutationScope ==
                        RecurringEventMutationScope.singleOccurrence,
                  )) ||
          draft.providerCalendarId != source.providerCalendarId ||
          draft.eventId != null && original == null ||
          draft.recurringMutationScope ==
              RecurringEventMutationScope.thisAndFuture ||
          (draft.providerRecurringEventId != null &&
              draft.recurringMutationScope == null)) {
        throw StateError('Invalid device calendar target.');
      }
      final zone = draft.startTimeZone ?? source.timeZone ?? localZone;
      final endZone = draft.endTimeZone ?? zone;
      int instant(DateTime date, String zone) =>
          (draft.allDay
                  ? DateTime.utc(date.year, date.month, date.day)
                  : providerDateTimeAsUtcInstant(
                      providerWallTimeIso8601String(date),
                      zone,
                    )!)
              .millisecondsSinceEpoch;
      final timing =
          baseline == null ||
          draft.start != baseline.start ||
          draft.end != baseline.end ||
          draft.allDay != baseline.allDay ||
          draft.startTimeZone != baseline.startTimeZone ||
          draft.endTimeZone != baseline.endTimeZone;
      final recurrence = draft.recurrence;
      final creating = !delete && baseline == null;
      final payload = <String, Object?>{
        if (creating && creationId != null) ...{
          'creationMarker': _key([creationId]),
        },
        if (minutes != null && original != null) 'reminders': raw?['reminders'],
        'source': jsonDecode(source.rawJson!),
        'event': raw?['event'],
        'delete': delete,
        'occurrence':
            draft.recurringMutationScope ==
            RecurringEventMutationScope.singleOccurrence,
        'original': raw?['begin'],
        if (!delete) ...{
          if (baseline == null || draft.title != baseline.title)
            'title': draft.title,
          if (draft.description != baseline?.description)
            'description': draft.description,
          if ((draft.location ?? '') != (baseline?.location ?? ''))
            'eventLocation': draft.location,
          if (timing ||
              draft.recurringMutationScope ==
                  RecurringEventMutationScope.singleOccurrence) ...{
            'start': instant(draft.start!, zone),
            'end': instant(draft.end!, endZone),
            'zone': zone,
            'endZone': endZone,
            'allDay': draft.allDay,
          },
          if (minutes != null) 'minutes': minutes,
          if (baseline == null && recurrence is Map)
            'rule': (recurrence['rules'] as List).firstOrNull,
        },
      };
      Future<void> commit({bool recoverOnly = false}) =>
          platform.mutateDeviceEvent({
            if (recoverOnly) ...{
              'source': payload['source'],
              'creationMarker': payload['creationMarker'],
            } else
              ...payload,
            if (creating && creationId != null) 'recoverCreation': recoverOnly,
          });
      if (creationId != null && original == null) {
        await CreationReceiptStore(db).createExternalEventOnce(
          id: creationId,
          resultId: source.id,
          recoveryOnly: recoveryOnly,
          create: ({required recoverOnly}) async {
            try {
              await commit(recoverOnly: recoverOnly);
            } on PlatformException catch (error) {
              if (!recoverOnly &&
                  (error.code == 'calendar/creation-rejected' ||
                      error.code == 'calendar/permission')) {
                throw ExternalEventCreationRejected(error);
              }
              rethrow;
            }
          },
        );
      } else {
        await commit();
      }
      // The write already committed. Never replay it on a failed follow-up read.
      try {
        await refresh(source.accountId, source.id);
      } on Object {
        /* Retry on resume. */
      }
      if (!creating) return null;
      final window = _projectionWindow;
      final start = instant(draft.start!, zone);
      return start < window.start.millisecondsSinceEpoch ||
              start >= window.end.millisecondsSinceEpoch
          ? window
          : null;
    });
  }
}
