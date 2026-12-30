import 'busy_provider.dart';

enum ProviderAuthenticationMethod {
  devicePermission,
  oauth,
  appleAppSpecificPassword,
  nextcloudLoginFlowV2,
  usernamePassword,
}

enum ProviderServiceType { calendar, tasks }

class ProviderProfileCapabilities {
  const ProviderProfileCapabilities({
    required this.provider,
    required this.authenticationMethod,
    required this.expectedServices,
    this.allowsGenericServer = false,
    this.allowsInsecureHttp = false,
    this.allowsCalendarCollectionMutations = false,
    this.allowsTaskCollectionMutations = false,
    this.allowsSchedulingMutations = false,
  });

  final BusyProvider provider;
  final ProviderAuthenticationMethod authenticationMethod;
  final Set<ProviderServiceType> expectedServices;
  final bool allowsGenericServer;
  final bool allowsInsecureHttp;
  final bool allowsCalendarCollectionMutations;
  final bool allowsTaskCollectionMutations;
  final bool allowsSchedulingMutations;
}

const providerProfiles = <BusyProvider, ProviderProfileCapabilities>{
  BusyProvider.deviceCalendars: ProviderProfileCapabilities(
    provider: BusyProvider.deviceCalendars,
    authenticationMethod: ProviderAuthenticationMethod.devicePermission,
    expectedServices: {ProviderServiceType.calendar},
  ),
  BusyProvider.google: ProviderProfileCapabilities(
    provider: BusyProvider.google,
    authenticationMethod: ProviderAuthenticationMethod.oauth,
    expectedServices: {ProviderServiceType.calendar, ProviderServiceType.tasks},
    allowsCalendarCollectionMutations: true,
    allowsTaskCollectionMutations: true,
  ),
  BusyProvider.microsoft: ProviderProfileCapabilities(
    provider: BusyProvider.microsoft,
    authenticationMethod: ProviderAuthenticationMethod.oauth,
    expectedServices: {ProviderServiceType.calendar, ProviderServiceType.tasks},
    allowsCalendarCollectionMutations: true,
    allowsTaskCollectionMutations: true,
  ),
  BusyProvider.appleICloud: ProviderProfileCapabilities(
    provider: BusyProvider.appleICloud,
    authenticationMethod: ProviderAuthenticationMethod.appleAppSpecificPassword,
    expectedServices: {ProviderServiceType.calendar},
  ),
  BusyProvider.nextcloud: ProviderProfileCapabilities(
    provider: BusyProvider.nextcloud,
    authenticationMethod: ProviderAuthenticationMethod.nextcloudLoginFlowV2,
    expectedServices: {ProviderServiceType.calendar, ProviderServiceType.tasks},
    allowsTaskCollectionMutations: true,
    allowsCalendarCollectionMutations: true,
    allowsSchedulingMutations: true,
  ),
  BusyProvider.caldav: ProviderProfileCapabilities(
    provider: BusyProvider.caldav,
    authenticationMethod: ProviderAuthenticationMethod.usernamePassword,
    expectedServices: {ProviderServiceType.calendar, ProviderServiceType.tasks},
    allowsGenericServer: true,
    allowsCalendarCollectionMutations: true,
    allowsTaskCollectionMutations: true,
  ),
};

class AccountServiceCapabilities {
  const AccountServiceCapabilities({
    this.hasPrincipal = false,
    this.hasCalendarHome = false,
    this.hasSchedulingInbox = false,
    this.hasSchedulingOutbox = false,
    this.supportedReports = const {},
    this.serverFeatures = const {},
  });

  final bool hasPrincipal;
  final bool hasCalendarHome;
  final bool hasSchedulingInbox;
  final bool hasSchedulingOutbox;
  final Set<String> supportedReports;
  final Set<String> serverFeatures;
}

class CollectionCapabilities {
  const CollectionCapabilities({
    this.permissionsKnown = true,
    this.allowsItemMutations = true,
    this.supportsMove = false,
    this.canRead = false,
    this.canReadPrivileges = false,
    this.canWriteContent = false,
    this.canWriteProperties = false,
    this.canAddMembers = false,
    this.canDeleteMembers = false,
    this.canReadFreeBusy = false,
    this.canSendInvitations = false,
    this.canSendReplies = false,
    this.canSendFreeBusy = false,
    this.supportsEvents = false,
    this.supportsTasks = false,
    this.supportsJournals = false,
    this.supportsSyncCollection = false,
    this.supportsCalendarMultiget = false,
    this.supportsCalendarQuery = false,
    this.supportedCalendarData = const {},
    this.maximumResourceSize,
    this.maximumInstances,
    this.providerAllowsCollectionMutation = false,
    this.providerAllowsSchedulingMutation = false,
  });

  final bool canRead;

  /// An absent or inaccessible optional ACL property does not grant or deny
  /// mutation privileges. Confirmed booleans below never turn true by default.
  final bool permissionsKnown;
  final bool allowsItemMutations;
  final bool supportsMove;
  final bool canReadPrivileges;
  final bool canWriteContent;
  final bool canWriteProperties;
  final bool canAddMembers;
  final bool canDeleteMembers;
  final bool canReadFreeBusy;
  final bool canSendInvitations;
  final bool canSendReplies;
  final bool canSendFreeBusy;
  final bool supportsEvents;
  final bool supportsTasks;
  final bool supportsJournals;
  final bool supportsSyncCollection;
  final bool supportsCalendarMultiget;
  final bool supportsCalendarQuery;
  final Set<String> supportedCalendarData;
  final int? maximumResourceSize;
  final int? maximumInstances;
  final bool providerAllowsCollectionMutation;
  final bool providerAllowsSchedulingMutation;

  bool get isReadOnly =>
      !allowsItemMutations || (permissionsKnown && !canWriteContent);
  bool get canAttemptCreateEvent =>
      allowsItemMutations &&
      supportsEvents &&
      (!permissionsKnown || canAddMembers);
  bool get canAttemptUpdateEvent =>
      allowsItemMutations &&
      supportsEvents &&
      (!permissionsKnown || canWriteContent);
  bool get canAttemptDeleteEvent =>
      allowsItemMutations &&
      supportsEvents &&
      (!permissionsKnown || canDeleteMembers);
  bool get canAttemptCreateTask =>
      allowsItemMutations &&
      supportsTasks &&
      (!permissionsKnown || canAddMembers);
  bool get canAttemptUpdateTask =>
      allowsItemMutations &&
      supportsTasks &&
      (!permissionsKnown || canWriteContent);
  bool get canAttemptDeleteTask =>
      allowsItemMutations &&
      supportsTasks &&
      (!permissionsKnown || canDeleteMembers);
  bool get canAttemptCreateJournal =>
      allowsItemMutations &&
      supportsJournals &&
      (!permissionsKnown || canAddMembers);
  bool get canAttemptUpdateJournal =>
      allowsItemMutations &&
      supportsJournals &&
      (!permissionsKnown || canWriteContent);
  bool get canAttemptDeleteJournal =>
      allowsItemMutations &&
      supportsJournals &&
      (!permissionsKnown || canDeleteMembers);
  bool get canCreateEvent => supportsEvents && canAddMembers;
  bool get canUpdateEvent => supportsEvents && canWriteContent;
  bool get canDeleteEvent => supportsEvents && canDeleteMembers;
  bool get canCreateTask => supportsTasks && canAddMembers;
  bool get canUpdateTask => supportsTasks && canWriteContent;
  bool get canDeleteTask => supportsTasks && canDeleteMembers;
  bool get canMutateCollection =>
      providerAllowsCollectionMutation && canWriteProperties;
  bool get canSchedule =>
      providerAllowsSchedulingMutation &&
      (canSendInvitations || canSendReplies);
}
