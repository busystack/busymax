import 'package:uuid/uuid.dart';

import '../../providers/provider_capabilities.dart';
import '../dav_errors.dart';
import '../http/dav_http_transport.dart';
import '../ical/ical_attachments.dart';
import '../ical/ical_document.dart';
import '../ical/ical_semantics.dart';
import '../ical/ical_timezone.dart';
import '../sync/dav_collection_remote_client.dart';
import '../xml/dav_xml.dart';
import 'dav_conflict_analyzer.dart';
import 'dav_mutation_patch.dart';

enum DavConditionalStatus { success, missing, preconditionFailed }

const davPartialMoveFailureCode = 'DavMovePartiallyCompleted';

final class DavConditionalResponse {
  const DavConditionalResponse({
    required this.status,
    required this.statusCode,
    required this.etag,
  });

  final DavConditionalStatus status;
  final int statusCode;
  final String? etag;
}

abstract interface class DavMutationRemoteClient {
  Future<DavConditionalResponse> conditionalPut({
    required Uri uri,
    required String rawIcs,
    required String correlationId,
    String? ifMatch,
    bool ifNoneMatch = false,
  });

  Future<DavConditionalResponse> conditionalDelete({
    required Uri uri,
    required String ifMatch,
    required String correlationId,
  });

  Future<DavConditionalResponse> conditionalMove({
    required Uri sourceUri,
    required Uri destinationUri,
    required String ifMatch,
    required String correlationId,
  });

  Future<DavFetchedMember> fetch({
    required String hrefKey,
    required Uri uri,
    required String correlationId,
  });
}

/// An explicitly scoped request policy, never a transport-wide header. Normal
/// edits and other providers continue to use their existing scheduling path.
abstract interface class DavSilentMutationRemoteClient {
  DavMutationRemoteClient withoutScheduling();
}

final class DavMutationHttpClient
    implements DavMutationRemoteClient, DavSilentMutationRemoteClient {
  DavMutationHttpClient({
    required DavHttpTransport transport,
    required String accountId,
    required String collectionId,
    required DavBasicCredential credential,
    DavXmlParser xmlParser = const DavXmlParser(),
    bool suppressScheduling = false,
    bool useScheduleTags = false,
  }) : _transport = transport,
       _accountId = accountId,
       _collectionId = collectionId,
       _credential = credential,
       _xmlParser = xmlParser,
       _suppressScheduling = suppressScheduling,
       _useScheduleTags = useScheduleTags;

  final DavHttpTransport _transport;
  final String _accountId;
  final String _collectionId;
  final DavBasicCredential _credential;
  final DavXmlParser _xmlParser;
  final bool _suppressScheduling;
  final bool _useScheduleTags;
  final _schedulingVersions = <Uri, ({String etag, String tag})>{};

  String? _scheduleTag(Uri uri, String? etag) {
    final version = _schedulingVersions[uri];
    return _useScheduleTags && version?.etag == etag ? version?.tag : null;
  }

  @override
  DavMutationRemoteClient withoutScheduling() => DavMutationHttpClient(
    transport: _transport,
    accountId: _accountId,
    collectionId: _collectionId,
    credential: _credential,
    xmlParser: _xmlParser,
    suppressScheduling: true,
  );

  @override
  Future<DavConditionalResponse> conditionalPut({
    required Uri uri,
    required String rawIcs,
    required String correlationId,
    String? ifMatch,
    bool ifNoneMatch = false,
  }) async {
    if ((ifMatch == null) == !ifNoneMatch || ifMatch?.trim().isEmpty == true) {
      throw ArgumentError(
        'A conditional PUT requires exactly one precondition.',
      );
    }
    final response = await _transport.send(
      DavRequest.icalendar(
        method: 'PUT',
        uri: uri,
        accountId: _accountId,
        collectionId: _collectionId,
        correlationId: correlationId,
        body: rawIcs,
        headers: {
          if (ifNoneMatch) 'if-none-match': '*',
          if (ifMatch != null) 'if-match': ifMatch,
          if (_scheduleTag(uri, ifMatch) case final tag?)
            'if-schedule-tag-match': tag,
          if (_suppressScheduling) 'x-nc-scheduling': 'false',
        },
      ),
      credential: _credential,
    );
    return _conditionalResponse(response, operation: 'update the object');
  }

  @override
  Future<DavConditionalResponse> conditionalDelete({
    required Uri uri,
    required String ifMatch,
    required String correlationId,
  }) async {
    if (ifMatch.trim().isEmpty) {
      throw ArgumentError('A conditional DELETE requires an exact ETag.');
    }
    final response = await _transport.send(
      DavRequest(
        method: 'DELETE',
        uri: uri,
        accountId: _accountId,
        collectionId: _collectionId,
        correlationId: correlationId,
        headers: {
          'if-match': ifMatch,
          if (_scheduleTag(uri, ifMatch) case final tag?)
            'if-schedule-tag-match': tag,
        },
        retryClass: DavRetryClass.conditionalMutation,
      ),
      credential: _credential,
    );
    return _conditionalResponse(response, operation: 'delete the object');
  }

  @override
  Future<DavConditionalResponse> conditionalMove({
    required Uri sourceUri,
    required Uri destinationUri,
    required String ifMatch,
    required String correlationId,
  }) async {
    if (ifMatch.trim().isEmpty ||
        sourceUri.scheme != destinationUri.scheme ||
        sourceUri.host != destinationUri.host ||
        sourceUri.port != destinationUri.port ||
        sourceUri.userInfo.isNotEmpty ||
        destinationUri.userInfo.isNotEmpty ||
        sourceUri.hasQuery ||
        destinationUri.hasQuery ||
        sourceUri.hasFragment ||
        destinationUri.hasFragment) {
      throw ArgumentError('A DAV MOVE requires valid same-origin resources.');
    }
    final response = await _transport.send(
      DavRequest(
        method: 'MOVE',
        uri: sourceUri,
        accountId: _accountId,
        collectionId: _collectionId,
        correlationId: correlationId,
        headers: {
          'destination': destinationUri.toString(),
          'depth': 'infinity',
          'overwrite': 'F',
          'if-match': ifMatch,
        },
        retryClass: DavRetryClass.conditionalMutation,
      ),
      credential: _credential,
    );
    if (response.statusCode == 405 || response.statusCode == 501) {
      throw DavException(
        kind: DavErrorKind.protocol,
        code: 'DavMoveUnsupported',
        categoryOverride: DavErrorCategory.davUnsupportedServer,
        statusCode: response.statusCode,
        safeMessage: 'The server does not support moving this resource.',
      );
    }
    return _conditionalResponse(response, operation: 'move the object');
  }

  @override
  Future<DavFetchedMember> fetch({
    required String hrefKey,
    required Uri uri,
    required String correlationId,
  }) async {
    final response = await _transport.send(
      DavRequest(
        method: 'GET',
        uri: uri,
        accountId: _accountId,
        collectionId: _collectionId,
        correlationId: correlationId,
        headers: const {'accept': 'text/calendar'},
        retryClass: DavRetryClass.safeRead,
      ),
      credential: _credential,
    );
    if (response.statusCode == 404) {
      return DavFetchedMember.missing(hrefKey: hrefKey, requestUri: uri);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _mutationException(response, operation: 'fetch the object');
    }
    final etag = response.etag;
    if (etag == null || etag.isEmpty) {
      throw DavException(
        kind: DavErrorKind.protocol,
        code: 'DavMutationFetchMissingEtag',
        safeMessage: 'The DAV object response omitted its ETag.',
        correlationId: correlationId,
      );
    }
    final scheduleTag = response.headers['schedule-tag'];
    if (scheduleTag != null && scheduleTag.trim().isNotEmpty) {
      _schedulingVersions[uri] = (etag: etag, tag: scheduleTag);
    } else {
      _schedulingVersions.remove(uri);
    }
    return DavFetchedMember.live(
      hrefKey: hrefKey,
      requestUri: response.requestUri,
      etag: etag,
      contentType: response.headers['content-type'],
      rawIcsBody: response.bodyText,
    );
  }

  DavConditionalResponse _conditionalResponse(
    DavResponse response, {
    required String operation,
  }) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return DavConditionalResponse(
        status: DavConditionalStatus.success,
        statusCode: response.statusCode,
        etag: response.etag,
      );
    }
    if (response.statusCode == 404) {
      return DavConditionalResponse(
        status: DavConditionalStatus.missing,
        statusCode: response.statusCode,
        etag: response.etag,
      );
    }
    if (response.statusCode == 412) {
      return DavConditionalResponse(
        status: DavConditionalStatus.preconditionFailed,
        statusCode: response.statusCode,
        etag: response.etag,
      );
    }
    throw _mutationException(response, operation: operation);
  }

  DavException _mutationException(
    DavResponse response, {
    required String operation,
  }) {
    Set<DavPropertyName> conditions = const {};
    if (response.bodyBytes.isNotEmpty) {
      try {
        conditions = _xmlParser.parseDavError(
          response.bodyBytes,
          correlationId: response.correlationId,
        );
      } on DavException {
        // The normal error remains typed by status; raw XML is never exposed.
      }
    }
    bool has(String namespace, String local) =>
        conditions.contains(DavPropertyName(namespace, local));
    final mapped = switch (response.statusCode) {
      401 => (DavErrorKind.authentication, 'DavAuthRejected'),
      403 || 409 when has(caldavNamespace, 'no-uid-conflict') => (
        DavErrorKind.uidConflict,
        'DavUidConflict',
      ),
      403 when has(caldavNamespace, 'valid-calendar-data') => (
        DavErrorKind.invalidCalendarData,
        'DavMalformedResource',
      ),
      403 when has(caldavNamespace, 'supported-calendar-component') => (
        DavErrorKind.unsupportedComponent,
        'DavUnsupportedComponent',
      ),
      413 => (DavErrorKind.maximumResourceSize, 'DavMaximumResourceSize'),
      403 || 507 when has(caldavNamespace, 'max-resource-size') => (
        DavErrorKind.maximumResourceSize,
        'DavMaximumResourceSize',
      ),
      403 => (DavErrorKind.authorization, 'DavPermissionDenied'),
      409 => (DavErrorKind.conflict, 'DavResourceConflict'),
      423 => (DavErrorKind.conflict, 'DavResourceLocked'),
      429 => (DavErrorKind.rateLimited, 'DavRateLimited'),
      415 => (DavErrorKind.invalidCalendarData, 'DavMalformedResource'),
      507 => (DavErrorKind.limitExceeded, 'DavQuotaOrSizeLimit'),
      >= 500 => (DavErrorKind.server, 'DavServerUnavailable'),
      _ when has(caldavNamespace, 'valid-calendar-data') => (
        DavErrorKind.invalidCalendarData,
        'DavMalformedResource',
      ),
      _ when has(caldavNamespace, 'supported-calendar-component') => (
        DavErrorKind.unsupportedComponent,
        'DavUnsupportedComponent',
      ),
      _ => (DavErrorKind.protocol, 'DavMutationRejected'),
    };
    return DavException(
      kind: mapped.$1,
      code: mapped.$2,
      safeMessage: 'The DAV server could not $operation.',
      statusCode: response.statusCode,
      correlationId: response.correlationId,
      retryAfter: parseDavRetryAfter(response.headers['retry-after']),
    );
  }
}

enum DavMutationOutcome { succeeded, conflict }

final class DavMutationResult {
  const DavMutationResult._({
    required this.outcome,
    required this.canonicalObject,
    required this.conflict,
    required this.conflictRemoteObject,
    required this.localCandidateRawIcs,
  });

  const DavMutationResult.succeeded(DavFetchedMember? canonicalObject)
    : this._(
        outcome: DavMutationOutcome.succeeded,
        canonicalObject: canonicalObject,
        conflict: null,
        conflictRemoteObject: null,
        localCandidateRawIcs: null,
      );

  const DavMutationResult.conflict(
    DavConflictAnalysis conflict, {
    DavFetchedMember? remoteObject,
    String? localCandidateRawIcs,
  }) : this._(
         outcome: DavMutationOutcome.conflict,
         canonicalObject: null,
         conflict: conflict,
         conflictRemoteObject: remoteObject,
         localCandidateRawIcs: localCandidateRawIcs,
       );

  final DavMutationOutcome outcome;
  final DavFetchedMember? canonicalObject;
  final DavConflictAnalysis? conflict;
  final DavFetchedMember? conflictRemoteObject;
  final String? localCandidateRawIcs;
}

final class DavNewObject {
  const DavNewObject({
    required this.uid,
    required this.initialMemberName,
    required this.rawIcs,
    required this.componentType,
    this.suppressScheduling = false,
  });

  final String uid;
  final String initialMemberName;
  final String rawIcs;
  final String componentType;
  final bool suppressScheduling;
}

final class DavNewObjectFactory {
  DavNewObjectFactory({
    String Function()? idFactory,
    DateTime Function()? nowUtc,
  }) : _idFactory = idFactory ?? const Uuid().v4,
       _nowUtc = nowUtc ?? (() => DateTime.now().toUtc());

  final String Function() _idFactory;
  final DateTime Function() _nowUtc;

  DavNewObject task({
    required String summary,
    String? description,
    String? dueRaw,
    List<IcalParameter> dueParameters = const [],
  }) {
    final uid = '${_idFactory()}@busymax.local';
    final timestamp = _utcIcal(_nowUtc());
    final component = IcalComponent(
      name: 'VTODO',
      children: [
        _newProperty('UID', uid),
        _newProperty('DTSTAMP', timestamp),
        _newProperty('CREATED', timestamp),
        _newProperty('LAST-MODIFIED', timestamp),
        _newProperty('SUMMARY', encodeIcalText(summary)),
        if (description != null)
          _newProperty('DESCRIPTION', encodeIcalText(description)),
        if (dueRaw != null)
          _newProperty('DUE', dueRaw, parameters: dueParameters),
      ],
      originalBeginLine: 'BEGIN:VTODO',
      originalEndLine: 'END:VTODO',
      structurallyDirty: true,
    );
    return DavNewObject(
      uid: uid,
      initialMemberName: '${_idFactory()}.ics',
      rawIcs: IcalDocument.create(components: [component]).serialize(),
      componentType: 'VTODO',
    );
  }

  DavNewObject event({
    required String summary,
    required String startRaw,
    required List<IcalParameter> startParameters,
    String? endRaw,
    List<IcalParameter> endParameters = const [],
    String? durationRaw,
    String? description,
    String? location,
  }) {
    if ((endRaw == null) == (durationRaw == null)) {
      throw ArgumentError('An event requires exactly one of end or duration.');
    }
    final uid = '${_idFactory()}@busymax.local';
    final component = IcalComponent(
      name: 'VEVENT',
      children: [
        _newProperty('UID', uid),
        _newProperty('DTSTAMP', _utcIcal(_nowUtc())),
        _newProperty('DTSTART', startRaw, parameters: startParameters),
        if (endRaw != null)
          _newProperty('DTEND', endRaw, parameters: endParameters),
        if (durationRaw != null) _newProperty('DURATION', durationRaw),
        _newProperty('SUMMARY', encodeIcalText(summary)),
        if (description != null)
          _newProperty('DESCRIPTION', encodeIcalText(description)),
        if (location != null)
          _newProperty('LOCATION', encodeIcalText(location)),
      ],
      originalBeginLine: 'BEGIN:VEVENT',
      originalEndLine: 'END:VEVENT',
      structurallyDirty: true,
    );
    return DavNewObject(
      uid: uid,
      initialMemberName: '${_idFactory()}.ics',
      rawIcs: IcalDocument.create(components: [component]).serialize(),
      componentType: 'VEVENT',
    );
  }
}

final class DavConditionalMutationService {
  DavConditionalMutationService({
    required DavMutationRemoteClient remoteClient,
    DavConflictAnalyzer conflictAnalyzer = const DavConflictAnalyzer(),
    String Function()? memberIdFactory,
    DateTime Function()? nowUtc,
    this.maximumConditionalAttempts = 3,
    this.implicitScheduling = false,
    this.schedulingValidator,
  }) : _remoteClient = remoteClient,
       _conflictAnalyzer = conflictAnalyzer,
       _memberIdFactory = memberIdFactory ?? const Uuid().v4,
       _nowUtc = nowUtc ?? (() => DateTime.now().toUtc());

  final DavMutationRemoteClient _remoteClient;
  final DavConflictAnalyzer _conflictAnalyzer;
  final String Function() _memberIdFactory;
  final DateTime Function() _nowUtc;
  final int maximumConditionalAttempts;
  final bool implicitScheduling;
  final void Function({String? baseline, String? candidate})?
  schedulingValidator;

  Future<DavFetchedMember> fetchForJournalRecovery({
    required Uri uri,
    required String correlationId,
  }) => _remoteClient.fetch(
    hrefKey: uri.path,
    uri: uri,
    correlationId: correlationId,
  );

  bool _sameIntendedObject(String intended, String current) =>
      _sameSemanticObject(intended, current, scheduling: implicitScheduling);

  bool _matchesCreatedCanonical(String intended, String canonical) =>
      _sameIntendedObject(intended, canonical) ||
      _sameServerNormalizedCreate(
        intended,
        canonical,
        scheduling: implicitScheduling,
      );

  Future<DavMutationResult> create({
    required Uri collectionUri,
    required DavNewObject object,
    required CollectionCapabilities capabilities,
    required String correlationId,
    bool reconcileFirst = false,
    Future<void> Function(Uri uri)? beforeCreateDispatch,
    bool requireContentPreservation = false,
  }) async {
    final allowed = switch (object.componentType) {
      'VEVENT' => capabilities.canAttemptCreateEvent,
      'VTODO' => capabilities.canAttemptCreateTask,
      'VJOURNAL' => capabilities.canAttemptCreateJournal,
      _ => false,
    };
    if (!allowed) throw _readOnlyError(correlationId);
    validateIcalResourceSize(object.rawIcs, capabilities.maximumResourceSize);
    if (!object.suppressScheduling) {
      schedulingValidator?.call(candidate: object.rawIcs);
    }
    final remote = object.suppressScheduling
        ? (_remoteClient is DavSilentMutationRemoteClient
              ? (_remoteClient as DavSilentMutationRemoteClient)
                    .withoutScheduling()
              : throw const DavException(
                  kind: DavErrorKind.unsupportedComponent,
                  code: 'DavSilentImportUnsupported',
                  safeMessage: 'This transport cannot suppress scheduling for an import.',
                ))
        : _remoteClient;
    var memberName = object.initialMemberName;
    if (reconcileFirst) {
      final uri = davCreationMemberUri(collectionUri, memberName);
      final existing = await remote.fetch(
        hrefKey: uri.path,
        uri: uri,
        correlationId: correlationId,
      );
      if (!existing.missing) {
        if (_matchesCreatedCanonical(object.rawIcs, existing.rawIcsBody!)) {
          return DavMutationResult.succeeded(existing);
        }
        // An uncertain create must not allocate a second name or send another
        // invitation after finding a different resource at its original href.
        return DavMutationResult.conflict(
          _retryLimitConflict(const {'CREATE'}),
          remoteObject: existing,
          localCandidateRawIcs: object.rawIcs,
        );
      }
    }
    for (var attempt = 0; attempt < maximumConditionalAttempts; attempt += 1) {
      final uri = davCreationMemberUri(collectionUri, memberName);
      final hrefKey = uri.path;
      // The queue must durably reserve each replacement filename before PUT.
      // A failed reservation must never transmit the request.
      await beforeCreateDispatch?.call(uri);
      try {
        final response = await remote.conditionalPut(
          uri: uri,
          rawIcs: object.rawIcs,
          correlationId: correlationId,
          ifNoneMatch: true,
        );
        if (response.status == DavConditionalStatus.preconditionFailed) {
          memberName = '${_memberIdFactory()}.ics';
          continue;
        }
        if (response.status == DavConditionalStatus.missing) continue;
        final canonical = await remote.fetch(
          hrefKey: hrefKey,
          uri: uri,
          correlationId: correlationId,
        );
        if (!canonical.missing &&
            (_matchesCreatedCanonical(object.rawIcs, canonical.rawIcsBody!) ||
                (!requireContentPreservation &&
                    object.componentType != 'VJOURNAL' &&
                    implicitScheduling &&
                    _sameResourceIdentity(
                      object.rawIcs,
                      canonical.rawIcsBody!,
                    ) &&
                    _sameItemLinkProperties(
                      object.rawIcs,
                      canonical.rawIcsBody!,
                    )))) {
          return DavMutationResult.succeeded(canonical);
        }
        // A successful PUT is not a filename collision. If the canonical
        // resource disappeared or changed identity, preserve an explicit
        // conflict; never create another meeting to compensate.
        return DavMutationResult.conflict(
          _retryLimitConflict(const {'CREATE'}),
          remoteObject: canonical,
          localCandidateRawIcs: object.rawIcs,
        );
      } on DavException catch (error) {
        if (!_isUnknownOutcome(error)) rethrow;
        final resolved = await remote.fetch(
          hrefKey: hrefKey,
          uri: uri,
          correlationId: correlationId,
        );
        if (!resolved.missing) {
          if (_matchesCreatedCanonical(object.rawIcs, resolved.rawIcsBody!)) {
            return DavMutationResult.succeeded(resolved);
          }
          return DavMutationResult.conflict(
            _retryLimitConflict(const {'CREATE'}),
            remoteObject: resolved,
            localCandidateRawIcs: object.rawIcs,
          );
        }
      }
    }
    throw DavException(
      kind: DavErrorKind.conflict,
      code: 'DavCreateCollisionLimitExceeded',
      safeMessage: 'The DAV server could not allocate a new object name.',
      correlationId: correlationId,
    );
  }

  Future<DavMutationResult> update({
    required String hrefKey,
    required Uri uri,
    required String baselineEtag,
    required String baselineRawIcs,
    required DavMutationPatch patch,
    required CollectionCapabilities capabilities,
    required String correlationId,
    bool reconcileFirst = false,
  }) async {
    final allowed = switch (patch.target.componentType.toUpperCase()) {
      'VEVENT' => capabilities.canAttemptUpdateEvent,
      'VTODO' => capabilities.canAttemptUpdateTask,
      'VJOURNAL' => capabilities.canAttemptUpdateJournal,
      _ => false,
    };
    if (baselineEtag.isEmpty || !allowed) {
      throw _readOnlyError(correlationId);
    }
    var expectedEtag = baselineEtag;
    var effectivePatch = patch;
    var comparisonBaseline = baselineRawIcs;
    var candidate = patch.applyTo(baselineRawIcs, nowUtc: _nowUtc());
    DavFetchedMember? lastCurrent;
    // Always reconcile scheduling objects against a fresh representation and
    // Schedule-Tag before writing. ETag remains an exact precondition too;
    // an old local attendee list must never overwrite a concurrent reply.
    if (reconcileFirst ||
        (implicitScheduling && _hasMeetingParticipants(baselineRawIcs))) {
      final current = await _remoteClient.fetch(
        hrefKey: hrefKey,
        uri: uri,
        correlationId: correlationId,
      );
      if (current.missing) {
        return DavMutationResult.conflict(
          _resourceMissingConflict(patch.changedProperties),
          remoteObject: current,
          localCandidateRawIcs: candidate,
        );
      }
      if (_sameIntendedObject(candidate, current.rawIcsBody!)) {
        return DavMutationResult.succeeded(current);
      }
      final analysis = _conflictAnalyzer.analyzeUpdate(
        baselineRawIcs: baselineRawIcs,
        currentRemoteRawIcs: current.rawIcsBody!,
        localPatch: effectivePatch,
        nowUtc: _nowUtc(),
      );
      if (!analysis.canRetryWithRemoteEtag) {
        return DavMutationResult.conflict(
          analysis,
          remoteObject: current,
          localCandidateRawIcs: candidate,
        );
      }
      expectedEtag = current.etag!;
      comparisonBaseline = current.rawIcsBody!;
      candidate = analysis.mergedRawIcs!;
      effectivePatch = analysis.rebasedPatch ?? effectivePatch;
    }
    for (var attempt = 0; attempt < maximumConditionalAttempts; attempt += 1) {
      validateIcalResourceSize(candidate, capabilities.maximumResourceSize);
      schedulingValidator?.call(
        baseline: comparisonBaseline,
        candidate: candidate,
      );
      try {
        final response = await _remoteClient.conditionalPut(
          uri: uri,
          rawIcs: candidate,
          correlationId: correlationId,
          ifMatch: expectedEtag,
        );
        if (response.status == DavConditionalStatus.success) {
          final canonical = await _remoteClient.fetch(
            hrefKey: hrefKey,
            uri: uri,
            correlationId: correlationId,
          );
          if (!canonical.missing) {
            if (_sameItemLinkProperties(candidate, canonical.rawIcsBody!)) {
              return DavMutationResult.succeeded(canonical);
            }
            return DavMutationResult.conflict(
              _moveConflict('DavConflictCalendarLinksNotPreserved', const {
                'URL',
                'ATTACH',
              }),
              remoteObject: canonical,
              localCandidateRawIcs: candidate,
            );
          }
        }
      } on DavException catch (error) {
        if (!_isUnknownOutcome(error)) rethrow;
      }

      final current = await _remoteClient.fetch(
        hrefKey: hrefKey,
        uri: uri,
        correlationId: correlationId,
      );
      lastCurrent = current;
      if (current.missing) {
        return DavMutationResult.conflict(
          _resourceMissingConflict(patch.changedProperties),
          remoteObject: current,
          localCandidateRawIcs: candidate,
        );
      }
      if (_sameIntendedObject(candidate, current.rawIcsBody!)) {
        return DavMutationResult.succeeded(current);
      }
      final analysis = _conflictAnalyzer.analyzeUpdate(
        baselineRawIcs: comparisonBaseline,
        currentRemoteRawIcs: current.rawIcsBody!,
        localPatch: effectivePatch,
        nowUtc: _nowUtc(),
      );
      if (!analysis.canRetryWithRemoteEtag) {
        return DavMutationResult.conflict(
          analysis,
          remoteObject: current,
          localCandidateRawIcs: candidate,
        );
      }
      expectedEtag = current.etag!;
      comparisonBaseline = current.rawIcsBody!;
      candidate = analysis.mergedRawIcs!;
      effectivePatch = analysis.rebasedPatch ?? effectivePatch;
    }
    return DavMutationResult.conflict(
      _retryLimitConflict(patch.changedProperties),
      remoteObject: lastCurrent,
      localCandidateRawIcs: candidate,
    );
  }

  Future<DavMutationResult> move({
    required String sourceHrefKey,
    required Uri sourceUri,
    required String destinationHrefKey,
    required Uri destinationUri,
    required String baselineEtag,
    required String baselineRawIcs,
    required String componentType,
    required CollectionCapabilities sourceCapabilities,
    required CollectionCapabilities destinationCapabilities,
    required String correlationId,
    DavMutationPatch? postMovePatch,
    bool reconcileFirst = false,
  }) async {
    final sourceSemantic = IcalSemanticDocument.parse(baselineRawIcs);
    if (!const {'VEVENT', 'VTODO', 'VJOURNAL'}.contains(componentType) ||
        sourceSemantic.primaryUid == null ||
        sourceSemantic.components.isEmpty ||
        sourceSemantic.components.any(
          (component) =>
              component.componentType != componentType ||
              component.uid != sourceSemantic.primaryUid,
        ) ||
        (postMovePatch != null &&
            (postMovePatch.target.componentType != componentType ||
                postMovePatch.target.uid != sourceSemantic.primaryUid))) {
      throw const DavException(
        kind: DavErrorKind.invalidCalendarData,
        code: 'DavMoveObjectInvalid',
        safeMessage: 'The DAV object could not be moved safely.',
      );
    }
    final journal = componentType == 'VJOURNAL';
    final isEvent = componentType == 'VEVENT';
    final canDelete = journal
        ? sourceCapabilities.canAttemptDeleteJournal
        : isEvent
        ? sourceCapabilities.canAttemptDeleteEvent
        : sourceCapabilities.canAttemptDeleteTask;
    final canCreate = journal
        ? destinationCapabilities.canAttemptCreateJournal
        : isEvent
        ? destinationCapabilities.canAttemptCreateEvent
        : destinationCapabilities.canAttemptCreateTask;
    final canUpdate = journal
        ? destinationCapabilities.canAttemptUpdateJournal
        : isEvent
        ? destinationCapabilities.canAttemptUpdateEvent
        : destinationCapabilities.canAttemptUpdateTask;
    if (baselineEtag.isEmpty ||
        !canDelete ||
        !canCreate ||
        (postMovePatch != null && !canUpdate) ||
        sourceHrefKey == destinationHrefKey ||
        sourceUri.scheme != destinationUri.scheme ||
        sourceUri.host != destinationUri.host ||
        sourceUri.port != destinationUri.port) {
      throw _readOnlyError(correlationId);
    }
    var expectedEtag = baselineEtag;
    var expectedRawIcs = baselineRawIcs;
    DavFetchedMember? lastRemote;
    var reconcileBeforeMove = reconcileFirst;
    var moveMayHaveCompleted = reconcileFirst;
    var attempt = 0;
    while (attempt < maximumConditionalAttempts) {
      if (!reconcileBeforeMove) {
        attempt += 1;
        validateIcalResourceSize(
          expectedRawIcs,
          destinationCapabilities.maximumResourceSize,
        );
        if (postMovePatch != null) {
          validateIcalResourceSize(
            _moveCandidate(expectedRawIcs, postMovePatch, _nowUtc()),
            destinationCapabilities.maximumResourceSize,
          );
        }
        var moveSucceeded = false;
        try {
          final response = await _remoteClient.conditionalMove(
            sourceUri: sourceUri,
            destinationUri: destinationUri,
            ifMatch: expectedEtag,
            correlationId: correlationId,
          );
          if (response.status == DavConditionalStatus.success) {
            moveSucceeded = true;
            moveMayHaveCompleted = true;
            final destination = await _remoteClient.fetch(
              hrefKey: destinationHrefKey,
              uri: destinationUri,
              correlationId: correlationId,
            );
            if (!destination.missing &&
                _sameIntendedObject(expectedRawIcs, destination.rawIcsBody!)) {
              return await _finishMoveAtDestination(
                destination,
                postMovePatch: postMovePatch,
                destinationCapabilities: destinationCapabilities,
                correlationId: correlationId,
              );
            }
          }
        } on DavException catch (error) {
          if (moveSucceeded) throw _partialMoveFailure(error);
          if (!_isUnknownOutcome(error)) rethrow;
          moveMayHaveCompleted = true;
        }
      } else {
        reconcileBeforeMove = false;
      }

      late final DavFetchedMember destination;
      late final DavFetchedMember source;
      try {
        destination = await _remoteClient.fetch(
          hrefKey: destinationHrefKey,
          uri: destinationUri,
          correlationId: correlationId,
        );
        source = await _remoteClient.fetch(
          hrefKey: sourceHrefKey,
          uri: sourceUri,
          correlationId: correlationId,
        );
      } on DavException catch (error) {
        if (moveMayHaveCompleted) throw _partialMoveFailure(error);
        rethrow;
      }
      lastRemote = destination.missing ? source : destination;
      if (source.missing) {
        if (destination.missing) {
          return DavMutationResult.conflict(
            _moveConflict('DavConflictMoveSourceRemoved', const {'DELETE'}),
            remoteObject: source,
            localCandidateRawIcs: _moveCandidate(
              expectedRawIcs,
              postMovePatch,
              _nowUtc(),
            ),
          );
        }
        final destinationRaw = destination.rawIcsBody!;
        final alreadyFinal = _sameIntendedObject(
          _moveCandidate(expectedRawIcs, postMovePatch, _nowUtc()),
          destinationRaw,
        );
        if (alreadyFinal) {
          return DavMutationResult.succeeded(destination);
        }
        if (_sameIntendedObject(expectedRawIcs, destinationRaw)) {
          return _finishMoveAtDestination(
            destination,
            postMovePatch: postMovePatch,
            destinationCapabilities: destinationCapabilities,
            correlationId: correlationId,
          );
        }
        return DavMutationResult.conflict(
          _moveConflict('DavConflictMoveDestinationChanged', const {
            'RESOURCE',
          }),
          remoteObject: destination,
          localCandidateRawIcs: _moveCandidate(
            expectedRawIcs,
            postMovePatch,
            _nowUtc(),
          ),
        );
      }
      if (!destination.missing) {
        return DavMutationResult.conflict(
          _moveConflict('DavConflictMoveDestinationExists', const {
            'DESTINATION',
          }),
          remoteObject: destination,
          localCandidateRawIcs: _moveCandidate(
            expectedRawIcs,
            postMovePatch,
            _nowUtc(),
          ),
        );
      }
      if (!_sameIntendedObject(expectedRawIcs, source.rawIcsBody!)) {
        return DavMutationResult.conflict(
          _moveConflict('DavConflictStaleMove', const {'RESOURCE'}),
          remoteObject: source,
          localCandidateRawIcs: _moveCandidate(
            expectedRawIcs,
            postMovePatch,
            _nowUtc(),
          ),
        );
      }
      moveMayHaveCompleted = false;
      expectedEtag = source.etag!;
      expectedRawIcs = source.rawIcsBody!;
    }
    return DavMutationResult.conflict(
      _moveConflict('DavConflictStaleMove', const {'RESOURCE'}),
      remoteObject: lastRemote,
      localCandidateRawIcs: _moveCandidate(
        expectedRawIcs,
        postMovePatch,
        _nowUtc(),
      ),
    );
  }

  Future<DavMutationResult> _finishMoveAtDestination(
    DavFetchedMember destination, {
    required DavMutationPatch? postMovePatch,
    required CollectionCapabilities destinationCapabilities,
    required String correlationId,
  }) async {
    if (postMovePatch == null) {
      return DavMutationResult.succeeded(destination);
    }
    try {
      final result = await update(
        hrefKey: destination.hrefKey,
        uri: destination.requestUri,
        baselineEtag: destination.etag!,
        baselineRawIcs: destination.rawIcsBody!,
        patch: postMovePatch,
        capabilities: destinationCapabilities,
        correlationId: correlationId,
      );
      if (result.outcome == DavMutationOutcome.succeeded) return result;
      final remote = result.conflictRemoteObject;
      final moveConflictCode = remote == null || remote.missing
          ? 'DavConflictMoveSourceRemoved'
          : 'DavConflictMoveDestinationChanged';
      return DavMutationResult.conflict(
        _moveConflict(
          moveConflictCode,
          result.conflict?.remoteChangedProperties ?? const {'RESOURCE'},
        ),
        remoteObject: remote,
        localCandidateRawIcs: result.localCandidateRawIcs,
      );
    } on DavException catch (error) {
      throw _partialMoveFailure(error);
    }
  }

  Future<DavMutationResult> delete({
    required String hrefKey,
    required Uri uri,
    required String baselineEtag,
    required String baselineRawIcs,
    required bool isEvent,
    required CollectionCapabilities capabilities,
    required String correlationId,
  }) async {
    final journal =
        IcalSemanticDocument.parse(baselineRawIcs).dominantComponentType ==
        'VJOURNAL';
    final allowed = journal
        ? capabilities.canAttemptDeleteJournal
        : isEvent
        ? capabilities.canAttemptDeleteEvent
        : capabilities.canAttemptDeleteTask;
    if (baselineEtag.isEmpty || !allowed) {
      throw _readOnlyError(correlationId);
    }
    var expectedEtag = baselineEtag;
    var comparisonBaseline = baselineRawIcs;
    DavFetchedMember? lastCurrent;
    if (implicitScheduling && _hasMeetingParticipants(baselineRawIcs)) {
      final current = await _remoteClient.fetch(
        hrefKey: hrefKey,
        uri: uri,
        correlationId: correlationId,
      );
      if (current.missing) return const DavMutationResult.succeeded(null);
      final analysis = _conflictAnalyzer.analyzeDelete(
        baselineRawIcs: baselineRawIcs,
        currentRemoteRawIcs: current.rawIcsBody!,
      );
      if (!analysis.canRetryWithRemoteEtag) {
        return DavMutationResult.conflict(
          analysis,
          remoteObject: current,
          localCandidateRawIcs: baselineRawIcs,
        );
      }
      expectedEtag = current.etag!;
      comparisonBaseline = current.rawIcsBody!;
    }
    for (var attempt = 0; attempt < maximumConditionalAttempts; attempt += 1) {
      schedulingValidator?.call(baseline: comparisonBaseline);
      try {
        final response = await _remoteClient.conditionalDelete(
          uri: uri,
          ifMatch: expectedEtag,
          correlationId: correlationId,
        );
        if (response.status == DavConditionalStatus.success ||
            response.status == DavConditionalStatus.missing) {
          return const DavMutationResult.succeeded(null);
        }
      } on DavException catch (error) {
        if (!_isUnknownOutcome(error)) rethrow;
      }
      final current = await _remoteClient.fetch(
        hrefKey: hrefKey,
        uri: uri,
        correlationId: correlationId,
      );
      lastCurrent = current;
      if (current.missing) {
        return const DavMutationResult.succeeded(null);
      }
      final analysis = _conflictAnalyzer.analyzeDelete(
        baselineRawIcs: comparisonBaseline,
        currentRemoteRawIcs: current.rawIcsBody!,
      );
      if (!analysis.canRetryWithRemoteEtag) {
        return DavMutationResult.conflict(
          analysis,
          remoteObject: current,
          localCandidateRawIcs: baselineRawIcs,
        );
      }
      expectedEtag = current.etag!;
      comparisonBaseline = current.rawIcsBody!;
    }
    return DavMutationResult.conflict(
      _retryLimitConflict(const {'DELETE'}),
      remoteObject: lastCurrent,
      localCandidateRawIcs: baselineRawIcs,
    );
  }
}

IcalProperty _newProperty(
  String name,
  String value, {
  List<IcalParameter> parameters = const [],
}) => IcalProperty(
  group: null,
  name: name,
  parameters: List.unmodifiable(parameters),
  rawValue: value,
  originalPhysicalLines: const [],
  isDirty: true,
);

Uri davCreationMemberUri(Uri collectionUri, String memberName) {
  if (!RegExp(r'^[A-Za-z0-9-]+[.]ics$').hasMatch(memberName)) {
    throw ArgumentError.value(memberName, 'memberName');
  }
  final base = collectionUri.path.endsWith('/')
      ? collectionUri
      : collectionUri.replace(path: '${collectionUri.path}/');
  return base.resolve(memberName);
}

bool _sameItemLinkProperties(String intended, String canonical) {
  const changed = {'URL', 'ATTACH'};
  try {
    final before = IcalSemanticDocument.parse(intended);
    final after = IcalSemanticDocument.parse(canonical);
    String identity(IcalSemanticComponent entry) =>
        '${entry.componentType}|${entry.uid}|${entry.recurrenceIdKey}';
    final entries = {
      for (final entry in after.components)
        identity(entry): entry.documentComponent,
    };
    for (final entry in before.components) {
      final original = entry.documentComponent;
      final stored = entries.remove(identity(entry));
      if (stored == null) {
        if (original.properties.any(
          (property) => changed.contains(property.name),
        )) {
          return false;
        }
      } else if (changedIcalProperties(
        original,
        stored,
      ).any(changed.contains)) {
        return false;
      }
    }
    return !entries.values.any(
      (component) => component.properties.any(
        (property) => changed.contains(property.name),
      ),
    );
  } on DavException {
    return false;
  }
}

bool _sameSemanticObject(
  String intended,
  String current, {
  bool scheduling = false,
}) {
  try {
    String normalized(String raw) {
      if (!scheduling) return raw;
      final document = IcalDocument.parse(raw);
      for (final component in document.calendarComponents) {
        for (final property in component.properties.where(
          (p) => p.name == 'ATTENDEE' || p.name == 'ORGANIZER',
        )) {
          if (property.parameters.any((p) => p.name == 'SCHEDULE-STATUS')) {
            property.parameters.removeWhere((p) => p.name == 'SCHEDULE-STATUS');
            property.isDirty = true;
          }
        }
      }
      return document.serialize();
    }

    final intendedSemantic = IcalSemanticDocument.parse(normalized(intended));
    final currentSemantic = IcalSemanticDocument.parse(normalized(current));
    if (intendedSemantic.primaryUid != currentSemantic.primaryUid) return false;
    if (intendedSemantic.semanticHash == currentSemantic.semanticHash) {
      return true;
    }
    // A server can return UTC observance cutoffs for equivalent local cutoffs.
    // Compare their actual instants, retaining every other field in the hash.
    final intendedZones = IcalSemanticDocument.parse(
      canonicalIcalObservanceCutoffs(normalized(intended)),
    );
    final currentZones = IcalSemanticDocument.parse(
      canonicalIcalObservanceCutoffs(normalized(current)),
    );
    return intendedZones.semanticHash == currentZones.semanticHash;
  } on DavException {
    return false;
  }
}

/// CalDAV servers are allowed to store a representation that differs from the
/// submitted resource.  For an uncertain create, accept only a resource with
/// the same component identity whose remaining differences are explicitly
/// server-owned metadata; a UID match by itself is not sufficient.
bool _sameServerNormalizedCreate(
  String intended,
  String canonical, {
  required bool scheduling,
}) {
  if (!_sameResourceIdentity(intended, canonical)) return false;
  try {
    return _sameSemanticObject(
      _withoutServerManagedCreateFields(intended, scheduling: scheduling),
      _withoutServerManagedCreateFields(canonical, scheduling: scheduling),
    );
  } on DavException {
    return false;
  }
}

String _withoutServerManagedCreateFields(
  String raw, {
  required bool scheduling,
}) {
  final document = IcalDocument.parse(raw);

  void normalize(IcalComponent component) {
    final before = component.children.length;
    component.children.removeWhere(
      (child) =>
          child is IcalProperty &&
          const {
            'DTSTAMP',
            'LAST-MODIFIED',
            'CREATED',
            'SEQUENCE',
          }.contains(child.name),
    );
    if (component.children.length != before) {
      component.structurallyDirty = true;
    }
    for (final property in component.properties) {
      if (!scheduling ||
          (property.name != 'ATTENDEE' && property.name != 'ORGANIZER')) {
        continue;
      }
      if (property.parameters.any(
        (parameter) =>
            parameter.name == 'SCHEDULE-STATUS' ||
            parameter.name == 'SCHEDULE-AGENT',
      )) {
        property.parameters.removeWhere(
          (parameter) =>
              parameter.name == 'SCHEDULE-STATUS' ||
              parameter.name == 'SCHEDULE-AGENT',
        );
        property.isDirty = true;
      }
    }
    for (final child in component.components) {
      normalize(child);
    }
  }

  normalize(document.root);
  return document.serialize();
}

bool _sameResourceIdentity(String intended, String current) {
  try {
    final a = IcalSemanticDocument.parse(intended);
    final b = IcalSemanticDocument.parse(current);
    return a.primaryUid != null &&
        a.primaryUid == b.primaryUid &&
        b.components.isNotEmpty &&
        b.components.every(
          (c) =>
              c.uid == a.primaryUid &&
              c.componentType == a.components.first.componentType,
        );
  } on DavException {
    return false;
  }
}

DavException _partialMoveFailure(DavException error) {
  if (error.code == davPartialMoveFailureCode) return error;
  return DavException(
    kind: error.kind,
    code: davPartialMoveFailureCode,
    safeMessage: error.safeMessage,
    statusCode: error.statusCode,
    correlationId: error.correlationId,
    retryAfter: error.retryAfter,
    categoryOverride: error.category,
  );
}

bool _isUnknownOutcome(DavException error) =>
    error.kind == DavErrorKind.network ||
    error.kind == DavErrorKind.timeout ||
    error.kind == DavErrorKind.unknownOutcome;

DavException _readOnlyError(String correlationId) => DavException(
  kind: DavErrorKind.authorization,
  code: 'DavReadOnly',
  safeMessage: 'This DAV collection does not allow that change.',
  correlationId: correlationId,
);

DavConflictAnalysis _resourceMissingConflict(Set<String> localChanges) =>
    DavConflictAnalysis(
      outcome: DavConflictOutcome.conflict,
      localChangedProperties: Set.unmodifiable(localChanges),
      remoteChangedProperties: const {'DELETE'},
      mergedRawIcs: null,
      conflictCode: 'DavConflictRemoteObjectRemoved',
    );

DavConflictAnalysis _retryLimitConflict(Set<String> localChanges) =>
    DavConflictAnalysis(
      outcome: DavConflictOutcome.conflict,
      localChangedProperties: Set.unmodifiable(localChanges),
      remoteChangedProperties: const {'RESOURCE'},
      mergedRawIcs: null,
      conflictCode: 'DavConflictRetryLimitExceeded',
    );

DavConflictAnalysis _moveConflict(String code, Set<String> remoteChanges) =>
    DavConflictAnalysis(
      outcome: DavConflictOutcome.conflict,
      localChangedProperties: const {'MOVE'},
      remoteChangedProperties: Set.unmodifiable(remoteChanges),
      mergedRawIcs: null,
      conflictCode: code,
    );

String _moveCandidate(
  String sourceRawIcs,
  DavMutationPatch? postMovePatch,
  DateTime nowUtc,
) => postMovePatch == null
    ? sourceRawIcs
    : postMovePatch.applyTo(sourceRawIcs, nowUtc: nowUtc.toUtc());

String _utcIcal(DateTime value) {
  final utc = value.toUtc();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${utc.year.toString().padLeft(4, '0')}${two(utc.month)}'
      '${two(utc.day)}T${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
}

bool _hasMeetingParticipants(String raw) => IcalSemanticDocument.parse(raw)
    .components
    .any(
      (c) =>
          c.componentType == 'VEVENT' &&
          c.organizers.isNotEmpty &&
          c.attendees.isNotEmpty,
    );
