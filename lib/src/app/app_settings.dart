import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../l10n/app_locale.dart';
import '../l10n/first_day_of_week.dart';
import '../l10n/time_format.dart';

export '../l10n/first_day_of_week.dart' show BusyMaxFirstDayOfWeekPreference;
export '../l10n/time_format.dart' show BusyMaxTimeFormatPreference;
import '../core/logging/redacting_logger.dart';
import '../schedule/schedule_sidebar_order.dart';
import '../schedule/schedule_view_mode.dart';

enum BusyMaxThemeFamily { yaru }

enum BusyMaxThemeModePreference { system, light, dark }

enum NotificationDetailLevel { private, normal }

class CreationDestination {
  const CreationDestination({required this.accountId, required this.id});

  final String accountId;
  final String id;

  factory CreationDestination.fromJson(Object? value) {
    if (value is! Map) throw const FormatException('Invalid destination');
    final accountId = value['accountId'];
    final id = value['id'];
    if (accountId is! String ||
        accountId.isEmpty ||
        id is! String ||
        id.isEmpty) {
      throw const FormatException('Invalid destination');
    }
    return CreationDestination(accountId: accountId, id: id);
  }

  Map<String, String> toJson() => {'accountId': accountId, 'id': id};

  @override
  bool operator ==(Object other) =>
      other is CreationDestination &&
      other.accountId == accountId &&
      other.id == id;

  @override
  int get hashCode => Object.hash(accountId, id);
}

CreationDestination? _destinationFromJson(Object? value) {
  try {
    return CreationDestination.fromJson(value);
  } on FormatException {
    return null;
  }
}

T? preferredCreationDestination<T>(
  Iterable<T> candidates, {
  required CreationDestination? selected,
  required CreationDestination? lastUsed,
  required CreationDestination Function(T) destinationOf,
}) {
  final available = candidates.toList();
  for (final preferred in [selected, lastUsed]) {
    if (preferred == null) continue;
    for (final candidate in available) {
      if (destinationOf(candidate) == preferred) return candidate;
    }
  }
  return null;
}

const defaultScheduleDayStartMinute = 7 * 60;
const defaultScheduleDayEndMinute = 22 * 60;
const Object _unset = Object();

extension BusyMaxThemeModePreferenceX on BusyMaxThemeModePreference {
  ThemeMode get themeMode {
    return switch (this) {
      BusyMaxThemeModePreference.system => ThemeMode.system,
      BusyMaxThemeModePreference.light => ThemeMode.light,
      BusyMaxThemeModePreference.dark => ThemeMode.dark,
    };
  }
}

class AppSettings {
  const AppSettings({
    required this.themeFamily,
    required this.themeModePreference,
    required this.localeTag,
    this.timeFormatPreference = BusyMaxTimeFormatPreference.system,
    this.firstDayOfWeekPreference = BusyMaxFirstDayOfWeekPreference.system,
    required this.notifySyncFailures,
    required this.notifyConflicts,
    required this.notifyDueToday,
    required this.notifyEventReminders,
    required this.notifyTaskReminders,
    required this.runInBackgroundWhenClosed,
    required this.showTrayIcon,
    required this.startMinimizedToTray,
    required this.quitExitsCompletely,
    required this.notificationDetailLevel,
    required this.quietHoursEnabled,
    required this.quietHoursStart,
    required this.quietHoursEnd,
    required this.redactTaskContentInDiagnostics,
    required this.lastDueTodayNotificationDate,
    this.dueTodayNotificationTime = '09:00',
    required this.taskListScheduleVisibility,
    this.accountScheduleVisibility = const {},
    required this.scheduleViewMode,
    this.androidScheduleViewMode,
    required this.scheduleDayStartMinute,
    required this.scheduleDayEndMinute,
    this.defaultCalendar,
    this.defaultTaskList,
    this.lastUsedCalendar,
    this.lastUsedTaskList,
    this.scheduleFiltersExpanded = false,
    this.subscribedCalendarsExpanded = true,
    this.collapsedScheduleAccounts = const {},
    this.sidebarOrder = const ScheduleSidebarOrder.empty(),
  });

  factory AppSettings.defaults() {
    return const AppSettings(
      themeFamily: BusyMaxThemeFamily.yaru,
      themeModePreference: BusyMaxThemeModePreference.system,
      localeTag: null,
      timeFormatPreference: BusyMaxTimeFormatPreference.system,
      firstDayOfWeekPreference: BusyMaxFirstDayOfWeekPreference.system,
      notifySyncFailures: true,
      notifyConflicts: true,
      notifyDueToday: false,
      notifyEventReminders: true,
      notifyTaskReminders: true,
      runInBackgroundWhenClosed: true,
      showTrayIcon: true,
      startMinimizedToTray: false,
      quitExitsCompletely: true,
      notificationDetailLevel: NotificationDetailLevel.normal,
      quietHoursEnabled: false,
      quietHoursStart: '22:00',
      quietHoursEnd: '07:00',
      redactTaskContentInDiagnostics: true,
      lastDueTodayNotificationDate: null,
      taskListScheduleVisibility: <String, bool>{},
      sidebarOrder: ScheduleSidebarOrder.empty(),
      scheduleViewMode: ScheduleViewMode.week,
      scheduleDayStartMinute: defaultScheduleDayStartMinute,
      scheduleDayEndMinute: defaultScheduleDayEndMinute,
    );
  }

  factory AppSettings.fromJson(Map<String, Object?> json) {
    final defaults = AppSettings.defaults();
    final dayStart = _minuteOfDay(
      json['scheduleDayStartMinute'],
      defaults.scheduleDayStartMinute,
    );
    final dayEnd = _minuteOfDay(
      json['scheduleDayEndMinute'],
      defaults.scheduleDayEndMinute,
      allowEndOfDay: true,
    );
    final (
      scheduleDayStartMinute,
      scheduleDayEndMinute,
    ) = _validScheduleDayRange(
      startMinute: dayStart,
      endMinute: dayEnd,
      fallbackStart: defaults.scheduleDayStartMinute,
      fallbackEnd: defaults.scheduleDayEndMinute,
    );
    final notificationDetailLevel =
        _enumFromNameOrNull(
          NotificationDetailLevel.values,
          json['notificationDetailLevel'],
        ) ??
        switch (json['detailedNotifications']) {
          true => NotificationDetailLevel.normal,
          false => NotificationDetailLevel.private,
          _ => defaults.notificationDetailLevel,
        };
    var quietHoursStart = _normalizedTimeOfDay(
      json['quietHoursStart'],
      defaults.quietHoursStart,
    );
    var quietHoursEnd = _normalizedTimeOfDay(
      json['quietHoursEnd'],
      defaults.quietHoursEnd,
    );
    if (quietHoursStart == quietHoursEnd) {
      quietHoursStart = defaults.quietHoursStart;
      quietHoursEnd = defaults.quietHoursEnd;
    }
    final runInBackgroundWhenClosed =
        json['runInBackgroundWhenClosed'] as bool? ??
        defaults.runInBackgroundWhenClosed;
    final startMinimizedToTray =
        json['startMinimizedToTray'] as bool? ?? defaults.startMinimizedToTray;
    final showTrayIcon =
        (json['showTrayIcon'] as bool? ?? defaults.showTrayIcon) ||
        runInBackgroundWhenClosed ||
        startMinimizedToTray;
    return AppSettings(
      themeFamily: _enumFromName(
        BusyMaxThemeFamily.values,
        json['themeFamily'],
        defaults.themeFamily,
      ),
      themeModePreference: _enumFromName(
        BusyMaxThemeModePreference.values,
        json['themeModePreference'],
        defaults.themeModePreference,
      ),
      localeTag: normalizeBusyMaxLocaleTag(json['localeTag']?.toString()),
      timeFormatPreference: _enumFromName(
        BusyMaxTimeFormatPreference.values,
        json['timeFormatPreference'],
        defaults.timeFormatPreference,
      ),
      firstDayOfWeekPreference: _enumFromName(
        BusyMaxFirstDayOfWeekPreference.values,
        json['firstDayOfWeekPreference'],
        defaults.firstDayOfWeekPreference,
      ),
      notifySyncFailures:
          json['notifySyncFailures'] as bool? ?? defaults.notifySyncFailures,
      notifyConflicts:
          json['notifyConflicts'] as bool? ?? defaults.notifyConflicts,
      notifyDueToday:
          json['notifyDueToday'] as bool? ?? defaults.notifyDueToday,
      notifyEventReminders:
          json['notifyEventReminders'] as bool? ??
          defaults.notifyEventReminders,
      notifyTaskReminders:
          json['notifyTaskReminders'] as bool? ?? defaults.notifyTaskReminders,
      runInBackgroundWhenClosed: runInBackgroundWhenClosed,
      showTrayIcon: showTrayIcon,
      startMinimizedToTray: startMinimizedToTray,
      quitExitsCompletely:
          json['quitExitsCompletely'] as bool? ?? defaults.quitExitsCompletely,
      notificationDetailLevel: notificationDetailLevel,
      quietHoursEnabled:
          json['quietHoursEnabled'] as bool? ?? defaults.quietHoursEnabled,
      quietHoursStart: quietHoursStart,
      quietHoursEnd: quietHoursEnd,
      redactTaskContentInDiagnostics:
          json['redactTaskContentInDiagnostics'] as bool? ??
          defaults.redactTaskContentInDiagnostics,
      dueTodayNotificationTime: _normalizedTimeOfDay(
        json['dueTodayNotificationTime'],
        defaults.dueTodayNotificationTime,
      ),
      lastDueTodayNotificationDate: json['lastDueTodayNotificationDate']
          ?.toString(),
      taskListScheduleVisibility: _boolMap(json['taskListScheduleVisibility']),
      accountScheduleVisibility: _boolMap(json['accountScheduleVisibility']),
      scheduleFiltersExpanded: json['scheduleFiltersExpanded'] == true,
      subscribedCalendarsExpanded: json['subscribedCalendarsExpanded'] != false,
      collapsedScheduleAccounts: switch (json['collapsedScheduleAccounts']) {
        final List<Object?> ids => Set.unmodifiable(ids.whereType<String>()),
        _ => const {},
      },
      sidebarOrder: ScheduleSidebarOrder.fromJson(json['sidebarOrder']),
      scheduleViewMode: _enumFromName(
        ScheduleViewMode.values,
        json['scheduleViewMode'],
        defaults.scheduleViewMode,
      ),
      androidScheduleViewMode: _enumFromNameOrNull(
        ScheduleViewMode.values,
        json['androidScheduleViewMode'],
      ),
      scheduleDayStartMinute: scheduleDayStartMinute,
      scheduleDayEndMinute: scheduleDayEndMinute,
      defaultCalendar: _destinationFromJson(json['defaultCalendar']),
      defaultTaskList: _destinationFromJson(json['defaultTaskList']),
      lastUsedCalendar: _destinationFromJson(json['lastUsedCalendar']),
      lastUsedTaskList: _destinationFromJson(json['lastUsedTaskList']),
    );
  }

  final BusyMaxThemeFamily themeFamily;
  final BusyMaxThemeModePreference themeModePreference;
  final String? localeTag;
  final BusyMaxTimeFormatPreference timeFormatPreference;
  final BusyMaxFirstDayOfWeekPreference firstDayOfWeekPreference;
  final bool notifySyncFailures;
  final bool notifyConflicts;
  final bool notifyDueToday;
  final bool notifyEventReminders;
  final bool notifyTaskReminders;
  final bool runInBackgroundWhenClosed;
  final bool showTrayIcon;
  final bool startMinimizedToTray;
  final bool quitExitsCompletely;
  final NotificationDetailLevel notificationDetailLevel;
  final bool quietHoursEnabled;
  final String quietHoursStart;
  final String quietHoursEnd;
  final bool redactTaskContentInDiagnostics;
  final String? lastDueTodayNotificationDate;
  final String dueTodayNotificationTime;
  final Map<String, bool> taskListScheduleVisibility;
  final Map<String, bool> accountScheduleVisibility;
  final bool scheduleFiltersExpanded;
  final bool subscribedCalendarsExpanded;
  final Set<String> collapsedScheduleAccounts;
  final ScheduleSidebarOrder sidebarOrder;
  final ScheduleViewMode scheduleViewMode;
  final ScheduleViewMode? androidScheduleViewMode;
  final int scheduleDayStartMinute;
  final int scheduleDayEndMinute;
  final CreationDestination? defaultCalendar;
  final CreationDestination? defaultTaskList;
  final CreationDestination? lastUsedCalendar;
  final CreationDestination? lastUsedTaskList;

  ThemeMode get themeMode => themeModePreference.themeMode;

  Locale? get locale => busyMaxLocaleFromTag(localeTag);

  Map<String, Object?> toJson() {
    return {
      'themeFamily': themeFamily.name,
      'themeModePreference': themeModePreference.name,
      'localeTag': localeTag,
      'timeFormatPreference': timeFormatPreference.name,
      'firstDayOfWeekPreference': firstDayOfWeekPreference.name,
      'notifySyncFailures': notifySyncFailures,
      'notifyConflicts': notifyConflicts,
      'notifyDueToday': notifyDueToday,
      'notifyEventReminders': notifyEventReminders,
      'notifyTaskReminders': notifyTaskReminders,
      'runInBackgroundWhenClosed': runInBackgroundWhenClosed,
      'showTrayIcon': showTrayIcon,
      'startMinimizedToTray': startMinimizedToTray,
      'quitExitsCompletely': quitExitsCompletely,
      'notificationDetailLevel': notificationDetailLevel.name,
      'quietHoursEnabled': quietHoursEnabled,
      'quietHoursStart': quietHoursStart,
      'quietHoursEnd': quietHoursEnd,
      'redactTaskContentInDiagnostics': redactTaskContentInDiagnostics,
      'lastDueTodayNotificationDate': lastDueTodayNotificationDate,
      'dueTodayNotificationTime': dueTodayNotificationTime,
      'taskListScheduleVisibility': taskListScheduleVisibility,
      'accountScheduleVisibility': accountScheduleVisibility,
      'scheduleFiltersExpanded': scheduleFiltersExpanded,
      'subscribedCalendarsExpanded': subscribedCalendarsExpanded,
      'collapsedScheduleAccounts': [...collapsedScheduleAccounts],
      'sidebarOrder': sidebarOrder.toJson(),
      'scheduleViewMode': scheduleViewMode.name,
      'androidScheduleViewMode': androidScheduleViewMode?.name,
      'scheduleDayStartMinute': scheduleDayStartMinute,
      'scheduleDayEndMinute': scheduleDayEndMinute,
      'defaultCalendar': defaultCalendar?.toJson(),
      'defaultTaskList': defaultTaskList?.toJson(),
      'lastUsedCalendar': lastUsedCalendar?.toJson(),
      'lastUsedTaskList': lastUsedTaskList?.toJson(),
    };
  }

  AppSettings copyWith({
    BusyMaxThemeFamily? themeFamily,
    BusyMaxThemeModePreference? themeModePreference,
    Object? localeTag = _unset,
    BusyMaxTimeFormatPreference? timeFormatPreference,
    BusyMaxFirstDayOfWeekPreference? firstDayOfWeekPreference,
    bool? notifySyncFailures,
    bool? notifyConflicts,
    bool? notifyDueToday,
    bool? notifyEventReminders,
    bool? notifyTaskReminders,
    bool? runInBackgroundWhenClosed,
    bool? showTrayIcon,
    bool? startMinimizedToTray,
    bool? quitExitsCompletely,
    NotificationDetailLevel? notificationDetailLevel,
    bool? quietHoursEnabled,
    String? quietHoursStart,
    String? quietHoursEnd,
    bool? redactTaskContentInDiagnostics,
    String? lastDueTodayNotificationDate,
    String? dueTodayNotificationTime,
    Map<String, bool>? taskListScheduleVisibility,
    Map<String, bool>? accountScheduleVisibility,
    bool? scheduleFiltersExpanded,
    bool? subscribedCalendarsExpanded,
    Set<String>? collapsedScheduleAccounts,
    ScheduleSidebarOrder? sidebarOrder,
    ScheduleViewMode? scheduleViewMode,
    Object? androidScheduleViewMode = _unset,
    int? scheduleDayStartMinute,
    int? scheduleDayEndMinute,
    Object? defaultCalendar = _unset,
    Object? defaultTaskList = _unset,
    Object? lastUsedCalendar = _unset,
    Object? lastUsedTaskList = _unset,
    bool clearLastDueTodayNotificationDate = false,
  }) {
    final (
      resolvedScheduleDayStartMinute,
      resolvedScheduleDayEndMinute,
    ) = _validScheduleDayRange(
      startMinute: scheduleDayStartMinute ?? this.scheduleDayStartMinute,
      endMinute: scheduleDayEndMinute ?? this.scheduleDayEndMinute,
      fallbackStart: this.scheduleDayStartMinute,
      fallbackEnd: this.scheduleDayEndMinute,
    );
    return AppSettings(
      themeFamily: themeFamily ?? this.themeFamily,
      timeFormatPreference: timeFormatPreference ?? this.timeFormatPreference,
      firstDayOfWeekPreference:
          firstDayOfWeekPreference ?? this.firstDayOfWeekPreference,
      themeModePreference: themeModePreference ?? this.themeModePreference,
      localeTag: identical(localeTag, _unset)
          ? this.localeTag
          : normalizeBusyMaxLocaleTag(localeTag as String?),
      notifySyncFailures: notifySyncFailures ?? this.notifySyncFailures,
      notifyConflicts: notifyConflicts ?? this.notifyConflicts,
      notifyDueToday: notifyDueToday ?? this.notifyDueToday,
      notifyEventReminders: notifyEventReminders ?? this.notifyEventReminders,
      notifyTaskReminders: notifyTaskReminders ?? this.notifyTaskReminders,
      runInBackgroundWhenClosed:
          runInBackgroundWhenClosed ?? this.runInBackgroundWhenClosed,
      showTrayIcon: showTrayIcon ?? this.showTrayIcon,
      startMinimizedToTray: startMinimizedToTray ?? this.startMinimizedToTray,
      quitExitsCompletely: quitExitsCompletely ?? this.quitExitsCompletely,
      notificationDetailLevel:
          notificationDetailLevel ?? this.notificationDetailLevel,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietHoursStart: quietHoursStart ?? this.quietHoursStart,
      quietHoursEnd: quietHoursEnd ?? this.quietHoursEnd,
      redactTaskContentInDiagnostics:
          redactTaskContentInDiagnostics ?? this.redactTaskContentInDiagnostics,
      dueTodayNotificationTime:
          dueTodayNotificationTime ?? this.dueTodayNotificationTime,
      lastDueTodayNotificationDate: clearLastDueTodayNotificationDate
          ? null
          : lastDueTodayNotificationDate ?? this.lastDueTodayNotificationDate,
      taskListScheduleVisibility:
          taskListScheduleVisibility ?? this.taskListScheduleVisibility,
      accountScheduleVisibility:
          accountScheduleVisibility ?? this.accountScheduleVisibility,
      scheduleFiltersExpanded:
          scheduleFiltersExpanded ?? this.scheduleFiltersExpanded,
      subscribedCalendarsExpanded:
          subscribedCalendarsExpanded ?? this.subscribedCalendarsExpanded,
      collapsedScheduleAccounts:
          collapsedScheduleAccounts ?? this.collapsedScheduleAccounts,
      sidebarOrder: sidebarOrder ?? this.sidebarOrder,
      scheduleViewMode: scheduleViewMode ?? this.scheduleViewMode,
      androidScheduleViewMode: identical(androidScheduleViewMode, _unset)
          ? this.androidScheduleViewMode
          : androidScheduleViewMode as ScheduleViewMode?,
      scheduleDayStartMinute: resolvedScheduleDayStartMinute,
      scheduleDayEndMinute: resolvedScheduleDayEndMinute,
      defaultCalendar: identical(defaultCalendar, _unset)
          ? this.defaultCalendar
          : defaultCalendar as CreationDestination?,
      defaultTaskList: identical(defaultTaskList, _unset)
          ? this.defaultTaskList
          : defaultTaskList as CreationDestination?,
      lastUsedCalendar: identical(lastUsedCalendar, _unset)
          ? this.lastUsedCalendar
          : lastUsedCalendar as CreationDestination?,
      lastUsedTaskList: identical(lastUsedTaskList, _unset)
          ? this.lastUsedTaskList
          : lastUsedTaskList as CreationDestination?,
    );
  }

  bool isTaskListVisibleInSchedule(String accountId, String taskListId) {
    return taskListScheduleVisibility[_taskListVisibilityKey(
          accountId,
          taskListId,
        )] ??
        true;
  }

  bool isAccountVisibleInSchedule(String accountId) =>
      accountScheduleVisibility[accountId] != false;
}

abstract class LocalSettingsStore {
  Future<Map<String, Object?>> load();
  Future<void> save(Map<String, Object?> json);
}

/// Cross-engine stores rebase a mutation on durable settings under one lock.
abstract interface class AtomicLocalSettingsStore
    implements LocalSettingsStore {
  Future<Map<String, Object?>> update(
    Map<String, Object?> Function(Map<String, Object?> current) mutation,
  );
}

class JsonFileLocalSettingsStore implements LocalSettingsStore {
  const JsonFileLocalSettingsStore();

  @override
  Future<Map<String, Object?>> load() async {
    final file = await _settingsFile();
    if (!await file.exists()) {
      return <String, Object?>{};
    }
    final content = await file.readAsString();
    if (content.trim().isEmpty) {
      return <String, Object?>{};
    }
    return (jsonDecode(content) as Map).cast<String, Object?>();
  }

  @override
  Future<void> save(Map<String, Object?> json) async {
    final file = await _settingsFile();
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(json), flush: true);
    await temporary.rename(file.path);
  }

  Future<File> _settingsFile() async {
    final directory = await getApplicationSupportDirectory();
    return File(p.join(directory.path, 'settings.json'));
  }
}

typedef _AppSettingsMutation = AppSettings Function(AppSettings current);

class AppSettingsController extends StateNotifier<AppSettings> {
  AppSettingsController(
    this._store, {
    AppSettings? initialSettings,
    this.onPersistenceChanged,
  }) : super(initialSettings ?? AppSettings.defaults()) {
    _persistenceState = state;
    if (initialSettings == null) {
      _loadFuture = _load();
    } else {
      _loadComplete = true;
      _loadFuture = Future<void>.value();
    }
    _writeTail = _loadFuture;
  }

  final LocalSettingsStore _store;
  final void Function(bool failed)? onPersistenceChanged;
  final _logger = RedactingLogger(Logger('AppSettings'));
  final List<_AppSettingsMutation> _mutationsDuringLoad =
      <_AppSettingsMutation>[];
  late AppSettings _persistenceState;
  late final Future<void> _loadFuture;
  late Future<void> _writeTail;
  var _loadComplete = false;
  var _disposed = false;
  var _mutationSerial = 0;
  final _unsavedMutations = <_AppSettingsMutation>[];

  Future<void> get ready => _loadFuture;

  Future<void> reload() {
    final serial = _mutationSerial;
    final refresh = _writeTail.then((_) async {
      final loaded = AppSettings.fromJson(await _store.load());
      if (_disposed ||
          serial != _mutationSerial ||
          _unsavedMutations.isNotEmpty) {
        return;
      }
      _persistenceState = loaded;
      state = loaded;
    });
    _writeTail = refresh.catchError((Object error) {
      _logger.warning('Could not refresh settings: ${redactForLog(error)}');
      if (!_disposed) onPersistenceChanged?.call(true);
    });
    return _writeTail;
  }

  Future<void> retrySave() => _mutate((settings) => settings);

  Future<void> setTimeFormatPreference(BusyMaxTimeFormatPreference value) =>
      _mutate((current) => current.copyWith(timeFormatPreference: value));

  Future<void> setFirstDayOfWeekPreference(
    BusyMaxFirstDayOfWeekPreference value,
  ) => _mutate((current) => current.copyWith(firstDayOfWeekPreference: value));

  Future<void> setDefaultCalendar(CreationDestination? value) =>
      _mutate((current) => current.copyWith(defaultCalendar: value));

  Future<void> setDefaultTaskList(CreationDestination? value) =>
      _mutate((current) => current.copyWith(defaultTaskList: value));

  Future<void> rememberCalendar(CreationDestination value) =>
      _mutate((current) => current.copyWith(lastUsedCalendar: value));

  Future<void> rememberTaskList(CreationDestination value) =>
      _mutate((current) => current.copyWith(lastUsedTaskList: value));

  Future<void> setScheduleFiltersExpanded(bool expanded) =>
      _mutate((current) => current.copyWith(scheduleFiltersExpanded: expanded));

  Future<void> setSubscribedCalendarsExpanded(bool expanded) => _mutate(
    (current) => current.copyWith(subscribedCalendarsExpanded: expanded),
  );

  Future<void> setAccountExpandedInSchedule(String accountId, bool expanded) =>
      _mutate((current) {
        final ids = Set.of(current.collapsedScheduleAccounts);
        if (expanded) {
          ids.remove(accountId);
        } else {
          ids.add(accountId);
        }
        return current.copyWith(
          collapsedScheduleAccounts: Set.unmodifiable(ids),
        );
      });

  Future<void> registerSidebarIds(
    SidebarOrderSection section,
    Iterable<String> ids, {
    String? accountId,
  }) async {
    final snapshot = List<String>.unmodifiable(ids);
    // Listeners can run before settings load or during widget initialization.
    // Wait before registering so the first snapshot extends the saved order.
    await ready;
    if (_disposed) return;
    await _mutateSidebarOrder(
      (order) => order.register(section, snapshot, accountId: accountId),
    );
  }

  Future<void> moveSidebarItem(
    SidebarOrderSection section,
    String id,
    int offset,
    Iterable<String> presentIds, {
    String? accountId,
  }) {
    final snapshot = List<String>.unmodifiable(presentIds);
    return _mutateSidebarOrder(
      (order) =>
          order.move(section, id, offset, snapshot, accountId: accountId),
    );
  }

  Future<void> replaceSidebarId(
    SidebarOrderSection section,
    String oldId,
    String newId, {
    required String accountId,
  }) => _mutateSidebarOrder(
    (order) => order.replaceId(section, oldId, newId, accountId: accountId),
  );

  Future<void> _mutateSidebarOrder(
    ScheduleSidebarOrder Function(ScheduleSidebarOrder) transform,
  ) {
    if (_loadComplete &&
        identical(transform(state.sidebarOrder), state.sidebarOrder)) {
      return Future<void>.value();
    }
    return _mutate(
      (current) =>
          current.copyWith(sidebarOrder: transform(current.sidebarOrder)),
    );
  }

  Future<void> setThemeModePreference(BusyMaxThemeModePreference preference) {
    return _mutate(
      (current) => current.copyWith(themeModePreference: preference),
    );
  }

  Future<void> setLocaleTag(String? localeTag) {
    return _mutate((current) => current.copyWith(localeTag: localeTag));
  }

  Future<void> setScheduleViewMode(ScheduleViewMode mode) {
    return _mutate((current) => current.copyWith(scheduleViewMode: mode));
  }

  Future<void> setAndroidScheduleViewMode(ScheduleViewMode mode) {
    return _mutate(
      (current) => current.copyWith(androidScheduleViewMode: mode),
    );
  }

  Future<void> setScheduleDayStartMinute(int minute) {
    return _mutate((current) {
      final start = _minuteOfDay(minute, current.scheduleDayStartMinute);
      final end = start >= current.scheduleDayEndMinute
          ? math.min(start + 60, 24 * 60)
          : current.scheduleDayEndMinute;
      return current.copyWith(
        scheduleDayStartMinute: start,
        scheduleDayEndMinute: end,
      );
    });
  }

  Future<void> setScheduleDayEndMinute(int minute) {
    return _mutate((current) {
      final end = _minuteOfDay(
        minute,
        current.scheduleDayEndMinute,
        allowEndOfDay: true,
      );
      final start = end <= current.scheduleDayStartMinute
          ? math.max(end - 60, 0)
          : current.scheduleDayStartMinute;
      return current.copyWith(
        scheduleDayStartMinute: start,
        scheduleDayEndMinute: end,
      );
    });
  }

  Future<void> setNotifySyncFailures(bool enabled) {
    return _mutate((current) => current.copyWith(notifySyncFailures: enabled));
  }

  Future<void> setNotifyConflicts(bool enabled) {
    return _mutate((current) => current.copyWith(notifyConflicts: enabled));
  }

  Future<void> setNotifyDueToday(bool enabled) {
    return _mutate((current) => current.copyWith(notifyDueToday: enabled));
  }

  Future<void> setNotifyEventReminders(bool enabled) {
    return _mutate(
      (current) => current.copyWith(notifyEventReminders: enabled),
    );
  }

  Future<void> setNotifyTaskReminders(bool enabled) {
    return _mutate((current) => current.copyWith(notifyTaskReminders: enabled));
  }

  Future<void> setRunInBackgroundWhenClosed(bool enabled) {
    return _mutate(
      (current) => current.copyWith(
        runInBackgroundWhenClosed: enabled,
        showTrayIcon: enabled ? true : current.showTrayIcon,
      ),
    );
  }

  Future<void> setShowTrayIcon(bool enabled) {
    return _mutate(
      (current) => current.copyWith(
        showTrayIcon: enabled,
        runInBackgroundWhenClosed: enabled
            ? current.runInBackgroundWhenClosed
            : false,
        startMinimizedToTray: enabled ? current.startMinimizedToTray : false,
      ),
    );
  }

  Future<void> setStartMinimizedToTray(bool enabled) {
    return _mutate(
      (current) => current.copyWith(
        startMinimizedToTray: enabled,
        showTrayIcon: enabled ? true : current.showTrayIcon,
      ),
    );
  }

  Future<void> setQuitExitsCompletely(bool enabled) {
    return _mutate((current) => current.copyWith(quitExitsCompletely: enabled));
  }

  Future<void> setNotificationDetailLevel(NotificationDetailLevel level) {
    return _mutate(
      (current) => current.copyWith(notificationDetailLevel: level),
    );
  }

  Future<void> setQuietHoursEnabled(bool enabled) {
    return _mutate((current) => current.copyWith(quietHoursEnabled: enabled));
  }

  Future<void> setQuietHoursStart(String time) {
    return _mutate((current) {
      final normalized = _normalizedTimeOfDay(time, current.quietHoursStart);
      if (normalized == current.quietHoursEnd) {
        return current;
      }
      return current.copyWith(quietHoursStart: normalized);
    });
  }

  Future<void> setQuietHoursEnd(String time) {
    return _mutate((current) {
      final normalized = _normalizedTimeOfDay(time, current.quietHoursEnd);
      if (normalized == current.quietHoursStart) {
        return current;
      }
      return current.copyWith(quietHoursEnd: normalized);
    });
  }

  Future<void> setRedactTaskContentInDiagnostics(bool enabled) {
    return _mutate(
      (current) => current.copyWith(redactTaskContentInDiagnostics: enabled),
    );
  }

  Future<void> setDueTodayNotificationTime(String value) => _mutate(
    (current) => current.copyWith(
      dueTodayNotificationTime: _normalizedTimeOfDay(
        value,
        current.dueTodayNotificationTime,
      ),
    ),
  );

  Future<void> markDueTodayNotified(String date) {
    return _mutate(
      (current) => current.copyWith(lastDueTodayNotificationDate: date),
    );
  }

  Future<void> setTaskListVisibleInSchedule({
    required String accountId,
    required String taskListId,
    required bool visible,
  }) {
    return _mutate((current) {
      final next = Map<String, bool>.from(current.taskListScheduleVisibility)
        ..[_taskListVisibilityKey(accountId, taskListId)] = visible;
      return current.copyWith(taskListScheduleVisibility: next);
    });
  }

  Future<void> setAccountVisibleInSchedule({
    required String accountId,
    required bool visible,
  }) => setAccountsVisibleInSchedule([accountId], visible: visible);

  Future<void> setAccountsVisibleInSchedule(
    Iterable<String> accountIds, {
    required bool visible,
  }) {
    final ids = accountIds.toList(growable: false);
    return _mutate((current) {
      final next = Map<String, bool>.of(current.accountScheduleVisibility);
      for (final id in ids) {
        if (visible) {
          next.remove(id);
        } else {
          next[id] = false;
        }
      }
      return current.copyWith(accountScheduleVisibility: next);
    });
  }

  Future<void> _load() async {
    final loaded = await loadInitialAppSettings(_store);

    _persistenceState = loaded;
    var merged = loaded;
    for (final mutation in _mutationsDuringLoad) {
      merged = mutation(merged);
    }
    _mutationsDuringLoad.clear();
    _loadComplete = true;
    if (!_disposed) {
      state = merged;
    }
  }

  Future<void> _mutate(_AppSettingsMutation mutation) {
    final next = mutation(state);
    if (!_loadComplete) {
      _mutationsDuringLoad.add(mutation);
    }

    final previousWrite = _writeTail;
    final write = _persistAfter(previousWrite, mutation, ++_mutationSerial);
    _writeTail = write;
    state = next;
    return write;
  }

  Future<void> _persistAfter(
    Future<void> previousWrite,
    _AppSettingsMutation mutation,
    int serial,
  ) async {
    await previousWrite;
    final next = mutation(_persistenceState);
    _persistenceState = next;
    try {
      if (_store case final AtomicLocalSettingsStore store) {
        _unsavedMutations.add(mutation);
        final persisted = await store.update((json) {
          var current = AppSettings.fromJson(json);
          for (final pending in _unsavedMutations) {
            current = pending(current);
          }
          return current.toJson();
        });
        _unsavedMutations.clear();
        _persistenceState = AppSettings.fromJson(persisted);
        if (!_disposed && serial == _mutationSerial) state = _persistenceState;
      } else {
        await _store.save(next.toJson());
      }
      if (!_disposed) onPersistenceChanged?.call(false);
    } on Object catch (error) {
      _logger.warning('Could not save settings: ${redactForLog(error)}');
      if (!_disposed) onPersistenceChanged?.call(true);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class BusyMaxThemeController {
  const BusyMaxThemeController(this._settingsController);

  final AppSettingsController _settingsController;

  Future<void> setThemeMode(BusyMaxThemeModePreference preference) {
    return _settingsController.setThemeModePreference(preference);
  }
}

final localSettingsStoreProvider = Provider<LocalSettingsStore>(
  (ref) => const JsonFileLocalSettingsStore(),
);

final initialAppSettingsProvider = Provider<AppSettings?>((ref) => null);

final appSettingsPersistenceFailedProvider = StateProvider<bool>(
  (ref) => false,
);

final appSettingsControllerProvider =
    StateNotifierProvider<AppSettingsController, AppSettings>((ref) {
      return AppSettingsController(
        ref.watch(localSettingsStoreProvider),
        initialSettings: ref.watch(initialAppSettingsProvider),
        onPersistenceChanged: (failed) =>
            ref.read(appSettingsPersistenceFailedProvider.notifier).state =
                failed,
      );
    });

final busyMaxThemeControllerProvider = Provider<BusyMaxThemeController>((ref) {
  return BusyMaxThemeController(
    ref.watch(appSettingsControllerProvider.notifier),
  );
});

Future<AppSettings> loadInitialAppSettings(LocalSettingsStore store) async {
  try {
    return AppSettings.fromJson(await store.load());
  } on Object {
    return AppSettings.defaults();
  }
}

T _enumFromName<T extends Enum>(List<T> values, Object? name, T fallback) {
  return _enumFromNameOrNull(values, name) ?? fallback;
}

T? _enumFromNameOrNull<T extends Enum>(List<T> values, Object? name) {
  if (name == null) {
    return null;
  }
  for (final value in values) {
    if (value.name == name.toString()) {
      return value;
    }
  }
  return null;
}

String _normalizedTimeOfDay(Object? value, String fallback) {
  final parts = value?.toString().trim().split(':') ?? const <String>[];
  if (parts.length != 2) {
    return fallback;
  }
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null ||
      minute == null ||
      hour < 0 ||
      hour > 23 ||
      minute < 0 ||
      minute > 59) {
    return fallback;
  }
  return '${hour.toString().padLeft(2, '0')}:'
      '${minute.toString().padLeft(2, '0')}';
}

int _minuteOfDay(Object? value, int fallback, {bool allowEndOfDay = false}) {
  final minute = switch (value) {
    int() => value,
    String() => int.tryParse(value) ?? fallback,
    _ => fallback,
  };
  final max = allowEndOfDay ? 24 * 60 : 24 * 60 - 1;
  if (minute < 0 || minute > max) {
    return fallback;
  }
  return minute;
}

(int, int) _validScheduleDayRange({
  required int startMinute,
  required int endMinute,
  required int fallbackStart,
  required int fallbackEnd,
}) {
  if (startMinute < 0 ||
      startMinute >= 24 * 60 ||
      endMinute <= 0 ||
      endMinute > 24 * 60 ||
      endMinute <= startMinute) {
    return (fallbackStart, fallbackEnd);
  }
  return (startMinute, endMinute);
}

Map<String, bool> _boolMap(Object? value) {
  if (value is! Map) {
    return <String, bool>{};
  }
  return value.map((key, value) {
    return MapEntry(key.toString(), value == true);
  });
}

String _taskListVisibilityKey(String accountId, String taskListId) {
  return '$accountId::$taskListId';
}
