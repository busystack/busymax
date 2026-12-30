import 'package:busymax/src/providers/busy_provider.dart';

import '../../../calendar_providers/calendar_provider_capabilities.dart';
import '../../../dav/mutation/dav_event_move_policy.dart';
import '../../../dav/nextcloud/nextcloud_dav_context.dart';
import '../../../dav/storage/dav_collection_capabilities.dart';
import '../../../db/app_database.dart';
import '../../../microsoft_calendar/microsoft_shared_calendar_address.dart';
import 'calendar_json.dart';

class CalendarSourceEntity {
  const CalendarSourceEntity({
    required this.id,
    required this.accountId,
    required this.provider,
    required this.providerCalendarId,
    required this.summary,
    required this.selected,
    this.supportsDeviceAlerts = false,
    this.remindersEnabled = true,
    required this.hidden,
    required this.readOnly,
    required this.isDeleted,
    this.primaryCalendar = false,
    this.description,
    this.backgroundColor,
    this.foregroundColor,
    this.colorId,
    this.timeZone,
    this.accessRole,
    this.dataOwner,
    this.isRemovable,
    this.authenticatedAccountEmail,
    this.pendingCreate = false,
    this.davCollectionId,
    this.allowedConferenceSolutions = const [],
    this.davEffectivePermissions = const {},
    this.davSchedulingPrincipal,
  });

  factory CalendarSourceEntity.fromRow(
    CalendarSource row, {
    DavCollection? davCollection,
    DavAccountService? davService,
    String? authenticatedAccountEmail,
    bool pendingCreate = false,
  }) {
    return CalendarSourceEntity(
      id: row.id,
      accountId: row.accountId,
      provider: BusyProviderCodec.requireStorageValue(row.provider),
      providerCalendarId: row.providerCalendarId,
      summary: row.summary,
      selected: row.selected,
      supportsDeviceAlerts:
          row.provider == 'device_calendars' &&
          calendarJsonMap(row.rawJson)['alerts'] == true,
      remindersEnabled: row.remindersEnabled,
      hidden: row.hidden,
      readOnly: row.readOnly,
      isDeleted: row.isDeleted,
      primaryCalendar: row.primaryCalendar,
      description: row.description,
      backgroundColor: row.backgroundColor,
      foregroundColor: row.foregroundColor,
      colorId: row.colorId,
      timeZone: row.timeZone,
      accessRole: row.accessRole,
      dataOwner: row.dataOwner,
      isRemovable: row.isRemovable,
      authenticatedAccountEmail: authenticatedAccountEmail,
      pendingCreate: pendingCreate,
      davCollectionId: row.davCollectionId,
      davSchedulingPrincipal: davCollection == null
          ? null
          : davSchedulingPrincipalForCollection(
              davCollection,
              service: davService,
            ),
      allowedConferenceSolutions: _conferenceSolutions(row.rawJson),
      davEffectivePermissions:
          const {'nextcloud', 'apple_icloud', 'caldav'}.contains(row.provider)
          ? (davCollection == null
                ? calendarJsonMap(row.rawJson)
                : davSourcePermissionProjection(
                    davCollection,
                    service: davService,
                  ))
          : const {},
    );
  }

  final String id;
  final String accountId;
  final BusyProvider provider;
  bool get isMixedDavCollection =>
      provider.isDav &&
      davEffectivePermissions['supportedComponentMask'] is int &&
      (davEffectivePermissions['supportedComponentMask'] as int) & 3 == 3;
  final String providerCalendarId;
  final String summary;
  final bool selected;
  final bool supportsDeviceAlerts;
  final bool remindersEnabled;
  final bool hidden;
  final bool readOnly;
  final bool isDeleted;
  final bool primaryCalendar;
  final String? description;
  final String? backgroundColor;
  final String? foregroundColor;
  final String? colorId;
  final String? timeZone;
  final String? accessRole;
  final String? dataOwner;
  final bool? isRemovable;
  final String? authenticatedAccountEmail;
  final bool pendingCreate;
  final String? davCollectionId;
  final List<String> allowedConferenceSolutions;
  final Map<String, Object?> davEffectivePermissions;
  final Uri? davSchedulingPrincipal;

  bool get usesImplicitScheduling =>
      provider == BusyProvider.caldav &&
      davEffectivePermissions['implicitScheduling'] == true;

  CalendarSourceCapabilities get capabilities =>
      CalendarSourceCapabilities.fromSource(this);

  bool get isCurrentGoogleDataOwner {
    if (provider != BusyProvider.google) return false;
    final owner = dataOwner?.trim().toLowerCase();
    final identity = authenticatedAccountEmail?.trim().toLowerCase();
    return owner != null &&
        owner.isNotEmpty &&
        identity != null &&
        identity.isNotEmpty &&
        owner == identity;
  }

  bool get hasAuthenticatedGoogleIdentity =>
      provider == BusyProvider.google &&
      authenticatedAccountEmail?.trim().isNotEmpty == true;
}

enum CalendarRenameMode { unavailable, global, personal }

enum CalendarRemovalMode { unavailable, delete, removeFromList }

/// The event operations currently permitted by a calendar source.
///
/// Keeping this policy with the source model gives every presentation surface
/// and mutation entry point the same answer. Visibility is deliberately not a
/// write capability: a hidden calendar can still own an event that is opened
/// from a notification or deep link.
class CalendarSourceCapabilities {
  const CalendarSourceCapabilities({
    required this.canCreateEvents,
    required this.canEditEvents,
    required this.canDeleteEvents,
    required this.canRenameCalendar,
    required this.canDeleteCalendar,
    required this.canChangeCalendarColor,
    required this.canChangeProviderVisibility,
    this.canExportCalendar = false,
    required this.renameMode,
    required this.removalMode,
  });

  factory CalendarSourceCapabilities.fromSource(CalendarSourceEntity source) {
    final available = !source.isDeleted;
    final writable = !source.readOnly && available;
    final openedMicrosoftOwner =
        source.provider == BusyProvider.microsoft &&
        MicrosoftSharedPrimaryCalendarAddress.parse(
              source.providerCalendarId,
            ) !=
            null;
    final management = calendarManagementCapabilities(source.provider);
    final dav = source.davEffectivePermissions;
    final davMetadataWritable =
        available &&
        (dav['canWriteProperties'] == true ||
            source.provider == BusyProvider.caldav &&
                dav['permissionsKnown'] == false);
    final parentPrivileges = (dav['parentPrivileges'] as List? ?? [])
        .whereType<String>()
        .toSet();
    final davRemovable =
        available &&
        (davPrivilege(parentPrivileges, 'unbind') ||
            source.provider == BusyProvider.caldav &&
                dav['parentPrivilegesKnown'] == 'false');
    final receivedShare =
        dav['delegated'] != true &&
        dav['ownerHref'] != null &&
        dav['principalHref'] != null &&
        Uri.parse(dav['ownerHref']! as String).path
                .replaceFirst(RegExp(r'/+$'), '') !=
            Uri.parse(dav['principalHref']! as String).path
                .replaceFirst(RegExp(r'/+$'), '');
    final renameMode = switch (source.provider) {
      BusyProvider.nextcloud ||
      BusyProvider.caldav when davMetadataWritable => CalendarRenameMode.global,
      BusyProvider.google || BusyProvider.microsoft
          when available && source.pendingCreate =>
        CalendarRenameMode.global,
      BusyProvider.google when available =>
        source.primaryCalendar || source.isCurrentGoogleDataOwner
            ? CalendarRenameMode.global
            : CalendarRenameMode.personal,
      BusyProvider.microsoft when writable && !openedMicrosoftOwner =>
        CalendarRenameMode.global,
      _ => CalendarRenameMode.unavailable,
    };
    final removalMode = switch (source.provider) {
      // Generic CalDAV has no standard shared-calendar unsubscribe operation.
      BusyProvider.caldav
          when davCollectionOwnershipFromHrefs(
                ownerHref: dav['ownerHref'] as String?,
                principalHref:
                    (dav['accountPrincipalHref'] ?? dav['principalHref'])
                        as String?,
                shared: dav['shared'] == true,
                delegated: dav['delegated'] == true,
              ) !=
              DavCollectionOwnership.owned =>
        CalendarRemovalMode.unavailable,
      BusyProvider.nextcloud || BusyProvider.caldav when davRemovable =>
        receivedShare
            ? CalendarRemovalMode.removeFromList
            : CalendarRemovalMode.delete,
      BusyProvider.google || BusyProvider.microsoft
          when available && source.pendingCreate =>
        CalendarRemovalMode.delete,
      BusyProvider.microsoft when available && openedMicrosoftOwner =>
        CalendarRemovalMode.removeFromList,
      BusyProvider.google
          when available &&
              !source.primaryCalendar &&
              source.isCurrentGoogleDataOwner =>
        CalendarRemovalMode.delete,
      BusyProvider.google
          when available &&
              !source.primaryCalendar &&
              source.hasAuthenticatedGoogleIdentity &&
              source.dataOwner?.trim().isNotEmpty == true =>
        CalendarRemovalMode.removeFromList,
      BusyProvider.microsoft
          when available &&
              !source.primaryCalendar &&
              source.isRemovable == true =>
        CalendarRemovalMode.delete,
      _ => CalendarRemovalMode.unavailable,
    };
    return CalendarSourceCapabilities(
      canExportCalendar:
          available &&
          source.davCollectionId != null &&
          management.supportsNativeExport,
      canCreateEvents: source.provider.isDav
          ? available &&
                (source.davEffectivePermissions['canAttemptCreateEvents'] ??
                        source.davEffectivePermissions['canCreateEvents']) ==
                    true
          : writable,
      canEditEvents: source.provider.isDav
          ? available &&
                (source.davEffectivePermissions['canAttemptEditEvents'] ??
                        source.davEffectivePermissions['canEditEvents']) ==
                    true
          : writable,
      canDeleteEvents: source.provider.isDav
          ? available &&
                (source.davEffectivePermissions['canAttemptDeleteEvents'] ??
                        source.davEffectivePermissions['canDeleteEvents']) ==
                    true
          : writable,
      canRenameCalendar:
          management.supportsRename &&
          renameMode != CalendarRenameMode.unavailable,
      canDeleteCalendar:
          management.supportsDelete &&
          removalMode == CalendarRemovalMode.delete,
      canChangeCalendarColor:
          management.supportsColor &&
          (source.provider == BusyProvider.nextcloud ||
                  source.provider == BusyProvider.caldav
              ? davMetadataWritable
              : source.provider == BusyProvider.google
              ? available
              : writable && !openedMicrosoftOwner),
      canChangeProviderVisibility:
          source.provider == BusyProvider.google &&
          available &&
          !source.primaryCalendar,
      renameMode: renameMode,
      removalMode: removalMode,
    );
  }

  static const unavailable = CalendarSourceCapabilities(
    canCreateEvents: false,
    canEditEvents: false,
    canDeleteEvents: false,
    canRenameCalendar: false,
    canDeleteCalendar: false,
    canChangeCalendarColor: false,
    canChangeProviderVisibility: false,
    renameMode: CalendarRenameMode.unavailable,
    removalMode: CalendarRemovalMode.unavailable,
  );

  final bool canCreateEvents;
  final bool canEditEvents;
  final bool canDeleteEvents;
  final bool canRenameCalendar;
  final bool canDeleteCalendar;
  final bool canChangeCalendarColor;
  final bool canChangeProviderVisibility;
  final bool canExportCalendar;
  final CalendarRenameMode renameMode;
  final CalendarRemovalMode removalMode;

  bool get canRemoveCalendar => removalMode != CalendarRemovalMode.unavailable;
}

enum CalendarMutationOperation {
  createCalendar,
  createEvent,
  editEvent,
  moveEvent,
  deleteEvent,
  renameCalendar,
  changeCalendarColor,
  changeProviderVisibility,
  deleteCalendar,
  removeCalendar,
}

class CalendarMutationNotAllowed implements Exception {
  const CalendarMutationNotAllowed({
    required this.operation,
    required this.sourceId,
    this.reason = CalendarMutationDenialReason.capability,
  });

  final CalendarMutationOperation operation;
  final String sourceId;
  final CalendarMutationDenialReason reason;

  @override
  String toString() {
    return 'CalendarMutationNotAllowed('
        '${operation.name}, source: $sourceId, reason: ${reason.name})';
  }
}

enum CalendarMutationDenialReason {
  capability,
  pendingChanges,
  destinationPendingCreate,
}

List<CalendarSourceEntity> writableCalendarSources(
  Iterable<CalendarSourceEntity> sources, {
  String? editingSourceId,
}) {
  return [
    for (final source in sources)
      if (source.capabilities.canCreateEvents ||
          (source.id == editingSourceId && source.capabilities.canEditEvents))
        source,
  ];
}

List<String> _conferenceSolutions(String? rawJson) {
  final raw = calendarJsonMap(rawJson);
  final allowed = raw['allowedOnlineMeetingProviders'];
  final conferenceProperties = raw['conferenceProperties'];
  final googleAllowed = conferenceProperties is Map
      ? conferenceProperties['allowedConferenceSolutionTypes']
      : null;
  final providers = <String>{
    if (allowed is List)
      for (final value in allowed)
        if (value != null && value.toString().trim().isNotEmpty)
          value.toString().trim(),
    if (googleAllowed is List)
      for (final value in googleAllowed)
        if (value != null && value.toString().trim().isNotEmpty)
          value.toString().trim(),
    if (raw['defaultOnlineMeetingProvider'] case final value?
        when value.toString().trim().isNotEmpty)
      value.toString().trim(),
  };
  return providers.toList(growable: false);
}
