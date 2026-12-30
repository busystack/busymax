import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/dav_providers.dart';
import '../../../app/providers/sync_providers.dart';
import '../../../l10n/l10n.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../accounts/domain/account_connection_state.dart';
import 'account_settings_feedback.dart';

AccountSettingsFeedback? primaryAccountFeedback(
  BuildContext context,
  WidgetRef ref,
  AccountEntity account,
) {
  final l10n = context.l10n;
  if (account.needsReconnect) {
    return AccountSettingsFeedback(
      AccountSettingsFailure.authorization,
      l10n.accountReconnectRequired,
      AccountSettingsRecovery.reconnect,
    );
  }
  if (account.connectionState == AccountConnectionState.permissionChanged) {
    return AccountSettingsFeedback(
      AccountSettingsFailure.permissions,
      l10n.davPermissionChanged,
      account.provider == BusyProvider.nextcloud
          ? AccountSettingsRecovery.revalidate
          : AccountSettingsRecovery.reconnect,
    );
  }
  if (account.connectionState ==
      AccountConnectionState.unsupportedServerProfile) {
    return AccountSettingsFeedback(
      AccountSettingsFailure.configuration,
      l10n.davUnsupportedServer,
      AccountSettingsRecovery.revalidate,
    );
  }
  if (account.provider.isDav) {
    final failure = ref
        .watch(accountSyncActivityProvider)
        .failure(account.id, 'dav');
    if (failure != null) {
      return AccountSettingsFeedback.fromError(l10n, failure);
    }
    final discovery = ref.watch(davAccountDiscoveryProvider(account.id));
    if (discovery.valueOrNull?.lastDiscoveryErrorCode case final code?) {
      return AccountSettingsFeedback.fromDavCode(l10n, code);
    }
    if (discovery.hasError) {
      return AccountSettingsFeedback.fromError(l10n, discovery.error!);
    }
  }
  if ((account.provider == BusyProvider.google ||
          account.provider == BusyProvider.microsoft) &&
      account.connectionState ==
          AccountConnectionState.temporarilyUnavailable) {
    final activity = ref.watch(accountSyncActivityProvider);
    final calendar = activity.failure(account.id, 'calendar');
    final tasks = activity.failure(account.id, 'tasks');
    if (calendar != null || tasks != null) {
      // Only the same recorded failure establishes a shared account problem.
      // Independent service outcomes keep their own messages and actions.
      return calendar != null && identical(calendar, tasks)
          ? AccountSettingsFeedback.fromError(l10n, calendar)
          : null;
    }
  }
  return account.connectionState ==
          AccountConnectionState.temporarilyUnavailable
      ? AccountSettingsFeedback(
          AccountSettingsFailure.temporary,
          l10n.accountSyncProblem,
          AccountSettingsRecovery.retry,
        )
      : null;
}

String accountIdentityLabel(BuildContext context, AccountEntity account) {
  final name = account.displayName?.trim();
  final address = account.email?.trim();
  if (account.provider == BusyProvider.nextcloud) {
    return [
      if (name != null && name.isNotEmpty && name != account.providerAccountId)
        name,
      account.providerAccountId,
      account.authority,
    ].join(' · ');
  }
  if (name != null && name.isNotEmpty) {
    if (address != null && address.isNotEmpty && address != name) {
      return '$name · $address';
    }
    return name;
  }
  if (address != null && address.isNotEmpty) {
    return address;
  }
  return context.l10n.signedInAccount;
}

String accountProviderLabel(BuildContext context, BusyProvider provider) {
  return switch (provider) {
    BusyProvider.google => context.l10n.googleProvider,
    BusyProvider.microsoft => context.l10n.microsoftProvider,
    BusyProvider.appleICloud => context.l10n.appleICloudProvider,
    BusyProvider.nextcloud => context.l10n.nextcloudProvider,
    BusyProvider.deviceCalendars => context.l10n.deviceCalendars,
    BusyProvider.webCal => 'WebCal',
    BusyProvider.caldav => 'CalDAV',
  };
}

String accountConnectionIssueMessage(
  BuildContext context,
  AccountEntity account,
) => switch (account.connectionState) {
  AccountConnectionState.retired => context.l10n.googleRetired,
  AccountConnectionState.reauthenticationRequired =>
    account.provider == BusyProvider.google
        ? context.l10n.googleReconnectRequired
        : context.l10n.accountReconnectRequired,
  AccountConnectionState.temporarilyUnavailable =>
    context.l10n.davTemporarilyUnavailable,
  AccountConnectionState.permissionChanged => context.l10n.davPermissionChanged,
  AccountConnectionState.unsupportedServerProfile =>
    context.l10n.davUnsupportedServer,
  AccountConnectionState.connected ||
  AccountConnectionState.connecting ||
  AccountConnectionState.signedOut => '',
};

String accountConnectionStateLabel(
  BuildContext context,
  AccountEntity account,
) => switch (account.connectionState) {
  AccountConnectionState.retired => context.l10n.googleRetired,
  AccountConnectionState.connected => context.l10n.davConnected,
  AccountConnectionState.connecting => context.l10n.davConnecting,
  AccountConnectionState.reauthenticationRequired =>
    context.l10n.davReauthenticationRequired,
  AccountConnectionState.temporarilyUnavailable =>
    context.l10n.davTemporarilyUnavailable,
  AccountConnectionState.permissionChanged => context.l10n.davPermissionChanged,
  AccountConnectionState.unsupportedServerProfile =>
    context.l10n.davUnsupportedServer,
  AccountConnectionState.signedOut => context.l10n.davSignedOut,
};
