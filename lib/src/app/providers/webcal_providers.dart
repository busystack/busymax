import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../webcal/webcal_http_client.dart';
import '../../webcal/webcal_subscription_service.dart';
import 'notification_providers.dart';
import 'runtime_providers.dart';

final webCalHttpTransportProvider = Provider<WebCalHttpTransport>(
  (ref) => IoWebCalHttpTransport(),
);

final webCalSubscriptionServiceProvider = Provider<WebCalSubscriptionService>((
  ref,
) {
  return WebCalSubscriptionService(
    database: ref.watch(databaseProvider),
    secretStore: ref.watch(secretStoreProvider),
    httpTransport: ref.watch(webCalHttpTransportProvider),
    onNotificationScheduleChanged: () =>
        ref.read(notificationReconcilerProvider).reconcile(),
  );
});

final webCalSubscriptionsProvider =
    StreamProvider<List<WebCalSubscriptionEntity>>((ref) {
      return ref.watch(webCalSubscriptionServiceProvider).watchSubscriptions();
    });
