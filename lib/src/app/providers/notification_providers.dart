import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/time/provider_date_time.dart';
import '../../core/time/stored_temporal_projection.dart';
import '../../db/app_database.dart';
import '../../features/notifications/desktop_notification_service.dart';
import '../../features/notifications/notification_cancellation_queue.dart';
import '../../features/notifications/notification_reconciler.dart';
import '../../features/notifications/notification_schedule_service.dart';
import '../../features/notifications/notification_scheduler.dart';
import '../../features/notifications/operational_notification_coordinator.dart';
import '../../platform/common/desktop_services.dart';
import '../../schedule/schedule_commands.dart';
import '../app_settings.dart';
import 'desktop_providers.dart';
import 'runtime_providers.dart';

final desktopNotificationBackendProvider = Provider<DesktopNotificationBackend>(
  (ref) => const DisabledDesktopNotificationBackend(),
);

final desktopNotificationReadinessProvider =
    StateProvider<DesktopNotificationReadiness>(
      (ref) => const DesktopNotificationReadiness.initializing(),
    );

// Survives scheduler invalidation, settings changes and backend replacement.
final notificationCancellationQueueProvider =
    Provider<NotificationCancellationQueue>(
      (ref) => NotificationCancellationQueue(),
    );

final desktopNotificationServiceProvider = Provider<DesktopNotificationService>(
  (ref) {
    final settings = ref.watch(appSettingsControllerProvider);
    final window = ref.watch(desktopWindowServiceProvider);
    final navigation = ref.watch(desktopNavigationServiceProvider);
    var disposed = false;
    ref.onDispose(() => disposed = true);
    return DesktopNotificationService(
      backend: ref.watch(desktopNotificationBackendProvider),
      cancellationQueue: ref.watch(notificationCancellationQueueProvider),
      settings: settings,
      locale: settings.locale,
      deliveryAllowed: () =>
          !disposed &&
          ref.read(desktopNotificationReadinessProvider).permissionGranted !=
              false,
      onDeliveryStateChanged: (succeeded) {
        if (disposed) return;
        final previous = ref.read(desktopNotificationReadinessProvider);
        ref
            .read(desktopNotificationReadinessProvider.notifier)
            .state = DesktopNotificationReadiness(
          succeeded
              ? DesktopNotificationReadinessState.available
              : previous.state,
          permissionGranted: previous.permissionGranted,
          deliveryFailed: !succeeded,
          diagnosticCode: succeeded ? null : 'native-submission-failed',
        );
      },
      onRoutedNotification: (payload) async {
        await window.showWindow();
        navigation.open(
          payload['notificationRoute'] == 'due-today'
              ? DesktopNavigationDestination.tasks
              : DesktopNavigationDestination.settings,
          notificationPayload: payload,
        );
      },
      onReconnectActivated: (id) async {
        await window.showWindow();
        navigation.open(
          DesktopNavigationDestination.settings,
          reconnectAccountId: id,
        );
      },
      onDestinationActivated: (destination) async {
        await window.showWindow();
        navigation.open(destination);
      },
    );
  },
);

final operationalNotificationTransportProvider =
    Provider<OperationalNotificationTransport>((ref) {
      final desktop = ref.watch(desktopNotificationServiceProvider);
      return OperationalNotificationTransport(
        deliver: desktop.deliverOperationalIssue,
        cancel: desktop.cancelReminder,
      );
    });

final operationalNotificationCoordinatorProvider =
    Provider<OperationalNotificationCoordinator>((ref) {
      final coordinator = OperationalNotificationCoordinator(
        database: ref.watch(databaseProvider),
        settings: () => ref.read(appSettingsControllerProvider),
        transport: () => ref.read(operationalNotificationTransportProvider),
      );
      ref.listen(
        appSettingsControllerProvider,
        (previous, next) => coordinator.settingsChanged(
          withdraw:
              previous?.notificationDetailLevel !=
                      next.notificationDetailLevel &&
                  next.notificationDetailLevel ==
                      NotificationDetailLevel.private ||
              previous?.localeTag != next.localeTag,
          releaseDeferred:
              previous?.quietHoursEnabled != next.quietHoursEnabled ||
              previous?.quietHoursStart != next.quietHoursStart ||
              previous?.quietHoursEnd != next.quietHoursEnd,
        ),
      );
      ref.onDispose(coordinator.stop);
      return coordinator;
    });

final operationalNotificationReporterProvider =
    Provider<OperationalNotificationReporter>(
      (ref) => ref.watch(operationalNotificationCoordinatorProvider),
    );

// This handler outlives individual schedulers, so a visible Linux notification
// can route to the current scheduler even after an explicit invalidation.
final _reminderActionHandlerProvider = Provider<ScheduledReminderActionHandler>(
  (ref) =>
      (row, action) => ref
          .read(notificationSchedulerProvider)
          .handleReminderAction(row, action),
);

final Provider<NotificationScheduler> notificationSchedulerProvider =
    Provider<NotificationScheduler>((ref) {
      ref.watch(operationalNotificationCoordinatorProvider).start();
      final database = ref.watch(databaseProvider);
      final timeZoneSource = ref.watch(localTimeZoneSourceProvider);
      var disposed = false;
      String? previousZone;
      Duration? previousOffset;
      late final NotificationScheduler scheduler;
      scheduler = NotificationScheduler(
        database: database,
        notifications: ref.read(desktopNotificationServiceProvider),
        beforeCheck: () async {
          final zone = await timeZoneSource.currentIanaTimeZone();
          if (disposed) return;
          final offset = DateTime.now().timeZoneOffset;
          if (zone == previousZone && offset == previousOffset) return;
          await scheduler.localTimeChanged();
          if (disposed) return;
          final schedules = NotificationScheduleService(
            database: database,
            preserveLifecycle: true,
          );
          for (final account
              in await database.select(database.accounts).get()) {
            if (disposed) return;
            await schedules.rebuildUpcomingNotifications(account.id);
          }
          previousZone = zone;
          previousOffset = offset;
        },
        // Read the independent router without making it a dependency of the
        // scheduler it resolves when an action arrives.
        onReminderAction: ref.read(_reminderActionHandlerProvider),
        onNotificationActivated: (row) => _openNotificationSource(ref, row),
        onUnavailable: () => _reportNotificationUnavailable(ref),
      );
      ref.listen(desktopNotificationServiceProvider, (_, notifications) {
        scheduler.updateNotifications(notifications);
      });
      ref.listen(desktopNotificationReadinessProvider, (previous, next) {
        if (previous?.permissionGranted != next.permissionGranted) {
          scheduler.updateNotifications(
            ref.read(desktopNotificationServiceProvider),
          );
        }
      });
      scheduler.start();
      ref.onDispose(() {
        disposed = true;
        scheduler.stop();
      });
      return scheduler;
    });

final notificationReconcilerProvider = Provider<NotificationReconciler>(
  (ref) => CallbackNotificationReconciler(() async {
    await ref.read(notificationSchedulerProvider).checkNow();
    await ref.read(operationalNotificationCoordinatorProvider).reconcile();
  }),
);

final notificationSourceUnavailableProvider = StateProvider<int>((ref) => 0);

Future<void> _reportNotificationUnavailable(Ref ref) async {
  final counter = ref.read(notificationSourceUnavailableProvider.notifier);
  counter.state++;
  await ref.read(desktopWindowServiceProvider).showWindow();
}

final _notificationOpenSequenceProvider = StateProvider<int>((ref) => 0);

Future<void> _openNotificationSource(
  Ref ref,
  NotificationScheduleData row,
) async {
  return switch (row.sourceType) {
    'event' => _openEventNotification(ref, row),
    'task' => _openTaskNotification(ref, row),
    _ => ref.read(desktopWindowServiceProvider).showWindow(),
  };
}

Future<void> _openEventNotification(
  Ref ref,
  NotificationScheduleData row,
) async {
  final database = ref.read(databaseProvider);
  final event =
      await (database.select(database.calendarEvents)..where(
            (table) =>
                table.accountId.equals(row.accountId) &
                table.id.equals(row.sourceId) &
                table.isDeleted.equals(false) &
                table.isCancelled.equals(false),
          ))
          .getSingleOrNull();
  if (event == null) {
    await _reportNotificationUnavailable(ref);
    return;
  }

  await _openScheduleItemFromNotification(
    ref,
    kind: ScheduleWorkspaceCommandKind.openCalendarEvent,
    date: calendarEventStartAsLocal(event),
    accountId: event.accountId,
    sourceId: event.calendarSourceId,
    itemId: event.id,
  );
}

Future<void> _openTaskNotification(
  Ref ref,
  NotificationScheduleData row,
) async {
  final database = ref.read(databaseProvider);
  final task =
      await (database.select(database.tasks)
            ..where(
              (table) =>
                  table.accountId.equals(row.accountId) &
                  table.id.equals(row.sourceId) &
                  table.pendingDelete.equals(false),
            )
            ..limit(1))
          .getSingleOrNull();
  if (task == null) {
    await _reportNotificationUnavailable(ref);
    return;
  }

  await _openScheduleItemFromNotification(
    ref,
    kind: ScheduleWorkspaceCommandKind.openTask,
    date: _taskCommandDate(task),
    accountId: task.accountId,
    sourceId: task.taskListId,
    itemId: task.id,
  );
}

Future<void> _openScheduleItemFromNotification(
  Ref ref, {
  required ScheduleWorkspaceCommandKind kind,
  required DateTime? date,
  required String accountId,
  required String sourceId,
  required String itemId,
}) async {
  await ref.read(desktopWindowServiceProvider).showWindow();
  final sequenceController = ref.read(
    _notificationOpenSequenceProvider.notifier,
  );
  final sequence = sequenceController.state + 1;
  sequenceController.state = sequence;
  ref
      .read(scheduleWorkspaceCommandProvider.notifier)
      .state = ScheduleWorkspaceCommand(
    kind,
    sequence,
    date: date,
    accountId: accountId,
    sourceId: sourceId,
    itemId: itemId,
  );
  ref
      .read(desktopNavigationServiceProvider)
      .open(DesktopNavigationDestination.schedule);
}

DateTime? _taskCommandDate(Task task) {
  return providerDateTimeAsLocal(
        task.microsoftDueDateTime,
        task.microsoftDueTimeZone,
      ) ??
      providerDateTimeAsLocal(
        task.microsoftReminderDateTime,
        task.microsoftReminderTimeZone,
      ) ??
      taskDueAsLocal(task);
}
