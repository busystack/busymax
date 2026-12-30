import 'dart:async';

import 'package:flutter/services.dart';

/// Narrow Android API surface owned by BusyMax.
///
/// Interactive methods fail with `android/activity-unavailable` in a headless
/// engine. Silent authorization, clock queries, and operation gates are safe
/// without an attached Activity.
final class BusyMaxAndroidPlatform {
  BusyMaxAndroidPlatform({MethodChannel? methodChannel, EventChannel? events})
    : _methodChannel =
          methodChannel ?? const MethodChannel('io.busystack.busymax/android'),
      _events = events ?? const EventChannel('io.busystack.busymax/events');

  static final BusyMaxAndroidPlatform instance = BusyMaxAndroidPlatform();

  final MethodChannel _methodChannel;
  final EventChannel _events;

  Stream<AndroidPlatformEvent>? _eventStream;

  Stream<AndroidPlatformEvent> get events => _eventStream ??= _events
      .receiveBroadcastStream()
      .map((value) => AndroidPlatformEvent.fromMap(_stringMap(value)))
      .asBroadcastStream();

  Future<String> currentTimeZoneId() async =>
      await _methodChannel.invokeMethod<String>('currentTimeZoneId') ??
      'Etc/UTC';

  Future<bool> uses24HourFormat() async =>
      await _methodChannel.invokeMethod<bool>('uses24HourFormat') ?? false;

  /// Dart weekday numbering (Monday = 1 through Sunday = 7), or unavailable.
  Future<int?> getFirstWeekday() =>
      _methodChannel.invokeMethod<int>('getFirstWeekday');

  Future<bool> hasCalendarPermission({bool write = false}) async =>
      await _methodChannel.invokeMethod<bool>('hasCalendarPermission', {
        'write': write,
      }) ??
      false;
  Future<bool> requestCalendarPermission({bool write = false}) async =>
      await _methodChannel.invokeMethod<bool>('requestCalendarPermission', {
        'write': write,
      }) ??
      false;

  Future<List<Map<String, Object?>>> _calendarRows(
    String method, [
    Object? arguments,
  ]) async {
    final rows = await _methodChannel.invokeListMethod<Object?>(
      method,
      arguments,
    );
    if (rows == null) throw StateError('Calendar Provider unavailable');
    return rows.map(_stringMap).toList();
  }

  Future<List<Map<String, Object?>>> deviceCalendars() =>
      _calendarRows('deviceCalendars');
  Future<List<Map<String, Object?>>> deviceOccurrences(
    Map<String, Object?> source,
    int start,
    int end,
  ) => _calendarRows('deviceOccurrences', {
    'source': source,
    'start': start,
    'end': end,
  });
  Future<void> mutateDeviceEvent(Map<String, Object?> command) =>
      _methodChannel.invokeMethod<void>('mutateDeviceEvent', command);

  Future<bool> microsoftAuthorizationAvailable() async =>
      await _methodChannel.invokeMethod<bool>(
        'microsoftAuthorizationAvailable',
      ) ??
      false;

  Future<AndroidAuthorizationToken> authorizeMicrosoftInteractively({
    required List<String> scopes,
    String? authorizationAttemptId,
    String? clientId,
    String? authorityTenant,
  }) async => AndroidAuthorizationToken.fromMap(
    _stringMap(
      await _methodChannel.invokeMethod<Object?>(
        'authorizeMicrosoftInteractive',
        {
          'scopes': scopes,
          'authorizationAttemptId': ?authorizationAttemptId,
          'clientId': ?clientId,
          'authorityTenant': ?authorityTenant,
        },
      ),
    ),
  );

  Future<AndroidAuthorizationToken> authorizeMicrosoftSilently({
    required String accountId,
    required List<String> scopes,
    String? clientId,
    String? authorityTenant,
    String? nativeAccountId,
    String? authority,
    String? claims,
    bool forceRefresh = false,
  }) async => AndroidAuthorizationToken.fromMap(
    _stringMap(
      await _methodChannel.invokeMethod<Object?>('authorizeMicrosoftSilent', {
        'accountId': accountId,
        'scopes': scopes,
        'clientId': ?clientId,
        'authorityTenant': ?authorityTenant,
        'nativeAccountId': ?nativeAccountId,
        'authority': ?authority,
        'claims': ?claims,
        'forceRefresh': forceRefresh,
      }),
    ),
  );

  Future<void> bindAuthorization({
    required String provider,
    required String accountId,
    required String nativeAccountId,
    String? username,
    String? authority,
    String? clientId,
    String? authorityTenant,
  }) {
    final arguments = <String, Object?>{
      'provider': provider,
      'accountId': accountId,
      'nativeAccountId': nativeAccountId,
    };
    if (username != null) arguments['username'] = username;
    if (authority != null) arguments['authority'] = authority;
    if (clientId != null) arguments['clientId'] = clientId;
    if (authorityTenant != null) arguments['authorityTenant'] = authorityTenant;
    return _methodChannel.invokeMethod<void>('bindAuthorization', arguments);
  }

  Future<AndroidRegistrationIdentity> microsoftRegistrationIdentity() async =>
      AndroidRegistrationIdentity.fromMap(
        _stringMap(
          await _methodChannel.invokeMethod<Object?>(
            'microsoftRegistrationIdentity',
          ),
        ),
      );
  Future<AndroidNativeBinding?> readAuthorizationBinding(
    String provider,
    String accountId,
  ) async {
    final value = await _methodChannel.invokeMethod<Object?>(
      'readAuthorizationBinding',
      {'provider': provider, 'accountId': accountId},
    );
    return value == null
        ? null
        : AndroidNativeBinding.fromMap(_stringMap(value));
  }

  Future<void> clearAuthorizationBinding(String provider, String accountId) =>
      _methodChannel.invokeMethod<void>('clearAuthorizationBinding', {
        'provider': provider,
        'accountId': accountId,
      });

  Future<void> removeAuthorization({
    required String provider,
    required String accountId,
    bool revoke = false,
  }) => _methodChannel.invokeMethod<void>('removeAuthorization', {
    'provider': provider,
    'accountId': accountId,
    'revoke': revoke,
  });

  Future<void> cancelInteractiveAuthorization({
    String? authorizationAttemptId,
  }) => _methodChannel.invokeMethod<void>('cancelInteractiveAuthorization', {
    'authorizationAttemptId': ?authorizationAttemptId,
  });

  Future<AndroidDocument?> openDocument({
    List<String> mimeTypes = const ['text/calendar'],
    int maximumBytes = 16 * 1024 * 1024,
  }) async {
    final value = await _methodChannel.invokeMethod<Object?>('openDocument', {
      'mimeTypes': mimeTypes,
      'maximumBytes': maximumBytes,
    });
    return value == null ? null : AndroidDocument.fromMap(_stringMap(value));
  }

  Future<List<AndroidAttachmentDocument>> openAttachmentDocuments({
    required bool multiple,
    required int maximumBytes,
  }) async {
    final values = await _methodChannel.invokeListMethod<Object?>(
      'openDocument',
      {
        'mimeTypes': ['*/*'],
        'maximumBytes': maximumBytes,
        'attachmentSelection': true,
        'multiple': multiple,
      },
    );
    return [
      for (final value in values ?? const [])
        AndroidAttachmentDocument.fromMap(_stringMap(value)),
    ];
  }

  /// Reads a URI BusyMax received through ACTION_VIEW or ACTION_SEND.
  ///
  /// The native side deliberately accepts only content URIs and enforces the
  /// same bound as the document picker; callers never treat the URI as a path.
  Future<AndroidDocument> readDocumentUri(
    Uri uri, {
    int maximumBytes = 16 * 1024 * 1024,
  }) async => AndroidDocument.fromMap(
    _stringMap(
      await _methodChannel.invokeMethod<Object?>('readDocumentUri', {
        'uri': uri.toString(),
        'maximumBytes': maximumBytes,
      }),
    ),
  );

  Future<void> publishSyncActivity(List<List<String?>> scopes) =>
      _methodChannel.invokeMethod<void>('publishSyncActivity', scopes);

  Future<List<Object?>> externalSyncActivity() async =>
      await _methodChannel.invokeListMethod<Object?>('externalSyncActivity') ??
      const [];

  Future<void> notifyDataChanged() =>
      _methodChannel.invokeMethod<void>('notifyDataChanged');

  Future<String?> createDocument({
    required String suggestedName,
    required String mimeType,
    required Uint8List bytes,
  }) => _methodChannel.invokeMethod<String>('createDocument', {
    'suggestedName': suggestedName,
    'mimeType': mimeType,
    'bytes': bytes,
  });

  Future<String?> exportDocumentTree({
    required String folderName,
    required List<AndroidExportResource> resources,
  }) => _methodChannel.invokeMethod<String>('exportDocumentTree', {
    'folderName': folderName,
    'resources': [for (final resource in resources) resource.toMap()],
  });

  Future<bool> launchExternalUri(Uri uri) async =>
      await _methodChannel.invokeMethod<bool>('launchExternalUri', {
        'uri': uri.toString(),
      }) ??
      false;

  /// Null means route/DNS information was unavailable; callers retain recovery.
  Future<bool?> requiresLocalNetworkAccess(String host) => _methodChannel
      .invokeMethod<bool>('requiresLocalNetworkAccess', {'host': host});

  Future<bool> hasLocalNetworkAccess() async =>
      await _methodChannel.invokeMethod<bool>('hasLocalNetworkAccess') ?? true;

  Future<bool> requestLocalNetworkAccess() async =>
      await _methodChannel.invokeMethod<bool>('requestLocalNetworkAccess') ??
      false;

  Future<void> openAppSettings() =>
      _methodChannel.invokeMethod<void>('openAppSettings');

  Future<void> openNotificationSettings() =>
      _methodChannel.invokeMethod<void>('openNotificationSettings');

  Future<Map<String, Object?>> notificationCapabilities() async => _stringMap(
    await _methodChannel.invokeMethod<Object?>('notificationCapabilities'),
  );

  Future<void> prepareNotificationChannels({
    required String reminders,
    required String summaries,
    required String status,
  }) => _methodChannel.invokeMethod<void>('prepareNotificationChannels', {
    'reminders': reminders,
    'summaries': summaries,
    'status': status,
  });

  Future<String> acquireAccountGate(
    String accountId, {
    Duration timeout = const Duration(seconds: 30),
    bool shared = false,
  }) async => (await _methodChannel.invokeMethod<String>('acquireAccountGate', {
    'accountId': accountId,
    'timeoutMillis': timeout.inMilliseconds,
    'shared': shared,
  }))!;

  Future<void> releaseAccountGate(String leaseId) => _methodChannel
      .invokeMethod<void>('releaseAccountGate', {'leaseId': leaseId});

  /// Releases every gate acquired by this Flutter engine.
  ///
  /// WorkManager calls this before tearing down a stopped background engine;
  /// the native plugin also performs the same cleanup when detached.
  Future<void> releaseOwnedAccountGates() =>
      _methodChannel.invokeMethod<void>('releaseOwnedAccountGates');

  Future<AndroidActivation?> takeInitialActivation() async {
    final value = await _methodChannel.invokeMethod<Object?>(
      'takeInitialActivation',
    );
    return value == null ? null : AndroidActivation.fromMap(_stringMap(value));
  }
}

final class AndroidAuthorizationToken {
  const AndroidAuthorizationToken({
    required this.accessToken,
    required this.scopes,
    required this.nativeAccountId,
    this.username,
    this.authority,
    this.expiresAtUtc,
  });

  factory AndroidAuthorizationToken.fromMap(Map<String, Object?> map) {
    final token = map['accessToken']?.toString() ?? '';
    final nativeAccountId = map['nativeAccountId']?.toString() ?? '';
    if (token.isEmpty || nativeAccountId.isEmpty) {
      throw const FormatException(
        'Android authorization result is incomplete.',
      );
    }
    return AndroidAuthorizationToken(
      accessToken: token,
      scopes: [
        for (final scope in map['scopes'] as List? ?? const []) '$scope',
      ],
      nativeAccountId: nativeAccountId,
      username: map['username']?.toString(),
      authority: map['authority']?.toString(),
      expiresAtUtc: switch (map['expiresAtEpochMillis']) {
        final int value => DateTime.fromMillisecondsSinceEpoch(
          value,
          isUtc: true,
        ),
        _ => null,
      },
    );
  }

  final String accessToken;
  final List<String> scopes;
  final String nativeAccountId;
  final String? username;
  final String? authority;
  final DateTime? expiresAtUtc;
}

final class AndroidDocument {
  const AndroidDocument({
    required this.uri,
    required this.bytes,
    this.name,
    this.mimeType,
  });

  factory AndroidDocument.fromMap(Map<String, Object?> map) => AndroidDocument(
    uri: Uri.parse(map['uri']! as String),
    bytes: map['bytes']! as Uint8List,
    name: map['name']?.toString(),
    mimeType: map['mimeType']?.toString(),
  );

  final Uri uri;
  final Uint8List bytes;
  final String? name;
  final String? mimeType;
}

final class AndroidAttachmentDocument {
  const AndroidAttachmentDocument({this.name, this.mimeType, this.bytes});

  factory AndroidAttachmentDocument.fromMap(Map<String, Object?> map) =>
      AndroidAttachmentDocument(
        name: map['name'] as String?,
        mimeType: map['mimeType'] as String?,
        bytes: map['bytes'] as Uint8List?,
      );

  final String? name;
  final String? mimeType;
  final Uint8List? bytes;
}

final class AndroidExportResource {
  const AndroidExportResource({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;

  Map<String, Object?> toMap() => {'name': name, 'bytes': bytes};
}

final class AndroidActivation {
  const AndroidActivation({
    required this.kind,
    this.uri,
    this.mimeType,
    this.action,
    this.payload,
  });

  factory AndroidActivation.fromMap(Map<String, Object?> map) =>
      AndroidActivation(
        kind: map['kind']?.toString() ?? 'unknown',
        uri: switch (map['uri']) {
          final String value when value.isNotEmpty => Uri.tryParse(value),
          _ => null,
        },
        mimeType: map['mimeType']?.toString(),
        action: map['action']?.toString(),
        payload: map['payload']?.toString(),
      );

  final String kind;
  final Uri? uri;
  final String? mimeType;
  final String? action;
  final String? payload;
}

final class AndroidPlatformEvent {
  const AndroidPlatformEvent(this.type, this.data);

  factory AndroidPlatformEvent.fromMap(Map<String, Object?> map) =>
      AndroidPlatformEvent(
        map['type']?.toString() ?? map['kind']?.toString() ?? 'unknown',
        map,
      );

  final String type;
  final Map<String, Object?> data;
}

Map<String, Object?> _stringMap(Object? value) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) return value.cast<String, Object?>();
  throw const FormatException('Android platform response is not a map.');
}

final class AndroidRegistrationIdentity {
  const AndroidRegistrationIdentity({
    required this.packageName,
    required this.signatureHash,
    required this.redirectUri,
    this.retiringClientId,
  });
  factory AndroidRegistrationIdentity.fromMap(Map<String, Object?> map) =>
      AndroidRegistrationIdentity(
        packageName: map['packageName']! as String,
        signatureHash: map['signatureHash']! as String,
        redirectUri: map['redirectUri']! as String,
        retiringClientId: map['retiringClientId'] as String?,
      );
  final String? retiringClientId;
  final String packageName;
  final String signatureHash;
  final String redirectUri;
}

final class AndroidNativeBinding {
  const AndroidNativeBinding({
    required this.nativeAccountId,
    this.username,
    this.authority,
    this.clientId,
    this.authorityTenant,
    this.originalRegistration = false,
  });
  factory AndroidNativeBinding.fromMap(Map<String, Object?> map) =>
      AndroidNativeBinding(
        nativeAccountId: map['nativeAccountId']! as String,
        username: map['username'] as String?,
        authority: map['authority'] as String?,
        clientId: map['clientId'] as String?,
        authorityTenant: map['authorityTenant'] as String?,
        originalRegistration: map['originalRegistration'] == true,
      );
  final bool originalRegistration;
  final String nativeAccountId;
  final String? username;
  final String? authority;
  final String? clientId;
  final String? authorityTenant;
}
