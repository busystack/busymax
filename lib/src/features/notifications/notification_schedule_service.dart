import 'dart:convert';

import '../../microsoft_calendar/microsoft_shared_calendar_address.dart';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import 'package:busymax/src/providers/busy_provider.dart';

import '../../calendar_providers/calendar_description.dart';
import '../../core/time/stored_temporal_projection.dart';
import '../../core/time/provider_date_time.dart';
import '../../dav/ical/ical_task_alarm.dart';
import '../../db/app_database.dart';
import '../accounts/data/accounts_repository.dart';
import 'reminder_delivery_policy.dart';

class NotificationScheduleService {
  NotificationScheduleService({
    required AppDatabase database,
    DateTime Function()? nowUtc,
    this.preserveLifecycle = false,
  }) : _database = database,
       _nowUtc = nowUtc ?? (() => DateTime.now().toUtc());

  final AppDatabase _database;
  final DateTime Function() _nowUtc;
  final bool preserveLifecycle;

  Future<bool> rebuildUpcomingEventNotifications(
    String accountId, {
    Set<String>? sourceIds,
  }) => _rebuild(accountId, 'event', sourceIds);

  // A null scope is the account-wide consistency pass. An empty page
  // has no work, including no cleanup of other pages' alarms.
  Future<bool> _rebuild(
    String accountId,
    String sourceType,
    Set<String>? sourceIds,
  ) async {
    if (sourceIds != null && sourceIds.isEmpty) return false;
    final Iterable<List<String>?> scopes = sourceIds == null
        ? [null]
        : sourceIds.toList().slices(400);
    return _database.synchronizeNotifications(
      () => _database.transaction(() async {
        var changed = false;
        for (final ids in scopes) {
          final desired = sourceType == 'event'
              ? await _eventNotifications(accountId, sourceIds: ids)
              : await _taskNotifications(accountId, sourceIds: ids);
          final updated = await _reconcileNotifications(
            accountId: accountId,
            sourceType: sourceType,
            sourceIds: ids,
            notifications: desired.values,
          );
          if (updated) changed = true;
        }
        return changed;
      }),
    );
  }

  Expression<bool> _inScope(Expression<String> column, Iterable<String>? ids) =>
      ids == null ? const Constant(true) : column.isIn(ids);

  Future<Map<String, _PendingNotification>> _eventNotifications(
    String accountId, {
    Iterable<String>? sourceIds,
  }) async {
    final notifications = <String, _PendingNotification>{};
    final events = _database.calendarEvents;
    final sources = _database.calendarSources;
    final query =
        _database.select(events).join([
          innerJoin(sources, sources.id.equalsExp(events.calendarSourceId)),
        ])..where(
          events.accountId.equals(accountId) &
              _inScope(events.id, sourceIds) &
              events.isDeleted.equals(false) &
              events.isCancelled.equals(false) &
              sources.accountId.equals(accountId) &
              sources.provider.equals('device_calendars').not() &
              sources.remindersEnabled.equals(true) &
              sources.isDeleted.equals(false),
        );
    for (final row in await query.get()) {
      final event = row.readTable(events);
      final source = row.readTable(sources);
      final sourceMetadata = _decodeJson(source.rawJson ?? '{}');
      if (sourceMetadata is Map &&
          MicrosoftSharedPrimaryCalendarAddress.parse(
                source.providerCalendarId,
              ) !=
              null &&
          (sourceMetadata['_busymaxOwnerAccessUnavailable'] == true ||
              (event.visibility?.toLowerCase() == 'private' &&
                  sourceMetadata['canViewPrivateItems'] != true))) {
        continue;
      }
      final startUtc = calendarEventStartAsLocal(event)?.toUtc();
      if (startUtc == null) {
        continue;
      }
      final endUtc = calendarEventEndAsLocal(event)?.toUtc();
      final reminders = _eventReminders(
        event,
        source: source,
        startUtc: startUtc,
        endUtc: endUtc,
      );
      for (final reminder in reminders) {
        final reminderAt = reminder.scheduledAtUtc;
        final id = 'event|${event.id}|${reminder.key}';
        notifications[id] = _PendingNotification(
          id: id,
          accountId: accountId,
          sourceType: 'event',
          sourceId: event.id,
          scheduledAtUtc: reminderAt,
          expiresAtUtc: eventReminderExpiry(reminderAt, endUtc ?? startUtc),
          title: event.title,
          body: _eventPreview(event),
        );
      }
    }
    return notifications;
  }

  String? _eventPreview(CalendarEvent event) {
    if (event.provider != BusyProvider.google.storageValue ||
        event.description == null) {
      return event.description ?? event.location;
    }
    try {
      return htmlCalendarDescriptionToPlainText(event.description!);
    } on Object {
      // Preview content is optional; it must never block alarm reconciliation.
      return event.location;
    }
  }

  Future<bool> rebuildUpcomingTaskNotifications(
    String accountId, {
    Set<String>? sourceIds,
  }) => _rebuild(accountId, 'task', sourceIds);

  Future<Map<String, _PendingNotification>> _taskNotifications(
    String accountId, {
    Iterable<String>? sourceIds,
  }) async {
    final notifications = <String, _PendingNotification>{};
    final existing =
        await (_database.select(_database.notificationSchedule)..where(
              (row) =>
                  row.accountId.equals(accountId) &
                  row.sourceType.equals('task') &
                  _inScope(row.sourceId, sourceIds),
            ))
            .get();
    final existingById = {for (final row in existing) row.id: row};
    final existingBySource = <String, List<NotificationScheduleData>>{};
    for (final row in existing) {
      (existingBySource[row.sourceId] ??= []).add(row);
    }
    final account = await (_database.select(
      _database.accounts,
    )..where((row) => row.id.equals(accountId))).getSingleOrNull();
    final provider = account == null
        ? null
        : BusyProviderCodec.requireStorageValue(account.provider);
    final isDav = provider?.isDav == true;
    final tasks = _database.tasks;
    final lists = _database.taskLists;
    final query =
        _database.select(tasks).join([
          innerJoin(
            lists,
            lists.accountId.equalsExp(tasks.accountId) &
                lists.id.equalsExp(tasks.taskListId),
            useColumns: false,
          ),
        ])..where(
          tasks.accountId.equals(accountId) &
              _inScope(tasks.id, sourceIds) &
              tasks.pendingDelete.equals(false) &
              tasks.serverMissing.equals(false) &
              (tasks.deleted.isNull() | tasks.deleted.equals(false)) &
              (tasks.hidden.isNull() | tasks.hidden.equals(false)) &
              lists.remindersEnabled.equals(true) &
              lists.pendingDelete.equals(false) &
              lists.serverMissing.equals(false),
        );
    final alarmsById = <String, (Task, _TaskReminder)>{};
    for (final row in await query.get()) {
      final task = row.readTable(tasks);
      if (!isVisibleTaskProjection(task)) continue;
      if (task.status == 'completed' || task.status == 'cancelled') {
        continue;
      }
      final reminders = isDav
          ? _davTaskReminders(task)
          : _providerTaskReminders(task);
      final baseId = 'task|${task.accountId}|${task.taskListId}|${task.id}';
      for (final reminder in reminders) {
        alarmsById[reminder.key == null ? baseId : '$baseId|${reminder.key}'] =
            (task, reminder);
      }
    }
    for (final entry in alarmsById.entries) {
      final canonicalId = entry.key;
      final (task, reminder) = entry.value;
      // ID replacement preserves the delivery ID for an unchanged alarm.
      // Reserve the canonical IDs of other live alarms before reusing any ID.
      final previous =
          (existingBySource[task.id] ?? const <NotificationScheduleData>[])
              .where(
                (row) =>
                    row.scheduledAtUtc ==
                        reminder.scheduledAtUtc.millisecondsSinceEpoch &&
                    !alarmsById.containsKey(row.id) &&
                    !notifications.containsKey(row.id) &&
                    _matchesPreviousTaskReminderId(row.id, task),
              );
      final id = existingById.containsKey(canonicalId)
          ? canonicalId
          : previous.firstOrNull?.id ?? canonicalId;
      notifications[id] = _PendingNotification(
        id: id,
        accountId: accountId,
        sourceType: 'task',
        sourceId: task.id,
        taskListId: task.taskListId,
        scheduledAtUtc: reminder.scheduledAtUtc,
        expiresAtUtc: taskReminderExpiry(reminder.scheduledAtUtc),
        title: task.title,
        body: task.notes ?? task.bodyContent,
      );
    }
    return notifications;
  }

  /// Validate the alarm itself against the same projection used by rebuilds.
  /// Preserve the original alarm time for snoozes and transferred local IDs.
  /// Repair a changed source immediately, even while sync awaits another page.
  Future<bool> validateAndReconcileReminder(
    NotificationScheduleData row, {
    bool forOpen = false,
  }) async => await _validatedReminder(row, forOpen: forOpen) != null;

  /// Resolves the current list from the matched alarm, including after a
  /// verified local ID replacement. Delivery IDs may retain an old list or ID.
  Future<String?> taskListForOpenReminder(NotificationScheduleData row) async =>
      (await _validatedReminder(row, forOpen: true))?.taskListId;

  Future<_PendingNotification?> _validatedReminder(
    NotificationScheduleData row, {
    required bool forOpen,
  }) => _database.synchronizeNotifications(
    () => _database.transaction(() async {
      final current = await (_database.select(
        _database.notificationSchedule,
      )..where((table) => table.id.equals(row.id))).getSingleOrNull();
      if (current == null ||
          current.generation != row.generation ||
          current.accountId != row.accountId ||
          current.sourceType != row.sourceType ||
          current.sourceId != row.sourceId ||
          current.scheduledAtUtc != row.scheduledAtUtc ||
          !forOpen &&
              (current.dismissedAtUtc != null ||
                  current.expiredAtUtc != null)) {
        return null;
      }
      final account = await (_database.select(
        _database.accounts,
      )..where((table) => table.id.equals(row.accountId))).getSingleOrNull();
      final eligible =
          account != null &&
          accountLocalReminderEligibleStates.contains(account.authState);
      final desired = !eligible
          ? <String, _PendingNotification>{}
          : switch (row.sourceType) {
              'event' => await _eventNotifications(
                row.accountId,
                sourceIds: [row.sourceId],
              ),
              'task' => await _taskNotifications(
                row.accountId,
                sourceIds: [row.sourceId],
              ),
              _ => <String, _PendingNotification>{},
            };
      final reminder = desired[row.id];
      await _reconcileNotifications(
        accountId: row.accountId,
        sourceType: row.sourceType,
        sourceIds: [row.sourceId],
        notifications: desired.values,
      );
      if (reminder != null &&
          reminder.sourceId == row.sourceId &&
          reminder.scheduledAtUtc.millisecondsSinceEpoch ==
              row.scheduledAtUtc) {
        final reconciled = await (_database.select(
          _database.notificationSchedule,
        )..where((table) => table.id.equals(row.id))).getSingleOrNull();
        // Android auto-cancels a body-clicked post before cold reconciliation.
        // Open may reveal its valid source without clearing terminal delivery
        // state. Snooze, Dismiss and delivery still require an actionable row.
        if (reconciled != null &&
            (forOpen || !reminderHasExpired(reconciled, _nowUtc()))) {
          return reminder;
        }
      }
      return null;
    }),
  );

  Future<void> rebuildUpcomingNotifications(String accountId) async {
    await rebuildUpcomingEventNotifications(accountId);
    await rebuildUpcomingTaskNotifications(accountId);
  }

  /// Read-only eligibility for withdrawing a retained, consumed delivery.
  /// Its history must survive temporary collection/account disablement.
  Future<bool> isReminderSourceEligible(NotificationScheduleData row) async {
    final account = await (_database.select(
      _database.accounts,
    )..where((table) => table.id.equals(row.accountId))).getSingleOrNull();
    if (account == null ||
        !accountLocalReminderEligibleStates.contains(account.authState)) {
      return false;
    }
    final desired = switch (row.sourceType) {
      'event' => await _eventNotifications(
        row.accountId,
        sourceIds: [row.sourceId],
      ),
      'task' => await _taskNotifications(
        row.accountId,
        sourceIds: [row.sourceId],
      ),
      _ => <String, _PendingNotification>{},
    };
    return desired[row.id]?.scheduledAtUtc.millisecondsSinceEpoch ==
        row.scheduledAtUtc;
  }

  // Called inside the caller's notification gate and transaction. Report
  // actual mutations so a page without changes need not wake the scheduler.
  Future<bool> _reconcileNotifications({
    required String accountId,
    required String sourceType,
    required Iterable<_PendingNotification> notifications,
    Iterable<String>? sourceIds,
  }) async {
    final desired = {
      for (final notification in notifications) notification.id: notification,
    };
    var changed = false;
    final account = await (_database.select(
      _database.accounts,
    )..where((row) => row.id.equals(accountId))).getSingleOrNull();
    if (account == null) {
      final deleted =
          await (_database.delete(_database.notificationSchedule)..where(
                (row) =>
                    row.accountId.equals(accountId) &
                    row.sourceType.equals(sourceType) &
                    _inScope(row.sourceId, sourceIds),
              ))
              .go();
      return deleted > 0;
    }
    if (!accountLocalReminderEligibleStates.contains(account.authState)) {
      desired.clear();
    }

    final existing =
        await (_database.select(_database.notificationSchedule)..where(
              (row) =>
                  row.accountId.equals(accountId) &
                  row.sourceType.equals(sourceType) &
                  _inScope(row.sourceId, sourceIds),
            ))
            .get();
    if (existing.isEmpty && desired.isEmpty) return false;
    final existingById = {for (final row in existing) row.id: row};
    final registrations = {
      for (final batch in existingById.keys.toList().slices(400))
        for (final mapping in await (_database.select(
          _database.androidNotificationMappings,
        )..where((row) => row.scheduleId.isIn(batch))).get())
          mapping.scheduleId: mapping.generation,
    };
    final temporarilyDisabled = existing.isEmpty
        ? const <String>{}
        : !accountLocalReminderEligibleStates.contains(account.authState)
        ? existing.map((row) => row.sourceId).toSet()
        : await _disabledCollectionSourceIds(accountId, sourceType, sourceIds);
    final updatedAt = DateTime.now().millisecondsSinceEpoch;
    final now = _nowUtc().millisecondsSinceEpoch;

    for (final notification in desired.values) {
      final existingRow = existingById[notification.id];
      final scheduledAt = notification.scheduledAtUtc.millisecondsSinceEpoch;
      final expiresAt = notification.expiresAtUtc.millisecondsSinceEpoch;
      if (existingRow != null) {
        if (existingRow.scheduledAtUtc == scheduledAt &&
            existingRow.expiresAtUtc == expiresAt &&
            existingRow.sourceId == notification.sourceId &&
            existingRow.title == notification.title &&
            existingRow.body == notification.body) {
          continue;
        }
        changed = true;
        final resetLifecycle =
            !preserveLifecycle &&
            _shouldResetLifecycle(
              existingRow,
              scheduledAtUtc: scheduledAt,
              nowUtc: now,
            );
        await (_database.update(_database.notificationSchedule)..where(
              (row) =>
                  row.id.equals(notification.id) &
                  row.accountId.equals(accountId),
            ))
            .write(
              NotificationScheduleCompanion(
                generation: existingRow.scheduledAtUtc != scheduledAt
                    ? Value(const Uuid().v4())
                    : const Value.absent(),
                sourceId: Value(notification.sourceId),
                scheduledAtUtc: Value(scheduledAt),
                expiresAtUtc: Value(expiresAt),
                expiredAtUtc: resetLifecycle
                    ? const Value(null)
                    : const Value.absent(),
                deferredUntilUtc: resetLifecycle
                    ? const Value(null)
                    : const Value.absent(),
                title: Value(notification.title),
                body: Value(notification.body),
                sentAtUtc: resetLifecycle
                    ? const Value(null)
                    : const Value.absent(),
                dismissedAtUtc: resetLifecycle
                    ? const Value(null)
                    : const Value.absent(),
                snoozedUntilUtc: resetLifecycle
                    ? const Value(null)
                    : const Value.absent(),
                updatedAtLocal: Value(updatedAt),
              ),
            );
        continue;
      }

      changed = true;
      await _database
          .into(_database.notificationSchedule)
          .insert(
            NotificationScheduleCompanion.insert(
              id: notification.id,
              generation: Value(const Uuid().v4()),
              accountId: notification.accountId,
              sourceType: notification.sourceType,
              sourceId: notification.sourceId,
              scheduledAtUtc: scheduledAt,
              expiresAtUtc: Value(expiresAt),
              expiredAtUtc: Value(expiresAt <= now ? now : null),
              title: notification.title,
              body: Value(notification.body),
              createdAtLocal: updatedAt,
              updatedAtLocal: updatedAt,
            ),
          );
    }

    // Expiry and catch-up consolidation are durable delivery decisions. They
    // never change the source item, and rebuilding cannot revive them.
    final candidates =
        await (_database.select(_database.notificationSchedule)..where(
              (row) =>
                  row.accountId.equals(accountId) &
                  row.sourceType.equals(sourceType) &
                  _inScope(row.sourceId, sourceIds) &
                  row.sentAtUtc.isNull() &
                  row.dismissedAtUtc.isNull() &
                  row.expiredAtUtc.isNull(),
            ))
            .get();
    final missedBySource = <String, List<NotificationScheduleData>>{};
    for (final row in candidates) {
      if (!desired.containsKey(row.id)) continue;
      if (reminderHasExpired(row, _nowUtc())) {
        changed = true;
        await (_database.update(_database.notificationSchedule)
              ..where((table) => table.id.equals(row.id)))
            .write(NotificationScheduleCompanion(expiredAtUtc: Value(now)));
      } else if (row.snoozedUntilUtc == null && row.scheduledAtUtc <= now) {
        (missedBySource[row.sourceId] ??= []).add(row);
      }
    }
    for (final missed in missedBySource.values) {
      missed.sort((a, b) => b.scheduledAtUtc.compareTo(a.scheduledAtUtc));
      for (final row in missed.skip(1)) {
        changed = true;
        await (_database.update(_database.notificationSchedule)
              ..where((table) => table.id.equals(row.id)))
            .write(NotificationScheduleCompanion(expiredAtUtc: Value(now)));
      }
    }

    for (final row in existing) {
      if (desired.containsKey(row.id)) {
        continue;
      }
      if (row.sentAtUtc != null ||
          row.snoozedUntilUtc != null ||
          row.dismissedAtUtc != null ||
          row.expiredAtUtc != null ||
          registrations[row.id] == row.generation ||
          temporarilyDisabled.contains(row.sourceId)) {
        // Keep consumed history and in-flight identity through disablement.
        // An Android registration may have fired without a sent observation
        // yet. Native reconciliation must observe/withdraw it before cleanup
        // can discard an unsent row. A registration alone is not submission.
        // The desktop scheduler watches this table. Even an equal-value
        // UPDATE emits again in Drift and would keep an overdue disabled
        // reminder reconciling itself indefinitely.
        if (row.title.isNotEmpty || row.body != null) {
          changed = true;
          await (_database.update(
            _database.notificationSchedule,
          )..where((table) => table.id.equals(row.id))).write(
            const NotificationScheduleCompanion(
              title: Value(''),
              body: Value(null),
            ),
          );
        }
        continue;
      }
      changed = true;
      await (_database.delete(
        _database.notificationSchedule,
      )..where((table) => table.id.equals(row.id))).go();
    }
    return changed;
  }

  Future<Set<String>> _disabledCollectionSourceIds(
    String accountId,
    String sourceType,
    Iterable<String>? sourceIds,
  ) async {
    if (sourceType == 'event') {
      final events = _database.calendarEvents;
      final sources = _database.calendarSources;
      final query =
          _database.select(events).join([
            innerJoin(sources, sources.id.equalsExp(events.calendarSourceId)),
          ])..where(
            events.accountId.equals(accountId) &
                _inScope(events.id, sourceIds) &
                sources.remindersEnabled.equals(false) &
                sources.isDeleted.equals(false),
          );
      return {for (final row in await query.get()) row.readTable(events).id};
    }
    final tasks = _database.tasks;
    final lists = _database.taskLists;
    final query =
        _database.select(tasks).join([
          innerJoin(
            lists,
            lists.accountId.equalsExp(tasks.accountId) &
                lists.id.equalsExp(tasks.taskListId),
          ),
        ])..where(
          tasks.accountId.equals(accountId) &
              _inScope(tasks.id, sourceIds) &
              lists.remindersEnabled.equals(false) &
              lists.pendingDelete.equals(false) &
              lists.serverMissing.equals(false),
        );
    return {for (final row in await query.get()) row.readTable(tasks).id};
  }
}

List<_TaskReminder> _providerTaskReminders(Task task) {
  if (task.microsoftIsReminderOn != true) return const [];
  final reminderAt = providerDateTimeAsUtcInstant(
    task.microsoftReminderDateTime,
    task.microsoftReminderTimeZone,
  );
  return reminderAt == null
      ? const []
      : [_TaskReminder(key: null, scheduledAtUtc: reminderAt)];
}

List<_TaskReminder> _davTaskReminders(Task task) {
  final startUtc = _davTaskTemporalUtc(task.providerMetadataJson, 'start');
  final dueUtc = _davTaskTemporalUtc(task.providerMetadataJson, 'due');
  List<IcalTaskAlarm> alarms;
  try {
    alarms = decodeIcalTaskAlarms(task.taskAlarmsJson);
  } on Object {
    alarms = const [];
  }
  final result = <_TaskReminder>[];
  var usesLegacyId = true;
  for (var index = 0; index < alarms.length; index += 1) {
    final alarm = alarms[index];
    if (alarm.action != 'DISPLAY' && alarm.action != 'AUDIO') continue;
    final reference = alarm.isRelatedToDue ? dueUtc : startUtc;
    final scheduledAt =
        alarm.absoluteUtc ??
        (alarm.relativeOffset == null || reference == null
            ? null
            : reference.add(alarm.relativeOffset!));
    if (scheduledAt == null) continue;
    final repeatInterval = alarm.repeatInterval;
    final repeatCount = repeatInterval == null ? 0 : alarm.repeatCount ?? 0;
    for (var repetition = 0; repetition <= repeatCount; repetition += 1) {
      result.add(
        _TaskReminder(
          key: usesLegacyId
              ? null
              : repetition == 0
              ? 'dav-$index'
              : 'dav-$index-repeat-$repetition',
          scheduledAtUtc: scheduledAt.add(
            (repeatInterval ?? Duration.zero) * repetition,
          ),
        ),
      );
      usesLegacyId = false;
    }
  }
  if (result.isNotEmpty) return result;
  return _providerTaskReminders(task);
}

DateTime? _davTaskTemporalUtc(String? metadataJson, String prefix) {
  if (metadataJson == null || metadataJson.isEmpty) return null;
  final decoded = _decodeJson(metadataJson);
  if (decoded is! Map) return null;
  final exact = decoded['${prefix}Utc'];
  final native =
      decoded['native${prefix[0].toUpperCase()}${prefix.substring(1)}'];
  if (native is! Map) return null;
  final raw = native['raw'];
  final kind = native['kind'];
  if (kind != 'floatingDateTime' && kind != 'date' && exact is String) {
    return DateTime.tryParse(exact)?.toUtc();
  }
  if (raw is! String || kind is! String) return null;
  final match = RegExp(
    r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(?:Z)?)?$',
  ).firstMatch(raw);
  if (match == null) return null;
  int part(int index) => int.tryParse(match.group(index) ?? '') ?? 0;
  final wall = DateTime(part(1), part(2), part(3), part(4), part(5), part(6));
  if (kind == 'utcDateTime') {
    return DateTime.utc(
      wall.year,
      wall.month,
      wall.day,
      wall.hour,
      wall.minute,
      wall.second,
    );
  }
  if (kind == 'tzidDateTime') {
    final timeZoneId = native['timeZoneId'];
    final isoWall =
        '${wall.year.toString().padLeft(4, '0')}-'
        '${wall.month.toString().padLeft(2, '0')}-'
        '${wall.day.toString().padLeft(2, '0')}T'
        '${wall.hour.toString().padLeft(2, '0')}:'
        '${wall.minute.toString().padLeft(2, '0')}:'
        '${wall.second.toString().padLeft(2, '0')}';
    return providerDateTimeAsUtcInstant(isoWall, timeZoneId?.toString());
  }
  return wall.toUtc();
}

final class _TaskReminder {
  const _TaskReminder({required this.key, required this.scheduledAtUtc});

  final String? key;
  final DateTime scheduledAtUtc;
}

bool _shouldResetLifecycle(
  NotificationScheduleData existing, {
  required int scheduledAtUtc,
  required int nowUtc,
}) {
  if (existing.scheduledAtUtc == scheduledAtUtc) {
    return false;
  }

  final alreadyHandled =
      existing.sentAtUtc != null ||
      existing.dismissedAtUtc != null ||
      existing.expiredAtUtc != null;
  final legacyPastDueReminder =
      alreadyHandled &&
      existing.scheduledAtUtc <= nowUtc &&
      scheduledAtUtc <= nowUtc;
  return !legacyPastDueReminder;
}

class _PendingNotification {
  const _PendingNotification({
    required this.id,
    required this.accountId,
    required this.sourceType,
    required this.sourceId,
    required this.scheduledAtUtc,
    required this.expiresAtUtc,
    required this.title,
    this.body,
    this.taskListId,
  });

  final String id;
  final String accountId;
  final String sourceType;
  final String sourceId;
  final DateTime scheduledAtUtc;
  final DateTime expiresAtUtc;
  final String title;
  final String? body;
  final String? taskListId;
}

bool _matchesPreviousTaskReminderId(String scheduleId, Task task) {
  final currentListPrefix = 'task|${task.accountId}|${task.taskListId}|';
  if (scheduleId.startsWith(currentListPrefix)) {
    // The schedule row already points to task.id. Acknowledgement can update
    // that reference while preserving the original delivery key in this list.
    final itemAndAlarm = scheduleId.substring(currentListPrefix.length);
    final separator = itemAndAlarm.indexOf('|');
    if (separator == -1 ||
        _taskAlarmSuffix.hasMatch(itemAndAlarm.substring(separator))) {
      return true;
    }
  }
  final metadata = _decodeJson(task.providerMetadataJson ?? '{}');
  final aliases = metadata is Map ? metadata['_busymaxTaskIdAliases'] : null;
  final previousLists = metadata is Map
      ? metadata['_busymaxTaskPreviousListIds']
      : null;
  for (final id in [
    task.id,
    if (aliases is List) ...aliases.whereType<String>(),
  ]) {
    for (final list in [
      if (previousLists is List) ...previousLists.whereType<String>(),
    ]) {
      final base = 'task|${task.accountId}|$list|$id';
      if (_matchesTaskAlarmId(scheduleId, base)) return true;
    }
    // A locally created task can retain its alarm across acknowledgement of
    // both its temporary list and its temporary task ID.
    final temporaryListPrefix = 'task|${task.accountId}|local-tasklist-';
    if (id.startsWith('local-task-') &&
        scheduleId.startsWith(temporaryListPrefix)) {
      final rest = scheduleId.substring(temporaryListPrefix.length);
      final separator = rest.indexOf('|');
      if (separator != -1) {
        final previousId = rest.substring(separator + 1);
        if (_matchesTaskAlarmId(previousId, id)) return true;
      }
    }
  }
  return false;
}

final _taskAlarmSuffix = RegExp(r'^\|dav-\d+(?:-repeat-\d+)?$');

bool _matchesTaskAlarmId(String id, String base) =>
    id == base ||
    id.startsWith(base) && _taskAlarmSuffix.hasMatch(id.substring(base.length));

List<_EventReminder> _eventReminders(
  CalendarEvent event, {
  required DateTime startUtc,
  required DateTime? endUtc,
  CalendarSource? source,
}) {
  final raw = event.remindersJson;
  if (raw == null || raw.isEmpty) {
    return const [];
  }
  final provider = BusyProviderCodec.requireStorageValue(event.provider);
  final decoded = _decodeJson(raw);
  if (provider == BusyProvider.microsoft && decoded is Map) {
    final map = decoded.cast<String, Object?>();
    final enabled = map['isReminderOn'] == true;
    final minutes = map['reminderMinutesBeforeStart'];
    return enabled && minutes is int
        ? [
            _EventReminder(
              key: '$minutes',
              scheduledAtUtc: startUtc.subtract(Duration(minutes: minutes)),
              relevantUntilUtc: startUtc,
            ),
          ]
        : const [];
  }
  if (provider == BusyProvider.google && decoded is Map) {
    final map = decoded.cast<String, Object?>();
    if (map['useDefault'] == true) {
      return _minuteReminders(
        _googleDefaultReminderMinutes(source),
        startUtc: startUtc,
      );
    }
    final overrides = map['overrides'];
    if (overrides is! List) {
      return const [];
    }
    return _minuteReminders([
      for (final item in overrides)
        if (item is Map && item['method'] == 'popup' && item['minutes'] is int)
          item['minutes'] as int,
    ], startUtc: startUtc);
  }
  if ((provider == BusyProvider.appleICloud ||
          provider == BusyProvider.nextcloud ||
          provider == BusyProvider.caldav ||
          provider == BusyProvider.webCal) &&
      decoded is Map) {
    return _davEventReminders(
      decoded.cast<String, Object?>(),
      startUtc: startUtc,
      endUtc: endUtc,
    );
  }
  return const [];
}

List<_EventReminder> _minuteReminders(
  Iterable<int> minutes, {
  required DateTime startUtc,
}) {
  return [
    for (final value in minutes.toSet())
      _EventReminder(
        key: '$value',
        scheduledAtUtc: startUtc.subtract(Duration(minutes: value)),
        relevantUntilUtc: startUtc,
      ),
  ];
}

List<_EventReminder> _davEventReminders(
  Map<String, Object?> reminderData, {
  required DateTime startUtc,
  required DateTime? endUtc,
}) {
  if (reminderData['davEditableRows'] case final List rows) {
    return _minuteReminders([
      for (final row in rows)
        if (row is Map && row['minutes'] is int && (row['minutes'] as int) >= 0)
          row['minutes'] as int,
    ], startUtc: startUtc);
  }
  final rawAlarms = reminderData['alarms'];
  if (rawAlarms is List) {
    final result = <_EventReminder>[];
    for (var index = 0; index < rawAlarms.length; index += 1) {
      final rawAlarm = rawAlarms[index];
      if (rawAlarm is! Map) continue;
      try {
        final alarm = IcalTaskAlarm.fromJson(rawAlarm.cast<String, Object?>());
        if (alarm.action != 'DISPLAY' && alarm.action != 'AUDIO') continue;
        final absolute = alarm.absoluteUtc;
        final relative = alarm.relativeOffset;
        final reference = alarm.isRelatedToDue ? endUtc : startUtc;
        final scheduledAt =
            absolute ??
            (relative == null || reference == null
                ? null
                : reference.add(relative));
        if (scheduledAt != null) {
          final repeatInterval = alarm.repeatInterval;
          final repeatCount = repeatInterval == null
              ? 0
              : alarm.repeatCount ?? 0;
          for (var repetition = 0; repetition <= repeatCount; repetition += 1) {
            final repeatedAt = scheduledAt.add(
              (repeatInterval ?? Duration.zero) * repetition,
            );
            final referenceUntil = alarm.isRelatedToDue ? endUtc : startUtc;
            final relevantUntil =
                referenceUntil != null && referenceUntil.isAfter(repeatedAt)
                ? referenceUntil
                : repeatedAt;
            result.add(
              _EventReminder(
                key: repetition == 0
                    ? 'dav-$index'
                    : 'dav-$index-repeat-$repetition',
                scheduledAtUtc: repeatedAt.toUtc(),
                relevantUntilUtc: relevantUntil,
              ),
            );
          }
        }
      } on Object {
        // Unsupported alarms remain losslessly stored with the event.
      }
    }
    return result;
  }

  final legacyMinutes = reminderData['minutes'];
  if (legacyMinutes is! List) return const [];
  return [
    for (final value in legacyMinutes)
      if (value is int)
        _EventReminder(
          key: 'dav-minutes-$value',
          scheduledAtUtc: startUtc.subtract(Duration(minutes: value)),
          relevantUntilUtc: startUtc,
        ),
  ];
}

Object? _decodeJson(String raw) {
  try {
    return jsonDecode(raw);
  } on Object {
    return null;
  }
}

List<int> _googleDefaultReminderMinutes(CalendarSource? source) {
  final raw = source?.rawJson;
  if (raw == null || raw.isEmpty) {
    return const [];
  }

  final decoded = _decodeJson(raw);
  if (decoded is! Map) {
    return const [];
  }

  final reminders = decoded['defaultReminders'];
  if (reminders is! List) {
    return const [];
  }

  return [
    for (final item in reminders)
      if (item is Map && item['method'] == 'popup' && item['minutes'] is int)
        item['minutes'] as int,
  ];
}

final class _EventReminder {
  const _EventReminder({
    required this.key,
    required this.scheduledAtUtc,
    required this.relevantUntilUtc,
  });

  final String key;
  final DateTime scheduledAtUtc;
  final DateTime relevantUntilUtc;
}
