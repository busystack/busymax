import 'dart:convert';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../calendar_providers/calendar_colors.dart';
import '../../../calendar_providers/calendar_mutation.dart';
import '../../../calendar_providers/calendar_sync_dto.dart';
import '../../../dav/dav_errors.dart';
import '../../../dav/mutation/dav_collection_administration.dart';
import '../../../dav/nextcloud/nextcloud_collection_service.dart';
import '../../../dav/nextcloud/nextcloud_dav_context.dart';
import '../../../dav/xml/dav_xml.dart';
import '../../../db/app_database.dart';
import '../../../microsoft_calendar/microsoft_shared_calendar_address.dart';
import '../../accounts/domain/account_collection_creation_capabilities.dart';
import '../../maps/data/location_resolution_repository.dart';
import '../../notifications/notification_schedule_service.dart';
import 'calendar_identity.dart';
import 'calendar_json.dart';
import 'calendar_source.dart';

final class CalendarSourceStore {
  const CalendarSourceStore(
    this._database,
    this._now,
    this._nextcloudCollections,
    this._genericCollections,
    this._onNotificationScheduleChanged,
  );
  final AppDatabase _database;
  final NextcloudCollectionService Function(String accountId)?
  _nextcloudCollections;
  final DavCollectionAdministration Function(String accountId)?
  _genericCollections;
  final DateTime Function() _now;
  final Future<void> Function()? _onNotificationScheduleChanged;
  Stream<List<CalendarSourceEntity>> watchSourcesForAccounts(
    List<String> accountIds,
  ) {
    if (accountIds.isEmpty) {
      return Stream.value(const []);
    }
    final query = _database.select(_database.calendarSources).join([
      leftOuterJoin(
        _database.davCollections,
        _database.davCollections.id.equalsExp(
          _database.calendarSources.davCollectionId,
        ),
      ),
      leftOuterJoin(
        _database.davAccountServices,
        _database.davAccountServices.accountId.equalsExp(
          _database.calendarSources.accountId,
        ),
      ),
      innerJoin(
        _database.accounts,
        _database.accounts.id.equalsExp(_database.calendarSources.accountId),
      ),
      leftOuterJoin(
        _database.pendingOps,
        _database.pendingOps.calendarSourceId.equalsExp(
              _database.calendarSources.id,
            ) &
            _database.pendingOps.operationType.equals('calendar.create'),
      ),
    ]);
    query.where(
      _database.calendarSources.accountId.isIn(accountIds) &
          _database.calendarSources.isDeleted.equals(false),
    );
    query.orderBy([
      OrderingTerm.asc(_database.calendarSources.accountId),
      OrderingTerm.asc(_database.calendarSources.summary),
    ]);
    return query.watch().map(
      (rows) => [
        for (final result in rows)
          CalendarSourceEntity.fromRow(
            result.readTable(_database.calendarSources),
            davCollection: result.readTableOrNull(_database.davCollections),
            davService: result.readTableOrNull(_database.davAccountServices),
            authenticatedAccountEmail: result
                .readTable(_database.accounts)
                .email,
            pendingCreate: result.readTableOrNull(_database.pendingOps) != null,
          ),
      ],
    );
  }

  Future<List<CalendarSourceEntity>> listVisibleSources(
    List<String> accountIds,
  ) async {
    if (accountIds.isEmpty) {
      return const [];
    }
    final query = _database.select(_database.calendarSources).join([
      leftOuterJoin(
        _database.davCollections,
        _database.davCollections.id.equalsExp(
          _database.calendarSources.davCollectionId,
        ),
      ),
      leftOuterJoin(
        _database.davAccountServices,
        _database.davAccountServices.accountId.equalsExp(
          _database.calendarSources.accountId,
        ),
      ),
      innerJoin(
        _database.accounts,
        _database.accounts.id.equalsExp(_database.calendarSources.accountId),
      ),
      leftOuterJoin(
        _database.pendingOps,
        _database.pendingOps.calendarSourceId.equalsExp(
              _database.calendarSources.id,
            ) &
            _database.pendingOps.operationType.equals('calendar.create') &
            _database.pendingOps.state.equals('pending'),
      ),
    ]);
    query.where(
      _database.calendarSources.accountId.isIn(accountIds) &
          _database.calendarSources.selected.equals(true) &
          _database.calendarSources.hidden.equals(false) &
          _database.calendarSources.isDeleted.equals(false),
    );
    final rows = await query.get();
    return [
      for (final result in rows)
        CalendarSourceEntity.fromRow(
          result.readTable(_database.calendarSources),
          davCollection: result.readTableOrNull(_database.davCollections),
          davService: result.readTableOrNull(_database.davAccountServices),
          authenticatedAccountEmail: result.readTable(_database.accounts).email,
          pendingCreate: result.readTableOrNull(_database.pendingOps) != null,
        ),
    ];
  }

  Future<CalendarSourceEntity> _sourceEntity(CalendarSource source) async {
    final account = await (_database.select(
      _database.accounts,
    )..where((row) => row.id.equals(source.accountId))).getSingle();
    return CalendarSourceEntity.fromRow(
      source,
      davCollection: source.davCollectionId == null
          ? null
          : await (_database.select(_database.davCollections)
                  ..where((r) => r.id.equals(source.davCollectionId!)))
                .getSingleOrNull(),
      davService: await (_database.select(
        _database.davAccountServices,
      )..where((r) => r.accountId.equals(source.accountId))).getSingleOrNull(),
      authenticatedAccountEmail: account.email,
      pendingCreate: await pendingCalendarCreate(source.id) != null,
    );
  }

  NextcloudCollectionService _requiredNextcloudCollections(
    CalendarSource source,
  ) {
    if (_nextcloudCollections == null || source.davCollectionId == null) {
      throw UnsupportedError(
        'Nextcloud collection administration is unavailable.',
      );
    }
    return _nextcloudCollections(source.accountId);
  }

  Future<void> setSourceSelected(String sourceId, bool selected) async {
    await (_database.update(
      _database.calendarSources,
    )..where((row) => row.id.equals(sourceId))).write(
      CalendarSourcesCompanion(
        selected: Value(selected),
        updatedAtLocal: Value(_now().millisecondsSinceEpoch),
      ),
    );
  }

  Future<void> setSourceRemindersEnabled(String sourceId, bool enabled) async {
    final source = await (_database.select(
      _database.calendarSources,
    )..where((row) => row.id.equals(sourceId))).getSingle();
    await (_database.update(
      _database.calendarSources,
    )..where((row) => row.id.equals(sourceId))).write(
      CalendarSourcesCompanion(
        remindersEnabled: Value(enabled),
        updatedAtLocal: Value(_now().millisecondsSinceEpoch),
      ),
    );
    await NotificationScheduleService(
      database: _database,
      nowUtc: () => _now().toUtc(),
    ).rebuildUpcomingEventNotifications(source.accountId);
    await _onNotificationScheduleChanged?.call();
  }

  Future<void> setSourceProviderHidden(String sourceId, bool hidden) async {
    final source = await (_database.select(
      _database.calendarSources,
    )..where((row) => row.id.equals(sourceId))).getSingle();
    final entity = await _sourceEntity(source);
    _requireCalendarSourceCapability(
      source,
      operation: CalendarMutationOperation.changeProviderVisibility,
      allowed: entity.capabilities.canChangeProviderVisibility,
    );
    if (source.hidden == hidden) return;

    final now = _now();
    final nowUtc = now.toUtc().toIso8601String();
    final createOp = await pendingCalendarCreate(source.id);
    await _database.transaction(() async {
      await (_database.update(
        _database.calendarSources,
      )..where((row) => row.id.equals(sourceId))).write(
        CalendarSourcesCompanion(
          hidden: Value(hidden),
          updatedAtLocal: Value(now.millisecondsSinceEpoch),
        ),
      );
      await _enqueueOrMergeCalendarPatch(
        source,
        request: {
          'hidden': hidden,
          calendarMutationScopeKey: calendarMutationScopePersonal,
        },
        nowUtc: nowUtc,
        dependsOnOpId: createOp?.id,
      );
    });
  }

  Future<String> createLocalSource({
    required String accountId,
    required String summary,
  }) async {
    final title = summary.trim();

    if (title.isEmpty) {
      throw ArgumentError.value(summary, 'summary', 'Calendar title is empty.');
    }
    final account = await (_database.select(
      _database.accounts,
    )..where((row) => row.id.equals(accountId))).getSingle();
    final provider = BusyProviderCodec.requireStorageValue(account.provider);
    if (accountCollectionCreationModes(provider).calendarMode !=
        CalendarCollectionCreationMode.cloudPendingOperation) {
      throw CalendarMutationNotAllowed(
        operation: CalendarMutationOperation.createCalendar,
        sourceId: accountId,
      );
    }

    final uuid = const Uuid();
    final providerCalendarId = 'local:${uuid.v4()}';
    final id = CalendarIdentity.sourceId(
      accountId: accountId,
      provider: provider,
      providerCalendarId: providerCalendarId,
    );
    final operationId = uuid.v4();
    final now = _now();
    final nowUtc = now.toUtc().toIso8601String();
    await _database.transaction(() async {
      await _database
          .into(_database.calendarSources)
          .insert(
            CalendarSourcesCompanion.insert(
              id: id,
              accountId: accountId,
              provider: provider.storageValue,
              providerCalendarId: providerCalendarId,
              summary: title,
              rawJson: Value(
                jsonEncode({
                  'id': providerCalendarId,
                  'summary': title,
                  '_localCreated': true,
                }),
              ),
              createdAtLocal: now.millisecondsSinceEpoch,
              updatedAtLocal: now.millisecondsSinceEpoch,
            ),
          );
      await _database.pendingOpsDao.enqueue(
        PendingOpsCompanion.insert(
          id: operationId,
          accountId: accountId,
          provider: Value(provider.storageValue),
          entityType: 'calendar',
          operation: 'create',
          operationType: const Value('calendar.create'),
          calendarSourceId: Value(id),
          providerCalendarId: Value(providerCalendarId),
          localTempId: Value(providerCalendarId),
          requestJson: jsonEncode({'summary': title}),
          createdAtUtc: nowUtc,
          updatedAtUtc: nowUtc,
        ),
      );
    });
    return id;
  }

  Future<void> renameLocalSource(String sourceId, String summary) async {
    final source = await (_database.select(
      _database.calendarSources,
    )..where((row) => row.id.equals(sourceId))).getSingle();
    final entity = await _sourceEntity(source);
    _requireCalendarSourceCapability(
      source,
      operation: CalendarMutationOperation.renameCalendar,
      allowed: entity.capabilities.canRenameCalendar,
    );
    final title = summary.trim();
    if (entity.provider == BusyProvider.caldav) {
      final administration = _genericCollections?.call(source.accountId);
      if (administration == null || source.davCollectionId == null) {
        throw UnsupportedError(
          'CalDAV collection administration is unavailable.',
        );
      }
      final result = await administration.update(source.davCollectionId!, {
        const DavPropertyName(davNamespace, 'displayname'): title,
      });
      if (result == DavCollectionAdministrationOutcome.refreshPending ||
          result ==
              DavCollectionAdministrationOutcome.reconciledRefreshPending) {
        throw const DavRefreshPending();
      }
      return;
    }
    if (entity.provider == BusyProvider.nextcloud) {
      final result = await _requiredNextcloudCollections(source).update(
        source.davCollectionId!,
        {const DavPropertyName(davNamespace, 'displayname'): title},
      );
      if (result == NextcloudMutationOutcome.refreshPending) {
        throw const NextcloudRefreshPending();
      }
      return;
    }
    if (title.isEmpty) {
      throw ArgumentError.value(summary, 'summary', 'Calendar title is empty.');
    }
    final now = _now();
    final nowUtc = now.toUtc().toIso8601String();
    final createOp = await pendingCalendarCreate(source.id);
    await _database.transaction(() async {
      await (_database.update(
        _database.calendarSources,
      )..where((row) => row.id.equals(sourceId))).write(
        CalendarSourcesCompanion(
          summary: Value(title),
          updatedAtLocal: Value(now.millisecondsSinceEpoch),
        ),
      );
      var rewroteCreate = false;
      if (_isProvablyUnsentCalendarCreate(createOp)) {
        final createSnapshot = createOp!;
        final request = _calendarPendingRequest(createSnapshot)
          ..['summary'] = title;
        rewroteCreate =
            await (_database.update(_database.pendingOps)..where(
                  (row) =>
                      row.id.equals(createSnapshot.id) &
                      row.state.equals(createSnapshot.state) &
                      row.attemptCount.equals(createSnapshot.attemptCount) &
                      row.requestJson.equals(createSnapshot.requestJson) &
                      row.updatedAtUtc.equals(createSnapshot.updatedAtUtc),
                ))
                .write(
                  PendingOpsCompanion(
                    requestJson: Value(jsonEncode(request)),
                    updatedAtUtc: Value(nowUtc),
                  ),
                ) ==
            1;
      }
      if (!rewroteCreate) {
        await _enqueueOrMergeCalendarPatch(
          source,
          request: {
            'summary': title,
            calendarMutationScopeKey:
                entity.capabilities.renameMode == CalendarRenameMode.personal
                ? calendarMutationScopePersonal
                : calendarMutationScopeGlobal,
          },
          nowUtc: nowUtc,
          dependsOnOpId: createOp?.id,
        );
      }
    });
  }

  Future<void> setSourceColor(
    String sourceId,
    CalendarColorChoice choice,
  ) async {
    final source = await (_database.select(
      _database.calendarSources,
    )..where((row) => row.id.equals(sourceId))).getSingle();
    final entity = await _sourceEntity(source);
    _requireCalendarSourceCapability(
      source,
      operation: CalendarMutationOperation.changeCalendarColor,
      allowed: entity.capabilities.canChangeCalendarColor,
    );
    final supportedChoice = calendarColorChoices(entity.provider).any(
      (candidate) =>
          candidate.providerValue == choice.providerValue &&
          candidate.backgroundColor.toLowerCase() ==
              choice.backgroundColor.toLowerCase(),
    );
    if (entity.provider == BusyProvider.caldav && supportedChoice) {
      final administration = _genericCollections?.call(source.accountId);
      if (administration == null || source.davCollectionId == null) {
        throw UnsupportedError(
          'CalDAV collection administration is unavailable.',
        );
      }
      final result = await administration.update(source.davCollectionId!, {
        const DavPropertyName(appleIcalNamespace, 'calendar-color'):
            choice.backgroundColor,
      });
      if (result == DavCollectionAdministrationOutcome.refreshPending ||
          result ==
              DavCollectionAdministrationOutcome.reconciledRefreshPending) {
        throw const DavRefreshPending();
      }
      return;
    }
    if (entity.provider == BusyProvider.nextcloud && supportedChoice) {
      final result = await _requiredNextcloudCollections(source)
          .update(source.davCollectionId!, {
            const DavPropertyName(appleIcalNamespace, 'calendar-color'):
                choice.backgroundColor,
          });
      if (result == NextcloudMutationOutcome.refreshPending) {
        throw const NextcloudRefreshPending();
      }
      return;
    }
    if (!supportedChoice) {
      throw ArgumentError.value(
        choice.providerValue,
        'choice',
        'Unsupported calendar color.',
      );
    }

    final now = _now();
    final nowUtc = now.toUtc().toIso8601String();
    final createOp = await pendingCalendarCreate(source.id);
    final foregroundColor = calendarColorForegroundHex(choice.backgroundColor);
    final request = switch (entity.provider) {
      BusyProvider.google => <String, Object?>{
        'backgroundColor': choice.backgroundColor,
        'foregroundColor': foregroundColor,
        calendarMutationScopeKey: calendarMutationScopePersonal,
      },
      BusyProvider.microsoft => <String, Object?>{
        'colorId': choice.providerValue,
      },
      BusyProvider.appleICloud ||
      BusyProvider.nextcloud ||
      BusyProvider.caldav => throw StateError(
        'DAV calendar colors are not mutable.',
      ),
      BusyProvider.deviceCalendars || BusyProvider.webCal => throw StateError(
        'WebCal subscription colors use local subscription operations.',
      ),
    };
    await _database.transaction(() async {
      await (_database.update(
        _database.calendarSources,
      )..where((row) => row.id.equals(sourceId))).write(
        CalendarSourcesCompanion(
          backgroundColor: Value(choice.backgroundColor),
          foregroundColor: entity.provider == BusyProvider.google
              ? Value(foregroundColor)
              : const Value.absent(),
          colorId: Value(
            entity.provider == BusyProvider.microsoft
                ? choice.providerValue
                : null,
          ),
          updatedAtLocal: Value(now.millisecondsSinceEpoch),
        ),
      );
      await _enqueueOrMergeCalendarPatch(
        source,
        request: request,
        nowUtc: nowUtc,
        dependsOnOpId: createOp?.id,
      );
    });
  }

  Future<void> deleteLocalSource(String sourceId) async {
    final source = await (_database.select(
      _database.calendarSources,
    )..where((row) => row.id.equals(sourceId))).getSingle();
    final entity = await _sourceEntity(source);
    if (entity.provider == BusyProvider.caldav) {
      _requireCalendarSourceCapability(
        source,
        operation: CalendarMutationOperation.deleteCalendar,
        allowed: entity.capabilities.canDeleteCalendar,
      );
      final administration = _genericCollections?.call(source.accountId);
      if (administration == null || source.davCollectionId == null) {
        throw UnsupportedError(
          'CalDAV collection administration is unavailable.',
        );
      }
      final result = await administration.remove(source.davCollectionId!);
      if (result == DavCollectionAdministrationOutcome.refreshPending ||
          result ==
              DavCollectionAdministrationOutcome.reconciledRefreshPending) {
        throw const DavRefreshPending();
      }
      return;
    }
    if (entity.provider == BusyProvider.nextcloud) {
      final result = await _requiredNextcloudCollections(source)
          .remove(source.davCollectionId!);
      if (result == NextcloudMutationOutcome.refreshPending) {
        throw const NextcloudRefreshPending();
      }
      return;
    }
    final removalMode = entity.capabilities.removalMode;
    final openedMicrosoftOwner =
        entity.provider == BusyProvider.microsoft &&
        MicrosoftSharedPrimaryCalendarAddress.parse(
              source.providerCalendarId,
            ) !=
            null;
    final createOp = await pendingCalendarCreate(source.id);
    _requireCalendarSourceCapability(
      source,
      operation: removalMode == CalendarRemovalMode.removeFromList
          ? CalendarMutationOperation.removeCalendar
          : CalendarMutationOperation.deleteCalendar,
      allowed: createOp != null || entity.capabilities.canRemoveCalendar,
    );
    final now = _now();
    final nowUtc = now.toUtc().toIso8601String();
    await _database.transaction(() async {
      if (_isProvablyUnsentCalendarCreate(createOp)) {
        final deleted =
            await (_database.delete(_database.pendingOps)..where(
                  (row) =>
                      row.id.equals(createOp!.id) &
                      row.state.equals(createOp.state) &
                      row.attemptCount.equals(createOp.attemptCount) &
                      row.requestJson.equals(createOp.requestJson) &
                      row.updatedAtUtc.equals(createOp.updatedAtUtc),
                ))
                .go();
        if (deleted != 1) {
          throw StateError(
            'The calendar creation is no longer safe to cancel locally.',
          );
        }
        await (_database.delete(_database.pendingOps)..where(
              (row) =>
                  row.accountId.equals(source.accountId) &
                  row.calendarSourceId.equals(source.id),
            ))
            .go();
        await (_database.delete(
          _database.calendarSources,
        )..where((row) => row.id.equals(sourceId))).go();
        return;
      }
      final otherWork = (await _pendingCalendarWork(source.id))
          .where((operation) => operation.id != createOp?.id);
      if (otherWork.isNotEmpty) {
        throw CalendarMutationNotAllowed(
          operation: removalMode == CalendarRemovalMode.removeFromList
              ? CalendarMutationOperation.removeCalendar
              : CalendarMutationOperation.deleteCalendar,
          sourceId: source.id,
          reason: CalendarMutationDenialReason.pendingChanges,
        );
      }
      await (_database.update(
        _database.calendarSources,
      )..where((row) => row.id.equals(sourceId))).write(
        CalendarSourcesCompanion(
          isDeleted: const Value(true),
          hidden: const Value(true),
          rawJson: openedMicrosoftOwner
              ? Value(
                  jsonEncode({
                    ...calendarJsonMap(source.rawJson),
                    '_busymaxLocallyRemovedOwnerCalendar': true,
                  }),
                )
              : const Value.absent(),
          updatedAtLocal: Value(now.millisecondsSinceEpoch),
        ),
      );
      if (openedMicrosoftOwner) return;
      await _database.pendingOpsDao.enqueue(
        PendingOpsCompanion.insert(
          id: const Uuid().v4(),
          accountId: source.accountId,
          provider: Value(source.provider),
          entityType: 'calendar',
          operation: removalMode == CalendarRemovalMode.removeFromList
              ? 'remove'
              : 'delete',
          operationType: Value(
            removalMode == CalendarRemovalMode.removeFromList
                ? 'calendar.remove'
                : 'calendar.delete',
          ),
          calendarSourceId: Value(source.id),
          providerCalendarId: Value(source.providerCalendarId),
          dependsOnOpId: Value(createOp?.id),
          requestJson: jsonEncode({
            calendarRemovalPreviousHiddenKey: source.hidden,
          }),
          baselineRawJson: Value(source.rawJson),
          createdAtUtc: nowUtc,
          updatedAtUtc: nowUtc,
        ),
      );
    });
    await NotificationScheduleService(
      database: _database,
      nowUtc: () => _now().toUtc(),
    ).rebuildUpcomingEventNotifications(source.accountId);
    await _onNotificationScheduleChanged?.call();
  }

  Future<void> upsertSource({
    required String accountId,
    required CalendarSourceDto source,
    bool reopenLocallyRemovedOwner = false,
  }) async {
    final now = _now().millisecondsSinceEpoch;
    final id = CalendarIdentity.sourceId(
      accountId: accountId,
      provider: source.provider,
      providerCalendarId: source.providerCalendarId,
    );
    await _database.transaction(() async {
      final existing = await (_database.select(
        _database.calendarSources,
      )..where((row) => row.id.equals(id))).getSingleOrNull();
      final locallyRemovedOwner =
          source.provider == BusyProvider.microsoft &&
          MicrosoftSharedPrimaryCalendarAddress.parse(
                source.providerCalendarId,
              ) !=
              null &&
          existing != null &&
          existing.isDeleted &&
          calendarJsonMap(
                existing.rawJson,
              )['_busymaxLocallyRemovedOwnerCalendar'] ==
              true;
      if (locallyRemovedOwner && !reopenLocallyRemovedOwner) return;
      final pendingPatchFields = existing == null
          ? const <String>{}
          : await _pendingCalendarPatchFields(existing.id);
      final preservePendingColor =
          pendingPatchFields.contains('backgroundColor') ||
          pendingPatchFields.contains('foregroundColor') ||
          pendingPatchFields.contains('colorId');
      final preservePendingHidden = pendingPatchFields.contains('hidden');
      final preservePendingRemoval =
          existing != null && await _hasActiveCalendarRemoval(existing.id);
      final isDeleted = preservePendingRemoval || source.isDeleted;
      await _database
          .into(_database.calendarSources)
          .insertOnConflictUpdate(
            CalendarSourcesCompanion.insert(
              id: id,
              accountId: accountId,
              provider: source.provider.storageValue,
              providerCalendarId: source.providerCalendarId,
              summary: pendingPatchFields.contains('summary')
                  ? existing!.summary
                  : source.summary,
              description: Value(
                pendingPatchFields.contains('description')
                    ? existing!.description
                    : source.description,
              ),
              primaryCalendar: Value(source.primaryCalendar),
              selected: Value(existing?.selected ?? source.selected),
              remindersEnabled: Value(existing?.remindersEnabled ?? true),
              hidden: Value(
                isDeleted ||
                    (preservePendingHidden ? existing!.hidden : source.hidden),
              ),
              readOnly: Value(source.readOnly),
              backgroundColor: Value(
                preservePendingColor
                    ? existing!.backgroundColor
                    : source.backgroundColor,
              ),
              foregroundColor: Value(
                preservePendingColor
                    ? existing!.foregroundColor
                    : source.foregroundColor,
              ),
              colorId: Value(
                preservePendingColor ? existing!.colorId : source.colorId,
              ),
              timeZone: Value(
                pendingPatchFields.contains('timeZone')
                    ? existing!.timeZone
                    : source.timeZone,
              ),
              accessRole: Value(source.accessRole),
              dataOwner: Value(source.dataOwner),
              isRemovable: Value(source.isRemovable),
              isDeleted: Value(isDeleted),
              rawJson: Value(jsonEncode(source.rawJson)),
              createdAtLocal: existing?.createdAtLocal ?? now,
              updatedAtLocal: now,
            ),
          );
      if (source.provider == BusyProvider.google && source.isDeleted) {
        await LocationResolutionRepository(_database)
            .removeGoogleSeriesSourcesForCalendar(
              accountId: accountId,
              sourceId: id,
            );
      }
    });
  }

  /// Reconciles a provider's complete calendar-list snapshot.
  ///
  /// A missing provider calendar is tombstoned locally together with its
  /// synchronized event cache. Calendar creations that are still queued are
  /// excluded because they cannot be expected to appear in the provider
  /// snapshot yet.
  Future<void> reconcileProviderSourceSnapshot({
    required String accountId,
    required BusyProvider provider,
    required Set<String> activeProviderCalendarIds,
  }) async {
    final now = _now().millisecondsSinceEpoch;
    await _database.transaction(() async {
      final pendingCreates =
          await (_database.select(_database.pendingOps)..where(
                (row) =>
                    row.accountId.equals(accountId) &
                    row.operationType.equals('calendar.create'),
              ))
              .get();
      final pendingCreateSourceIds = {
        for (final operation in pendingCreates)
          if (operation.calendarSourceId != null) operation.calendarSourceId!,
      };
      final pendingCreateProviderIds = {
        for (final operation in pendingCreates)
          if (operation.providerCalendarId != null)
            operation.providerCalendarId!,
      };
      final sources =
          await (_database.select(_database.calendarSources)..where(
                (row) =>
                    row.accountId.equals(accountId) &
                    row.provider.equals(provider.storageValue),
              ))
              .get();
      final missingSourceIds = {
        for (final source in sources)
          if (!activeProviderCalendarIds.contains(source.providerCalendarId) &&
              !(provider == BusyProvider.microsoft &&
                  MicrosoftSharedPrimaryCalendarAddress.parse(
                        source.providerCalendarId,
                      ) !=
                      null) &&
              !pendingCreateSourceIds.contains(source.id) &&
              !pendingCreateProviderIds.contains(source.providerCalendarId))
            source.id,
      };
      if (missingSourceIds.isEmpty) return;

      for (final sourceId in missingSourceIds) {
        await LocationResolutionRepository(_database)
            .removeGoogleSeriesSourcesForCalendar(
              accountId: accountId,
              sourceId: sourceId,
            );
      }

      final missingEventIds = {
        for (final event
            in await (_database.select(_database.calendarEvents)..where(
                  (row) =>
                      row.accountId.equals(accountId) &
                      row.calendarSourceId.isIn(missingSourceIds),
                ))
                .get())
          event.id,
      };

      await (_database.update(_database.calendarSources)..where(
            (row) =>
                row.accountId.equals(accountId) & row.id.isIn(missingSourceIds),
          ))
          .write(
            CalendarSourcesCompanion(
              isDeleted: const Value(true),
              hidden: const Value(true),
              updatedAtLocal: Value(now),
            ),
          );
      await (_database.update(_database.calendarEvents)..where(
            (row) =>
                row.accountId.equals(accountId) &
                row.calendarSourceId.isIn(missingSourceIds) &
                row.syncStatus.equals('synced') &
                row.isDeleted.equals(false),
          ))
          .write(
            CalendarEventsCompanion(
              isDeleted: const Value(true),
              updatedAtLocal: Value(now),
            ),
          );
      if (missingEventIds.isNotEmpty) {
        await (_database.delete(_database.notificationSchedule)..where(
              (row) =>
                  row.accountId.equals(accountId) &
                  row.sourceType.equals('event') &
                  row.sourceId.isIn(missingEventIds),
            ))
            .go();
      }
      await (_database.delete(_database.syncCursors)..where(
            (row) =>
                row.accountId.equals(accountId) &
                row.provider.equals(provider.storageValue) &
                row.projectionSourceId.isIn(missingSourceIds),
          ))
          .go();
    });
  }

  Future<void> restoreSourceAfterRemovalFailure(PendingOp op) async {
    final operationType =
        op.operationType ?? '${op.entityType}.${op.operation}';
    if (operationType != 'calendar.delete' &&
        operationType != 'calendar.remove') {
      return;
    }
    final sourceId = op.calendarSourceId;
    if (sourceId == null) return;
    final source = await (_database.select(
      _database.calendarSources,
    )..where((row) => row.id.equals(sourceId))).getSingleOrNull();
    if (source == null || !source.isDeleted) return;
    await (_database.update(
      _database.calendarSources,
    )..where((row) => row.id.equals(sourceId))).write(
      CalendarSourcesCompanion(
        isDeleted: const Value(false),
        hidden: Value(_calendarRemovalPreviousHidden(op)),
        updatedAtLocal: Value(_now().millisecondsSinceEpoch),
      ),
    );
  }

  Future<void> discardPendingCalendarCreation(PendingOp op) async {
    if (calendarOperationType(op) != 'calendar.create') return;
    final sourceId = op.calendarSourceId;
    if (sourceId == null) return;
    await _database.transaction(() async {
      final accountOperations = await (_database.select(
        _database.pendingOps,
      )..where((row) => row.accountId.equals(op.accountId))).get();
      final discardedIds = <String>{op.id};
      var changed = true;
      while (changed) {
        changed = false;
        for (final operation in accountOperations) {
          if (discardedIds.contains(operation.id) ||
              (operation.calendarSourceId != sourceId &&
                  !discardedIds.contains(operation.dependsOnOpId))) {
            continue;
          }
          discardedIds.add(operation.id);
          changed = true;
        }
      }
      for (final operationId in discardedIds) {
        await _database.pendingOpsDao.deleteOp(operationId);
      }
      await (_database.delete(
        _database.calendarSources,
      )..where((row) => row.id.equals(sourceId))).go();
    });
    await NotificationScheduleService(
      database: _database,
      nowUtc: () => _now().toUtc(),
    ).rebuildUpcomingEventNotifications(op.accountId);
    await _onNotificationScheduleChanged?.call();
  }

  Future<void> restoreSourceAfterPatchDiscard(PendingOp op) async {
    if (calendarOperationType(op) != 'calendar.patch') return;
    final sourceId = op.calendarSourceId;
    if (sourceId == null) return;
    final source = await (_database.select(
      _database.calendarSources,
    )..where((row) => row.id.equals(sourceId))).getSingleOrNull();
    if (source == null) return;
    final request = calendarJsonMap(op.requestJson);
    final previous = calendarJsonObject(
      request[calendarPatchPreviousValuesKey],
    );
    final baseline = calendarJsonMap(op.baselineRawJson);
    final changesSummary = request.containsKey('summary');
    final changesColor =
        request.containsKey('backgroundColor') ||
        request.containsKey('foregroundColor') ||
        request.containsKey('colorId');
    final changesHidden = request.containsKey('hidden');
    if (!changesSummary && !changesColor && !changesHidden) return;
    final provider = BusyProviderCodec.requireStorageValue(source.provider);
    final baselineSummary = switch (provider) {
      BusyProvider.google =>
        baseline['summaryOverride']?.toString().trim().isNotEmpty == true
            ? baseline['summaryOverride']!.toString()
            : baseline['summary']?.toString(),
      BusyProvider.microsoft => baseline['name']?.toString(),
      BusyProvider.appleICloud ||
      BusyProvider.nextcloud ||
      BusyProvider.caldav ||
      BusyProvider.deviceCalendars ||
      BusyProvider.webCal => null,
    };
    final baselineColorId = switch (provider) {
      BusyProvider.google => baseline['colorId']?.toString(),
      BusyProvider.microsoft => baseline['color']?.toString(),
      BusyProvider.appleICloud ||
      BusyProvider.nextcloud ||
      BusyProvider.caldav ||
      BusyProvider.deviceCalendars ||
      BusyProvider.webCal => null,
    };
    final baselineBackground = switch (provider) {
      BusyProvider.google => baseline['backgroundColor']?.toString(),
      BusyProvider.microsoft => calendarSourceBackgroundColorHex(
        provider: provider,
        backgroundColor: baseline['hexColor']?.toString(),
        colorId: baselineColorId,
      ),
      BusyProvider.appleICloud ||
      BusyProvider.nextcloud ||
      BusyProvider.caldav ||
      BusyProvider.deviceCalendars ||
      BusyProvider.webCal => null,
    };
    await (_database.update(
      _database.calendarSources,
    )..where((row) => row.id.equals(sourceId))).write(
      CalendarSourcesCompanion(
        summary: changesSummary
            ? Value(
                previous['summary']?.toString() ??
                    baselineSummary ??
                    source.summary,
              )
            : const Value.absent(),
        backgroundColor: changesColor
            ? Value(
                previous.containsKey('backgroundColor')
                    ? previous['backgroundColor']?.toString()
                    : baselineBackground,
              )
            : const Value.absent(),
        foregroundColor: changesColor
            ? Value(
                previous.containsKey('foregroundColor')
                    ? previous['foregroundColor']?.toString()
                    : baseline['foregroundColor']?.toString(),
              )
            : const Value.absent(),
        colorId: changesColor
            ? Value(
                previous.containsKey('colorId')
                    ? previous['colorId']?.toString()
                    : baselineColorId,
              )
            : const Value.absent(),
        hidden: changesHidden
            ? Value(
                previous['hidden'] is bool
                    ? previous['hidden']! as bool
                    : baseline['hidden'] == true,
              )
            : const Value.absent(),
        updatedAtLocal: Value(_now().millisecondsSinceEpoch),
      ),
    );
  }

  Future<PendingOp?> pendingCalendarCreate(String sourceId) {
    return (_database.select(_database.pendingOps)
          ..where(
            (row) =>
                row.calendarSourceId.equals(sourceId) &
                row.operationType.equals('calendar.create'),
          )
          ..limit(1))
        .getSingleOrNull();
  }

  Future<List<PendingOp>> _pendingCalendarWork(String sourceId) {
    return (_database.select(
      _database.pendingOps,
    )..where((row) => row.calendarSourceId.equals(sourceId))).get();
  }

  bool _isProvablyUnsentCalendarCreate(PendingOp? operation) =>
      operation != null &&
      operation.state == 'pending' &&
      operation.attemptCount == 0;

  Future<Set<String>> _pendingCalendarPatchFields(String sourceId) async {
    final operations =
        await (_database.select(_database.pendingOps)..where(
              (row) =>
                  row.calendarSourceId.equals(sourceId) &
                  row.operationType.equals('calendar.patch') &
                  row.state.equals('pending'),
            ))
            .get();
    const projectedFields = <String>{
      'summary',
      'description',
      'timeZone',
      'backgroundColor',
      'foregroundColor',
      'colorId',
      'hidden',
    };
    return {
      for (final operation in operations)
        ..._calendarPendingRequest(operation).keys
            .where(projectedFields.contains),
    };
  }

  Future<bool> _hasActiveCalendarRemoval(String sourceId) async {
    final operations =
        await (_database.select(_database.pendingOps)..where(
              (row) =>
                  row.calendarSourceId.equals(sourceId) &
                  (row.operationType.equals('calendar.delete') |
                      row.operationType.equals('calendar.remove')) &
                  row.state.equals('pending'),
            ))
            .get();
    return operations.any(
      (operation) =>
          operation.nextAttemptAtUtc?.startsWith('9999-12-31') != true,
    );
  }

  Future<void> _enqueueOrMergeCalendarPatch(
    CalendarSource source, {
    required Map<String, Object?> request,
    required String nowUtc,
    String? dependsOnOpId,
  }) async {
    final queuedRequest = _calendarPatchRequestWithPreviousValues(
      source,
      request,
    );
    final requestedScope =
        queuedRequest[calendarMutationScopeKey]?.toString() ??
        calendarMutationScopeGlobal;
    final candidates =
        await (_database.select(_database.pendingOps)
              ..where(
                (row) =>
                    row.calendarSourceId.equals(source.id) &
                    row.operationType.equals('calendar.patch') &
                    row.state.equals('pending') &
                    row.attemptCount.equals(0),
              )
              ..orderBy([(row) => OrderingTerm.asc(row.createdAtUtc)]))
            .get();
    PendingOp? existing;
    for (final candidate in candidates) {
      final candidateScope =
          _calendarPendingRequest(
            candidate,
          )[calendarMutationScopeKey]?.toString() ??
          calendarMutationScopeGlobal;
      if (candidateScope == requestedScope) {
        existing = candidate;
        break;
      }
    }
    if (existing != null) {
      final existingOp = existing;
      final existingRequest = _calendarPendingRequest(existingOp);
      final existingPrevious = calendarJsonObject(
        existingRequest[calendarPatchPreviousValuesKey],
      );
      final queuedPrevious = calendarJsonObject(
        queuedRequest[calendarPatchPreviousValuesKey],
      );
      final merged = existingRequest..addAll(queuedRequest);
      merged[calendarPatchPreviousValuesKey] = {
        ...queuedPrevious,
        ...existingPrevious,
      };
      await (_database.update(
        _database.pendingOps,
      )..where((row) => row.id.equals(existingOp.id))).write(
        PendingOpsCompanion(
          requestJson: Value(jsonEncode(merged)),
          dependsOnOpId: Value(existingOp.dependsOnOpId ?? dependsOnOpId),
          updatedAtUtc: Value(nowUtc),
        ),
      );
      return;
    }
    await _database.pendingOpsDao.enqueue(
      PendingOpsCompanion.insert(
        id: const Uuid().v4(),
        accountId: source.accountId,
        provider: Value(source.provider),
        entityType: 'calendar',
        operation: 'patch',
        operationType: const Value('calendar.patch'),
        calendarSourceId: Value(source.id),
        providerCalendarId: Value(source.providerCalendarId),
        dependsOnOpId: Value(dependsOnOpId),
        requestJson: jsonEncode(queuedRequest),
        baselineRawJson: Value(source.rawJson),
        createdAtUtc: nowUtc,
        updatedAtUtc: nowUtc,
      ),
    );
  }
}

void _requireCalendarSourceCapability(
  CalendarSource source, {
  required CalendarMutationOperation operation,
  required bool allowed,
}) {
  if (allowed) {
    return;
  }
  throw CalendarMutationNotAllowed(operation: operation, sourceId: source.id);
}

Map<String, Object?> _calendarPendingRequest(PendingOp op) {
  final decoded = jsonDecode(op.requestJson);
  if (decoded is! Map) {
    return <String, Object?>{};
  }
  return decoded.cast<String, Object?>();
}

String calendarOperationType(PendingOp op) {
  return op.operationType ?? '${op.entityType}.${op.operation}';
}

Map<String, Object?> _calendarPatchRequestWithPreviousValues(
  CalendarSource source,
  Map<String, Object?> request,
) {
  final queued = <String, Object?>{...request};
  final previous = <String, Object?>{};
  if (request.containsKey('summary')) {
    previous['summary'] = source.summary;
  }
  if (request.containsKey('backgroundColor') ||
      request.containsKey('foregroundColor') ||
      request.containsKey('colorId')) {
    previous['backgroundColor'] = source.backgroundColor;
    previous['foregroundColor'] = source.foregroundColor;
    previous['colorId'] = source.colorId;
  }
  if (request.containsKey('hidden')) {
    previous['hidden'] = source.hidden;
  }
  if (previous.isNotEmpty) {
    queued[calendarPatchPreviousValuesKey] = previous;
  }
  return queued;
}

bool _calendarRemovalPreviousHidden(PendingOp op) {
  final requestValue = calendarJsonMap(
    op.requestJson,
  )[calendarRemovalPreviousHiddenKey];
  if (requestValue is bool) return requestValue;
  final baselineValue = calendarJsonMap(op.baselineRawJson)['hidden'];
  return baselineValue is bool ? baselineValue : false;
}

Future<void> requireWritableCalendarSource(
  CalendarSource source, {
  required AppDatabase database,
  required CalendarMutationOperation operation,
}) async {
  if (source.provider == 'device_calendars') {
    throw CalendarMutationNotAllowed(operation: operation, sourceId: source.id);
  }
  final collection = source.davCollectionId == null
      ? null
      : await (database.select(database.davCollections)..where(
              (r) =>
                  r.accountId.equals(source.accountId) &
                  r.id.equals(source.davCollectionId!),
            ))
            .getSingleOrNull();
  final capabilities = CalendarSourceEntity.fromRow(
    source,
    davCollection: collection,
  ).capabilities;
  final allowed = switch (operation) {
    CalendarMutationOperation.createEvent => capabilities.canCreateEvents,
    CalendarMutationOperation.editEvent ||
    CalendarMutationOperation.moveEvent => capabilities.canEditEvents,
    CalendarMutationOperation.deleteEvent => capabilities.canDeleteEvents,
    _ => false,
  };
  if (allowed) {
    return;
  }
  throw CalendarMutationNotAllowed(operation: operation, sourceId: source.id);
}
