import 'package:busymax/src/providers/busy_provider.dart';

import '../../calendar_providers/calendar_mutation.dart';
import '../../calendar_providers/calendar_sync_dto.dart';
import '../../calendar_providers/cloud_calendar_client.dart';
import '../../core/time/provider_date_time.dart';
import '../../google_calendar/google_calendar_mapper.dart';
import '../../microsoft_calendar/microsoft_calendar_mapper.dart';
import '../recurrence/domain/event_recurrence_codec.dart';
import '../recurrence/domain/recurrence_rule.dart';
import '../recurrence/domain/series_timing_change.dart';
import 'calendar_event_replay_codec.dart' as replay;

/// Provider-specific recurrence transformations and comparisons. This code
/// never sends requests or writes pending operations.
final class CalendarSeriesReplay {
  const CalendarSeriesReplay(this.provider);
  final BusyProvider provider;

  CalendarEventDto decode(String calendarId, Map<String, Object?> raw) =>
      provider == BusyProvider.google
      ? googleCalendarEventFromJson(calendarId, raw)
      : microsoftCalendarEventFromJson(calendarId, raw);

  Map<String, Object?> exceptionWritableState(Map<String, Object?> raw) {
    final state = provider == BusyProvider.google
        ? (googleEventMutationToJson(CalendarEventMutation(providerRaw: raw))
            ..['status'] = raw['status'] ?? 'confirmed')
        : replay.semanticSnapshot(provider, raw);
    if (state['allDay'] == true) return state;
    // A checked or acknowledged revision may use different RFC3339 offsets
    // or fractional precision. Compare instants while retaining zone identity
    // and every other writable field for concurrent-change detection.
    for (final field in ['start', 'end']) {
      final temporal = replay.mapValue(raw[field]);
      final value = temporal['dateTime']?.toString();
      if (value == null) continue;
      final instant = providerDateTimeAsUtcInstant(
        value,
        temporal['timeZone']?.toString(),
      );
      if (instant == null) continue;
      state[field] = provider == BusyProvider.google
          ? {
              ...replay.mapValue(state[field]),
              'dateTime': instant.toIso8601String(),
            }
          : instant.toIso8601String();
    }
    return state;
  }

  bool sameExceptionSchedule(
    CalendarEventDto restored,
    CalendarEventDto original,
  ) {
    if (original.isDeleted || original.isCancelled) {
      return restored.isDeleted || restored.isCancelled;
    }
    if (restored.allDay != original.allDay) return false;
    if (original.allDay) {
      return restored.startDate == original.startDate &&
          restored.endDate == original.endDate;
    }
    return providerDateTimeAsUtcInstant(
              restored.startDateTime,
              restored.startTimeZone,
            ) ==
            providerDateTimeAsUtcInstant(
              original.startDateTime,
              original.startTimeZone,
            ) &&
        providerDateTimeAsUtcInstant(
              restored.endDateTime,
              restored.endTimeZone,
            ) ==
            providerDateTimeAsUtcInstant(
              original.endDateTime,
              original.endTimeZone,
            );
  }

  CalendarEventDto resolveExceptionTiming(
    CalendarEventDto exception,
    CalendarEventDto master,
    SeriesTimingChange plan,
    Map<String, Object?> request,
  ) {
    if (exception.isDeleted || exception.isCancelled) return exception;
    DateTime endpoint(CalendarEventDto event, bool end) {
      final value = end
          ? (event.allDay ? event.endDate : event.endDateTime)
          : (event.allDay ? event.startDate : event.startDateTime);
      if (event.allDay) return _naiveWallTime(DateTime.parse(value!));
      final instant = providerDateTimeAsUtcInstant(
        value,
        end ? event.endTimeZone : event.startTimeZone,
      )!;
      return _naiveWallTime(
        providerInstantInTimeZone(instant, master.startTimeZone),
      );
    }

    final start = endpoint(exception, false);
    final end = endpoint(exception, true);
    final baseline = request[calendarEventTimingBaselineKey] as Map;
    final beforeEnd = providerDateTimeAsCivilTime(
      baseline['end']?.toString(),
      baseline['endTimeZone']?.toString(),
    )!;
    final desiredEnd = request.containsKey('end')
        ? providerDateTimeAsCivilTime(
            request['end']?.toString(),
            request['endTimeZone']?.toString(),
          )!
        : beforeEnd;
    final resolved = plan.occurrenceTiming(
      originalStart: providerDateTimeAsCivilTime(
        exception.providerOriginalStartKey,
        master.startTimeZone,
      )!,
      start: start,
      end: end,
      baselineStart: start,
      baselineEnd: end,
      masterDuration: endpoint(
        master,
        true,
      ).difference(endpoint(master, false)),
      endDelta: desiredEnd.difference(beforeEnd),
      startChanged: request.containsKey('start'),
      endChanged: request.containsKey('end'),
    );
    if (resolved == null || resolved.end.isBefore(resolved.start)) {
      throw const SeriesExceptionPreservationUnsupported(
        'An exception has no valid interval in the revised series. The series was not changed.',
      );
    }
    if (resolved.preserved) return exception;
    Map<String, Object?> temporal(DateTime wall, String? zone) {
      if (plan.allDay && provider == BusyProvider.google) {
        return {'date': _isoDate(wall)};
      }
      final instant = providerWallTimeToInstant(wall, plan.timeZone);
      return {
        'dateTime': provider == BusyProvider.google
            ? instant.toUtc().toIso8601String()
            : providerWallTimeIso8601String(
                providerInstantInTimeZone(instant, zone),
              ),
        if (zone != null) 'timeZone': zone,
      };
    }

    return decode(master.providerCalendarId, {
      ...exception.rawJson,
      if (provider == BusyProvider.microsoft) 'isAllDay': plan.allDay,
      'start': temporal(
        resolved.start,
        request['startTimeZone']?.toString() ?? plan.timeZone,
      ),
      'end': temporal(
        resolved.end,
        request['endTimeZone']?.toString() ?? plan.timeZone,
      ),
    });
  }

  bool requestMatches(CalendarEventDto current, Map<String, Object?> request) {
    final mutation = replay.eventMutation(
      request,
      fallbackTimeZone: current.startTimeZone,
    );
    final body = provider == BusyProvider.google
        ? googleEventMutationToJson(mutation)
        : microsoftEventMutationToJson(mutation);
    final expected = replay.semanticSnapshot(provider, body);
    final actual = replay.semanticSnapshot(provider, current.rawJson);
    for (final field in replay.eventMutationFields(request, provider)) {
      Object? left = expected[field];
      Object? right = actual[field];
      if ((field == 'start' || field == 'end') && expected['allDay'] != true) {
        left = providerDateTimeAsUtcInstant(
          left?.toString(),
          expected['${field}TimeZone']?.toString(),
        )?.toIso8601String();
        right = providerDateTimeAsUtcInstant(
          right?.toString(),
          actual['${field}TimeZone']?.toString(),
        )?.toIso8601String();
      }
      if (field == calendarEventRecurrenceField) {
        final before = EventRecurrenceCodec.decode(
          provider,
          left,
          baseDate: dtoStart(current),
        );
        final after = EventRecurrenceCodec.decode(
          provider,
          right,
          baseDate: dtoStart(current),
        );
        if (before.isSupported &&
            before.repeats &&
            after.isSupported &&
            after.repeats) {
          left = before.toRrule();
          right = after.toRrule();
        }
      }
      if (!replay.deepEquals(left, right)) return false;
    }
    return true;
  }

  Map<String, Object?> requestForMaster(
    Map<String, Object?> request,
    CalendarEventDto master,
  ) {
    final result = {...request};
    final baseline = request[calendarEventTimingBaselineKey];
    final timing = baseline is Map ? baseline : null;
    final planJson = request[calendarEventSeriesTimingKey];
    if (planJson is Map) {
      final plan = SeriesTimingChange.fromJson(
        planJson.cast<String, Object?>(),
      );
      result['start'] = providerWallTimeIso8601String(plan.masterStart);
      final oldStart = providerDateTimeAsCivilTime(
        master.allDay ? master.startDate : master.startDateTime,
        master.startTimeZone,
      )!;
      final oldEnd = providerDateTimeAsCivilTime(
        master.allDay ? master.endDate : master.endDateTime,
        master.endTimeZone,
      )!;
      final beforeStart = providerDateTimeAsCivilTime(
        timing?['start']?.toString(),
        timing?['startTimeZone']?.toString(),
      )!;
      final beforeEnd = providerDateTimeAsCivilTime(
        timing?['end']?.toString(),
        timing?['endTimeZone']?.toString(),
      )!;
      final desiredStart = providerDateTimeAsCivilTime(
        request['start']?.toString(),
        request['startTimeZone']?.toString(),
      )!;
      final desiredEnd = request.containsKey('end')
          ? providerDateTimeAsCivilTime(
              request['end']?.toString(),
              request['endTimeZone']?.toString(),
            )!
          : beforeEnd;
      result['end'] = providerWallTimeIso8601String(
        plan.masterStart.add(
          oldEnd.difference(oldStart) +
              desiredEnd.difference(beforeEnd) -
              desiredStart.difference(beforeStart),
        ),
      );
      result[calendarEventRecurrenceField] = plan.encode(
        master.recurrenceJson!,
      );
      return result;
    }
    if (request.containsKey('start')) {
      final timeZone = request['startTimeZone']?.toString();
      final masterStart = providerDateTimeAsCivilTime(
        master.allDay ? master.startDate : master.startDateTime,
        master.startTimeZone,
      );
      final originalStart = providerDateTimeAsCivilTime(
        (timing?['start'] ?? request[calendarEventOriginalStartKey])
            ?.toString(),
        timing == null ? timeZone : timing['startTimeZone']?.toString(),
      );
      final desiredStart = providerDateTimeAsCivilTime(
        request['start']?.toString(),
        timeZone,
      );
      if (masterStart == null ||
          originalStart == null ||
          desiredStart == null) {
        throw StateError('The recurring series start could not be adjusted.');
      }
      result['start'] = providerWallTimeIso8601String(
        _naiveWallTime(masterStart).add(
          _naiveWallTime(desiredStart)
              .difference(_naiveWallTime(originalStart)),
        ),
      );
    }
    if (request.containsKey('end')) {
      final timeZone = request['endTimeZone']?.toString();
      final masterEnd = providerDateTimeAsCivilTime(
        master.allDay ? master.endDate : master.endDateTime,
        master.endTimeZone,
      );
      final originalEnd = providerDateTimeAsCivilTime(
        (timing?['end'] ?? request[calendarEventOriginalEndKey])?.toString(),
        timing == null ? timeZone : timing['endTimeZone']?.toString(),
      );
      final desiredEnd = providerDateTimeAsCivilTime(
        request['end']?.toString(),
        timeZone,
      );
      if (masterEnd == null || originalEnd == null || desiredEnd == null) {
        throw StateError('The recurring series end could not be adjusted.');
      }
      result['end'] = providerWallTimeIso8601String(
        _naiveWallTime(masterEnd).add(
          _naiveWallTime(desiredEnd).difference(_naiveWallTime(originalEnd)),
        ),
      );
    }
    if (request.containsKey('start') && master.recurrenceJson != null) {
      final adjustedStart = providerDateTimeAsCivilTime(
        result['start']?.toString(),
        request['startTimeZone']?.toString(),
      );
      if (adjustedStart == null) {
        throw StateError('The recurring series start could not be adjusted.');
      }
      result[calendarEventRecurrenceField] = _reanchorSeriesRecurrence(
        provider,
        master.recurrenceJson!,
        originalStart: providerDateTimeAsCivilTime(
          master.allDay ? master.startDate : master.startDateTime,
          master.startTimeZone,
        ),
        adjustedStart: adjustedStart,
        allDay: request['allDay'] as bool? ?? master.allDay,
        originalTimeZone: master.startTimeZone,
        adjustedTimeZone:
            request['startTimeZone']?.toString() ?? master.startTimeZone,
      );
    }
    return result;
  }

  Object _reanchorSeriesRecurrence(
    BusyProvider provider,
    Object original, {
    required DateTime? originalStart,
    required DateTime adjustedStart,
    required bool allDay,
    required String? originalTimeZone,
    required String? adjustedTimeZone,
  }) {
    final rule = EventRecurrenceCodec.decode(
      provider,
      original,
      baseDate: originalStart,
    );
    if (rule.isSupported && rule.repeats) {
      final untilDate = rule.untilDateFor(timeZone: originalTimeZone);
      final adjustedRule = untilDate == null
          ? rule
          : rule.withUntilDate(
              untilDate,
              allDay: allDay,
              baseDate: adjustedStart,
              timeZone: adjustedTimeZone,
            );
      return EventRecurrenceCodec.encode(
        provider,
        adjustedRule,
        baseDate: adjustedStart,
        allDay: allDay,
        timeZone: adjustedTimeZone,
        original: original,
      )!;
    }
    if (provider == BusyProvider.microsoft && original is Map) {
      final recurrence = Map<String, Object?>.from(original);
      final originalRange = recurrence['range'];
      if (originalRange is Map) {
        recurrence['range'] = {
          ...Map<String, Object?>.from(originalRange),
          'startDate': _isoDate(adjustedStart),
        };
      }
      return recurrence;
    }
    return original;
  }

  String _isoDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  DateTime _naiveWallTime(DateTime value) => providerCivilDateTime(value);

  DateTime requiredDateTime(Object? value, String field) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    if (parsed == null) throw StateError('Missing or invalid $field.');
    return parsed;
  }

  DateTime? dtoStart(CalendarEventDto event) => DateTime.tryParse(
    event.allDay ? event.startDate ?? '' : event.startDateTime ?? '',
  );

  bool sameOccurrenceStart(
    DateTime left,
    DateTime right, {
    required bool allDay,
  }) {
    if (!allDay) return left.toUtc() == right.toUtc();
    return left.year == right.year &&
        left.month == right.month &&
        left.day == right.day;
  }

  RecurrenceRule trimRuleBefore(
    RecurrenceRule rule,
    DateTime targetStart, {
    required bool allDay,
  }) {
    if (allDay) {
      final previousDate = DateTime(
        targetStart.year,
        targetStart.month,
        targetStart.day - 1,
      );
      return rule.copyWith(count: null, untilRaw: _basicIcalDate(previousDate));
    }
    final until = targetStart.toUtc().subtract(const Duration(seconds: 1));
    return rule.copyWith(count: null, untilRaw: _utcIcalDateTime(until));
  }

  String _basicIcalDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}'
      '${value.month.toString().padLeft(2, '0')}'
      '${value.day.toString().padLeft(2, '0')}';

  String _utcIcalDateTime(DateTime value) {
    final utc = value.toUtc();
    return '${_basicIcalDate(utc)}T'
        '${utc.hour.toString().padLeft(2, '0')}'
        '${utc.minute.toString().padLeft(2, '0')}'
        '${utc.second.toString().padLeft(2, '0')}Z';
  }

  Object? newGoogleMeetRequest(Map<String, Object?> raw, String requestId) {
    final conference = raw['conferenceData'];
    if (conference is! Map) return null;
    final solution = conference['conferenceSolution'];
    final key = solution is Map ? solution['key'] : null;
    final type = key is Map ? key['type']?.toString() : null;
    if (type != 'hangoutsMeet') return null;
    return {
      'createRequest': {
        'requestId': requestId,
        'conferenceSolutionKey': {'type': 'hangoutsMeet'},
      },
    };
  }
}
