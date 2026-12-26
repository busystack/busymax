import 'dart:async';

import 'package:busymax/src/core/secrets/secret_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../config/build_config.dart';
import '../../core/http/native_terminating_http_client.dart';
import '../../db/app_database.dart';
import '../../features/connectivity/network_connectivity_service.dart';
import '../../features/feedback/data/feedback_api_client.dart';
import '../../features/maps/data/location_resolution_repository.dart';
import '../../features/sync/account_sync_operations.dart';
import '../../google_tasks/http/retrying_http_client.dart';
import '../../platform/common/desktop_services.dart';

final buildConfigProvider = Provider<BuildConfig>(
  (ref) => BuildConfig.fromEnvironment(),
);

final locationResolutionRepositoryProvider =
    Provider<LocationResolutionRepository>(
      (ref) => LocationResolutionRepository(ref.watch(databaseProvider)),
    );
final databaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase.open();
  ref.onDispose(database.close);
  return database;
});

final secureStorageProvider = Provider<FlutterSecureStorage>(
  (ref) => const FlutterSecureStorage(),
);

final networkConnectivityMonitorProvider = Provider<NetworkConnectivityMonitor>(
  (ref) {
    final monitor = NetworkConnectivityMonitor();
    ref.onDispose(() => unawaited(monitor.dispose()));
    return monitor;
  },
);

final networkAvailabilityProvider = StreamProvider<NetworkAvailability>((ref) {
  return ref.watch(networkConnectivityMonitorProvider).watch();
});

final baseHttpClientProvider = Provider<http.Client>((ref) {
  final client = ConnectivityAwareHttpClient(
    inner: NativeTerminatingHttpClient(),
    requireNetwork: ref
        .watch(networkConnectivityMonitorProvider)
        .requireNetwork,
  );
  ref.onDispose(client.close);
  return client;
});

final retryingHttpClientProvider = Provider<http.Client>((ref) {
  return RetryingHttpClient(inner: ref.watch(baseHttpClientProvider));
});

final feedbackSubmissionServiceProvider = Provider<FeedbackSubmissionService>((
  ref,
) {
  final config = ref.watch(buildConfigProvider);
  return FeedbackApiClient(
    httpClient: ref.watch(baseHttpClientProvider),
    endpoint: Uri.parse(config.feedbackEndpoint),
  );
});

final secretStoreProvider = Provider<SecretStore>((ref) {
  return SecureSecretStore(ref.watch(secureStorageProvider));
});

final localTimeZoneSourceProvider = Provider<LocalTimeZoneSource>(
  (ref) => const FixedLocalTimeZoneSource('Etc/UTC'),
);

final androidLocalTimeZoneStateProvider = StateProvider<String>(
  (ref) => 'Etc/UTC',
);
final androidSystemUses24HourProvider = StateProvider<bool>((ref) => false);

final localTimeZoneProvider = Provider<String>(
  (ref) => ref.watch(androidLocalTimeZoneStateProvider),
);

final crossEngineAccountGateProvider = Provider<CrossEngineAccountGate>(
  (ref) => const InProcessAccountGate(),
);
