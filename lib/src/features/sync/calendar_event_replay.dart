import 'dart:convert';

import 'package:busymax/src/providers/busy_provider.dart';

import '../../calendar_providers/calendar_create_identity.dart';
import '../../calendar_providers/calendar_mutation.dart';
import '../../calendar_providers/calendar_sync_dto.dart';
import '../../calendar_providers/cloud_calendar_client.dart';
import '../../core/time/provider_date_time.dart';
import '../../db/app_database.dart';
import '../../google_calendar/google_calendar_api_client.dart';
import '../../google_calendar/google_calendar_errors.dart';
import '../../google_calendar/google_calendar_mapper.dart';
import '../../microsoft_calendar/microsoft_calendar_api_client.dart';
import '../../microsoft_calendar/microsoft_calendar_errors.dart';
import '../../microsoft_calendar/microsoft_calendar_mapper.dart';
import '../../microsoft_calendar/microsoft_shared_calendar_address.dart';
import '../calendar/domain/google_status_event.dart';
import '../recurrence/domain/event_recurrence_codec.dart';
import '../recurrence/domain/recurrence_rule.dart';
import '../recurrence/domain/series_timing_change.dart';
import 'calendar_event_replay_codec.dart' as replay;
import 'calendar_event_replay_store.dart';
import 'calendar_exception_replay.dart';
import 'calendar_replay_operation.dart';
import 'calendar_series_replay.dart';

/// Executes one provider event mutation. The queue owns retries, conflict
/// reporting and acknowledgement of the pending operation.
final class CalendarEventReplay {
  CalendarEventReplay(this._client, this._store);
  final CloudCalendarClient _client;
  final CalendarEventReplayStore _store;
  late final _series = CalendarSeriesReplay(_client.provider);
  late final _exceptions = CalendarExceptionReplay(_client, _store, _series);

  Future<void> _requireSharedEventWriteAllowed(
    PendingOp op, {
    CalendarEvent? local,
  }) async {
    final calendarId = op.providerCalendarId;
    final address = calendarId == null
        ? null
        : MicrosoftSharedPrimaryCalendarAddress.parse(calendarId);
    if (address == null) return;
    final client = _client;
    if (client is! MicrosoftCalendarApiClient) {
      throw const CalendarOperationRejected(
        'shared_calendar_unavailable',
        'Owner-mailbox access is unavailable.',
      );
    }
    late final CalendarSourceDto fresh;
    try {
      fresh = await client.getSharedPrimaryCalendar(address.owner);
    } on MicrosoftCalendarApiError catch (error) {
      if (error.statusCode != 403 && error.statusCode != 404) rethrow;
      throw const CalendarOperationRejected(
        'calendar_permission_changed',
        'Owner-mailbox access was revoked.',
      );
    }
    await _store.upsertSource(fresh);
    if (fresh.readOnly ||
        (local?.visibility?.toLowerCase() == 'private' &&
            fresh.rawJson['canViewPrivateItems'] != true)) {
      throw const CalendarOperationRejected(
        'calendar_permission_changed',
        'This delegated calendar or private event is no longer writable.',
      );
    }
  }

  Future<void> createEvent(PendingOp op) async {
    await _requireSharedEventWriteAllowed(op);
    final providerCalendarId = requireCalendarValue(
      op.providerCalendarId,
      'calendarId',
    );
    final request = await _eventCreateRequest(op);
    final importUid = request[calendarEventImportIcalUidKey]?.toString();
    final googleEventId = _client.provider == BusyProvider.google
        ? request[calendarEventGoogleCreateIdKey]?.toString()
        : null;
    late final CalendarEventDto event;
    try {
      final mutation = replay.eventMutation(
        request,
        fallbackTimeZone: await _store.fallbackTimeZone(op),
        providerEventId: importUid == null ? googleEventId : null,
        transactionId: request[calendarEventMicrosoftTransactionIdKey]
            ?.toString(),
      );
      if (importUid != null && _client.provider == BusyProvider.google) {
        final importer = _client;
        if (importer is! PrivateCalendarImportClient) {
          throw StateError('Google private-copy import is unavailable.');
        }
        final privateImporter = importer as PrivateCalendarImportClient;
        final existing = await privateImporter.eventsWithICalUid(
          calendarId: providerCalendarId,
          iCalUid: importUid,
        );
        if (existing.length > 1) {
          throw StateError('Multiple remote events match the imported UID.');
        }
        event = existing.isNotEmpty
            ? existing.single
            : await privateImporter.importEvent(
                calendarId: providerCalendarId,
                iCalUid: importUid,
                mutation: mutation,
              );
      } else {
        event = await _client.createEvent(
          calendarId: providerCalendarId,
          mutation: mutation,
          guestUpdatePolicy: replay.guestUpdatePolicy(request),
        );
      }
    } on GoogleCalendarApiError catch (error) {
      if (_client.provider != BusyProvider.google ||
          googleEventId == null ||
          error.statusCode != 409) {
        rethrow;
      }
      event = await _client.getEvent(
        calendarId: providerCalendarId,
        eventId: googleEventId,
      );
    }
    await _store.replaceLocalEvent(op, event);
  }

  Future<void> importEventException(PendingOp op) async {
    final calendarId = requireCalendarValue(
      op.providerCalendarId,
      'calendarId',
    );
    final localMaster = await _store.localEvent(op);
    await _requireSharedEventWriteAllowed(op, local: localMaster);
    final masterId = await _providerEventId(op, localMaster);
    final request = op.calendarRequest;
    final originalStart = requireCalendarValue(
      request['originalStart']?.toString(),
      'originalStart',
    );
    final allDayOriginal =
        localMaster.allDay &&
        RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(originalStart);
    final originalZone =
        allDayOriginal && _client.provider == BusyProvider.microsoft
        ? await _importOriginalStartZone(op, localMaster)
        : null;
    if (_client.provider != BusyProvider.google &&
        _client.provider != BusyProvider.microsoft) {
      throw const CalendarOperationRejected(
        'unsupported_import_exception',
        'This provider cannot safely resolve an imported occurrence yet.',
      );
    }
    final List<CalendarEventDto> instances;
    Set<String> cancelledIds = const {};
    if (_client is GoogleCalendarApiClient) {
      instances = await _client.findImportEventInstances(
        calendarId: calendarId,
        recurringEventId: masterId,
        originalStart: originalStart,
      );
    } else {
      final microsoft = _client as MicrosoftCalendarApiClient;
      final snapshot = await microsoft.getSeriesExceptionSnapshot(
        calendarId: calendarId,
        recurringEventId: masterId,
      );
      cancelledIds = snapshot.cancelledIds;
      final originalInstant = allDayOriginal
          ? providerWallTimeToInstant(
              DateTime.parse(originalStart),
              originalZone,
            )
          : DateTime.tryParse(originalStart);
      if (originalInstant == null) {
        throw StateError('The original start cannot be searched in Graph.');
      }
      final nearby = await microsoft.listEventInstances(
        calendarId: calendarId,
        recurringEventId: masterId,
        rangeStart: originalInstant.toUtc().subtract(const Duration(days: 1)),
        rangeEnd: originalInstant.toUtc().add(const Duration(days: 2)),
      );
      instances = {
        for (final item in [...snapshot.exceptions, ...nearby])
          item.providerEventId: item,
      }.values.toList();
    }
    final matching = instances
        .where(
          (instance) => _sameImportOriginalStart(
            instance.providerOriginalStartKey,
            originalStart,
            allDayZone: originalZone,
          ),
        )
        .toList();
    final savedId = request['_importInstanceId']?.toString();
    final savedOccurrenceId = request['_importOccurrenceId']?.toString();
    if (matching.isEmpty &&
        request['cancelled'] == true &&
        savedOccurrenceId != null &&
        cancelledIds.contains(savedOccurrenceId)) {
      final savedRaw = request['_importInstanceRaw'];
      if (savedRaw is! Map) {
        throw StateError('The cancelled occurrence identity was not saved.');
      }
      await _upsertImportedCancellation(
        calendarId,
        Map<String, Object?>.from(savedRaw),
      );
      return;
    }
    if (matching.isEmpty && savedId != null) {
      try {
        matching.add(
          await _client.getEvent(calendarId: calendarId, eventId: savedId),
        );
      } on MicrosoftCalendarApiError catch (error) {
        if (error.statusCode != 404) rethrow;
      }
    }
    if (matching.length != 1) {
      throw StateError(
        'The imported occurrence could not be identified uniquely.',
      );
    }
    final instance = matching.single;
    if (savedId == null) {
      request['_importInstanceId'] = instance.providerEventId;
      request['_importOccurrenceId'] = instance.rawJson['occurrenceId'];
      request['_importInstanceRaw'] = instance.rawJson;
      await _store.saveRequestIdentity(op, request);
    }
    if (request['cancelled'] == true) {
      if (!instance.isCancelled) {
        await _client.deleteEvent(
          calendarId: calendarId,
          eventId: instance.providerEventId,
          guestUpdatePolicy: CalendarGuestUpdatePolicy.doNotSend,
          ifMatch: instance.etagOrChangeKey,
        );
      }
      await _upsertImportedCancellation(calendarId, instance.rawJson);
      return;
    }
    if (instance.isCancelled) {
      throw StateError(
        'The imported occurrence is already cancelled remotely.',
      );
    }
    final patchRequest = <String, Object?>{...request}
      ..remove('originalStart')
      ..remove('cancelled')
      ..remove('_importInstanceId')
      ..remove('_importOccurrenceId')
      ..remove('_importInstanceRaw');
    final updated = await _client.updateEvent(
      calendarId: calendarId,
      eventId: instance.providerEventId,
      mutation: replay.eventMutation(
        patchRequest,
        fallbackTimeZone: await _store.fallbackTimeZone(op),
      ),
      guestUpdatePolicy: CalendarGuestUpdatePolicy.doNotSend,
      ifMatch: instance.etagOrChangeKey,
    );
    await _store.upsertEvent(updated);
  }

  Future<void> _upsertImportedCancellation(
    String calendarId,
    Map<String, Object?> raw,
  ) async {
    final cancelledRaw = <String, Object?>{...raw};
    final CalendarEventDto event;
    if (_client.provider == BusyProvider.google) {
      cancelledRaw['status'] = 'cancelled';
      event = googleCalendarEventFromJson(calendarId, cancelledRaw);
    } else {
      cancelledRaw['isCancelled'] = true;
      event = microsoftCalendarEventFromJson(calendarId, cancelledRaw);
    }
    await _store.upsertEvent(event);
  }

  Future<String> _importOriginalStartZone(
    PendingOp op,
    CalendarEvent master,
  ) async {
    final recurrence = master.recurrenceJson;
    if (recurrence != null) {
      final decoded = jsonDecode(recurrence);
      if (decoded is Map && decoded['range'] is Map) {
        final range = decoded['range'] as Map;
        final zone = range['recurrenceTimeZone']?.toString().trim();
        if (zone != null && zone.isNotEmpty) return zone;
      }
    }
    final raw = replay.jsonObject(master.rawJson ?? '{}');
    final originalZone = raw['originalStartTimeZone']?.toString().trim();
    if (originalZone != null && originalZone.isNotEmpty) return originalZone;
    final zone = await _store.fallbackTimeZone(op, local: master);
    if (zone == null || zone.trim().isEmpty) {
      throw StateError('The all-day series timezone is unavailable.');
    }
    return zone;
  }

  bool _sameImportOriginalStart(
    String? remote,
    String expected, {
    String? allDayZone,
  }) {
    if (remote == expected) return true;
    if (remote == null) return false;
    if (expected.length == 10 && allDayZone != null) {
      final instant = DateTime.tryParse(remote);
      if (instant == null || !instant.isUtc) return false;
      final date = providerInstantInTimeZone(instant, allDayZone);
      return '${date.year.toString().padLeft(4, '0')}-'
              '${date.month.toString().padLeft(2, '0')}-'
              '${date.day.toString().padLeft(2, '0')}' ==
          expected;
    }
    if (expected.length == 10 || remote.length == 10) {
      return false;
    }
    final remoteInstant = DateTime.tryParse(remote);
    final expectedInstant = DateTime.tryParse(expected);
    return remoteInstant != null &&
        expectedInstant != null &&
        remoteInstant.toUtc().isAtSameMomentAs(expectedInstant.toUtc());
  }

  Future<Map<String, Object?>> _eventCreateRequest(PendingOp op) async {
    final request = op.calendarRequest;
    if (request.containsKey(calendarEventImportIcalUidKey)) return request;
    final identity = switch (_client.provider) {
      BusyProvider.google => (
        key: calendarEventGoogleCreateIdKey,
        value: googleCalendarCreateEventId(op.id),
      ),
      BusyProvider.microsoft => (
        key: calendarEventMicrosoftTransactionIdKey,
        value: microsoftCalendarCreateTransactionId(op.id),
      ),
      BusyProvider.appleICloud ||
      BusyProvider.nextcloud ||
      BusyProvider.caldav ||
      BusyProvider.deviceCalendars ||
      BusyProvider.webCal => null,
    };
    if (identity == null ||
        request[identity.key]?.toString().trim().isNotEmpty == true) {
      return request;
    }
    request[identity.key] = identity.value;
    await _store.saveRequestIdentity(op, request);
    return request;
  }

  Future<void> patchEvent(PendingOp op) async {
    final providerCalendarId = requireCalendarValue(
      op.providerCalendarId,
      'calendarId',
    );
    final local = await _store.localEvent(op);
    await _requireSharedEventWriteAllowed(op, local: local);
    final request = op.calendarRequest;
    final recurringScope = request[calendarEventRecurringScopeKey]?.toString();
    final providerEventId = await _providerEventId(op, local);
    final checkedVersion = await _ensureNoEventConflict(op, local, request);
    if (recurringScope == 'thisAndFuture') {
      await _patchGoogleFollowingEvents(
        op,
        local: local,
        request: request,
        checkedVersion: checkedVersion,
      );
      return;
    }
    var mutationRequest = request;
    if (recurringScope == 'entireSeries') {
      final resolved = request[replay.seriesResolvedRequestKey];
      if (resolved is Map) {
        mutationRequest = resolved.cast<String, Object?>();
      } else {
        final master =
            checkedVersion ??
            await _client.getEvent(
              calendarId: providerCalendarId,
              eventId: providerEventId,
            );
        mutationRequest = _series.requestForMaster(request, master);
        request[replay.seriesResolvedRequestKey] = mutationRequest;
        await _store.saveSeriesRequest(op, request);
      }
    }
    if (_client.provider == BusyProvider.google &&
        mutationRequest.containsKey('googleStatusProperties')) {
      // Older queued edits may predate the serialized discriminator. Read the
      // authoritative event type, but never include eventType in the PATCH.
      final current =
          checkedVersion ??
          await _client.getEvent(
            calendarId: providerCalendarId,
            eventId: providerEventId,
          );
      final type = current.rawJson['eventType']?.toString();
      if (!googleStatusEventTypes.contains(type)) {
        throw StateError('The Google status event type is unavailable.');
      }
      final queuedType =
          mutationRequest[calendarEventGoogleStatusTypeContextKey]?.toString();
      if (queuedType != null && queuedType != type) {
        throw CalendarOperationRejected.conflict(
          'The Google status event type changed.',
        );
      }
      mutationRequest = {
        ...mutationRequest,
        calendarEventGoogleStatusTypeContextKey: type,
      };
    }
    if (request[calendarEventSeriesTimingKey] is Map &&
        recurringScope == 'entireSeries') {
      final master =
          checkedVersion ??
          await _client.getEvent(
            calendarId: providerCalendarId,
            eventId: providerEventId,
          );
      await _exceptions.prepare(op, request, master);
    }
    final appliedMaster = request[replay.seriesAppliedMasterKey];
    final event = appliedMaster is Map && recurringScope == 'entireSeries'
        ? _series.decode(
            providerCalendarId,
            appliedMaster.cast<String, Object?>(),
          )
        : await _client.updateEvent(
            calendarId: providerCalendarId,
            eventId: providerEventId,
            mutation: replay.eventMutation(
              mutationRequest,
              fallbackTimeZone: await _store.fallbackTimeZone(op, local: local),
            ),
            guestUpdatePolicy: replay.guestUpdatePolicy(request),
            ifMatch: _client.provider == BusyProvider.google
                ? checkedVersion?.etagOrChangeKey
                : null,
          );
    if (recurringScope == 'entireSeries') {
      if (request[calendarEventSeriesTimingKey] is Map) {
        request[replay.seriesAppliedMasterKey] = event.rawJson;
        await _store.saveSeriesRequest(op, request);
        await _exceptions.restore(op, request, event);
      }
    }
    await _store.applyEdit(op, event);
    if (recurringScope == 'entireSeries') {
      await _store.markRecurringRowsSynced(op, local);
    }
  }

  Future<void> deleteEvent(PendingOp op) async {
    final providerCalendarId = requireCalendarValue(
      op.providerCalendarId,
      'calendarId',
    );
    final local = await _store.localEvent(op);
    await _requireSharedEventWriteAllowed(op, local: local);
    final request = op.calendarRequest;
    final providerEventId = await _providerEventId(op, local);
    final checkedVersion = await _ensureEventUnchanged(op, local, 'delete');
    if (request[calendarEventRecurringScopeKey]?.toString() ==
        'thisAndFuture') {
      await _deleteGoogleFollowingEvents(
        op,
        local: local,
        request: request,
        checkedVersion: checkedVersion,
      );
      await _store.markDeleted(op);
      return;
    }
    await _client.deleteEvent(
      calendarId: providerCalendarId,
      eventId: providerEventId,
      guestUpdatePolicy: replay.guestUpdatePolicy(request),
      ifMatch: _client.provider == BusyProvider.google
          ? checkedVersion?.etagOrChangeKey
          : null,
    );
    await _store.markDeleted(op);
  }

  Future<void> moveEvent(PendingOp op) async {
    if (_client.provider != BusyProvider.google) {
      throw const CalendarOperationRejected(
        'unsupported_calendar_operation',
        'Native event movement is only available for Google Calendar.',
      );
    }
    final sourceCalendarId = requireCalendarValue(
      op.providerCalendarId,
      'sourceCalendarId',
    );
    final request = op.calendarRequest;
    final destinationCalendarId = requireCalendarValue(
      request[calendarEventDestinationCalendarIdKey]?.toString(),
      'destinationCalendarId',
    );
    final local = await _store.localEvent(op);
    final providerEventId = await _providerEventId(op, local);
    await _ensureEventUnchanged(op, local, 'move');
    final event = await _client.moveEvent(
      sourceCalendarId: sourceCalendarId,
      eventId: providerEventId,
      destinationCalendarId: destinationCalendarId,
      guestUpdatePolicy: replay.guestUpdatePolicy(request),
    );
    await _store.replaceLocalEvent(op, event);
  }

  Future<void> respondToEvent(PendingOp op) async {
    final providerCalendarId = requireCalendarValue(
      op.providerCalendarId,
      'calendarId',
    );
    final local = await _store.localEvent(op);
    final providerEventId = await _providerEventId(op, local);
    final request = op.calendarRequest;
    final response = replay.invitationResponse(request['response']);
    final event = await _client.respondToEvent(
      calendarId: providerCalendarId,
      eventId: providerEventId,
      response: response,
      attendeeEmail: request['attendeeEmail']?.toString(),
      sendResponse: request['sendResponse'] != false,
    );
    if (event != null) {
      await _store.upsertEvent(event);
      return;
    }
    await _store.confirmResponse(op, local);
  }

  Future<void> _patchGoogleFollowingEvents(
    PendingOp op, {
    required CalendarEvent local,
    required Map<String, Object?> request,
    required CalendarEventDto? checkedVersion,
  }) async {
    if (_client.provider != BusyProvider.google) {
      throw const CalendarOperationRejected(
        'unsupported_recurring_scope',
        'This-and-following edits are not supported by this provider API.',
      );
    }
    final calendarId = requireCalendarValue(
      op.providerCalendarId,
      'calendarId',
    );
    final masterId = requireCalendarValue(
      request[calendarEventTargetProviderIdKey]?.toString(),
      'recurringEventId',
    );
    final currentMaster =
        checkedVersion ??
        await _client.getEvent(calendarId: calendarId, eventId: masterId);
    final snapshotValue = request[replay.googleSplitMasterRawKey];
    late final CalendarEventDto originalMaster;
    if (snapshotValue is Map) {
      originalMaster = googleCalendarEventFromJson(
        calendarId,
        snapshotValue.cast<String, Object?>(),
      );
    } else {
      originalMaster = currentMaster;
      request[replay.googleSplitMasterRawKey] = originalMaster.rawJson;
      await _store.saveSeriesRequest(op, request);
    }
    final targetStart = _series.requiredDateTime(
      request[calendarEventOriginalStartKey],
      calendarEventOriginalStartKey,
    );
    final masterStart = _series.dtoStart(originalMaster);
    if (masterStart == null) {
      throw StateError('The recurring master start is unavailable.');
    }
    if (_series.sameOccurrenceStart(
      masterStart,
      targetStart,
      allDay: originalMaster.allDay,
    )) {
      final mutationRequest = _series.requestForMaster(request, originalMaster);
      if (request[calendarEventSeriesTimingKey] is Map) {
        // At the first occurrence, following edits update the whole master.
        // Persist the exact attempt before the HTTP call so a lost response
        // can be recognized without applying the timing difference twice.
        request.putIfAbsent(replay.googleTrimRequestKey, () => mutationRequest);
        await _exceptions.prepare(op, request, originalMaster);
      }
      final applied = request[replay.seriesAppliedMasterKey];
      final savedMaster = applied is Map
          ? _series.decode(calendarId, applied.cast<String, Object?>())
          : await _client.updateEvent(
              calendarId: calendarId,
              eventId: masterId,
              mutation: replay.eventMutation(
                mutationRequest,
                fallbackTimeZone: await _store.fallbackTimeZone(
                  op,
                  local: local,
                ),
              ),
              guestUpdatePolicy: replay.guestUpdatePolicy(request),
              ifMatch: checkedVersion?.etagOrChangeKey,
            );
      if (request[calendarEventSeriesTimingKey] is Map) {
        request[replay.seriesAppliedMasterKey] = savedMaster.rawJson;
        request[replay.googleTrimmedMasterKey] = savedMaster.rawJson;
        await _store.saveSeriesRequest(op, request);
        await _store.storeSeriesMaster(op, savedMaster);
        await _exceptions.restore(op, request, savedMaster);
      }
      if (request.containsKey('location')) {
        await _store.locations.removeGoogleSeriesSourceUnlessLocationMatches(
          accountId: _store.accountId,
          sourceId: local.calendarSourceId,
          providerSeriesId: masterId,
          expectedLocation: request['location']?.toString() ?? '',
        );
      }
      await _store.markRecurringRowsSynced(op, local);
      return;
    }

    final timing = request[calendarEventSeriesTimingKey];
    final recurrenceStart = timing is Map
        ? SeriesTimingChange.fromJson(timing.cast<String, Object?>())
              .originalMasterStart
        : masterStart;
    final rule = EventRecurrenceCodec.decode(
      BusyProvider.google,
      originalMaster.recurrenceJson,
      baseDate: recurrenceStart,
    );
    if (!rule.isSupported || !rule.repeats) {
      throw const CalendarOperationRejected(
        'unsupported_recurrence_rule',
        'The Google recurrence rule cannot be split without data loss.',
      );
    }
    final trimmedRule = _series.trimRuleBefore(
      rule,
      targetStart,
      allDay: originalMaster.allDay,
    );
    final trimmedRecurrence = EventRecurrenceCodec.encode(
      BusyProvider.google,
      trimmedRule,
      baseDate: recurrenceStart,
      allDay: originalMaster.allDay,
      timeZone: originalMaster.startTimeZone,
      original: originalMaster.recurrenceJson,
    );
    var followingRule = await _followingGoogleRule(
      rule,
      calendarId: calendarId,
      masterId: masterId,
      targetStart: targetStart,
      savedFollowingCount:
          switch (request[replay.googleSplitFollowingCountKey]) {
            final num value => value.toInt(),
            _ => null,
          },
    );
    if (rule.count != null &&
        !request.containsKey(replay.googleSplitFollowingCountKey)) {
      request[replay.googleSplitFollowingCountKey] = followingRule.count;
      await _store.saveSeriesRequest(op, request);
    }

    final splitRequest = {
      ...replay.semanticSnapshot(BusyProvider.google, originalMaster.rawJson),
      for (final entry in request.entries)
        if (!replay.eventRequestMetadataFields.contains(entry.key))
          entry.key: entry.value,
      'allDay': request.containsKey('allDay')
          ? request['allDay']
          : local.allDay,
      'start': request.containsKey('start')
          ? request['start']
          : _localStart(local),
      'end': request.containsKey('end') ? request['end'] : _localEnd(local),
      'startTimeZone': request.containsKey('startTimeZone')
          ? request['startTimeZone']
          : local.startTimeZone,
      'endTimeZone': request.containsKey('endTimeZone')
          ? request['endTimeZone']
          : local.endTimeZone,
    };
    final splitStart = _series.requiredDateTime(splitRequest['start'], 'start');
    // A regular series has no status-event discriminator. The semantic
    // snapshot's empty status-property map is not a provider mutation.
    splitRequest.remove('googleStatusProperties');
    splitRequest.remove('googleStatusEventType');
    final timingPlan = request[calendarEventSeriesTimingKey];
    if (timingPlan is Map) {
      final plan = SeriesTimingChange.fromJson(
        timingPlan.cast<String, Object?>(),
      );
      if (followingRule.count != plan.previewRule(following: true).count) {
        throw CalendarOperationRejected.conflict(
          'The provider occurrence positions do not agree with the approved following-series count. The series was not changed.',
        );
      }
      // Only COUNT is reduced by the split. The approved plan already aligned
      // UNTIL with the new time on the unchanged ending date.
      followingRule = plan.rule.copyWith(count: followingRule.count);
    }
    splitRequest[calendarEventRecurrenceField] = EventRecurrenceCodec.encode(
      BusyProvider.google,
      followingRule,
      baseDate: splitStart,
      allDay: splitRequest['allDay'] == true,
      timeZone: splitRequest['startTimeZone']?.toString(),
      original: originalMaster.recurrenceJson,
    );
    if (_series.newGoogleMeetRequest(originalMaster.rawJson, op.id)
        case final conference?) {
      splitRequest['conferenceJson'] = conference;
    } else {
      splitRequest.remove('conferenceJson');
    }
    if (request[calendarEventSeriesTimingKey] is Map) {
      await _exceptions.prepare(
        op,
        request,
        originalMaster,
        replacementRule: followingRule,
        replacementStart: splitStart,
      );
    }
    // The replacement rule, its ending mode and every exception mapping have
    // been validated before trimming the source series.
    if (request[replay.googleTrimmedMasterKey] is! Map) {
      if (request[calendarEventSeriesTimingKey] is Map) {
        request[replay.googleTrimRequestKey] = {
          calendarEventRecurrenceField: trimmedRecurrence,
        };
        await _store.saveSeriesRequest(op, request);
      }
      final trimmed = await _client.updateEvent(
        calendarId: calendarId,
        eventId: masterId,
        mutation: CalendarEventMutation(recurrence: trimmedRecurrence),
        guestUpdatePolicy: replay.guestUpdatePolicy(request),
        ifMatch: checkedVersion?.etagOrChangeKey,
      );
      if (request[calendarEventSeriesTimingKey] is Map) {
        request[replay.googleTrimmedMasterKey] = trimmed.rawJson;
        await _store.saveSeriesRequest(op, request);
        await _store.storeSeriesMaster(op, trimmed);
      }
    } else if (request[calendarEventSeriesTimingKey] is Map) {
      await _store.storeSeriesMaster(op, currentMaster);
    }

    final providerRaw = {...originalMaster.rawJson}..remove('conferenceData');
    final splitEventId = op.id.replaceAll('-', '').toLowerCase();
    late final CalendarEventDto splitEvent;
    final savedSplit = request[replay.seriesAppliedMasterKey];
    if (savedSplit is Map) {
      final saved = _series.decode(
        calendarId,
        savedSplit.cast<String, Object?>(),
      );
      splitEvent = await _client.getEvent(
        calendarId: calendarId,
        eventId: saved.providerEventId,
      );
      if (replay
          .changedSemanticFields(
            {'start': true, 'end': true, calendarEventRecurrenceField: true},
            replay.semanticSnapshot(_client.provider, saved.rawJson),
            replay.semanticSnapshot(_client.provider, splitEvent.rawJson),
            _client.provider,
          )
          .isNotEmpty) {
        throw CalendarOperationRejected.conflict(
          'The replacement series changed while its exceptions were being preserved.',
        );
      }
    } else {
      try {
        splitEvent = await _client.createEvent(
          calendarId: calendarId,
          mutation: replay.eventMutation(
            splitRequest,
            fallbackTimeZone: await _store.fallbackTimeZone(op, local: local),
            providerEventId: splitEventId,
            providerRaw: providerRaw,
          ),
          guestUpdatePolicy: replay.guestUpdatePolicy(request),
        );
      } on GoogleCalendarApiError catch (error) {
        if (error.statusCode != 409) rethrow;
        splitEvent = await _client.getEvent(
          calendarId: calendarId,
          eventId: splitEventId,
        );
      }
    }
    if (request[calendarEventSeriesTimingKey] is Map) {
      request[replay.seriesAppliedMasterKey] = splitEvent.rawJson;
      await _store.saveSeriesRequest(op, request);
      await _store.storeSeriesMaster(op, splitEvent);
      await _exceptions.restore(op, request, splitEvent);
    }
    await _store.locations.copyGoogleSeriesSource(
      accountId: _store.accountId,
      sourceId: local.calendarSourceId,
      fromProviderSeriesId: masterId,
      toProviderSeriesId: splitEventId,
      expectedLocation: splitEvent.location ?? '',
    );
    await _store.markRecurringRowsSynced(op, local);
  }

  Future<void> _deleteGoogleFollowingEvents(
    PendingOp op, {
    required CalendarEvent local,
    required Map<String, Object?> request,
    required CalendarEventDto? checkedVersion,
  }) async {
    if (_client.provider != BusyProvider.google) {
      throw const CalendarOperationRejected(
        'unsupported_recurring_scope',
        'This-and-following deletion is not supported by this provider API.',
      );
    }
    final calendarId = requireCalendarValue(
      op.providerCalendarId,
      'calendarId',
    );
    final masterId = requireCalendarValue(
      request[calendarEventTargetProviderIdKey]?.toString(),
      'recurringEventId',
    );
    final master =
        checkedVersion ??
        await _client.getEvent(calendarId: calendarId, eventId: masterId);
    final masterStart = _series.dtoStart(master);
    if (masterStart == null) {
      throw StateError('The recurring master start is unavailable.');
    }
    final targetStart = _series.requiredDateTime(
      request[calendarEventOriginalStartKey],
      calendarEventOriginalStartKey,
    );
    if (_series.sameOccurrenceStart(
      masterStart,
      targetStart,
      allDay: master.allDay,
    )) {
      await _client.deleteEvent(
        calendarId: calendarId,
        eventId: masterId,
        guestUpdatePolicy: replay.guestUpdatePolicy(request),
        ifMatch: checkedVersion?.etagOrChangeKey,
      );
      await _store.locations.removeGoogleSeriesSource(
        accountId: local.accountId,
        sourceId: local.calendarSourceId,
        providerSeriesId: masterId,
      );
      await _store.markRecurringRowsSynced(op, local);
      return;
    }
    final rule = EventRecurrenceCodec.decode(
      BusyProvider.google,
      master.recurrenceJson,
      baseDate: masterStart,
    );
    if (!rule.isSupported || !rule.repeats) {
      throw const CalendarOperationRejected(
        'unsupported_recurrence_rule',
        'The Google recurrence rule cannot be trimmed without data loss.',
      );
    }
    final trimmedRule = _series.trimRuleBefore(
      rule,
      targetStart,
      allDay: master.allDay,
    );
    await _client.updateEvent(
      calendarId: calendarId,
      eventId: masterId,
      mutation: CalendarEventMutation(
        recurrence: EventRecurrenceCodec.encode(
          BusyProvider.google,
          trimmedRule,
          baseDate: masterStart,
          allDay: master.allDay,
          timeZone: master.startTimeZone,
          original: master.recurrenceJson,
        ),
      ),
      guestUpdatePolicy: replay.guestUpdatePolicy(request),
      ifMatch: checkedVersion?.etagOrChangeKey,
    );
    await _store.markRecurringRowsSynced(op, local);
  }

  Future<RecurrenceRule> _followingGoogleRule(
    RecurrenceRule rule, {
    required String calendarId,
    required String masterId,
    required DateTime targetStart,
    required int? savedFollowingCount,
  }) async {
    final count = rule.count;
    if (count == null) return rule;
    if (savedFollowingCount case final saved?) {
      if (saved < 1 || saved > count) {
        throw StateError('The saved Google split count is invalid.');
      }
      return rule.copyWith(count: saved, untilRaw: null);
    }
    final instanceClient = _client;
    if (instanceClient is! CompleteRecurringInstanceClient) {
      throw StateError(
        'The Google client cannot enumerate the complete recurring series.',
      );
    }
    final instances = await (instanceClient as CompleteRecurringInstanceClient)
        .listAllEventInstances(
          calendarId: calendarId,
          recurringEventId: masterId,
        );
    final precedingOriginalStarts = <String>{};
    for (final instance in instances) {
      final originalKey = instance.providerOriginalStartKey;
      final original = DateTime.tryParse(originalKey ?? '');
      if (original != null && original.isBefore(targetStart)) {
        precedingOriginalStarts.add(originalKey!);
      }
    }
    final remaining = count - precedingOriginalStarts.length;
    if (remaining < 1) {
      throw StateError('The target occurrence is outside the recurrence.');
    }
    return rule.copyWith(count: remaining, untilRaw: null);
  }

  Future<CalendarEventDto?> _ensureNoEventConflict(
    PendingOp op,
    CalendarEvent local,
    Map<String, Object?> request,
  ) async {
    final baselineUpdatedUtc = _parseUtc(op.baselineUpdatedUtc);
    if (baselineUpdatedUtc == null &&
        request[calendarEventSeriesTimingKey] is! Map) {
      return null;
    }
    final current = await _client.getEvent(
      calendarId: op.providerCalendarId ?? local.providerCalendarId,
      eventId: await _providerEventId(op, local),
    );
    final applied =
        request[request[calendarEventRecurringScopeKey] == 'thisAndFuture'
            ? replay.googleTrimmedMasterKey
            : replay.seriesAppliedMasterKey];
    if (applied is Map) {
      final previous = replay.semanticSnapshot(
        _client.provider,
        applied.cast<String, Object?>(),
      );
      final remote = replay.semanticSnapshot(_client.provider, current.rawJson);
      final changed = replay.changedSemanticFields(
        request,
        previous,
        remote,
        _client.provider,
      );
      if (changed.isNotEmpty) {
        throw CalendarOperationRejected.conflict(
          'The recurring series changed while its exceptions were being preserved.',
        );
      }
      return current;
    }
    if (request[replay.seriesExceptionsKey] is List) {
      final resolved = request[replay.seriesResolvedRequestKey];
      final trimAttempt = request[replay.googleTrimRequestKey];
      if (request[calendarEventRecurringScopeKey] == 'entireSeries' &&
          resolved is Map &&
          _series.requestMatches(current, resolved.cast<String, Object?>())) {
        request[replay.seriesAppliedMasterKey] = current.rawJson;
        await _store.saveSeriesRequest(op, request);
        return current;
      }
      if (request[calendarEventRecurringScopeKey] == 'thisAndFuture' &&
          trimAttempt is Map &&
          _series.requestMatches(
            current,
            trimAttempt.cast<String, Object?>(),
          )) {
        final remainingFields = {...request};
        for (final field in trimAttempt.keys) {
          remainingFields.remove(field);
        }
        final changed = replay.changedSemanticFields(
          remainingFields,
          replay.eventBaselineSnapshot(
            _client.provider,
            op.baselineRawJson ?? local.baselineRawJson ?? '{}',
          ),
          replay.semanticSnapshot(_client.provider, current.rawJson),
          _client.provider,
        );
        if (changed.isNotEmpty) {
          throw CalendarOperationRejected.conflict(
            'Remote event changed fields: ${changed.toList()..sort()}',
          );
        }
        request[replay.googleTrimmedMasterKey] = current.rawJson;
        if (trimAttempt.containsKey('start')) {
          request[replay.seriesAppliedMasterKey] = current.rawJson;
        }
        await _store.saveSeriesRequest(op, request);
        return current;
      }
    }
    if (baselineUpdatedUtc == null) return current;
    final currentUpdatedUtc = _parseUtc(current.updatedAtServer);
    final mainDataAdvanced =
        currentUpdatedUtc != null &&
        currentUpdatedUtc.isAfter(baselineUpdatedUtc);
    // Google reminder changes update the ETag without advancing `updated`.
    // Compare the fields being written against the user's baseline before
    // using the fetched ETag to protect the checked revision at PATCH time.
    if (!mainDataAdvanced &&
        (_client.provider != BusyProvider.google ||
            !request.containsKey('remindersJson'))) {
      return current;
    }
    final baseline = replay.eventBaselineSnapshot(
      _client.provider,
      op.baselineRawJson ?? local.baselineRawJson ?? '{}',
    );
    final remote = replay.semanticSnapshot(_client.provider, current.rawJson);
    final changed = replay.changedSemanticFields(
      mainDataAdvanced ? request : {'remindersJson': request['remindersJson']},
      baseline,
      remote,
      _client.provider,
    );
    if (changed.isEmpty) {
      return current;
    }
    throw CalendarOperationRejected.conflict(
      'Remote event changed fields: ${changed.toList()..sort()}',
    );
  }

  Future<CalendarEventDto?> _ensureEventUnchanged(
    PendingOp op,
    CalendarEvent local,
    String action,
  ) async {
    final baselineUpdatedUtc = _parseUtc(op.baselineUpdatedUtc);
    if (baselineUpdatedUtc == null) {
      return null;
    }
    final current = await _client.getEvent(
      calendarId: op.providerCalendarId ?? local.providerCalendarId,
      eventId: await _providerEventId(op, local),
    );
    final encodedBaseline = op.baselineRawJson ?? local.baselineRawJson ?? '{}';
    final rawBaseline = replay.jsonObject(encodedBaseline);
    final semanticBaseline = rawBaseline[calendarEventSemanticBaselineKey];
    if (semanticBaseline is Map) {
      final baseline = semanticBaseline.cast<String, Object?>();
      final remote = replay.semanticSnapshot(_client.provider, current.rawJson);
      final changed = {
        for (final field in {...baseline.keys, ...remote.keys})
          if (!replay.deepEquals(baseline[field], remote[field])) field,
      };
      if (changed.isNotEmpty) {
        throw CalendarOperationRejected.conflict(
          'Remote event changed fields since local $action was queued: '
          '${changed.toList()..sort()}',
        );
      }
    }
    final currentUpdatedUtc = _parseUtc(current.updatedAtServer);
    if (currentUpdatedUtc != null &&
        currentUpdatedUtc.isAfter(baselineUpdatedUtc)) {
      throw CalendarOperationRejected.conflict(
        'Remote event changed since local $action was queued.',
      );
    }
    return current;
  }

  Future<String> _providerEventId(PendingOp op, CalendarEvent local) async {
    final target = op.calendarRequest[calendarEventTargetProviderIdKey]
        ?.toString()
        .trim();
    if (target != null && target.isNotEmpty) return target;
    if (local.providerEventId.startsWith('local:')) {
      throw const CalendarOperationRejected(
        'event_not_created',
        'Local event has not been created remotely yet.',
      );
    }
    return local.providerEventId;
  }

  DateTime? _parseUtc(String? value) {
    if (value == null || value.isEmpty) {
      return null;
    }
    return DateTime.tryParse(value)?.toUtc();
  }
}

String? _localStart(CalendarEvent event) =>
    event.allDay ? event.startDate : event.startDateTime;

String? _localEnd(CalendarEvent event) =>
    event.allDay ? event.endDate : event.endDateTime;
