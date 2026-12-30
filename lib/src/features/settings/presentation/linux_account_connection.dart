import 'dart:async';

import 'package:busymax/src/core/auth/authorization_attempt.dart';
import 'package:busymax/src/core/auth/oauth_models.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/busymax_design.dart';
import '../../../app/busymax_dialogs.dart';
import '../../../app/providers/linked_account_providers.dart';
import '../../../app/providers/repository_providers.dart';
import '../../../app/providers/sync_providers.dart';
import '../../../core/auth/oauth_registration.dart';
import '../../../dav/dav_errors.dart';
import '../../../dav/http/dav_http_transport.dart';
import '../../../dav/presentation/dav_account_dialogs.dart';
import '../../../dav/trust/nextcloud_http_client_factory.dart';
import '../../../dav/trust/nextcloud_trust_policy.dart';
import '../../../l10n/l10n.dart';
import '../../../l10n/oauth_error_description.dart';
import '../../../ui/common/nextcloud_certificate_review.dart';
import '../../../ui/linux/nextcloud_certificate_dialog.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../auth/application/account_connection.dart';
import '../../auth/presentation/registration_setup_dialog.dart';
import '../../calendar/data/microsoft_shared_calendar_service.dart';
import '../../connectivity/network_connectivity_service.dart';
import 'account_settings_feedback.dart';

bool requiresRegistrationRecovery(Object error) =>
    error is OAuthException &&
    const {
      OAuthFailureKind.registrationUnavailable,
      OAuthFailureKind.clientRejected,
      OAuthFailureKind.configuration,
    }.contains(error.classification);

/// Owns authorization for one Settings route. A cancelled dialog or request
/// can finish after its replacement, but cannot change the newer attempt.
final class LinuxAccountConnectionController extends ChangeNotifier {
  LinuxAccountConnectionController(
    this.ref, {
    required this.showMessage,
    required this.onSyncFailure,
  });

  final WidgetRef ref;
  final void Function(BuildContext, String) showMessage;
  final void Function(String, Object) onSyncFailure;
  bool _disposed = false;
  BusyProvider? _connectingProvider;
  BusyProvider? get connectingProvider => _connectingProvider;
  AuthorizationCancellation? _authorization;
  AuthorizationCancellation? _sharedConsent;
  DavCancellationToken? _dav;
  final _recoveryIds = <String>{};
  Set<String> get registrationRecoveryIds => Set.unmodifiable(_recoveryIds);

  void requireRegistrationRecovery(String id) {
    if (_recoveryIds.add(id)) notifyListeners();
  }

  void cancel() {
    if (_authorization?.wasCommitted == true) return;
    _authorization?.cancel();
    _dav?.cancel();
    _dav = null;
    _authorization = null;
    if (_connectingProvider != null) {
      _connectingProvider = null;
      if (!_disposed) notifyListeners();
    }
  }

  void cancelAll() {
    cancel();
    _sharedConsent?.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    cancelAll();
    super.dispose();
  }

  bool _active(AuthorizationCancellation attempt) =>
      !_disposed && identical(_authorization, attempt) && !attempt.isCancelled;

  Future<bool> connect(
    BuildContext context,
    BusyProvider provider, {
    AccountEntity? reconnecting,
    bool replaceRegistration = false,
  }) async {
    if (_disposed || _authorization != null) return false;
    final attempt = AuthorizationCancellation();
    _authorization = attempt;
    var addSeparate = false;
    try {
      final runSync = ref.read(signedInSyncRunnerProvider);
      final session = ref.read(authSessionControllerProvider.notifier);
      final accountId = await _authorize(
        context,
        attempt,
        provider,
        reconnecting,
        replaceRegistration,
      );
      if (accountId == null) return false;
      if (_active(attempt) && _recoveryIds.remove(accountId)) notifyListeners();
      await finishAccountConnection(
        accountId: accountId,
        cancellation: attempt,
        session: session,
        synchronize: () => runSync(
          accountId,
          reconnecting == null || provider != BusyProvider.google,
        ),
        onFollowUpFailure: (error) => onSyncFailure(accountId, error),
      );
      return true;
    } on Object catch (error) {
      if (!context.mounted ||
          !_active(attempt) ||
          accountConnectionWasCancelled(error)) {
        return false;
      }
      if (error is OAuthException &&
          provider == BusyProvider.google &&
          reconnecting != null &&
          error.classification == OAuthFailureKind.identityUnverified) {
        addSeparate =
            await _offerSeparateAccount(context, reconnecting) &&
            _active(attempt);
      } else {
        if (reconnecting != null && requiresRegistrationRecovery(error)) {
          requireRegistrationRecovery(reconnecting.id);
        }
        showMessage(context, _accountConnectionErrorMessage(context, error));
      }
    } finally {
      attempt.cancel();
      if (identical(_authorization, attempt)) {
        _authorization = null;
        _connectingProvider = null;
        _dav = null;
        if (!_disposed) notifyListeners();
      }
    }
    if (addSeparate && context.mounted) {
      return connect(context, BusyProvider.google);
    }
    return false;
  }

  Future<String?> _authorize(
    BuildContext context,
    AuthorizationCancellation attempt,
    BusyProvider provider,
    AccountEntity? reconnecting,
    bool replaceRegistration,
  ) async {
    bool begin() {
      if (!context.mounted || !_active(attempt)) return false;
      if (provider.isDav) {
        _dav = DavCancellationToken();
      }
      _connectingProvider = provider;
      notifyListeners();
      return _active(attempt);
    }

    Future<NextcloudTrustPolicy?> reviewCertificate(
      NextcloudCertificateException challenge,
      String owner,
    ) => reviewNextcloudCertificate(
      challenge,
      owner,
      (data) => context.mounted && _active(attempt)
          ? showLinuxNextcloudCertificate(context, data)
          : Future.value(null),
      caldavService: provider == BusyProvider.caldav,
    );

    switch (provider) {
      case BusyProvider.google:
      case BusyProvider.microsoft:
        final AuthorizationRequest request;
        if (reconnecting != null && !replaceRegistration) {
          GoogleServiceSelection? selected;
          if (provider == BusyProvider.google) {
            selected = await showGoogleServices(
              context,
              reconnecting.email ?? reconnecting.displayName ?? reconnecting.id,
              (
                calendar: reconnecting.calendarsEnabled,
                tasks: reconnecting.tasksEnabled,
              ),
            );
            if (selected == null || !context.mounted) return null;
          }
          request = AuthorizationRequest.reconnect(
            reconnecting.id,
            googleServices: selected,
          );
        } else {
          final handle = await showRegistrationSetup(
            context,
            ref,
            provider,
            initialGoogleServices:
                reconnecting == null || provider != BusyProvider.google
                ? null
                : (
                    calendar: reconnecting.calendarsEnabled,
                    tasks: reconnecting.tasksEnabled,
                  ),
            accountLabel: reconnecting == null
                ? null
                : reconnecting.email ??
                      reconnecting.displayName ??
                      reconnecting.id,
          );
          if (handle == null) return null;
          request = reconnecting == null
              ? AuthorizationRequest.newConnection(handle)
              : AuthorizationRequest.replace(
                  reconnecting.id,
                  handle,
                  googleServices: provider == BusyProvider.google
                      ? (calendar: handle.calendar, tasks: handle.tasks)
                      : null,
                );
        }
        if (!begin()) return null;
        final repository = ref.read(authRepositoryProvider);
        final authorization = request.withCancellation(attempt);
        final result = provider == BusyProvider.google
            ? await repository.signIn(request: authorization)
            : await repository.signInWithMicrosoft(request: authorization);
        return result.accountId;
      case BusyProvider.appleICloud:
        final input = await showAppleICloudCredentialDialog(
          context,
          fixedEmail: reconnecting?.email ?? reconnecting?.providerAccountId,
        );
        if (input == null || !begin()) return null;
        final service = ref.read(davAccountOnboardingServiceProvider);
        final result = await service.connectAppleICloud(
          reconnectingAccountId: reconnecting?.id,
          email: input.email,
          appSpecificPassword: input.password,
          cancellationToken: _dav,
        );
        return result.accountId;
      case BusyProvider.caldav:
        final input = await showCalDavCredentialDialog(
          context,
          fixedServer: reconnecting?.authority,
          fixedUsername: reconnecting?.providerAccountId,
        );
        if (input == null || !begin()) return null;
        final service = ref.read(davAccountOnboardingServiceProvider);
        final result = await service.connectCalDav(
          reconnectingAccountId: reconnecting?.id,
          serverUrl: input.serverUrl,
          username: input.username,
          password: input.password,
          reviewCertificate: reviewCertificate,
          cancellationToken: _dav,
        );
        return result.accountId;
      case BusyProvider.nextcloud:
        final server = await showNextcloudServerDialog(
          context,
          initialServer: reconnecting?.authority,
        );
        if (server == null || !begin()) return null;
        final service = ref.read(davAccountOnboardingServiceProvider);
        final result = await service.connectNextcloud(
          reconnectingAccountId: reconnecting?.id,
          enteredServer: server,
          reviewCanonicalServer: (entered, canonical) =>
              context.mounted && _active(attempt)
              ? showLinuxNextcloudCanonicalServer(context, entered, canonical)
              : Future.value(false),
          reviewCertificate: reviewCertificate,
          cancellationToken: _dav,
        );
        return result.accountId;
      case BusyProvider.deviceCalendars:
      case BusyProvider.webCal:
        throw StateError(
          'WebCal subscriptions use the calendar subscription dialog.',
        );
    }
  }

  Future<bool> _offerSeparateAccount(
    BuildContext context,
    AccountEntity reconnecting,
  ) async =>
      await showBusyMaxModalDialog<bool>(
        context,
        builder: (dialogContext) => BusyMaxDialogShell(
          title: context.l10n.reconnectGoogleAccount,
          maxWidth: 560,
          actions: [
            BusyMaxPushButton.standard(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.l10n.cancel),
            ),
            BusyMaxPushButton.suggested(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.l10n.addSeparateGoogleAccount),
            ),
          ],
          children: [
            Text(
              context.l10n.reconnectSelectedAccount(
                reconnecting.email ??
                    reconnecting.displayName ??
                    reconnecting.id,
              ),
            ),
            Text(context.l10n.googleIdentityUnverified),
          ],
        ),
      ) ??
      false;

  Future<void> openSharedCalendar(
    BuildContext context,
    AccountEntity account,
  ) async {
    _sharedConsent?.cancel();
    final cancellation = AuthorizationCancellation();
    _sharedConsent = cancellation;
    try {
      final owner = await showBusyMaxTextPrompt(
        context,
        title: context.l10n.openSharedCalendar,
        label: context.l10n.calendarOwnerEmail,
        message: context.l10n.openSharedPrimaryDescription,
        actionLabel: context.l10n.openSharedCalendar,
      );
      if (!context.mounted ||
          cancellation.isCancelled ||
          owner == null ||
          owner.trim().isEmpty) {
        return;
      }
      try {
        final result = await ref
            .read(microsoftSharedCalendarServiceProvider)
            .openPrimaryCalendar(
              accountId: account.id,
              owner: owner,
              cancellation: cancellation,
            );
        if (context.mounted &&
            !cancellation.isCancelled &&
            result.outcome ==
                MicrosoftSharedCalendarOpenOutcome.rangeUnavailable) {
          showMessage(context, context.l10n.scheduleRangeIncomplete);
        }
      } on Object catch (error) {
        if (context.mounted && !cancellation.isCancelled) {
          showMessage(
            context,
            context.l10n.calendarUpdateFailed(
              AccountSettingsFeedback.fromError(context.l10n, error).message,
            ),
          );
        }
      }
    } finally {
      cancellation.cancel();
      if (identical(_sharedConsent, cancellation)) {
        _sharedConsent = null;
      }
    }
  }
}

String _accountConnectionErrorMessage(BuildContext context, Object error) {
  if (error is DavException && error.code == 'DavAccountAlreadyConnected') {
    return context.l10n.accountAlreadyConnected;
  }
  if (error is DavException) {
    return AccountSettingsFeedback.fromError(context.l10n, error).message;
  }
  if (error is NetworkUnavailableException) {
    return context.l10n.networkOfflineTryAgain;
  }
  if (error is OAuthException && error.code == 'OAuthMissingRequiredScope') {
    return context.l10n.registrationGuideGoogleApis;
  }
  return localizedAuthorizationError(context.l10n, error);
}
