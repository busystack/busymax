import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../platform/common/desktop_services.dart';

final desktopWindowServiceProvider = Provider<DesktopWindowService>(
  (ref) => const NoOpDesktopWindowService(),
);

/// Sanitized platform adapter health only; never contains menu labels or user
/// content.
final desktopTrayDiagnosticProvider = StateProvider<String?>((ref) => null);

final linuxWindowServiceProvider = desktopWindowServiceProvider;

final desktopActivationServiceProvider = Provider<DesktopActivationService>(
  (ref) => const NoOpDesktopActivationService(),
);

final externalCalendarOpenServiceProvider = desktopActivationServiceProvider;

final desktopAutostartServiceProvider = Provider<DesktopAutostartService>(
  (ref) => const UnavailableDesktopAutostartService(),
);

final linuxAutostartServiceProvider = desktopAutostartServiceProvider;

final launchAtLoginStateProvider = FutureProvider<DesktopAutostartState>(
  (ref) => ref.watch(desktopAutostartServiceProvider).state(),
);

final launchAtLoginEnabledProvider = FutureProvider<bool>(
  (ref) async => (await ref.watch(launchAtLoginStateProvider.future)).isEnabled,
);

final launchAtLoginControllerProvider =
    StateNotifierProvider<LaunchAtLoginController, bool>(
      (ref) => LaunchAtLoginController(ref),
    );

/// Serializes changes across Settings instances, including the state readback.
class LaunchAtLoginController extends StateNotifier<bool> {
  LaunchAtLoginController(this._ref) : super(false);

  final Ref _ref;

  Future<void> setEnabled(bool enabled) async {
    if (state) return;
    state = true;
    try {
      await _ref.read(desktopAutostartServiceProvider).setEnabled(enabled);
    } finally {
      if (mounted) {
        _ref.invalidate(launchAtLoginStateProvider);
        try {
          await _ref.read(launchAtLoginStateProvider.future);
        } on Object {
          // The read provider exposes this failure separately from write errors.
        } finally {
          if (mounted) state = false;
        }
      }
    }
  }
}

final desktopNavigationServiceProvider = Provider<DesktopNavigationService>((
  ref,
) {
  final service = QueuedDesktopNavigationService();
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

final systemAppearanceSourceProvider = Provider<SystemAppearanceSource>((ref) {
  throw StateError('A platform SystemAppearanceSource was not configured.');
});
