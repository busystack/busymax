import 'dart:async';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:yaru/yaru.dart';

import '../../../app/app_bootstrap.dart';
import '../../../app/busymax_about_dialog.dart';
import '../../../app/busymax_design.dart';
import '../../../app/busymax_dialogs.dart';
import '../../../app/busymax_header_actions.dart';
import '../../../app/busymax_keyboard_shortcuts_dialog.dart';
import '../../../app/busymax_layout.dart';
import '../../../app/busymax_shortcuts.dart';
import '../../../app/busymax_surface_colors.dart';
import '../../../app/common/busymax_motion_widgets.dart';
import '../../../app/linux/linux_header_style.dart';
import '../../../app/linux/linux_page_frame.dart';
import '../../../calendar_providers/calendar_mutation.dart';
import '../../../core/logging/redacting_logger.dart';
import '../../../dav/storage/dav_collection_capabilities.dart';
import '../../../db/app_database.dart' show DavCollection;
import '../../../features/accounts/data/accounts_repository.dart';
import '../../../features/calendar/data/calendar_repository.dart';
import '../../../features/connectivity/network_connectivity_service.dart';
import '../../../features/feedback/presentation/feedback_dialog.dart';
import '../../../features/sync/sync_auth_error.dart';
import '../../../journal/journal_repository.dart';
import '../../../journal/presentation/journal_desktop_files.dart';
import '../../../journal/presentation/journal_item_details.dart';
import '../../../journal/presentation/journal_pane.dart';
import '../../../journal/presentation/linux_journal_dialog.dart';
import '../../../l10n/l10n.dart';
import '../../../l10n/nextcloud_collection_error_description.dart';
import '../../../l10n/oauth_error_description.dart';
import '../../../l10n/week_preferences_scope.dart';
import '../../../platform/gtk_animation_settings_service.dart';
import '../../../schedule/schedule_agenda_query.dart';
import '../../../schedule/schedule_commands.dart';
import '../../../schedule/schedule_creation_destinations.dart';
import '../../../schedule/schedule_event_rescheduling.dart';
import '../../../schedule/schedule_filters.dart';
import '../../../schedule/schedule_item.dart';
import '../../../schedule/schedule_navigation_intent.dart';
import '../../../schedule/schedule_projection.dart';
import '../../../schedule/schedule_query.dart';
import '../../../schedule/schedule_range.dart';
import '../../../schedule/schedule_repository.dart';
import '../../../schedule/schedule_scope.dart';
import '../../../schedule/schedule_search_criteria.dart';
import '../../../schedule/schedule_sidebar_sources.dart';
import '../../../schedule/schedule_source_visibility.dart';
import '../../../schedule/schedule_view_mode.dart';
import '../../../schedule/schedule_task_mutations.dart';
import '../../../schedule/task_list_mutation_intent.dart';
import '../../calendar/application/save_event_draft.dart';
import '../../calendar/domain/event_editor_draft.dart';
import '../../calendar/domain/event_timing_policy.dart';
import '../../calendar/presentation/event_editor.dart';
import '../../calendar/presentation/event_guest_delivery_dialog.dart';
import '../../maps/application/external_location_launcher.dart';
import '../../recurrence/presentation/recurrence_summary.dart';
import '../../sync/account_recovery_feedback.dart';
import '../../sync/domain_sync_schedule.dart';
import '../../sync/linux_sync_feedback.dart';
import '../../sync/sync_request.dart';
import '../../task_lists/data/task_lists_repository.dart';
import '../../tasks/domain/task_checklist_item.dart';
import '../../tasks/presentation/new_task_dialog.dart';
import '../application/saved_schedule_location.dart';
import '../application/schedule_export.dart';
import 'linux_event_attachments_dialog.dart';
import 'linux_schedule_body.dart';
import 'schedule_anchored_popover.dart';
import 'schedule_create_menu.dart';
import 'schedule_event_details_format.dart';
import 'schedule_item_details_popover.dart';
import 'schedule_item_exporter.dart';
import 'schedule_item_selection.dart';
import 'schedule_search_filters.dart';
import 'schedule_sidebar.dart';
import 'schedule_task_details_overlay.dart';
import 'schedule_task_route_controller.dart';
import 'schedule_toolbar.dart';

enum _ScheduleShortcut {
  search,
  sidebar,
  dismissSearch,
  previous,
  next,
  newEvent,
  newTask,
  newJournal,
  today,
  day,
  week,
  month,
  year,
  agenda,
}

bool _calendarItemHasExternalGuests(CalendarScheduleItem item) {
  return item.attendees.any(
    (attendee) => attendee['self'] != true && attendee['organizer'] != true,
  );
}

class _ScheduleShortcutIntent extends Intent {
  const _ScheduleShortcutIntent(this.command);

  final _ScheduleShortcut command;
}

const _scheduleShortcuts = <ShortcutActivator, Intent>{
  BusyMaxShortcutActivators.search: _ScheduleShortcutIntent(
    _ScheduleShortcut.search,
  ),
  BusyMaxShortcutActivators.sidebar: _ScheduleShortcutIntent(
    _ScheduleShortcut.sidebar,
  ),
  BusyMaxShortcutActivators.dismiss: _ScheduleShortcutIntent(
    _ScheduleShortcut.dismissSearch,
  ),
  SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true):
      _ScheduleShortcutIntent(_ScheduleShortcut.previous),
  SingleActivator(LogicalKeyboardKey.arrowRight, shift: true):
      _ScheduleShortcutIntent(_ScheduleShortcut.next),
  SingleActivator(LogicalKeyboardKey.keyE): _ScheduleShortcutIntent(
    _ScheduleShortcut.newEvent,
  ),
  SingleActivator(LogicalKeyboardKey.keyT): _ScheduleShortcutIntent(
    _ScheduleShortcut.newTask,
  ),
  BusyMaxShortcutActivators.newJournal: _ScheduleShortcutIntent(
    _ScheduleShortcut.newJournal,
  ),
  SingleActivator(LogicalKeyboardKey.keyT, shift: true):
      _ScheduleShortcutIntent(_ScheduleShortcut.today),
  SingleActivator(LogicalKeyboardKey.digit1): _ScheduleShortcutIntent(
    _ScheduleShortcut.day,
  ),
  SingleActivator(LogicalKeyboardKey.numpad1): _ScheduleShortcutIntent(
    _ScheduleShortcut.day,
  ),
  SingleActivator(LogicalKeyboardKey.digit2): _ScheduleShortcutIntent(
    _ScheduleShortcut.week,
  ),
  SingleActivator(LogicalKeyboardKey.numpad2): _ScheduleShortcutIntent(
    _ScheduleShortcut.week,
  ),
  SingleActivator(LogicalKeyboardKey.digit3): _ScheduleShortcutIntent(
    _ScheduleShortcut.month,
  ),
  SingleActivator(LogicalKeyboardKey.numpad3): _ScheduleShortcutIntent(
    _ScheduleShortcut.month,
  ),
  SingleActivator(LogicalKeyboardKey.digit4): _ScheduleShortcutIntent(
    _ScheduleShortcut.year,
  ),
  SingleActivator(LogicalKeyboardKey.numpad4): _ScheduleShortcutIntent(
    _ScheduleShortcut.year,
  ),
  SingleActivator(LogicalKeyboardKey.digit5): _ScheduleShortcutIntent(
    _ScheduleShortcut.agenda,
  ),
  SingleActivator(LogicalKeyboardKey.numpad5): _ScheduleShortcutIntent(
    _ScheduleShortcut.agenda,
  ),
};

class ScheduleWorkspace extends ConsumerStatefulWidget {
  const ScheduleWorkspace({
    super.key,
    this.initialScope = ScheduleScope.all,
    this.initialDate,
    this.notificationDeadline,
    this.initialTaskAccountId,
    this.initialTaskListId,
    this.initialTaskId,
    this.externalLocationLauncher,
  });

  final ScheduleScope initialScope;
  @visibleForTesting
  final DateTime? initialDate;
  final DateTime? notificationDeadline;
  final String? initialTaskAccountId;
  final String? initialTaskListId;
  final String? initialTaskId;
  final ExternalLocationLauncher? externalLocationLauncher;

  @override
  ConsumerState<ScheduleWorkspace> createState() => _ScheduleWorkspaceState();
}

class _ScheduleWorkspaceState extends ConsumerState<ScheduleWorkspace> {
  List<DavCollection> _journalSources = const [];
  static const _agendaInitialDays = 30;
  static const _agendaPageDays = 30;
  static const _agendaInitialTaskBucketLimit = 8;
  static const _agendaTaskBucketPageSize = 8;
  static const _pointerAnchorLifetime = Duration(seconds: 1);

  var _selectedDate = DateTime.now();
  var _mode = ScheduleViewMode.week;
  late ScheduleScope _scope;
  var _sidebarCollapsed = false;
  var _sidebarTransitionGeneration = 0;
  var _searchActive = false;
  var _searchQuery = '';
  bool? _sidebarBeforeSearch;
  ScheduleSearchCriteria? _searchCriteria;
  ScheduleSearchCriteria? _initialSearchCriteria;
  var _searchFirstWeekday = DateTime.monday;
  List<CalendarSourceEntity> _searchSources = const [];
  List<TaskListEntity> _searchTaskLists = const [];
  ScheduleSourceVisibility? _searchVisibility;
  var _searchInventoryReady = false;
  final _searchController = TextEditingController();
  final _workspaceFocusNode = FocusNode();
  var _fallbackSearchFocusRequest = 0;
  var _latestCanShowSidebar = false;
  var _latestAccounts = const <AccountEntity>[];
  var _latestWritableSources = const <CalendarSourceEntity>[];
  var _latestEligibleVisibleTaskLists = const <TaskListEntity>[];
  var _latestCanCreateTask = false;
  var _latestCanCreateJournal = false;
  var _latestItems = const <ScheduleItem>[];
  final _itemAnchorContexts = <String, BuildContext>{};
  final _createMenuController = BusyMaxMenuController();
  BusyMaxMenuSession? _createChoiceMenuSession;
  final _pointerAnchorClock = Stopwatch()..start();
  Offset? _recentSchedulePointerPosition;
  Duration? _recentSchedulePointerTime;
  ScheduleWorkspaceCommand? _pendingAnchoredCommand;
  ScheduleWorkspaceCommand? _revealedNotificationTarget;
  List<CalendarSourceEntity> _pendingAnchoredSources =
      const <CalendarSourceEntity>[];
  var _agendaLoadedDays = _agendaInitialDays;
  var _agendaOverdueTaskLimit = _agendaInitialTaskBucketLimit;
  var _agendaNoDateTaskLimit = _agendaInitialTaskBucketLimit;
  ScheduleViewMode? _lastSettingsMode;
  final _anchoredPopoverController = ScheduleAnchoredPopoverController();
  var _handlingModalHeaderAction = false;
  final _taskDetailsOverlayKey = GlobalKey<ScheduleTaskDetailsOverlayState>();
  late final _taskRoute = ScheduleTaskRouteController(
    watch: (target) => ref
        .read(scheduleRepositoryProvider)
        .watchTaskTarget(
          accountId: target.accountId,
          taskListId: target.taskListId,
          taskId: target.taskId,
        ),
    confirmDiscard: () => showBusyMaxConfirm(
      context,
      title: context.l10n.discardChanges,
      message: context.l10n.discardChangesConfirmation,
      confirmLabel: context.l10n.discardChangesAction,
      destructive: true,
      barrierColor: Colors.transparent,
    ),
    navigate: (location) => GoRouter.maybeOf(context)?.go(location),
    present: () => _taskDetailsOverlayKey.currentState?.present(),
    dismiss: () async => _taskDetailsOverlayKey.currentState?.dismiss(),
    onChanged: () => setState(() {}),
  );
  var _navigationGeneration = 0;
  ScheduleNavigationIntent? _navigationIntent;
  late final _mutations = ScheduleTaskMutations(
    repositoryFor: (id) => ref.read(tasksRepositoryForAccountProvider(id)),
    onChanged: () {
      if (mounted) setState(() {});
    },
  );

  @override
  void initState() {
    super.initState();
    if (widget.initialDate != null) {
      _selectedDate = DateUtils.dateOnly(widget.initialDate!);
    }
    _scope = widget.initialScope;
    _applyInitialScope();
    _scheduleInitialTaskWatch();
  }

  @override
  void dispose() {
    final createChoiceMenuSession = _createChoiceMenuSession;
    _createChoiceMenuSession = null;
    if (createChoiceMenuSession != null) {
      unawaited(createChoiceMenuSession.dismiss());
    }
    _taskRoute.dispose();
    _searchController.dispose();
    _workspaceFocusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final firstWeekday = _firstWeekday(context);
    if (_searchFirstWeekday == firstWeekday) return;
    _searchFirstWeekday = firstWeekday;
    _searchCriteria = _searchCriteria?.copyWith(firstWeekday: firstWeekday);
    _initialSearchCriteria = _initialSearchCriteria?.copyWith(
      firstWeekday: firstWeekday,
    );
  }

  @override
  void didUpdateWidget(covariant ScheduleWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialScope != widget.initialScope) {
      _scope = widget.initialScope;
      _applyInitialScope();
    }
    if (oldWidget.initialTaskAccountId != widget.initialTaskAccountId ||
        oldWidget.initialTaskListId != widget.initialTaskListId ||
        oldWidget.initialTaskId != widget.initialTaskId) {
      _scheduleInitialTaskWatch();
    }
  }

  @override
  Widget build(BuildContext context) {
    final replacements = ref.watch(taskListIdReplacementsProvider);
    _searchCriteria = _searchCriteria?.remapTaskLists(replacements);
    _initialSearchCriteria = _initialSearchCriteria?.remapTaskLists(
      replacements,
    );
    final settings = ref.watch(appSettingsControllerProvider);
    final journalSourcesState = ref.watch(scheduleJournalSourcesProvider);
    final journals = journalSourcesState.valueOrNull ?? const [];
    _journalSources = journals;
    if (widget.notificationDeadline == null) {
      _syncModeFromSettings(settings.scheduleViewMode);
    } else {
      _mode = ScheduleViewMode.agenda;
    }
    final range = _range(context);
    final searchActive = _searchActive;
    final accountsState = ref.watch(accountsStreamProvider);
    final accounts = accountsState.valueOrNull ?? const [];
    final accountsLoading =
        accountsState.isLoading && accountsState.valueOrNull == null;
    final accountsUnavailable =
        accountsState.hasError && accountsState.valueOrNull == null;
    final accountIds = accounts.map((account) => account.id).toList();
    final sourcesSnapshot = ref.watch(scheduleCalendarSourcesProvider);
    final listsSnapshot = ref.watch(scheduleTaskListsProvider);
    final sourcesLoading =
        sourcesSnapshot.isLoading && !sourcesSnapshot.hasValue;
    final sourcesUnavailable =
        sourcesSnapshot.hasError && !sourcesSnapshot.hasValue;
    final sources =
        sourcesSnapshot.valueOrNull ?? const <CalendarSourceEntity>[];
    final taskListsLoading = listsSnapshot.isLoading && !listsSnapshot.hasValue;
    final taskListsUnavailable =
        listsSnapshot.hasError && !listsSnapshot.hasValue;
    final taskLists = listsSnapshot.valueOrNull ?? const <TaskListEntity>[];
    final visibility = ScheduleSourceVisibility.fromSources(
      calendarSources: sources,
      taskLists: taskLists,
      settings: settings,
      journals: journals,
    );
    _searchSources = sources;
    _searchTaskLists = taskLists;
    _searchVisibility = visibility;
    _searchInventoryReady =
        accountsState.hasValue &&
        (journalSourcesState.hasValue || journalSourcesState.hasError) &&
        !accountsState.isLoading &&
        !accountsState.hasError &&
        sourcesSnapshot.hasValue &&
        !sourcesSnapshot.isLoading &&
        !sourcesSnapshot.hasError &&
        listsSnapshot.hasValue &&
        !listsSnapshot.isLoading &&
        !listsSnapshot.hasError;
    if (_searchActive && _searchCriteria == null) {
      _initializeSearch();
    }
    final firstWeekday = _firstWeekday(context);
    final revealed = _revealedNotificationTarget;
    final searchCriteria = _searchCriteria;
    final effectiveSearch = searchCriteria == null
        ? null
        : visibility.maskSearch(searchCriteria);
    final visibleSourceIds = {
      ...visibility.visibleCalendarSourceIds,
      if (revealed?.kind == ScheduleWorkspaceCommandKind.openCalendarEvent &&
          revealed?.sourceId != null)
        revealed!.sourceId!,
    };
    final visibleSources = sources
        .where(
          (source) => visibility.visibleCalendarSourceIds.contains(source.id),
        )
        .toList();
    final writableSources = writableCalendarSources(visibleSources);
    final routedTaskListKey = _initialTaskListKey;
    final visibleTaskListKeys = <ScheduleTaskListKey>{
      if (routedTaskListKey == null)
        ...visibility.visibleTaskListKeys
      else if (settings.isAccountVisibleInSchedule(routedTaskListKey.accountId))
        routedTaskListKey,
    };
    final queriedTaskListKeys = <ScheduleTaskListKey>{
      ...visibleTaskListKeys,
      if (revealed?.kind == ScheduleWorkspaceCommandKind.openTask &&
          revealed?.accountId != null &&
          revealed?.sourceId != null)
        ScheduleTaskListKey(
          accountId: revealed!.accountId!,
          taskListId: revealed.sourceId!,
        ),
    };
    final visibleTaskLists = taskLists
        .where(
          (list) => visibleTaskListKeys.contains(
            ScheduleTaskListKey(accountId: list.accountId, taskListId: list.id),
          ),
        )
        .toList();
    final eligibleVisibleLists = visibleTaskLists
        .where(
          (list) => ref.watch(scheduleTaskListCreateEligibleProvider(list)),
        )
        .toList();
    final canCreateTask = eligibleVisibleLists.isNotEmpty;
    final canCreateJournal = journals.any(
      (source) =>
          visibility.visibleJournalSourceIds.contains(source.id) &&
          collectionCapabilitiesFromStored(source).canAttemptCreateJournal,
    );
    _latestAccounts = accounts;
    _latestWritableSources = writableSources;
    _latestEligibleVisibleTaskLists = eligibleVisibleLists;
    _latestCanCreateTask = canCreateTask;
    _latestCanCreateJournal = canCreateJournal;

    final query = _scheduleQuery(
      range: range,
      searchActive: searchActive,
      searchCriteria: effectiveSearch,
      accountIds: accountIds.toSet(),
      sourceIds: visibleSourceIds,
      taskListKeys: queriedTaskListKeys,
      journalSourceIds: visibility.visibleJournalSourceIds,
    );
    final future = query == null
        ? null
        : ref.watch(schedulePageProvider(query).future);
    return _scheduleShortcutScope(
      ScheduleAnchoredPopoverScope(
        controller: _anchoredPopoverController,
        child: FutureBuilder<ScheduleAgendaPage>(
          future: future,
          builder: (context, snapshot) {
            final itemsLoading =
                snapshot.connectionState == ConnectionState.waiting &&
                (searchActive || !snapshot.hasData);
            final scheduleLoading =
                accountsLoading ||
                sourcesLoading ||
                taskListsLoading ||
                itemsLoading;
            final scheduleUnavailable =
                accountsUnavailable ||
                sourcesUnavailable ||
                taskListsUnavailable ||
                (snapshot.hasError && !snapshot.hasData);
            final snapshotItems =
                snapshot.data?.items ?? const <ScheduleItem>[];
            // A notification may reveal its target temporarily so the
            // anchored detail can open without revealing its collection.
            final availableItems = widget.notificationDeadline != null
                ? snapshotItems
                : snapshotItems
                      .where(
                        (item) =>
                            settings.isAccountVisibleInSchedule(
                              item.accountId,
                            ) ||
                            revealed?.matchesItem(item) == true,
                      )
                      .toList();
            final scopedItems = searchActive
                ? availableItems
                : ScheduleProjection.filterByScope(availableItems, _scope);
            final items =
                widget.notificationDeadline == null &&
                    !searchActive &&
                    _mode == ScheduleViewMode.agenda
                ? _agendaItems(scopedItems, range)
                : scopedItems;
            _latestItems = items;
            final displayRange = widget.notificationDeadline != null
                ? ScheduleRange.day(widget.notificationDeadline!)
                : searchActive
                ? _searchCriteria?.range ?? _rangeForSearchResults(items, range)
                : range;
            final displayMode = searchActive ? ScheduleViewMode.agenda : _mode;
            _consumePendingCommand(visibleSources, accounts, sources);
            final canShowSidebar =
                widget.notificationDeadline == null &&
                BusyMaxLayoutRules.showSidebar(
                  MediaQuery.sizeOf(context).width,
                );
            Widget buildSidebar(bool visible) {
              if (searchActive && _searchCriteria != null) {
                return SizedBox(
                  width: BusyMaxSizes.sidebarWidth,
                  child: _searchFilterPanel(),
                );
              }
              return SizedBox(
                width: BusyMaxSizes.sidebarWidth,
                child: Consumer(
                  builder: (context, ref, _) {
                    final page = visible && !searchActive
                        ? ref.watch(
                            schedulePageProvider(
                              ScheduleQuery(
                                ScheduleRange.month(
                                  _selectedDate,
                                  firstWeekday: firstWeekday,
                                ),
                                ScheduleFilters(
                                  accountIds: accountIds.toSet(),
                                  sourceIds:
                                      visibility.visibleCalendarSourceIds,
                                  taskListKeys: visibleTaskListKeys,
                                  sourceFilterActive: true,
                                  taskListFilterActive: true,
                                  journalSourceFilterActive: true,
                                  includeJournals: true,
                                  journalSourceIds:
                                      visibility.visibleJournalSourceIds,
                                  includeCalendarEvents:
                                      _scope != ScheduleScope.tasks,
                                  includeTasks: _scope != ScheduleScope.events,
                                  taskCompletion: ScheduleTaskCompletion.all,
                                  showNoDateTasks: false,
                                ),
                              ),
                            ),
                          )
                        : null;
                    final miniCalendarItems = ScheduleProjection.filterByScope(
                      page?.valueOrNull?.items ?? const <ScheduleItem>[],
                      _scope,
                    );
                    return ScheduleSidebar(
                      selectedDate: _selectedDate,
                      firstWeekday: firstWeekday,
                      items: miniCalendarItems,
                      showEndBorder: false,
                      onDateSelected: _openDay,
                      onMonthSelected: _setMonth,
                      onYearSelected: _setYear,
                      onWeekSelected: _setWeek,
                      onAddAccount: () => unawaited(
                        context.push<void>('/settings?page=accounts'),
                      ),
                    );
                  },
                ),
              );
            }

            final coverageFilters = searchActive && effectiveSearch != null
                ? effectiveSearch.filters(_searchQuery)
                : ScheduleFilters(
                    accountIds: accountIds.toSet(),
                    sourceIds: visibility.visibleCalendarSourceIds,
                    sourceFilterActive: true,
                    includeCalendarEvents: _scope != ScheduleScope.tasks,
                  );
            final coverageRange = searchActive
                ? _searchCriteria?.range ?? range
                : range;
            final cloudCoverage =
                snapshot.hasData &&
                    !scheduleLoading &&
                    coverageFilters.requiresCalendarCoverage
                ? ref
                      .read(scheduleRepositoryProvider)
                      .cloudCoverageCompleteFor(
                        coverageRange,
                        filters: coverageFilters,
                      )
                : true;
            final header = widget.notificationDeadline != null
                ? _summaryHeader()
                : ScheduleToolbar(
                    mode: _mode,
                    range: range,
                    selectedDate: _selectedDate,
                    onToday: _goToToday,
                    onPrevious: _previous,
                    onNext: _next,
                    onModeChanged: _setMode,
                    canCreateEvent: writableSources.isNotEmpty,
                    canCreateTask: canCreateTask,
                    onCreateEvent: () => unawaited(
                      _openNewEvent(
                        writableSources,
                        _defaultSelectedDateStart(),
                      ),
                    ),
                    onCreateTask: () => unawaited(
                      _openNewTask(
                        accounts,
                        due: _day(_defaultSelectedDateStart()),
                      ),
                    ),
                    onCreateJournal: canCreateJournal ? _createJournal : null,
                    createMenuController: _createMenuController,
                    onRefresh: () => unawaited(_refreshAll()),
                    canRefresh: accounts.isNotEmpty,
                    showRefreshActivity: true,
                    refreshInProgress: ref.watch(
                      accountSyncActivityProvider.select(
                        (activity) => activity.busy(allSyncScope),
                      ),
                    ),
                    animateRefresh:
                        ref.watch(gtkAnimationsEnabledProvider).valueOrNull !=
                        false,
                    coverageComplete: cloudCoverage,
                    onCoverageSettings: () => unawaited(
                      context.push<void>('/settings?page=accounts'),
                    ),
                    onRetryCoverage: () => ref
                        .read(scheduleRepositoryProvider)
                        .retryCloudCoverage(coverageRange, coverageFilters),
                    canShowSidebar: canShowSidebar,
                    sidebarVisible: canShowSidebar && !_sidebarCollapsed,
                    onToggleSidebar: () =>
                        _handleHeaderAction(BusyMaxHeaderAction.sidebarToggle),
                    onSearch: () =>
                        _handleHeaderAction(BusyMaxHeaderAction.search),
                    searchActive: searchActive,
                    searchController: _searchController,
                    searchFocusRequest: _fallbackSearchFocusRequest,
                    onSearchChanged: _setSearchQuery,
                    onClearSearch: _clearSearchQuery,
                    onSearchFilters:
                        searchActive && (!canShowSidebar || _sidebarCollapsed)
                        ? _showSearchFilters
                        : null,
                    onMenuSelected: _handleToolbarMenu,
                  );
            final main = BusyMaxBinaryPresentation(
              alternateActive: searchActive,
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: _recordSchedulePointer,
                child: LinuxScheduleBody(
                  isLoading: scheduleLoading,
                  coverageComplete: cloudCoverage,
                  isUnavailable: scheduleUnavailable,
                  mode: displayMode,
                  range: displayRange,
                  selectedDate: searchActive
                      ? displayRange.start
                      : _selectedDate,
                  firstWeekday: _firstWeekday(context),
                  dayStartMinute: settings.scheduleDayStartMinute,
                  dayEndMinute: settings.scheduleDayEndMinute,
                  hasAnySources:
                      visibility.hasCalendarSources ||
                      visibility.hasTaskLists ||
                      journals.isNotEmpty,
                  hasAccounts: accounts.isNotEmpty,
                  items: items,
                  onOpenSettings: () =>
                      unawaited(context.push<void>('/settings')),
                  onRetry: _retrySchedule,
                  onRefresh: accounts.isEmpty
                      ? null
                      : () => unawaited(_refreshAll()),
                  onDaySelected: _setDate,
                  onYearDaySelected: _openDay,
                  onMonthSelected: _setMonth,
                  onWeekSelected: _setWeek,
                  onEmptySlot: (start) => unawaited(
                    _openCreateChoice(
                      accounts,
                      visibleSources,
                      start,
                      canCreateTask: canCreateTask,
                    ),
                  ),
                  onRangeCreated: writableSources.isNotEmpty
                      ? (interval) => unawaited(
                          _openNewEvent(
                            visibleSources,
                            interval.start,
                            end: interval.end,
                          ),
                        )
                      : null,
                  onReschedule: _rescheduleEvent,
                  onCreateAtDay: (day, {anchorContext}) => unawaited(
                    _openCreateChoice(
                      accounts,
                      visibleSources,
                      DateTime(day.year, day.month, day.day, 9),
                      canCreateTask: canCreateTask,
                      anchorContext: anchorContext,
                    ),
                  ),
                  onNewEvent: () =>
                      unawaited(_openNewEvent(visibleSources, _selectedDate)),
                  onNewTask: () => unawaited(_openNewTask(accounts)),
                  onPrevious: _previous,
                  onNext: _next,
                  onAgendaLoadMore:
                      widget.notificationDeadline == null &&
                          !searchActive &&
                          _mode == ScheduleViewMode.agenda
                      ? _loadMoreAgendaDays
                      : null,
                  hasMoreAgendaOverdueTasks:
                      !searchActive &&
                      _mode == ScheduleViewMode.agenda &&
                      (snapshot.data?.hasMoreOverdueTasks ?? false),
                  hasMoreAgendaNoDateTasks:
                      !searchActive &&
                      _mode == ScheduleViewMode.agenda &&
                      (snapshot.data?.hasMoreNoDateTasks ?? false),
                  onAgendaLoadMoreOverdue:
                      widget.notificationDeadline == null &&
                          !searchActive &&
                          _mode == ScheduleViewMode.agenda
                      ? _loadMoreAgendaOverdueTasks
                      : null,
                  onAgendaLoadMoreNoDate:
                      widget.notificationDeadline == null &&
                          !searchActive &&
                          _mode == ScheduleViewMode.agenda
                      ? _loadMoreAgendaNoDateTasks
                      : null,
                  onItemSelected: (context, item, [globalPosition]) =>
                      unawaited(
                        _openItem(
                          context,
                          item,
                          searchActive ? sources : visibleSources,
                          globalPosition: globalPosition,
                        ),
                      ),
                  onItemAnchorAvailable: _handleItemAnchorAvailable,
                  onTaskCompletionChanged: _setTaskCompleted,
                  onChecklistItemCompletionChanged: _setChecklistItemCompleted,
                  canCreateEvent:
                      widget.notificationDeadline == null &&
                      writableSources.isNotEmpty,
                  canCreateTask:
                      widget.notificationDeadline == null && canCreateTask,
                  searchActive: searchActive,
                  searchCriteria: effectiveSearch,
                  searchQuery: _searchQuery,
                  navigationIntent: _navigationIntent,
                  taskListMutationIntent: _mutations.current,
                  onTaskListMutationConsumed: _mutations.consume,
                ),
              ),
            );
            return Scaffold(
              backgroundColor: BusyMaxSurfaceColors.of(context).window,
              body: LayoutBuilder(
                builder: (context, constraints) {
                  final showSidebar =
                      widget.notificationDeadline == null &&
                      BusyMaxLayoutRules.showSidebar(constraints.maxWidth);
                  _latestCanShowSidebar = showSidebar;
                  final sidebar = BusyMaxBinaryPresentation(
                    alternateActive: searchActive && _searchCriteria != null,
                    child: buildSidebar(showSidebar && !_sidebarCollapsed),
                  );
                  final frame = LinuxPageFrame(
                    header: header,
                    body: main,
                    sidebarHeader: const BusyMaxLinuxBrandHeader(),
                    sidebarBody: widget.notificationDeadline == null
                        ? sidebar
                        : null,
                    sidebarAvailable: showSidebar,
                    sidebarExpanded: !_sidebarCollapsed,
                    sidebarTransitionGeneration: _sidebarTransitionGeneration,
                  );
                  return ScheduleTaskDetailsOverlay(
                    key: _taskDetailsOverlayKey,
                    target: _taskRoute.target,
                    closeWhenUnavailable:
                        _taskRoute.target != _initialTaskRouteTarget,
                    onClose: () => unawaited(_taskRoute.close()),
                    onWindowCloseRequested: _taskRoute.canClose,
                    onDirtyChanged: (dirty) {
                      _taskRoute.dirty = dirty;
                    },
                    onMutationCommitted: _mutations.fromEditor,
                    child: frame,
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _scheduleShortcutScope(Widget child) => ScheduleItemAnchorScope(
    onAnchorAvailable: _handleItemAnchorAvailable,
    child: _buildScheduleShortcuts(child),
  );

  Widget _buildScheduleShortcuts(Widget child) {
    return Shortcuts(
      shortcuts: _scheduleShortcuts,
      child: Actions(
        actions: {_ScheduleShortcutIntent: _ScheduleShortcutAction(this)},
        child: Focus(
          focusNode: _workspaceFocusNode,
          autofocus: true,
          child: child,
        ),
      ),
    );
  }

  Widget _summaryHeader() => BusyMaxLinuxHeaderLayout(
    leading: BusyMaxLinuxHeaderControlGroup(
      children: [
        YaruIconButton(
          key: const ValueKey('notification-summary-close'),
          icon: const Icon(Icons.close),
          tooltip: context.l10n.close,
          onPressed: () => GoRouter.of(context).pop(),
        ),
      ],
    ),
    title: Text(
      '${context.l10n.dueDate} · ${DateFormat.yMMMd(context.l10n.localeName).format(widget.notificationDeadline!)}',
      style: busyMaxLinuxHeaderTitleStyle(context),
    ),
    trailing: const SizedBox.shrink(),
  );

  void _handleToolbarMenu(ScheduleToolbarMenuAction action) {
    switch (action) {
      case ScheduleToolbarMenuAction.refresh:
        _handleHeaderAction(BusyMaxHeaderAction.refresh);
      case ScheduleToolbarMenuAction.settings:
        _handleHeaderAction(BusyMaxHeaderAction.settings);
      case ScheduleToolbarMenuAction.keyboardShortcuts:
        _handleHeaderAction(BusyMaxHeaderAction.keyboardShortcuts);
      case ScheduleToolbarMenuAction.reportIssue:
        _handleHeaderAction(BusyMaxHeaderAction.reportIssue);
      case ScheduleToolbarMenuAction.about:
        _handleHeaderAction(BusyMaxHeaderAction.aboutBusyMax);
    }
  }

  void _handleHeaderAction(BusyMaxHeaderAction action) {
    if (!_canHandleRouteShortcut()) {
      if (_taskRoute.target != null || _anchoredPopoverController.isOpen) {
        unawaited(_dismissModalThenHandleHeaderAction(action));
      }
      return;
    }
    _dispatchHeaderAction(action);
  }

  Future<void> _dismissModalThenHandleHeaderAction(
    BusyMaxHeaderAction action,
  ) async {
    if (_handlingModalHeaderAction) {
      return;
    }
    _handlingModalHeaderAction = true;
    try {
      if (_taskRoute.target != null) {
        if (!await _taskRoute.close()) return;
      } else if (_anchoredPopoverController.isOpen) {
        await _anchoredPopoverController.dismiss();
      } else {
        return;
      }
      if (!mounted || !_canHandleRouteShortcut()) {
        return;
      }
      _dispatchHeaderAction(action);
    } finally {
      _handlingModalHeaderAction = false;
    }
  }

  void _dispatchHeaderAction(BusyMaxHeaderAction action) {
    if (widget.notificationDeadline != null &&
        const {
          BusyMaxHeaderAction.sidebarToggle,
          BusyMaxHeaderAction.search,
          BusyMaxHeaderAction.today,
          BusyMaxHeaderAction.previous,
          BusyMaxHeaderAction.next,
          BusyMaxHeaderAction.viewModeDay,
          BusyMaxHeaderAction.viewModeWeek,
          BusyMaxHeaderAction.viewModeMonth,
          BusyMaxHeaderAction.viewModeYear,
          BusyMaxHeaderAction.viewModeAgenda,
          BusyMaxHeaderAction.createEvent,
          BusyMaxHeaderAction.createTask,
        }.contains(action)) {
      return;
    }
    switch (action) {
      case BusyMaxHeaderAction.back:
        return;
      case BusyMaxHeaderAction.sidebarToggle:
        if (!_latestCanShowSidebar) {
          if (_searchActive) unawaited(_showSearchFilters());
          return;
        }
        setState(() {
          _sidebarCollapsed = !_sidebarCollapsed;
          _sidebarTransitionGeneration += 1;
        });
      case BusyMaxHeaderAction.today:
        _goToToday();
      case BusyMaxHeaderAction.previous:
        if (_mode == ScheduleViewMode.agenda) {
          return;
        }
        _previous();
      case BusyMaxHeaderAction.next:
        if (_mode == ScheduleViewMode.agenda) {
          return;
        }
        _next();
      case BusyMaxHeaderAction.viewModeDay:
        _setMode(ScheduleViewMode.day);
      case BusyMaxHeaderAction.viewModeWeek:
        _setMode(ScheduleViewMode.week);
      case BusyMaxHeaderAction.viewModeMonth:
        _setMode(ScheduleViewMode.month);
      case BusyMaxHeaderAction.viewModeYear:
        _setMode(ScheduleViewMode.year);
      case BusyMaxHeaderAction.viewModeAgenda:
        _setMode(ScheduleViewMode.agenda);
      case BusyMaxHeaderAction.search:
        if (_searchActive) {
          _closeSearch();
        } else {
          _openSearch();
          _focusSearch();
        }
      case BusyMaxHeaderAction.createEvent:
        if (_latestWritableSources.isEmpty) {
          return;
        }
        unawaited(
          _openNewEvent(_latestWritableSources, _defaultSelectedDateStart()),
        );
      case BusyMaxHeaderAction.createTask:
        if (!_latestCanCreateTask) {
          return;
        }
        unawaited(
          _openNewTask(_latestAccounts, due: _day(_defaultSelectedDateStart())),
        );
      case BusyMaxHeaderAction.refresh:
        unawaited(_refreshAll());
      case BusyMaxHeaderAction.settings:
        unawaited(context.push<void>('/settings'));
      case BusyMaxHeaderAction.keyboardShortcuts:
        unawaited(showBusyMaxKeyboardShortcutsDialog(context));
      case BusyMaxHeaderAction.reportIssue:
        unawaited(
          showBusyMaxFeedbackDialog(
            context,
            submissionService: ref.read(feedbackSubmissionServiceProvider),
          ),
        );
      case BusyMaxHeaderAction.aboutBusyMax:
        unawaited(showBusyMaxAboutDialog(context));
    }
  }

  ScheduleRange _range(BuildContext context) {
    final firstWeekday = _firstWeekday(context);
    if (_scope == ScheduleScope.upcoming) {
      return _agendaRangeFromToday();
    }
    return switch (_mode) {
      ScheduleViewMode.day => ScheduleRange.day(_selectedDate),
      ScheduleViewMode.week => ScheduleRange.week(
        _selectedDate,
        firstWeekday: firstWeekday,
      ),
      ScheduleViewMode.month => ScheduleRange.month(
        _selectedDate,
        firstWeekday: firstWeekday,
      ),
      ScheduleViewMode.year => ScheduleRange.year(_selectedDate),
      ScheduleViewMode.agenda => _agendaRangeFromToday(),
    };
  }

  ScheduleRange _agendaRangeFromToday() {
    return ScheduleRange.days(DateTime.now(), count: _agendaLoadedDays);
  }

  ScheduleRange _rangeForSearchResults(
    List<ScheduleItem> items,
    ScheduleRange fallback,
  ) {
    final days = items
        .map((item) => item.start)
        .nonNulls
        .map(ScheduleProjection.day)
        .toList();
    if (days.isEmpty) {
      return fallback;
    }
    days.sort();
    return ScheduleRange(
      start: days.first,
      end: DateTime(days.last.year, days.last.month, days.last.day + 1),
    );
  }

  void _initializeSearch() {
    final visibility = _searchVisibility;
    if (!_searchInventoryReady || visibility == null) return;
    _initialSearchCriteria = ScheduleSearchCriteria(
      type: switch (_scope) {
        ScheduleScope.events => ScheduleSearchType.events,
        ScheduleScope.tasks => ScheduleSearchType.tasks,
        _ => ScheduleSearchType.all,
      },
      referenceDate: _day(DateTime.now()),
      firstWeekday: _firstWeekday(context),
      sourceIds: visibility.visibleCalendarSourceIds,
      taskListKeys: visibility.visibleTaskListKeys,
      journalSourceIds: visibility.visibleJournalSourceIds,
    ).remapTaskLists(ref.read(taskListIdReplacementsProvider));
    _searchCriteria = _initialSearchCriteria;
  }

  void _openSearch() {
    setState(() {
      _sidebarBeforeSearch = _sidebarCollapsed;
      _searchActive = true;
      _initializeSearch();
    });
  }

  Widget _searchFilterPanel({VoidCallback? refresh, bool sidebar = true}) =>
      ScheduleSearchFilters(
        value: _searchCriteria!,
        accounts: [
          for (final account in _latestAccounts)
            if (_searchVisibility?.hiddenAccountIds.contains(account.id) !=
                true)
              account,
        ],
        sources: _searchSources,
        taskLists: _searchTaskLists,
        journalSources: _journalSources,
        sidebar: sidebar,
        showEndBorder: false,
        onChanged: (value) {
          setState(
            () => _searchCriteria = value.copyWith(
              firstWeekday: _firstWeekday(context),
            ),
          );
          refresh?.call();
        },
        onClear: () {
          setState(
            () => _searchCriteria = _initialSearchCriteria?.copyWith(
              firstWeekday: _firstWeekday(context),
            ),
          );
          refresh?.call();
        },
      );

  Future<void> _showSearchFilters() async {
    if (_searchCriteria == null) return;
    final dismissWhenWide = !BusyMaxLayoutRules.showSidebar(
      MediaQuery.sizeOf(context).width,
    );
    var dismissScheduled = false;
    await showBusyMaxModalDialog<void>(
      context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) {
          if (dismissWhenWide &&
              BusyMaxLayoutRules.showSidebar(
                MediaQuery.sizeOf(context).width,
              )) {
            if (!dismissScheduled) {
              dismissScheduled = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (context.mounted) Navigator.of(context).maybePop();
              });
            }
            return const SizedBox.shrink();
          }
          return BusyMaxDialogShell(
            title: dialogContext.l10n.searchFilters,
            children: [
              _searchFilterPanel(sidebar: false, refresh: () => update(() {})),
            ],
          );
        },
      ),
    );
  }

  ScheduleQuery? _scheduleQuery({
    required ScheduleRange range,
    required bool searchActive,
    required ScheduleSearchCriteria? searchCriteria,
    required Set<String> accountIds,
    required Set<String> sourceIds,
    required Set<ScheduleTaskListKey> taskListKeys,
    required Set<String> journalSourceIds,
  }) {
    if (widget.notificationDeadline case final deadline?) {
      return ScheduleQuery(
        ScheduleRange.day(deadline),
        ScheduleFilters(
          includeCalendarEvents: false,
          notificationDeadline: deadline,
        ),
      );
    }
    if (searchActive) {
      return searchCriteria == null
          ? null
          : ScheduleQuery(
              searchCriteria.range ?? range,
              searchCriteria.filters(_searchQuery),
            );
    }
    return ScheduleQuery(
      range,
      ScheduleFilters(
        query: _searchQuery,
        accountIds: accountIds,
        sourceIds: sourceIds,
        taskListKeys: taskListKeys,
        sourceFilterActive: true,
        taskListFilterActive: true,
        journalSourceIds: journalSourceIds,
        journalSourceFilterActive: true,
        includeJournals: true,
        includeCalendarEvents: _scope != ScheduleScope.tasks,
        includeTasks: _scope != ScheduleScope.events,
        taskCompletion: ScheduleTaskCompletion.all,
        showNoDateTasks: _mode != ScheduleViewMode.agenda,
      ),
      agenda: _mode == ScheduleViewMode.agenda
          ? (overdue: _agendaOverdueTaskLimit, noDate: _agendaNoDateTaskLimit)
          : null,
    );
  }

  List<ScheduleItem> _agendaItems(
    List<ScheduleItem> items,
    ScheduleRange range,
  ) => scheduleAgendaItems(items, range);

  void _setDate(DateTime date) {
    setState(() {
      _navigationIntent = null;
      if (_scope == ScheduleScope.today || _scope == ScheduleScope.upcoming) {
        _scope = ScheduleScope.all;
      }
      _selectedDate = _day(date);
      if (_mode == ScheduleViewMode.agenda) {
        _resetAgendaLoadedDays();
      }
    });
  }

  void _openDay(DateTime date) {
    setState(() {
      if (_scope == ScheduleScope.today || _scope == ScheduleScope.upcoming) {
        _scope = ScheduleScope.all;
      }
      _selectedDate = _day(date);
      _mode = ScheduleViewMode.day;
      _lastSettingsMode = ScheduleViewMode.day;
    });
    unawaited(
      ref
          .read(appSettingsControllerProvider.notifier)
          .setScheduleViewMode(ScheduleViewMode.day),
    );
  }

  void _setWeek(DateTime weekStart) {
    setState(() {
      if (_scope == ScheduleScope.today || _scope == ScheduleScope.upcoming) {
        _scope = ScheduleScope.all;
      }
      _selectedDate = _day(weekStart);
      _mode = ScheduleViewMode.week;
      _lastSettingsMode = ScheduleViewMode.week;
    });
    unawaited(
      ref
          .read(appSettingsControllerProvider.notifier)
          .setScheduleViewMode(ScheduleViewMode.week),
    );
  }

  void _setMonth(DateTime month) {
    setState(() {
      if (_scope == ScheduleScope.today || _scope == ScheduleScope.upcoming) {
        _scope = ScheduleScope.all;
      }
      _selectedDate = DateTime(month.year, month.month);
      _mode = ScheduleViewMode.month;
      _lastSettingsMode = ScheduleViewMode.month;
    });
    unawaited(
      ref
          .read(appSettingsControllerProvider.notifier)
          .setScheduleViewMode(ScheduleViewMode.month),
    );
  }

  void _setYear(DateTime year) {
    setState(() {
      if (_scope == ScheduleScope.today || _scope == ScheduleScope.upcoming) {
        _scope = ScheduleScope.all;
      }
      _selectedDate = DateTime(year.year);
      _mode = ScheduleViewMode.year;
      _lastSettingsMode = ScheduleViewMode.year;
    });
    unawaited(
      ref
          .read(appSettingsControllerProvider.notifier)
          .setScheduleViewMode(ScheduleViewMode.year),
    );
  }

  void _applyInitialScope() {
    switch (_scope) {
      case ScheduleScope.today:
        _selectedDate = _day(DateTime.now());
      case ScheduleScope.upcoming:
        _selectedDate = _day(DateTime.now());
        _mode = ScheduleViewMode.agenda;
      case ScheduleScope.tasks:
        _selectedDate = _day(DateTime.now());
        _mode = ScheduleViewMode.agenda;
      case ScheduleScope.all || ScheduleScope.events:
        break;
    }
  }

  void _syncModeFromSettings(ScheduleViewMode settingsMode) {
    final previousSettingsMode = _lastSettingsMode;
    if (previousSettingsMode == settingsMode) {
      return;
    }
    _lastSettingsMode = settingsMode;
    if (_scope != ScheduleScope.all && _scope != ScheduleScope.events) {
      return;
    }
    if (previousSettingsMode == null || _mode == previousSettingsMode) {
      if (_mode != ScheduleViewMode.agenda &&
          settingsMode == ScheduleViewMode.agenda) {
        _selectedDate = _day(DateTime.now());
        _resetAgendaLoadedDays();
      }
      _mode = settingsMode;
    }
  }

  void _goToToday() {
    if (_searchActive) return;
    setState(() {
      _navigationIntent = ScheduleNavigationIntent(
        cause: ScheduleNavigationCause.today,
        target: _day(DateTime.now()),
        direction: 0,
        generation: ++_navigationGeneration,
      );
      _selectedDate = _day(DateTime.now());
      if (_mode == ScheduleViewMode.agenda) {
        _resetAgendaLoadedDays();
      }
      if (_scope == ScheduleScope.today || _scope == ScheduleScope.upcoming) {
        _scope = ScheduleScope.all;
      }
    });
  }

  void _setMode(ScheduleViewMode mode, {DateTime? agendaDate}) {
    if (_searchActive || widget.notificationDeadline != null) return;
    if (_mode == mode) {
      if (mode == ScheduleViewMode.agenda && agendaDate != null) {
        _setDate(agendaDate);
      }
      return;
    }
    setState(() {
      _navigationIntent = null;
      _mode = mode;
      _lastSettingsMode = mode;
      if (mode == ScheduleViewMode.agenda) {
        _selectedDate = _day(agendaDate ?? DateTime.now());
        _resetAgendaLoadedDays();
      }
      if (_scope == ScheduleScope.today || _scope == ScheduleScope.upcoming) {
        _scope = ScheduleScope.all;
      }
    });
    unawaited(
      ref
          .read(appSettingsControllerProvider.notifier)
          .setScheduleViewMode(mode),
    );
  }

  void _focusSearch() {
    setState(() => _fallbackSearchFocusRequest += 1);
  }

  void _setSearchQuery(String value) {
    if (_searchQuery == value && _searchController.text == value) {
      return;
    }
    setState(() {
      _searchQuery = value;
      if (_searchController.text != value) {
        _searchController.value = TextEditingValue(
          text: value,
          selection: TextSelection.collapsed(offset: value.length),
        );
      }
    });
  }

  void _clearSearchQuery() {
    _setSearchQuery('');
  }

  void _closeSearch() {
    setState(() {
      _searchActive = false;
      _sidebarCollapsed = _sidebarBeforeSearch ?? _sidebarCollapsed;
      _sidebarBeforeSearch = null;
      _searchCriteria = null;
      _initialSearchCriteria = null;
      _searchQuery = '';
      _searchController.clear();
    });
    _workspaceFocusNode.requestFocus();
  }

  void _previous() => _movePeriod(-1);
  void _next() => _movePeriod(1);

  void _movePeriod(int direction) {
    if (_searchActive || _mode == ScheduleViewMode.agenda) return;
    setState(() {
      final target = adjacentScheduleDate(
        _selectedDate,
        _mode,
        direction,
        retainDayInYear: true,
      );
      _selectedDate = target;
      _navigationIntent = ScheduleNavigationIntent(
        cause: ScheduleNavigationCause.adjacentPeriod,
        target: target,
        direction: direction,
        generation: ++_navigationGeneration,
      );
      if (_scope == ScheduleScope.today || _scope == ScheduleScope.upcoming) {
        _scope = ScheduleScope.all;
      }
    });
  }

  bool _isScheduleShortcutEnabled(_ScheduleShortcut command) {
    if (!_canHandleRouteShortcut()) {
      return false;
    }
    if (widget.notificationDeadline != null) {
      return command == _ScheduleShortcut.dismissSearch;
    }
    return switch (command) {
      _ScheduleShortcut.search => true,
      _ScheduleShortcut.sidebar => _latestCanShowSidebar || _searchActive,
      _ScheduleShortcut.dismissSearch => _searchActive,
      _ScheduleShortcut.newEvent =>
        _canHandleScheduleShortcut() && _latestWritableSources.isNotEmpty,
      _ScheduleShortcut.newTask =>
        _canHandleScheduleShortcut() && _latestCanCreateTask,
      _ScheduleShortcut.newJournal =>
        _canHandleScheduleShortcut() && _latestCanCreateJournal,
      _ScheduleShortcut.today ||
      _ScheduleShortcut.day ||
      _ScheduleShortcut.week ||
      _ScheduleShortcut.month ||
      _ScheduleShortcut.year ||
      _ScheduleShortcut.agenda => _canHandleScheduleShortcut(),
      _ScheduleShortcut.previous || _ScheduleShortcut.next =>
        _canHandleScheduleShortcut() && _mode != ScheduleViewMode.agenda,
    };
  }

  void _invokeScheduleShortcut(_ScheduleShortcut command) {
    switch (command) {
      case _ScheduleShortcut.search:
        if (!_searchActive) {
          _openSearch();
        }
        _focusSearch();
      case _ScheduleShortcut.sidebar:
        _handleHeaderAction(BusyMaxHeaderAction.sidebarToggle);
      case _ScheduleShortcut.dismissSearch:
        if (widget.notificationDeadline != null) {
          GoRouter.of(context).pop();
        } else {
          _closeSearch();
        }
      case _ScheduleShortcut.previous:
        _previous();
      case _ScheduleShortcut.next:
        _next();
      case _ScheduleShortcut.newEvent:
        unawaited(
          _openNewEvent(_latestWritableSources, _defaultSelectedDateStart()),
        );
      case _ScheduleShortcut.newTask:
        unawaited(_openNewTask(_latestAccounts, due: _day(_selectedDate)));
      case _ScheduleShortcut.newJournal:
        _createJournal();
      case _ScheduleShortcut.today:
        _goToToday();
      case _ScheduleShortcut.day:
        _setMode(ScheduleViewMode.day);
      case _ScheduleShortcut.week:
        _setMode(ScheduleViewMode.week);
      case _ScheduleShortcut.month:
        _setMode(ScheduleViewMode.month);
      case _ScheduleShortcut.year:
        _setMode(ScheduleViewMode.year);
      case _ScheduleShortcut.agenda:
        _setMode(ScheduleViewMode.agenda);
    }
  }

  void _createJournal() {
    unawaited(showLinuxJournalDialog(context, JournalPaneAction.create));
  }

  DateTime _defaultSelectedDateStart() {
    return DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      9,
    );
  }

  bool _canHandleScheduleShortcut() {
    if (!_canHandleRouteShortcut() || _searchActive) {
      return false;
    }
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null) {
      return true;
    }
    return focusContext.widget is! EditableText &&
        focusContext.findAncestorWidgetOfExactType<EditableText>() == null;
  }

  bool _canHandleRouteShortcut() {
    if (!mounted || _taskRoute.target != null) {
      return false;
    }
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      return false;
    }
    return true;
  }

  void _loadMoreAgendaDays() {
    if (_mode != ScheduleViewMode.agenda) {
      return;
    }
    setState(() {
      _agendaLoadedDays += _agendaPageDays;
    });
  }

  void _loadMoreAgendaOverdueTasks() {
    if (_mode != ScheduleViewMode.agenda) {
      return;
    }
    setState(() {
      _agendaOverdueTaskLimit += _agendaTaskBucketPageSize;
    });
  }

  void _loadMoreAgendaNoDateTasks() {
    if (_mode != ScheduleViewMode.agenda) {
      return;
    }
    setState(() {
      _agendaNoDateTaskLimit += _agendaTaskBucketPageSize;
    });
  }

  void _resetAgendaLoadedDays() {
    _agendaLoadedDays = _agendaInitialDays;
    _agendaOverdueTaskLimit = _agendaInitialTaskBucketLimit;
    _agendaNoDateTaskLimit = _agendaInitialTaskBucketLimit;
  }

  Future<void> _openCreateChoice(
    List<AccountEntity> accounts,
    List<CalendarSourceEntity> sources,
    DateTime start, {
    required bool canCreateTask,
    BuildContext? anchorContext,
  }) async {
    if (_createChoiceMenuSession != null) {
      return;
    }
    final writableSources = writableCalendarSources(sources);
    final recentAnchorPoint = _takeRecentSchedulePointerPosition();
    final anchorPoint = anchorContext == null ? recentAnchorPoint : null;
    final canCreateEvent = writableSources.isNotEmpty;
    final journalDestination = _journalSources
        .where(
          (source) =>
              _searchVisibility?.visibleJournalSourceIds.contains(source.id) ==
                  true &&
              collectionCapabilitiesFromStored(source).canAttemptCreateJournal,
        )
        .firstOrNull;
    if (!canCreateEvent && !canCreateTask && journalDestination == null) {
      return;
    }
    final directChoice = singleAvailableScheduleCreateChoice(
      canCreateEvent: canCreateEvent,
      canCreateTask: canCreateTask,
      canCreateJournal: journalDestination != null,
    );
    if (directChoice != null) {
      await _openScheduleCreateChoice(
        directChoice,
        accounts: accounts,
        writableSources: writableSources,
        start: start,
      );
      return;
    }
    final menuSession = BusyMaxMenuSession();
    _createChoiceMenuSession = menuSession;
    ScheduleCreateChoice? choice;
    try {
      choice = await showScheduleCreateMenu(
        context: context,
        anchorContext: anchorContext?.mounted == true
            ? anchorContext
            : _createChoiceAnchorContext(),
        anchorPoint: anchorPoint,
        preferAbove: anchorContext != null,
        session: menuSession,
        canCreateEvent: canCreateEvent,
        canCreateTask: canCreateTask,
        canCreateJournal: journalDestination != null,
      );
    } finally {
      if (identical(_createChoiceMenuSession, menuSession)) {
        _createChoiceMenuSession = null;
      }
    }
    if (!mounted || choice == null) {
      return;
    }
    await _openScheduleCreateChoice(
      choice,
      accounts: accounts,
      writableSources: writableSources,
      start: start,
    );
  }

  Future<void> _openScheduleCreateChoice(
    ScheduleCreateChoice choice, {
    required List<AccountEntity> accounts,
    required List<CalendarSourceEntity> writableSources,
    required DateTime start,
  }) async {
    switch (choice) {
      case ScheduleCreateChoice.event:
        await _openNewEvent(writableSources, start);
      case ScheduleCreateChoice.task:
        await _openNewTask(accounts, due: _day(start));
      case ScheduleCreateChoice.journal:
        await showLinuxJournalDialog(
          context,
          JournalPaneAction.create,
          initialDate: start,
        );
    }
  }

  void _recordSchedulePointer(PointerDownEvent event) {
    _recentSchedulePointerPosition = event.position;
    _recentSchedulePointerTime = _pointerAnchorClock.elapsed;
  }

  Offset? _takeRecentSchedulePointerPosition() {
    final position = _recentSchedulePointerPosition;
    final recordedAt = _recentSchedulePointerTime;
    _recentSchedulePointerPosition = null;
    _recentSchedulePointerTime = null;
    if (HardwareKeyboard.instance.logicalKeysPressed.isNotEmpty ||
        position == null ||
        recordedAt == null) {
      return null;
    }
    final age = _pointerAnchorClock.elapsed - recordedAt;
    return age <= _pointerAnchorLifetime ? position : null;
  }

  BuildContext _createChoiceAnchorContext() {
    final focusedContext = FocusManager.instance.primaryFocus?.context;
    if (focusedContext == null ||
        !focusedContext.mounted ||
        ModalRoute.of(focusedContext) != ModalRoute.of(context)) {
      return context;
    }
    final renderObject = focusedContext.findRenderObject();
    return renderObject is RenderBox && renderObject.hasSize
        ? focusedContext
        : context;
  }

  Future<void> _openNewEvent(
    List<CalendarSourceEntity> sources,
    DateTime start, {
    DateTime? end,
  }) async {
    final writableSources = writableCalendarSources(sources);
    if (writableSources.isEmpty) {
      return;
    }
    final settings = ref.read(appSettingsControllerProvider);
    final allWritableSources = writableCalendarSources(_searchSources);
    final source =
        preferredCreationDestination(
          allWritableSources,
          selected: settings.defaultCalendar,
          lastUsed: settings.lastUsedCalendar,
          destinationOf: (source) =>
              CreationDestination(accountId: source.accountId, id: source.id),
        ) ??
        writableSources.first;
    await _openEventEditor(
      EventEditorDraft.newEvent(
        accountId: source.accountId,
        sourceId: source.id,
        providerCalendarId: source.providerCalendarId,
        start: start,
        end: end ?? start.add(const Duration(hours: 1)),
      ).copyWith(
        startTimeZone: ref.read(localTimeZoneProvider),
        endTimeZone: ref.read(localTimeZoneProvider),
      ),
      allWritableSources.isEmpty ? writableSources : allWritableSources,
    );
  }

  Future<void> _openItem(
    BuildContext anchorContext,
    ScheduleItem item,
    List<CalendarSourceEntity> sources, {
    Offset? globalPosition,
  }) async {
    final journal = item is JournalScheduleItem
        ? await JournalItemDetails.load(
            JournalRepository(ref.read(databaseProvider)),
            item,
            context.l10n.scheduleUnavailable,
          )
        : null;
    if (!mounted || !anchorContext.mounted) return;
    if (item is JournalScheduleItem && journal?.hasConflict == true) {
      await _openJournalEditor(anchorContext, item);
      return;
    }
    final locationDestination = resolveSavedScheduleLocation(
      item: item,
      repository: ref.read(locationResolutionRepositoryProvider),
    );
    final action = await showScheduleItemDetailsPopover(
      context: anchorContext,
      anchorContext: anchorContext,
      item: item,
      locationDestinationFuture: locationDestination,
      anchorPoint: globalPosition,
      journal: journal,
      saveJournalAttachment: journal == null
          ? null
          : journalDesktopFiles.saveAttachment,
    );
    if (!mounted || action == null) return;
    if (item is JournalScheduleItem && journal != null) {
      // A Schedule refresh can replace the row while its details are open.
      await _handleJournalDetailsAction(item, journal, action);
      return;
    }
    final anchorMounted = anchorContext.mounted;
    // A refresh can replace the row while the details are open. Resolve
    // CalDAV edit and export actions against the current repository data.
    if (!anchorMounted &&
        !(item.provider.isDav &&
            (action == ScheduleItemDetailsAction.edit ||
                action == ScheduleItemDetailsAction.export))) {
      return;
    }
    switch (action) {
      case ScheduleItemDetailsAction.export:
        await _exportItem(item, requireAuthoritative: !anchorMounted);
      case ScheduleItemDetailsAction.edit:
        if (item.capabilities.canEdit) {
          await _editItem(item, sources);
        }
      case ScheduleItemDetailsAction.delete:
        if (item.capabilities.canDelete) {
          await _deleteItem(item);
        }
      case ScheduleItemDetailsAction.joinMeeting:
        if (item is CalendarScheduleItem) {
          await _joinMeeting(item);
        }
      case ScheduleItemDetailsAction.attachments:
        if (item is CalendarScheduleItem) {
          await showLinuxEventAttachmentsDialog(context, item);
        }
      case ScheduleItemDetailsAction.acceptInvitation:
        if (item is CalendarScheduleItem) {
          await _respondToInvitation(item, CalendarInvitationResponse.accept);
        }
      case ScheduleItemDetailsAction.tentativeInvitation:
        if (item is CalendarScheduleItem) {
          await _respondToInvitation(
            item,
            CalendarInvitationResponse.tentative,
          );
        }
      case ScheduleItemDetailsAction.declineInvitation:
        if (item is CalendarScheduleItem) {
          await _respondToInvitation(item, CalendarInvitationResponse.decline);
        }
      case ScheduleItemDetailsAction.openLocation:
        await _openSavedLocation(await locationDestination);
      case ScheduleItemDetailsAction.journalReview:
      case ScheduleItemDetailsAction.journalOccurrence:
      case ScheduleItemDetailsAction.journalFuture:
        break;
    }
  }

  Future<void> _openJournalEditor(
    BuildContext parent,
    JournalScheduleItem item, {
    bool? scope,
  }) => showLinuxJournalDialog(
    parent,
    JournalPaneAction.open,
    item: item,
    initialOccurrenceScope: scope,
    openLinkedJournal: (anchor, linked) => _openItem(anchor, linked, const []),
  );

  Future<void> _handleJournalDetailsAction(
    JournalScheduleItem item,
    JournalItemDetails details,
    ScheduleItemDetailsAction action,
  ) async {
    final parent = context;
    final actions = JournalItemDetailsActions(
      JournalRepository(ref.read(databaseProvider)),
      item,
      journalDesktopFiles,
    );
    try {
      switch (action) {
        case ScheduleItemDetailsAction.export:
          await actions.export();
        case ScheduleItemDetailsAction.delete:
          final confirmed = await showBusyMaxConfirm(
            parent,
            title: parent.l10n.delete,
            message: parent.l10n.journalDeleteSeries,
            confirmLabel: parent.l10n.delete,
            destructive: true,
          );
          if (!confirmed || !mounted) return;
          if (await actions.delete(details.snapshot!) && parent.mounted) {
            await _openJournalEditor(parent, item);
          }
        case ScheduleItemDetailsAction.edit:
        case ScheduleItemDetailsAction.journalReview:
        case ScheduleItemDetailsAction.journalOccurrence:
        case ScheduleItemDetailsAction.journalFuture:
          await _openJournalEditor(
            parent,
            item,
            scope: switch (action) {
              ScheduleItemDetailsAction.journalOccurrence => false,
              ScheduleItemDetailsAction.journalFuture => true,
              _ => null,
            },
          );
        default:
          break;
      }
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.journalOperationFailed)),
        );
      }
    }
  }

  Future<void> _openSavedLocation(
    ExternalLocationDestination? destination,
  ) async {
    try {
      final launcher =
          widget.externalLocationLauncher ??
          ExternalLocationLauncher(
            platform: () => ExternalLocationPlatform.linux,
          );
      final result = await launcher.open(destination);
      if (result == ExternalLocationLaunchResult.opened) return;
    } on Object {
      // The external handoff is best-effort and never affects saved data.
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.externalLocationOpenFailed)),
      );
    }
  }

  Future<void> _editItem(
    ScheduleItem item,
    List<CalendarSourceEntity> sources,
  ) async {
    if (!item.capabilities.canEdit) {
      return;
    }
    if (item is CalendarScheduleItem) {
      final detail = await ref
          .read(calendarRepositoryProvider)
          .loadEventDetail(item.id);
      if (!mounted || detail == null) {
        return;
      }
      await _openEventEditor(EventEditorDraft.fromEventDetail(detail), sources);
      return;
    }
    if (item is TaskScheduleItem) {
      _openTaskDetails(item);
    }
  }

  Future<void> _exportItem(
    ScheduleItem item, {
    required bool requireAuthoritative,
  }) async {
    try {
      final raw = await ref
          .read(scheduleExportProvider)
          .prepare(
            item,
            requireAuthoritative: requireAuthoritative,
            chooseSeries: () async => !mounted ? null : _chooseSeriesExport(),
          );
      if (raw == null || !mounted) return;
      final file = await exportICalendarWithSaveDialog(
        suggestedName: scheduleExportFileName(item),
        calendarData: raw,
      );
      if (file == null) {
        return;
      }
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.exportedFile(file.path))),
      );
    } on Object catch (error) {
      if (error is NetworkUnavailableException) {
        return;
      }
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.exportFailed(redactForLog(error)))),
      );
    }
  }

  Future<bool?> _chooseSeriesExport() => showBusyMaxModalEditorDialog<bool>(
    context,
    maxHeight: 300,
    builder: (dialogContext) => BusyMaxModalEditorScaffold(
      title: context.l10n.export,
      cancelLabel: context.l10n.cancel,
      saveLabel: context.l10n.export,
      onCancel: () => Navigator.of(dialogContext).pop(),
      onSave: null,
      children: [
        BusyMaxGroupedList(
          filled: true,
          children: [
            BusyMaxActionRow(
              title: context.l10n.singleOccurrence,
              onTap: () => Navigator.of(dialogContext).pop(false),
            ),
            BusyMaxActionRow(
              title: context.l10n.entireSeries,
              onTap: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        ),
      ],
    ),
  );

  void _openTaskDetails(TaskScheduleItem item) {
    unawaited(
      _taskRoute.open(
        ScheduleTaskTarget(
          accountId: item.accountId,
          taskListId: item.sourceId,
          taskId: item.id,
        ),
      ),
    );
  }

  ScheduleTaskListKey? get _initialTaskListKey {
    final accountId = widget.initialTaskAccountId?.trim();
    final taskListId = widget.initialTaskListId?.trim();
    if (accountId == null ||
        accountId.isEmpty ||
        taskListId == null ||
        taskListId.isEmpty) {
      return null;
    }
    return ScheduleTaskListKey(accountId: accountId, taskListId: taskListId);
  }

  ScheduleTaskTarget? get _initialTaskRouteTarget {
    final listKey = _initialTaskListKey;
    final taskId = widget.initialTaskId?.trim();
    if (listKey == null || taskId == null || taskId.isEmpty) {
      return null;
    }
    return ScheduleTaskTarget(
      accountId: listKey.accountId,
      taskListId: listKey.taskListId,
      taskId: taskId,
    );
  }

  void _scheduleInitialTaskWatch() {
    unawaited(
      _taskRoute.follow(
        _initialTaskRouteTarget,
        ready: WidgetsBinding.instance.endOfFrame,
      ),
    );
  }

  Future<void> _rescheduleEvent(
    ScheduleRescheduleRequest request,
    bool Function() isActive,
  ) async {
    try {
      final result = await ScheduleReschedulingCoordinator(
        repository: ref.read(calendarRepositoryProvider),
        confirmSeriesTimingChange: (change, scope) async {
          if (!mounted) return false;
          final following = scope == RecurringEventMutationScope.thisAndFuture;
          return showBusyMaxConfirm(
            context,
            title: context.l10n.repeat,
            message: context.l10n.seriesPatternChangeConfirmation(
              recurrenceRuleSummary(
                context,
                change.previewRule(following: following, original: true),
                timeZone: change.timeZone,
              ),
              recurrenceRuleSummary(
                context,
                change.previewRule(following: following),
                timeZone: change.timeZone,
              ),
            ),
            confirmLabel: context.l10n.save,
          );
        },
        chooseScope: (detail, following) => _chooseRecurringEventMutationScope(
          detail.provider,
          editing: true,
          supportsFollowingOverride: following,
        ),
        chooseGuestUpdates: (draft) => showCalendarGuestDeliveryDialog(
          context,
          provider: request.item.provider,
          action: CalendarGuestDeliveryAction.save,
        ),
        requestSync: (accountId) async => ref
            .read(
              pendingCalendarMutationSyncRequesterForAccountProvider(accountId),
            )
            .request(),
      ).commit(request, isActive: () => mounted && isActive());
      if (!mounted) return;
      setState(() {});
      if (result == ScheduleRescheduleResult.savedWithNotificationFailure) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.scheduleRescheduleNotificationsFailed),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is StaleEventTiming
                ? context.l10n.scheduleRescheduleStale
                : context.l10n.scheduleRescheduleFailed,
          ),
        ),
      );
      setState(() {});
    }
  }

  void _requestCalendarMutationSync(String accountId) {
    unawaited(() async {
      await _syncCalendarMutation(accountId);
    }());
  }

  Future<bool> _syncCalendarMutation(String accountId) async {
    try {
      final account = await ref
          .read(accountsRepositoryProvider)
          .accountById(accountId);
      if (account?.isSyncEligible != true) {
        throw AccountNotSyncEligibleException(
          needsReconnect: account?.needsReconnect == true,
        );
      }
      await withSyncTrigger(
        SyncTrigger.localMutation,
        () => ref
            .read(accountSyncOperationsProvider)
            .syncCalendar(accountId, full: false),
      );
      return true;
    } on Object catch (error) {
      if (!mounted) {
        return false;
      }
      await showAccountSyncFailure(context, ref, accountId, error);
      return false;
    }
  }

  Future<void> _syncMovedEvent(
    String destinationAccountId,
    String sourceAccountId,
  ) async {
    final destinationSynced = await _syncCalendarMutation(destinationAccountId);
    if (destinationSynced) {
      await _syncCalendarMutation(sourceAccountId);
    }
  }

  Future<void> _openEventEditor(
    EventEditorDraft draft,
    List<CalendarSourceEntity> sources,
  ) async {
    final editableSources = writableCalendarSources(
      sources,
      editingSourceId: draft.eventId == null ? null : draft.sourceId,
    );
    if (editableSources.every((source) => source.id != draft.sourceId)) {
      return;
    }
    final result = await showBusyMaxEventEditorDialog(
      context,
      initialDraft: draft,
      sources: editableSources,
      accounts: _latestAccounts,
      categorySuggestionsByAccount: _categorySuggestionsByAccount(),
      submit: (edited, guestPolicy) async {
        final settings = ref.read(appSettingsControllerProvider.notifier);
        final outcome = await saveEventDraft(
          repository: ref.read(calendarRepositoryProvider),
          draft: edited,
          guestPolicy: guestPolicy,
          rememberDestination: () => settings.rememberCalendar(
            CreationDestination(
              accountId: edited.accountId,
              id: edited.sourceId,
            ),
          ),
          requestSync: () {
            if (draft.accountId == edited.accountId) {
              _requestCalendarMutationSync(edited.accountId);
            } else {
              unawaited(_syncMovedEvent(edited.accountId, draft.accountId));
            }
          },
        );
        if (mounted && outcome == EventSaveOutcome.followUpPending) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(context.l10n.pendingLocally)));
        }
      },
    );
    if (!mounted || result == null) {
      return;
    }
    final deletedEventId = result.deletedEventId;
    if (deletedEventId != null) {
      await _deleteEvent(
        deletedEventId,
        recurringScope: result.deletionScope,
        guestUpdatePolicy: result.guestUpdatePolicy,
      );
      return;
    }
  }

  Future<void> _deleteEvent(
    String eventId, {
    RecurringEventMutationScope? recurringScope,
    CalendarGuestUpdatePolicy guestUpdatePolicy =
        CalendarGuestUpdatePolicy.send,
  }) async {
    final accountId = await ref
        .read(calendarRepositoryProvider)
        .deleteLocalEvent(
          eventId,
          recurringScope: recurringScope,
          guestUpdatePolicy: guestUpdatePolicy,
        );
    _requestCalendarMutationSync(accountId);
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _deleteItem(ScheduleItem item) async {
    if (!item.capabilities.canDelete) {
      return;
    }
    RecurringEventMutationScope? recurringScope;
    if (item is CalendarScheduleItem && item.providerRecurringEventId != null) {
      recurringScope = await _chooseRecurringEventMutationScope(
        item.provider,
        supportsFollowingOverride: item.isDavSchedulingAttendee ? false : null,
      );
      if (recurringScope == null || !mounted) return;
    }
    var guestUpdatePolicy = CalendarGuestUpdatePolicy.send;
    if (item is CalendarScheduleItem &&
        (item.mayNotifyParticipants ||
            (item.provider != BusyProvider.caldav &&
                item.isOrganizer == true &&
                _calendarItemHasExternalGuests(item)))) {
      final choice = await showCalendarGuestDeliveryDialog(
        context,
        provider: item.provider,
        action: CalendarGuestDeliveryAction.delete,
      );
      if (choice == null) return;
      guestUpdatePolicy = choice;
    } else {
      final confirmed = await showBusyMaxConfirm(
        context,
        title: item is CalendarScheduleItem
            ? item.isDavSchedulingAttendee
                  ? context.l10n.nextcloudDeclineAndRemove
                  : context.l10n.deleteEvent
            : context.l10n.deleteTask,
        message: item is CalendarScheduleItem && item.isDavSchedulingAttendee
            ? context.l10n.nextcloudDeclineRemovalWarning
            : item is TaskScheduleItem
            ? item.isAssigned
                  ? '${context.l10n.deleteTaskConfirmation(item.title)}\n\n${context.l10n.deleteAssignedTaskWarning}'
                  : context.l10n.deleteTaskConfirmation(item.title)
            : context.l10n.deleteCalendarConfirmation(item.title),
        confirmLabel:
            item is CalendarScheduleItem && item.isDavSchedulingAttendee
            ? context.l10n.nextcloudDeclineAndRemove
            : context.l10n.delete,
        destructive: true,
      );
      if (!confirmed) return;
    }
    if (item is CalendarScheduleItem) {
      await _deleteEvent(
        item.id,
        recurringScope: recurringScope,
        guestUpdatePolicy: guestUpdatePolicy,
      );
      return;
    }
    if (item is TaskScheduleItem) {
      await _mutations.delete(item);
      if (mounted) setState(() {});
    }
  }

  Future<void> _respondToInvitation(
    CalendarScheduleItem item,
    CalendarInvitationResponse response,
  ) async {
    if (!item.canRespondToInvitation) return;
    try {
      RecurringEventMutationScope? scope;
      if (item.usesDavScheduling && item.providerRecurringEventId != null) {
        scope = await _chooseRecurringEventMutationScope(
          item.provider,
          editing: true,
          supportsFollowingOverride: false,
        );
        if (scope == null || !mounted) return;
      }
      final accountId = await ref
          .read(calendarRepositoryProvider)
          .respondToLocalEvent(item.id, response, recurringScope: scope);
      _requestCalendarMutationSync(accountId);
      if (mounted) setState(() {});
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.invitationResponseFailed(
              item.usesDavScheduling
                  ? localizedNextcloudCollectionError(context.l10n, error)
                  : redactForLog(error),
            ),
          ),
        ),
      );
    }
  }

  Future<void> _joinMeeting(CalendarScheduleItem item) async {
    final opened = await openScheduleWebLink(item.joinMeetingUrl);
    if (!opened && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.joinMeetingFailed)));
    }
  }

  Future<RecurringEventMutationScope?> _chooseRecurringEventMutationScope(
    BusyProvider provider, {
    bool editing = false,
    bool? supportsFollowingOverride,
  }) {
    final supportsFollowing =
        supportsFollowingOverride ??
        supportsThisAndFollowingEventMutation(provider);
    return showBusyMaxModalEditorDialog<RecurringEventMutationScope>(
      context,
      maxHeight: 420,
      builder: (dialogContext) => BusyMaxModalEditorScaffold(
        title: context.l10n.recurringEventScope,
        cancelLabel: context.l10n.cancel,
        saveLabel: editing ? context.l10n.save : context.l10n.delete,
        onCancel: () => Navigator.of(dialogContext).pop(),
        onSave: null,
        children: [
          BusyMaxGroupedList(
            filled: true,
            children: [
              BusyMaxActionRow(
                title: context.l10n.singleOccurrence,
                subtitle: context.l10n.chooseRecurringEventScope,
                leading: const Icon(Icons.event_outlined),
                onTap: () =>
                    Navigator.of(dialogContext)
                        .pop(RecurringEventMutationScope.singleOccurrence),
              ),
              BusyMaxActionRow(
                title: context.l10n.thisAndFollowingEvents,
                subtitle: supportsFollowing
                    ? null
                    : context.l10n.thisAndFutureUnavailable,
                leading: Icon(
                  supportsFollowing
                      ? Icons.update_outlined
                      : Icons.update_disabled_outlined,
                ),
                enabled: supportsFollowing,
                onTap: supportsFollowing
                    ? () =>
                          Navigator.of(dialogContext)
                              .pop(RecurringEventMutationScope.thisAndFuture)
                    : null,
              ),
              BusyMaxActionRow(
                title: context.l10n.entireSeries,
                leading: const Icon(Icons.repeat),
                onTap: () =>
                    Navigator.of(dialogContext)
                        .pop(RecurringEventMutationScope.entireSeries),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openNewTask(
    List<AccountEntity> accounts, {
    DateTime? due,
  }) async {
    if (accounts.isEmpty) {
      return;
    }
    TaskListEntity? initialList;
    final routedListKey = _initialTaskListKey;
    if (routedListKey != null) {
      for (final list in _latestEligibleVisibleTaskLists) {
        if (list.accountId == routedListKey.accountId &&
            list.id == routedListKey.taskListId &&
            ref.read(scheduleTaskListCreateEligibleProvider(list))) {
          initialList = list;
          break;
        }
      }
      if (initialList == null &&
          accounts.any((account) => account.id == routedListKey.accountId)) {
        final routedAccountLists = await ref
            .read(
              taskListsRepositoryForAccountProvider(routedListKey.accountId),
            )
            .listTaskLists();
        if (!mounted) {
          return;
        }
        for (final list in routedAccountLists) {
          if (list.id == routedListKey.taskListId &&
              ref.read(scheduleTaskListCreateEligibleProvider(list))) {
            initialList = list;
            break;
          }
        }
      }
    }
    if (initialList == null) {
      final settings = ref.read(appSettingsControllerProvider);
      initialList = preferredCreationDestination(
        _searchTaskLists.where(
          (list) => ref.read(scheduleTaskListCreateEligibleProvider(list)),
        ),
        selected: settings.defaultTaskList,
        lastUsed: settings.lastUsedTaskList,
        destinationOf: (list) =>
            CreationDestination(accountId: list.accountId, id: list.id),
      );
    }
    final draft = await showBusyMaxNewTaskDialog(
      context,
      ref: ref,
      accounts: accounts,
      initialAccountId:
          initialList?.accountId ?? ref.read(activeAccountProvider),
      initialListId: initialList?.id,
      initialDueUtc: due,
    );
    if (draft == null) {
      return;
    }
    final taskId = draft.committedTaskId!;
    unawaited(
      ref
          .read(appSettingsControllerProvider.notifier)
          .rememberTaskList(
            CreationDestination(
              accountId: draft.accountId,
              id: draft.taskListId,
            ),
          ),
    );
    if (mounted) {
      _mutations.begin(
        presentation: TaskListMutationPresentation.insertion,
        accountId: draft.accountId,
        taskListId: draft.taskListId,
        taskId: taskId,
      );
    }
  }

  Map<String, List<String>> _categorySuggestionsByAccount() {
    final byAccount = <String, Set<String>>{};
    for (final item in _latestItems) {
      if (item.categories.isEmpty) {
        continue;
      }
      byAccount
          .putIfAbsent(item.accountId, () => <String>{})
          .addAll(
            item.categories.where((category) => category.trim().isNotEmpty),
          );
    }
    return {
      for (final entry in byAccount.entries)
        entry.key: entry.value.toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())),
    };
  }

  Future<void> _setTaskCompleted(TaskScheduleItem item, bool completed) async {
    try {
      await _mutations.setCompleted(item, completed);
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l10n.operationFailed)));
      }
    }
  }

  Future<void> _setChecklistItemCompleted(
    TaskScheduleItem parent,
    TaskChecklistItemEntity item,
    bool completed,
  ) async {
    try {
      await _mutations.setChecklistCompleted(parent, item.id, completed);
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.syncFailed(
              localizedSyncFailureMessage(
                context.l10n,
                error,
                networkUnavailableMessage: context.l10n.networkOfflineTryAgain,
              ),
            ),
          ),
        ),
      );
    }
  }

  Future<void> _refreshAll() => refreshFromLinux(context, ref, allSyncScope);

  void _retrySchedule() {
    ref.invalidate(accountsStreamProvider);
    ref.invalidate(scheduleCalendarSourcesProvider);
    ref.invalidate(scheduleTaskListsForAccountProvider);
    ref.invalidate(schedulePageProvider);
  }

  void _consumePendingCommand(
    List<CalendarSourceEntity> sources,
    List<AccountEntity> accounts,
    List<CalendarSourceEntity> notificationSources,
  ) {
    final command = ref.watch(scheduleWorkspaceCommandProvider);
    if (command == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      ref.read(scheduleWorkspaceCommandProvider.notifier).state = null;
      switch (command.kind) {
        case ScheduleWorkspaceCommandKind.today:
          _goToToday();
        case ScheduleWorkspaceCommandKind.agenda:
          _setMode(ScheduleViewMode.agenda, agendaDate: command.date);
        case ScheduleWorkspaceCommandKind.newEvent:
          unawaited(_openNewEvent(sources, _selectedDate));
        case ScheduleWorkspaceCommandKind.newTask:
          unawaited(_openNewTask(accounts));
        case ScheduleWorkspaceCommandKind.openDate:
          _openCommandDate(command.date);
        case ScheduleWorkspaceCommandKind.openCalendarEvent:
          _queueAnchoredCommand(command, notificationSources);
        case ScheduleWorkspaceCommandKind.openTask:
          _queueAnchoredCommand(command, notificationSources);
      }
    });
  }

  void _queueAnchoredCommand(
    ScheduleWorkspaceCommand command,
    List<CalendarSourceEntity> sources,
  ) {
    _pendingAnchoredCommand = command;
    _pendingAnchoredSources = List<CalendarSourceEntity>.unmodifiable(sources);
    setState(() {
      _revealedNotificationTarget = command;
      _scope = ScheduleScope.all;
      _searchActive = false;
      _sidebarCollapsed = _sidebarBeforeSearch ?? _sidebarCollapsed;
      _sidebarBeforeSearch = null;
      _searchCriteria = null;
      _initialSearchCriteria = null;
      _searchQuery = '';
      _searchController.clear();
    });
    _openCommandDate(command.date ?? DateTime.now());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _tryOpenPendingAnchoredCommand();
      }
    });
  }

  void _handleItemAnchorAvailable(ScheduleItem item, BuildContext context) {
    _itemAnchorContexts[_itemAnchorKey(item)] = context;
    _tryOpenPendingAnchoredCommand();
  }

  void _tryOpenPendingAnchoredCommand() {
    if (!mounted) {
      return;
    }
    final command = _pendingAnchoredCommand;
    if (command == null) {
      return;
    }
    final item = _findLatestCommandItem(command);
    if (item == null) {
      return;
    }
    final anchorContext = _itemAnchorContexts[_itemAnchorKey(item)];
    if (anchorContext == null || !anchorContext.mounted) {
      return;
    }
    final sources = _pendingAnchoredSources;
    _pendingAnchoredCommand = null;
    _pendingAnchoredSources = const <CalendarSourceEntity>[];
    unawaited(
      _openRevealedNotificationItem(anchorContext, item, sources, command),
    );
  }

  Future<void> _openRevealedNotificationItem(
    BuildContext anchorContext,
    ScheduleItem item,
    List<CalendarSourceEntity> sources,
    ScheduleWorkspaceCommand command,
  ) async {
    try {
      await _openItem(anchorContext, item, sources);
    } finally {
      if (mounted && _revealedNotificationTarget == command) {
        setState(() => _revealedNotificationTarget = null);
      }
    }
  }

  ScheduleItem? _findLatestCommandItem(ScheduleWorkspaceCommand command) {
    return switch (command.kind) {
      ScheduleWorkspaceCommandKind.openCalendarEvent =>
        _findCommandItem<CalendarScheduleItem>(_latestItems, command),
      ScheduleWorkspaceCommandKind.openTask =>
        _findCommandItem<TaskScheduleItem>(_latestItems, command),
      _ => null,
    };
  }

  void _openCommandDate(DateTime? date) {
    if (date == null) {
      return;
    }
    setState(() {
      if (_scope == ScheduleScope.today || _scope == ScheduleScope.upcoming) {
        _scope = ScheduleScope.all;
      }
      _selectedDate = _day(date);
      _mode = ScheduleViewMode.day;
      _lastSettingsMode = ScheduleViewMode.day;
    });
    unawaited(
      ref
          .read(appSettingsControllerProvider.notifier)
          .setScheduleViewMode(ScheduleViewMode.day),
    );
  }
}

String _itemAnchorKey(ScheduleItem item) {
  return '${item.kind.name}:${item.accountId}:${item.sourceId}:${item.id}';
}

T? _findCommandItem<T extends ScheduleItem>(
  List<ScheduleItem> items,
  ScheduleWorkspaceCommand command,
) {
  for (final item in items) {
    if (item is T && command.matchesItem(item)) {
      return item;
    }
  }
  return null;
}

class _ScheduleShortcutAction extends ContextAction<_ScheduleShortcutIntent> {
  _ScheduleShortcutAction(this.state);

  final _ScheduleWorkspaceState state;

  @override
  bool isEnabled(_ScheduleShortcutIntent intent, [BuildContext? context]) {
    return state._isScheduleShortcutEnabled(intent.command);
  }

  @override
  Object? invoke(_ScheduleShortcutIntent intent, [BuildContext? context]) {
    state._invokeScheduleShortcut(intent.command);
    return null;
  }
}

int _firstWeekday(BuildContext context) {
  return BusyMaxWeekPreferencesScope.firstWeekdayOf(context);
}

DateTime _day(DateTime date) => DateTime(date.year, date.month, date.day);
