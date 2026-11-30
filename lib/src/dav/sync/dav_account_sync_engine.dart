import '../../features/sync/domain_sync_schedule.dart';

import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../calendar_providers/calendar_mutation.dart';
import '../../features/sync/scoped_pending_replay.dart';
import '../../features/sync/sync_request.dart';
import '../../core/secrets/secret_store.dart';
import '../../db/app_database.dart';
import '../../features/sync/account_sync_operations.dart';
import '../../features/accounts/domain/account_connection_state.dart';
import '../../providers/busy_provider.dart';
import '../dav_errors.dart';
import '../dav_provider_profile.dart';
import '../discovery/dav_discovery_repository.dart';
import '../discovery/dav_discovery_models.dart';
import '../discovery/dav_discovery_service.dart';
import '../http/dav_http_transport.dart';
import '../mutation/dav_conditional_mutation_service.dart';
import '../mutation/dav_pending_operations.dart';
import '../mutation/dav_pending_operation_selection.dart';
import '../mutation/dav_collection_administration.dart';
import '../storage/dav_object_repository.dart';
import '../storage/dav_collection_capabilities.dart';
import '../nextcloud/nextcloud_scheduling_policy.dart';
import 'dav_collection_remote_client.dart';
import 'dav_sync_engine.dart';

final class DavAccountSyncPolicy {
  const DavAccountSyncPolicy({
    this.discoveryMaxAge = const Duration(hours: 24),
    this.inventoryMaxAge = const Duration(hours: 1),
    this.maximumConcurrentCollections = 2,
  }) : assert(maximumConcurrentCollections > 0);

  final Duration discoveryMaxAge;
  final Duration inventoryMaxAge;
  final int maximumConcurrentCollections;
}

final class DavAccountSyncResult {
  const DavAccountSyncResult({
    required this.discoveryRefreshed,
    required this.collectionsSynchronized,
    required this.pendingOperationsApplied,
    required this.conflictsCreated,
    required this.followUpCollectionsSynchronized,
    required this.affectedObjectIds,
    this.collectionCreationFailures = const {},
    this.disposition = SyncDisposition.completed,
    this.affectedCollectionIds = const {},
  });

  /// Nonblocking administration failures keyed by their durable operation ID.
  /// These never masquerade as failed calendar/task synchronization.
  final Map<String, DavException> collectionCreationFailures;
  final bool discoveryRefreshed;
  final int collectionsSynchronized;
  final SyncDisposition disposition;
  final Set<String> affectedCollectionIds;
  final int pendingOperationsApplied;
  final int conflictsCreated;
  final int followUpCollectionsSynchronized;
  final Set<String> affectedObjectIds;
}

final class DavAccountSyncException implements Exception {
  DavAccountSyncException(Iterable<DavException> failures)
    : failures = List.unmodifiable(failures);

  final List<DavException> failures;

  @override
  String toString() =>
      'DavAccountSyncException(codes: '
      '${failures.map((failure) => failure.code).join(',')})';
}

/// Coordinates discovery, synchronization, pending writes, and notification
/// rebuilds for one DAV account.
final class DavAccountSyncEngine {
  DavAccountSyncEngine({
    required AppDatabase database,
    required SecretStore secretStore,
    required http.Client httpClient,
    required String accountId,
    CrossEngineAccountGate creationGate = const InProcessAccountGate(),
    DavAccountSyncPolicy policy = const DavAccountSyncPolicy(),
    DavTransportLimits transportLimits = const DavTransportLimits(),
    DavSyncLimits syncLimits = const DavSyncLimits(),
    Future<void> Function(String accountId, Set<String> affectedObjectIds)?
    rebuildNotifications,
    Future<void> Function(String accountId, DavException error)?
    reportPendingMutationFailure,
    DateTime Function()? nowUtc,
    String Function()? correlationIdFactory,
  }) : _database = database,
       _secretStore = secretStore,
       _httpClient = httpClient,
       _accountId = accountId,
       _creationGate = creationGate,
       _policy = policy,
       _transportLimits = transportLimits,
       _syncLimits = syncLimits,
       _rebuildNotifications = rebuildNotifications,
       _reportPendingMutationFailure = reportPendingMutationFailure,
       _nowUtc = nowUtc ?? (() => DateTime.now().toUtc()),
       _correlationIdFactory = correlationIdFactory ?? const Uuid().v4;

  final AppDatabase _database;
  final SecretStore _secretStore;
  final http.Client _httpClient;
  final String _accountId;
  final CrossEngineAccountGate _creationGate;
  final DavAccountSyncPolicy _policy;
  final DavTransportLimits _transportLimits;
  final DavSyncLimits _syncLimits;
  final Future<void> Function(String, Set<String>)? _rebuildNotifications;
  final Future<void> Function(String, DavException)?
  _reportPendingMutationFailure;
  final DateTime Function() _nowUtc;
  final String Function() _correlationIdFactory;

  final _requests =
      <
        (
          bool,
          bool,
          String?,
          SyncScopeKind?,
          SyncDomain?,
          DavCancellationToken?,
        ),
        Future<DavAccountSyncResult>
      >{};
  Future<void> _tail = Future.value();

  Future<DavAccountSyncResult> synchronize({
    bool full = false,
    String? collectionId,
    SyncScopeKind? projection,
    SyncDomain? domain,
    bool dispatchOnly = false,
    DavCancellationToken? cancellationToken,
    CollectionActivity? trackCollection,
  }) {
    final key = (
      full,
      dispatchOnly,
      collectionId,
      projection,
      domain,
      cancellationToken,
    );
    return _requests.putIfAbsent(key, () {
      final operation = _tail
          .then(
            (_) => _synchronize(
              full: full,
              collectionId: collectionId,
              projection: projection,
              domain: domain,
              dispatchOnly: dispatchOnly,
              cancellationToken: cancellationToken ?? DavCancellationToken(),
              trackCollection: trackCollection,
            ),
          )
          .whenComplete(() {
            _requests.remove(key);
          });
      _tail = operation.then<void>(
        (_) {},
        onError: (Object _, StackTrace _) {},
      );
      return operation;
    });
  }

  Future<DavAccountSyncResult> _synchronize({
    required bool full,
    required String? collectionId,
    required SyncScopeKind? projection,
    required SyncDomain? domain,
    required bool dispatchOnly,
    required DavCancellationToken cancellationToken,
    required CollectionActivity? trackCollection,
  }) async {
    final account = await (_database.select(
      _database.accounts,
    )..where((row) => row.id.equals(_accountId))).getSingleOrNull();
    if (account == null) {
      throw const DavException(
        kind: DavErrorKind.notFound,
        code: 'DavAccountRemoved',
        safeMessage: 'The DAV account is no longer available.',
      );
    }
    if (domain == SyncDomain.calendar && !account.calendarsEnabled ||
        domain == SyncDomain.tasks && !account.tasksEnabled) {
      return const DavAccountSyncResult(
        discoveryRefreshed: false,
        collectionsSynchronized: 0,
        pendingOperationsApplied: 0,
        conflictsCreated: 0,
        followUpCollectionsSynchronized: 0,
        affectedObjectIds: {},
        disposition: SyncDisposition.disabled,
      );
    }
    final provider = BusyProviderCodec.requireStorageValue(account.provider);
    if (!provider.isDav) {
      throw const DavException(
        kind: DavErrorKind.protocol,
        code: 'DavUnsupportedAccountProvider',
        safeMessage: 'This account does not use the DAV transport.',
      );
    }
    final certificateState = await (_database.select(
      _database.davAccountServices,
    )..where((r) => r.accountId.equals(_accountId))).getSingleOrNull();
    final certificateCode = certificateState?.lastDiscoveryErrorCode;
    if (provider == BusyProvider.nextcloud &&
        certificateCode?.startsWith('NextcloudCertificate') == true) {
      throw DavException(
        kind: DavErrorKind.tls,
        code: certificateCode!,
        safeMessage: 'Review the Nextcloud server certificate.',
      );
    }
    late final _DavCredentialContext loaded;
    try {
      loaded = await _loadCredential(account, provider);
    } on SecretStoreException catch (error) {
      final mapped = _mapSecretStoreFailure(error);
      await _setConnectionState(
        _requiresReconnect(mapped)
            ? AccountConnectionState.reauthenticationRequired
            : AccountConnectionState.temporarilyUnavailable,
      );
      throw mapped;
    }
    final profile = davProviderProfile(
      provider,
      nextcloudServer: provider == BusyProvider.nextcloud
          ? loaded.authority
          : null,
      caldavServer: provider == BusyProvider.caldav ? loaded.authority : null,
    );
    final transport = DavHttpTransport(
      client: _httpClient,
      profile: profile,
      accountAuthority: loaded.authority,
      limits: _transportLimits,
    );
    final savedService = await (_database.select(
      _database.davAccountServices,
    )..where((r) => r.accountId.equals(_accountId))).getSingleOrNull();
    if (savedService != null) {
      Object? metadata;
      try {
        metadata = jsonDecode(savedService.capabilitiesJson);
      } on FormatException {
        // Corrupt cached discovery data must trigger rediscovery, never grant
        // privileges or prevent recovering an otherwise usable account.
      }
      if (metadata is Map && metadata['serverFeatures'] is List) {
        transport.setServerFeatures(
          (metadata['serverFeatures'] as List).whereType<String>(),
        );
      }
    }
    final objectRepository = DavObjectRepository(database: _database);
    final discoveryRepository = DavDiscoveryRepository(database: _database);
    var discoveryRefreshed = false;
    var notificationProjectionsChanged = false;
    final affected = <String>{};
    final affectedCollections = <String>{};
    final failures = <DavException>[];

    try {
      cancellationToken.throwIfCancelled();
      // Permissions and delegated scheduling identities can change while
      // edits are offline. Refresh the complete inventory before replay; a
      // failed discovery keeps every queued operation and cached source.
      final accountWide = collectionId == null && domain == null;
      final scopedOperations = accountWide
          ? null
          : await scopedReplayIds(
              _database,
              _accountId,
              (op) =>
                  isDavPendingOperation(op) &&
                  (collectionId != null
                      ? op.davCollectionId == collectionId ||
                            op.destinationCollectionId == collectionId
                      : op.entityType ==
                            (domain == SyncDomain.calendar ? 'event' : 'task')),
              followsSelectedCopy: (op) =>
                  isDavPendingOperation(op) &&
                  pendingReplayPayload(
                        op,
                      )[calendarEventCopyConfirmationRequiredKey] ==
                      true,
            );
      final pendingCreations =
          !dispatchOnly && accountWide && provider == BusyProvider.caldav
          ? await (_database.select(_database.davCollectionCreations)..where(
                  (r) =>
                      r.accountId.equals(_accountId) &
                      r.state.isIn(const ['prepared', 'dispatched']),
                ))
                .get()
          : <DavCollectionCreation>[];
      final pendingDav =
          scopedOperations?.isNotEmpty ??
          ((provider == BusyProvider.nextcloud ||
                  provider == BusyProvider.caldav) &&
              (await (_database.select(_database.pendingOps)
                        ..where(
                          (r) =>
                              r.accountId.equals(_accountId) &
                              r.operationType.like('dav.%') &
                              r.state.isIn(const [
                                'pending',
                                'retry',
                                'in_progress',
                                'permission_blocked',
                              ]),
                        )
                        ..limit(1))
                      .get())
                  .isNotEmpty);
      if (full ||
          pendingDav ||
          pendingCreations.isNotEmpty ||
          !dispatchOnly && await _discoveryIsDue()) {
        discoveryRefreshed = true;
        final discovery =
            await DavDiscoveryService(
              transport: transport,
              profile: profile,
              accountAuthority: loaded.authority,
              accountId: _accountId,
              credential: loaded.basic,
              nowUtc: _nowUtc,
              collectionMethodCache: await discoveryRepository
                  .collectionMethodCache(_accountId),
            ).discover(
              correlationId: _correlationIdFactory(),
              cancellationToken: cancellationToken,
            );
        notificationProjectionsChanged = await discoveryRepository
            .commitSuccessfulInventory(discovery);
      }

      var recoveredCreation = false;
      final creationFailures = <String, DavException>{};
      for (final operation in pendingCreations) {
        if (DavCollectionAdministration.creationIsActive(
          _accountId,
          operation.id,
        )) {
          continue;
        }
        try {
          await DavCollectionAdministration(
            database: _database,
            creationGate: _creationGate,
            secrets: _secretStore,
            client: _httpClient,
            accountId: _accountId,
            refresh: () async {},
            requireNetwork: () async {
              cancellationToken.throwIfCancelled();
            },
          ).resumeCreation(operation.id, cancellation: cancellationToken);
          recoveredCreation = true;
        } on DavException catch (error) {
          // A denied/unsupported creation is scoped to this operation, not
          // to readable collections. Authentication, TLS and cancellation are
          // account/network boundaries and must still abort authoritatively.
          if (error.kind == DavErrorKind.authentication ||
              error.kind == DavErrorKind.tls ||
              error.kind == DavErrorKind.cancelled) {
            rethrow;
          }
          creationFailures[operation.id] = error;
        }
      }
      if (recoveredCreation) {
        final discovery =
            await DavDiscoveryService(
              transport: transport,
              profile: profile,
              accountAuthority: loaded.authority,
              accountId: _accountId,
              credential: loaded.basic,
              nowUtc: _nowUtc,
              collectionMethodCache: await discoveryRepository
                  .collectionMethodCache(_accountId),
            ).discover(
              correlationId: _correlationIdFactory(),
              cancellationToken: cancellationToken,
            );
        notificationProjectionsChanged =
            await discoveryRepository.commitSuccessfulInventory(discovery) ||
            notificationProjectionsChanged;
        discoveryRefreshed = true;
      }

      final eligible = dispatchOnly
          ? <DavCollection>[]
          : await _selectedCollections(domain: domain);
      final target = eligible
          .where((row) => row.id == collectionId)
          .firstOrNull;
      final targetEvents =
          account.calendarsEnabled &&
          target?.eventProjectionEnabled == true &&
          target?.eventsSelected == true;
      final targetTasks =
          account.tasksEnabled &&
          target?.taskProjectionEnabled == true &&
          target?.tasksSelected == true;
      final targetJournals =
          account.journalsEnabled &&
          target?.journalProjectionEnabled == true &&
          target?.journalsSelected == true;
      final enabled = switch (projection) {
        SyncScopeKind.calendarSource => targetEvents,
        SyncScopeKind.taskList => targetTasks,
        _ => targetEvents || targetTasks || targetJournals,
      };
      if (collectionId != null && (target == null || !enabled)) {
        final available = (await _availableCollections()).any(
          (row) => row.id == collectionId,
        );
        return DavAccountSyncResult(
          discoveryRefreshed: discoveryRefreshed,
          collectionsSynchronized: 0,
          pendingOperationsApplied: 0,
          conflictsCreated: 0,
          followUpCollectionsSynchronized: 0,
          affectedObjectIds: const {},
          disposition: available
              ? SyncDisposition.disabled
              : SyncDisposition.missing,
        );
      }
      final collections = collectionId == null
          ? eligible
          : [
              target!,
              if (targetEvents)
                ...eligible.where(
                  (row) =>
                      row.id != collectionId &&
                      _isSchedulingInbox(account.provider, row),
                ),
            ];
      affectedCollections.addAll(collections.map((row) => row.id));
      final initialResults = await _synchronizeCollections(
        collections,
        provider: provider,
        profile: profile,
        authority: loaded.authority,
        credential: loaded.basic,
        transport: transport,
        objectRepository: objectRepository,
        forceRebaseline: full,
        trackCollection: trackCollection,
        cancellationToken: cancellationToken,
      );
      for (final result in initialResults.results) {
        affected.addAll(result.affectedObjectIds);
      }
      failures.addAll(initialResults.failures);

      final hasBlockingFailure = failures.any(_blocksAccountReplay);
      DavReplaySummary replay = const DavReplaySummary(
        appliedCount: 0,
        conflictCount: 0,
        retryCount: 0,
        mutatedCollectionIds: {},
        affectedObjectIds: {},
        paused: false,
      );
      if (!hasBlockingFailure) {
        final replayer = DavPendingOperationsReplayer(
          database: _database,
          accountId: _accountId,
          objectRepository: objectRepository,
          nowUtc: _nowUtc,
          idFactory: _correlationIdFactory,
          onPermanentFailure: (operation, error) async {
            await _reportPendingMutationFailure?.call(_accountId, error);
          },
          serviceFactory: ({required account, required collection}) async {
            final policy = await NextcloudSchedulingPolicy.loadForProvider(
              _database,
              collection,
              provider,
            );
            final implicitScheduling =
                provider == BusyProvider.nextcloud ||
                (provider == BusyProvider.caldav &&
                    transport.supportsImplicitScheduling);
            return DavConditionalMutationService(
              implicitScheduling: implicitScheduling,
              schedulingValidator: policy?.validateChange,
              remoteClient: DavMutationHttpClient(
                useScheduleTags: implicitScheduling,
                transport: transport,
                accountId: _accountId,
                collectionId: collection.id,
                credential: loaded.basic,
              ),
              nowUtc: _nowUtc,
            );
          },
        );
        if ((provider == BusyProvider.caldav ||
                provider == BusyProvider.nextcloud) &&
            discoveryRefreshed) {
          await replayer.revalidatePermissionsAfterDiscovery(
            blockedCollectionIds: initialResults.failedCollectionIds,
            operationIds: scopedOperations,
          );
        }
        replay = await replayer.replayDueOperations(
          blockedCollectionIds: initialResults.failedCollectionIds,
          operationIds: scopedOperations,
        );
        affected.addAll(replay.affectedObjectIds);
      }

      affectedCollections.addAll(replay.mutatedCollectionIds);
      var followUpCount = 0;
      if (!replay.paused && replay.mutatedCollectionIds.isNotEmpty) {
        final currentById = {
          for (final collection in await _availableCollections())
            collection.id: collection,
        };
        final followUp = <DavCollection>[
          for (final id in replay.mutatedCollectionIds)
            if (currentById[id] != null) currentById[id]!,
        ];
        final followUpResults = await _synchronizeCollections(
          followUp,
          provider: provider,
          profile: profile,
          authority: loaded.authority,
          credential: loaded.basic,
          transport: transport,
          objectRepository: objectRepository,
          forceRebaseline: false,
          trackCollection: trackCollection,
          cancellationToken: cancellationToken,
        );
        followUpCount = followUpResults.results.length;
        for (final result in followUpResults.results) {
          affected.addAll(result.affectedObjectIds);
        }
        failures.addAll(followUpResults.failures);
      }

      if (replay.paused && provider == BusyProvider.nextcloud) {
        final certificateState = await (_database.select(
          _database.davAccountServices,
        )..where((r) => r.accountId.equals(_accountId))).getSingleOrNull();
        final code = certificateState?.lastDiscoveryErrorCode;
        if (code?.startsWith('NextcloudCertificate') == true) {
          failures.add(
            DavException(
              kind: DavErrorKind.tls,
              code: code!,
              safeMessage: 'Review the Nextcloud server certificate.',
            ),
          );
        }
      }
      if (replay.paused && provider == BusyProvider.caldav) {
        final current = await (_database.select(
          _database.accounts,
        )..where((r) => r.id.equals(_accountId))).getSingleOrNull();
        final state = AccountConnectionStateCodec.parse(
          current?.authState ?? 'signed_out',
        );
        if (state == AccountConnectionState.permissionChanged ||
            state == AccountConnectionState.reauthenticationRequired) {
          final denied = state == AccountConnectionState.permissionChanged;
          failures.add(
            DavException(
              kind: denied
                  ? DavErrorKind.authorization
                  : DavErrorKind.authentication,
              code: denied ? 'DavPermissionDenied' : 'DavAuthRejected',
              statusCode: denied ? 403 : 401,
              safeMessage: 'Queued CalDAV changes require account authorization before they can synchronize.',
            ),
          );
        }
      }
      if (failures.isNotEmpty) {
        if (affected.isNotEmpty || notificationProjectionsChanged) {
          await rebuildDavAffectedAccountNotifications(
            database: _database,
            accountId: _accountId,
            affectedObjectIds: affected,
            rebuild: _rebuildNotifications,
          );
        }
        final accountFailure = failures.where(_blocksAccountReplay).firstOrNull;
        if (accountFailure != null) {
          await _recordFailureState(accountFailure, discoveryRepository);
        } else {
          await _setConnectionState(
            failures.any(
                  (e) =>
                      e.category == DavErrorCategory.davPermissionDenied ||
                      e.category == DavErrorCategory.davReadOnly,
                )
                ? AccountConnectionState.permissionChanged
                : AccountConnectionState.temporarilyUnavailable,
          );
        }
        throw DavAccountSyncException(failures);
      }
      final hasPendingWrites = scopedOperations == null
          ? (await (_database.select(_database.pendingOps)
                      ..where(
                        (row) =>
                            row.accountId.equals(_accountId) &
                            row.operationType.like('dav.%'),
                      )
                      ..limit(1))
                    .get())
                .isNotEmpty
          : await hasScopedPendingReplay(_database, scopedOperations);
      final deferred =
          replay.paused ||
          replay.retryCount != 0 ||
          replay.conflictCount != 0 ||
          hasPendingWrites;
      if (!replay.paused && !dispatchOnly && accountWide) {
        await _finishAccountPass(recordFull: full && !deferred);
      }
      if (affected.isNotEmpty || notificationProjectionsChanged) {
        await rebuildDavAffectedAccountNotifications(
          database: _database,
          accountId: _accountId,
          affectedObjectIds: affected,
          rebuild: _rebuildNotifications,
        );
      }
      return DavAccountSyncResult(
        discoveryRefreshed: discoveryRefreshed,
        collectionsSynchronized: initialResults.results.length,
        pendingOperationsApplied: replay.appliedCount,
        conflictsCreated: replay.conflictCount,
        followUpCollectionsSynchronized: followUpCount,
        affectedObjectIds: Set.unmodifiable(affected),
        collectionCreationFailures: Map.unmodifiable(creationFailures),
        affectedCollectionIds: Set.unmodifiable(affectedCollections),
        disposition: dispatchOnly
            ? SyncDisposition.deferred
            : deferred
            ? (initialResults.results.isEmpty
                  ? SyncDisposition.deferred
                  : SyncDisposition.partial)
            : collections.isEmpty && (domain != null || !discoveryRefreshed)
            ? SyncDisposition.disabled
            : SyncDisposition.completed,
      );
    } on DavAccountSyncException {
      rethrow;
    } on DavException catch (error) {
      await _recordFailureState(error, discoveryRepository);
      rethrow;
    } on SecretStoreException catch (error) {
      final mapped = _mapSecretStoreFailure(error);
      await _setConnectionState(
        _requiresReconnect(mapped)
            ? AccountConnectionState.reauthenticationRequired
            : AccountConnectionState.temporarilyUnavailable,
      );
      throw mapped;
    }
  }

  Future<_DavCredentialContext> _loadCredential(
    Account account,
    BusyProvider provider,
  ) async {
    final secret = await _secretStore.readCredential(_accountId);
    if (provider == BusyProvider.appleICloud &&
        secret is AppleICloudSecretRecord) {
      if (secret.username != account.providerAccountId) {
        throw SecretStoreCredentialMismatchException(
          accountId: _accountId,
          expectedProvider: provider,
          actualProvider: secret.provider,
          actualKind: secret.kind,
        );
      }
      return _DavCredentialContext(
        authority: Uri.parse(account.authority),
        basic: DavBasicCredential(
          username: secret.username,
          password: secret.appSpecificPassword,
        ),
      );
    }
    if (provider == BusyProvider.caldav && secret is CalDavSecretRecord) {
      final authority = Uri.parse(account.authority);
      if (secret.serviceAuthority != authority ||
          secret.username != account.providerAccountId) {
        throw SecretStoreCredentialMismatchException(
          accountId: _accountId,
          expectedProvider: provider,
          actualProvider: secret.provider,
          actualKind: secret.kind,
        );
      }
      return _DavCredentialContext(
        authority: authority,
        basic: DavBasicCredential(
          username: secret.username,
          password: secret.password,
        ),
      );
    }
    if (provider == BusyProvider.nextcloud && secret is NextcloudSecretRecord) {
      final authority = Uri.parse(account.authority);
      if (secret.canonicalServer != authority ||
          secret.loginName != account.providerAccountId) {
        throw SecretStoreCredentialMismatchException(
          accountId: _accountId,
          expectedProvider: provider,
          actualProvider: secret.provider,
          actualKind: secret.kind,
        );
      }
      return _DavCredentialContext(
        authority: authority,
        basic: DavBasicCredential(
          username: secret.loginName,
          password: secret.appPassword,
        ),
      );
    }
    await _setConnectionState(AccountConnectionState.reauthenticationRequired);
    throw const DavException(
      kind: DavErrorKind.authentication,
      code: 'DavCredentialsRevoked',
      safeMessage: 'The DAV account credential is unavailable.',
    );
  }

  DavException _mapSecretStoreFailure(SecretStoreException error) {
    if (error.code == 'SecretStoreUnavailable') {
      return DavException(
        kind: DavErrorKind.network,
        code: 'DavCredentialStoreUnavailable',
        safeMessage: error.message,
      );
    }
    return const DavException(
      kind: DavErrorKind.authentication,
      code: 'DavCredentialsRevoked',
      safeMessage: 'The DAV account credential is unavailable or invalid.',
    );
  }

  Future<bool> _discoveryIsDue() async {
    final service = await (_database.select(
      _database.davAccountServices,
    )..where((row) => row.accountId.equals(_accountId))).getSingleOrNull();
    if (service == null ||
        service.capabilitiesSchemaVersion < davCapabilitiesSchemaVersion ||
        service.providerProfileVersion != davProviderProfileVersion ||
        service.lastDiscoveryErrorCode != null) {
      return true;
    }
    final validated = DateTime.tryParse(
      service.lastValidatedAtUtc ?? service.discoveredAtUtc,
    )?.toUtc();
    if (validated == null ||
        _nowUtc().toUtc().difference(validated) >= _policy.discoveryMaxAge) {
      return true;
    }
    final collections = await (_database.select(
      _database.davCollections,
    )..where((row) => row.accountId.equals(_accountId))).get();
    if (collections.isEmpty) return true;
    final oldestInventory = collections
        .map(
          (collection) =>
              DateTime.tryParse(collection.lastInventoryAtUtc ?? ''),
        )
        .whereType<DateTime>()
        .fold<DateTime?>(
          null,
          (oldest, value) =>
              oldest == null || value.isBefore(oldest) ? value : oldest,
        );
    return oldestInventory == null ||
        _nowUtc().toUtc().difference(oldestInventory.toUtc()) >=
            _policy.inventoryMaxAge;
  }

  Future<List<DavCollection>> _selectedCollections({SyncDomain? domain}) async {
    final account = await (_database.select(
      _database.accounts,
    )..where((r) => r.id.equals(_accountId))).getSingle();
    return (await _availableCollections())
        .where(
          (collection) =>
              (domain != SyncDomain.tasks &&
                  account.calendarsEnabled &&
                  ((collection.eventProjectionEnabled &&
                          collection.eventsSelected) ||
                      _isSchedulingInbox(account.provider, collection))) ||
              (domain != SyncDomain.calendar &&
                  account.tasksEnabled &&
                  collection.taskProjectionEnabled &&
                  collection.tasksSelected) ||
              (domain == null &&
                  account.journalsEnabled &&
                  collection.journalProjectionEnabled &&
                  collection.journalsSelected),
        )
        .toList();
  }

  bool _isSchedulingInbox(String provider, DavCollection collection) =>
      provider == 'nextcloud' &&
      collectionCapabilitiesFromStored(collection).canRead &&
      (jsonDecode(collection.resourceTypesJson) as List).contains(
        '{urn:ietf:params:xml:ns:caldav}schedule-inbox',
      );

  Future<List<DavCollection>> _availableCollections() =>
      (_database.select(_database.davCollections)..where(
            (row) =>
                row.accountId.equals(_accountId) &
                row.deleted.equals(false) &
                row.serverMissing.equals(false),
          ))
          .get();

  Future<_CollectionBatchResult> _synchronizeCollections(
    List<DavCollection> collections, {
    required BusyProvider provider,
    required DavProviderProfile profile,
    required Uri authority,
    required DavBasicCredential credential,
    required DavHttpTransport transport,
    required DavObjectRepository objectRepository,
    required bool forceRebaseline,
    required DavCancellationToken cancellationToken,
    required CollectionActivity? trackCollection,
  }) async {
    if (collections.isEmpty) return const _CollectionBatchResult();
    var nextIndex = 0;
    final results = <DavCollectionSyncResult>[];
    final failures = <DavException>[];
    final failedCollectionIds = <String>{};

    Future<void> worker() async {
      while (true) {
        cancellationToken.throwIfCancelled();
        if (nextIndex >= collections.length) return;
        final collection = collections[nextIndex];
        nextIndex += 1;
        try {
          Future<void> pull() async {
            final remote = DavCollectionHttpClient(
              transport: transport,
              profile: profile,
              accountAuthority: authority,
              accountId: _accountId,
              collectionId: collection.id,
              collectionUri: Uri.parse(collection.requestUri),
              credential: credential,
            );
            final result =
                await DavSyncEngine(
                  database: _database,
                  objectRepository: objectRepository,
                  remoteClient: remote,
                  accountId: _accountId,
                  collectionId: collection.id,
                  provider: provider,
                  limits: _syncLimits,
                  nowUtc: _nowUtc,
                ).synchronize(
                  correlationId: _correlationIdFactory(),
                  cancellationToken: cancellationToken,
                  forceRebaseline: forceRebaseline,
                );
            results.add(result);
          }

          if (trackCollection == null) {
            await pull();
          } else {
            await trackCollection(collection.id, pull);
          }
        } on DavException catch (error) {
          failures.add(error);
          failedCollectionIds.add(collection.id);
        }
      }
    }

    final workerCount =
        collections.length < _policy.maximumConcurrentCollections
        ? collections.length
        : _policy.maximumConcurrentCollections;
    await Future.wait([for (var i = 0; i < workerCount; i += 1) worker()]);
    return _CollectionBatchResult(
      results: results,
      failures: failures,
      failedCollectionIds: failedCollectionIds,
    );
  }

  Future<void> _recordFailureState(
    DavException error,
    DavDiscoveryRepository discoveryRepository,
  ) async {
    await discoveryRepository.recordDiscoveryFailure(_accountId, error.code);
    final state = switch (error.category) {
      DavErrorCategory.davAuthRejected ||
      DavErrorCategory.davCredentialsRevoked =>
        AccountConnectionState.reauthenticationRequired,
      DavErrorCategory.davPermissionDenied ||
      DavErrorCategory.davReadOnly => AccountConnectionState.permissionChanged,
      DavErrorCategory.davUnsupportedServer ||
      DavErrorCategory.davProtocolViolation ||
      DavErrorCategory.davUnsupportedComponent =>
        AccountConnectionState.unsupportedServerProfile,
      _ => AccountConnectionState.temporarilyUnavailable,
    };
    await _setConnectionState(state);
  }

  Future<void> _finishAccountPass({required bool recordFull}) async {
    final blocked =
        await (_database.select(_database.pendingOps)
              ..where(
                (r) =>
                    r.accountId.equals(_accountId) &
                    r.state.equals('permission_blocked'),
              )
              ..limit(1))
            .get();
    final now = _nowUtc().toUtc().toIso8601String();
    await (_database.update(
      _database.accounts,
    )..where((row) => row.id.equals(_accountId))).write(
      AccountsCompanion(
        authState: Value(
          blocked.isEmpty
              ? AccountConnectionState.connected.storageValue
              : AccountConnectionState.permissionChanged.storageValue,
        ),
        lastFullSyncAtUtc: recordFull ? Value(now) : const Value.absent(),
        updatedAtUtc: Value(now),
      ),
    );
  }

  Future<void> _setConnectionState(AccountConnectionState state) {
    return (_database.update(
      _database.accounts,
    )..where((row) => row.id.equals(_accountId))).write(
      AccountsCompanion(
        authState: Value(state.storageValue),
        updatedAtUtc: Value(_nowUtc().toUtc().toIso8601String()),
      ),
    );
  }
}

bool _requiresReconnect(DavException error) => switch (error.category) {
  DavErrorCategory.davAuthRejected ||
  DavErrorCategory.davCredentialsRevoked => true,
  _ => false,
};

final class _DavCredentialContext {
  const _DavCredentialContext({required this.authority, required this.basic});

  final Uri authority;
  final DavBasicCredential basic;
}

final class _CollectionBatchResult {
  const _CollectionBatchResult({
    this.results = const [],
    this.failures = const [],
    this.failedCollectionIds = const {},
  });

  final Set<String> failedCollectionIds;
  final List<DavCollectionSyncResult> results;
  final List<DavException> failures;
}

bool _blocksAccountReplay(DavException failure) =>
    _requiresReconnect(failure) ||
    failure.kind == DavErrorKind.tls ||
    failure.kind == DavErrorKind.cancelled;

/// A confirmed native MOVE can project a destination owned by another local
/// account. Rebuild its reminders as well as those of the account doing sync.
Future<void> rebuildDavAffectedAccountNotifications({
  required AppDatabase database,
  required String accountId,
  required Set<String> affectedObjectIds,
  required Future<void> Function(String, Set<String>)? rebuild,
}) async {
  if (rebuild == null) return;
  final accounts = <String>{accountId};
  if (affectedObjectIds.isNotEmpty) {
    final objects = await (database.select(
      database.davObjects,
    )..where((row) => row.id.isIn(affectedObjectIds))).get();
    accounts.addAll(objects.map((object) => object.accountId));
  }
  for (final id in accounts) {
    await rebuild(id, affectedObjectIds);
  }
}
