import 'dart:async';
import 'dart:convert';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busymax_android_platform/busymax_android_platform.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../app/app_bootstrap.dart';
import '../../app/common/busymax_motion_widgets.dart';
import '../../dav/storage/dav_collection_capabilities.dart';
import '../../features/accounts/data/accounts_repository.dart';
import '../../features/calendar/data/calendar_repository.dart';
import '../../features/calendar/domain/event_editor_draft.dart';
import '../../features/sync/sync_activity_icon.dart';
import '../../features/sync/sync_request.dart';
import '../../features/task_lists/data/task_lists_repository.dart';
import '../../features/tasks/data/tasks_repository.dart';
import '../../features/tasks/domain/task_checklist_item.dart';
import '../../journal/presentation/journal_pane.dart';
import '../../l10n/l10n.dart';
import '../../providers/busy_provider.dart';
import '../../schedule/schedule_agenda_query.dart';
import '../../schedule/schedule_creation_destinations.dart';
import '../../schedule/schedule_filters.dart';
import '../../schedule/schedule_item.dart';
import '../../schedule/schedule_navigation_intent.dart';
import '../../schedule/schedule_projection.dart';
import '../../schedule/schedule_range.dart';
import '../../schedule/schedule_search_criteria.dart';
import '../../schedule/schedule_sidebar_sources.dart';
import '../../schedule/schedule_source_visibility.dart';
import '../../schedule/schedule_view_mode.dart';
import '../../schedule/schedule_task_mutations.dart';
import '../../schedule/task_list_mutation_intent.dart';
import '../../ui/common/schedule/mini_calendar.dart';
import '../android_local_network_access.dart';
import '../android_workspace_navigation.dart';
import 'android_date_picker.dart';
import 'android_event_editor.dart';
import 'android_feedback_screen.dart';
import 'android_schedule_body.dart';
import 'android_schedule_coverage_dialog.dart';
import 'android_schedule_details.dart';
import 'android_schedule_format.dart';
import 'android_schedule_query.dart';
import 'android_schedule_search_filters.dart';
import 'android_settings_screen.dart';
import 'android_sources_pane.dart';
import 'android_tasks_screen.dart';

export 'android_event_editor.dart';
export 'android_schedule_format.dart'
    show androidMonthGridRange, androidYearGridRange;

class AndroidScheduleScreen extends ConsumerStatefulWidget {
  const AndroidScheduleScreen({super.key});

  @override
  ConsumerState<AndroidScheduleScreen> createState() =>
      _AndroidScheduleScreenState();
}

class _AndroidScheduleScreenState extends ConsumerState<AndroidScheduleScreen>
    with RouteAware {
  AndroidWorkspaceRequest? _queuedRequest;
  ModalRoute<dynamic>? _workspaceRoute;
  DateTime _anchor = DateTime.now();
  DateTime? _searchAnchor;
  List<ScheduleItem>? _cachedSearchItems;
  ScheduleSearchCriteria? _cachedSearchCriteria;
  String? _cachedSearchQuery;
  ScheduleAgendaPage? _cachedAgendaPage;
  String? _cachedAgendaScope;
  int _agendaDays = 30;
  int _overdueLimit = 8;
  int _noDateLimit = 8;
  DateTime? _notificationDate;
  bool _searching = false;
  bool _sidebarVisible = true;
  bool _persistentSourcesAvailable = false;
  bool _searchFiltersVisible = true;
  bool _allTaskLists = false;
  TaskListEntity? _creationTaskList;
  String _query = '';
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  ScheduleSearchCriteria? _searchCriteria;
  ScheduleSearchCriteria? _initialSearchCriteria;
  var _searchFirstWeekday = DateTime.monday;
  var _searchRequestGeneration = 0;
  var _navigationGeneration = 0;
  var _navigationDirection = 0;
  late final _mutations = ScheduleTaskMutations(
    repositoryFor: (id) => ref.read(tasksRepositoryForAccountProvider(id)),
    onChanged: () {
      if (mounted) setState(() {});
    },
    includeCompletedTimestamp: false,
  );
  late final _details = AndroidScheduleDetails(
    ref,
    onEditorResult: _consumeEditorResult,
    onMutationFailed: _mutations.clear,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != _workspaceRoute && route != null) {
      androidWorkspaceRouteObserver.unsubscribe(this);
      androidWorkspaceRouteObserver.subscribe(this, route);
      _workspaceRoute = route;
    }
    final firstWeekday = androidFirstWeekday(context);
    if (_searchFirstWeekday == firstWeekday) {
      return;
    }
    _searchFirstWeekday = firstWeekday;
    _searchCriteria = _searchCriteria?.copyWith(firstWeekday: firstWeekday);
    _initialSearchCriteria = _initialSearchCriteria?.copyWith(
      firstWeekday: firstWeekday,
    );
  }

  @override
  void dispose() {
    androidWorkspaceRouteObserver.unsubscribe(this);
    _searchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didPopNext() {
    final request = _queuedRequest;
    if (request != null) {
      _queuedRequest = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_openWorkspaceRequest(request));
        }
      });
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
    if (_allTaskLists && _searchCriteria != null) {
      final lists = ref.watch(scheduleTaskListsProvider).valueOrNull;
      if (lists != null) {
        _searchCriteria = _searchCriteria!.copyWith(
          taskListKeys: {
            for (final list in lists)
              ScheduleTaskListKey(
                accountId: list.accountId,
                taskListId: list.id,
              ),
          },
        );
      }
    }
    ref.listen(androidWorkspaceRequestProvider, (_, request) {
      if (request != null) {
        unawaited(_openWorkspaceRequest(request));
      }
    });
    final mode = settings.androidScheduleViewMode ?? settings.scheduleViewMode;
    final page = ref.watch(
      androidScheduleItemsProvider((
        anchor: DateTime(_anchor.year, _anchor.month, _anchor.day),
        mode: mode,
        query: _query,
        search: _searching ? _searchCriteria : null,
        firstWeekday: androidFirstWeekday(context),
        agendaDays: _agendaDays,
        overdueLimit: _overdueLimit,
        noDateLimit: _noDateLimit,
        notificationDate: _notificationDate,
      )),
    );
    final sourceInventory = ref.watch(calendarSourcesStreamProvider);
    final taskInventory = ref.watch(scheduleTaskListsProvider);
    final visibility = ScheduleSourceVisibility.fromSources(
      calendarSources: sourceInventory.valueOrNull ?? const [],
      taskLists: taskInventory.valueOrNull ?? const [],
      journals:
          ref.watch(scheduleJournalSourcesProvider).valueOrNull ?? const [],
      settings: settings,
    );
    var items = page.whenData((value) => value.items);
    if (!_searching && mode == ScheduleViewMode.agenda) {
      final sourceKeys = visibility.visibleCalendarSourceIds.toList()..sort();
      final listKeys =
          visibility.visibleTaskListKeys
              .map((key) => '${key.accountId}\u0000${key.taskListId}')
              .toList()
            ..sort();
      final scope = jsonEncode([
        ScheduleProjection.day(DateTime.now()).toIso8601String(),
        sourceKeys,
        listKeys,
        ...visibility.visibleJournalSourceIds.toList()..sort(),
      ]);
      if (!sourceInventory.isLoading &&
          !taskInventory.isLoading &&
          _cachedAgendaScope != scope) {
        _cachedAgendaPage = null;
        _cachedAgendaScope = scope;
      }
      if (page.hasValue) {
        _cachedAgendaPage = page.requireValue;
      }
      if (!items.hasValue && _cachedAgendaPage != null) {
        items = items.copyWithPrevious(AsyncData(_cachedAgendaPage!.items));
      }
    }
    final searchCriteria = _searchCriteria;
    if (_searching && searchCriteria != null) {
      if (_cachedSearchCriteria != searchCriteria ||
          _cachedSearchQuery != _query) {
        _cachedSearchItems = null;
        _cachedSearchCriteria = searchCriteria;
        _cachedSearchQuery = _query;
      }
      if (items.hasValue) {
        _cachedSearchItems = items.requireValue;
      } else if (_cachedSearchItems != null) {
        items = items.copyWithPrevious(AsyncData(_cachedSearchItems!));
      }
    }
    if (_notificationDate == null && visibility.hiddenAccountIds.isNotEmpty) {
      items = items.whenData(
        (visibleItems) => [
          for (final item in visibleItems)
            if (!visibility.hiddenAccountIds.contains(item.accountId)) item,
        ],
      );
    }
    final effectiveSearch = searchCriteria == null
        ? null
        : visibility.maskSearch(searchCriteria);
    final displayedRange =
        searchCriteria?.range ??
        (mode == ScheduleViewMode.agenda
            ? ScheduleRange.days(DateTime.now(), count: _agendaDays)
            : androidRangeFor(
                DateTime(_anchor.year, _anchor.month, _anchor.day),
                mode,
                firstWeekday: androidFirstWeekday(context),
              ));
    final coverageFilters = _searching && effectiveSearch != null
        ? effectiveSearch.filters(_query)
        : ScheduleFilters(
            sourceIds: visibility.visibleCalendarSourceIds,
            sourceFilterActive: true,
          );
    final bool? coverageComplete =
        _notificationDate == null &&
            items.hasValue &&
            coverageFilters.requiresCalendarCoverage
        ? ref
              .read(scheduleRepositoryProvider)
              .cloudCoverageCompleteFor(
                displayedRange,
                filters: coverageFilters,
              )
        : true;
    final presentation = _searching && effectiveSearch != null
        ? _buildSearchPresentation(
            items: items,
            criteria: effectiveSearch,
            query: _query,
            coverageComplete: coverageComplete,
          )
        : _buildCalendarPresentation(
            items: items,
            mode: mode,
            agendaPage: page.valueOrNull ?? _cachedAgendaPage,
            coverageComplete: coverageComplete,
          );
    final coverageWarning = coverageComplete == false
        ? IconButton(
            key: const ValueKey('schedule-coverage-warning'),
            tooltip: context.l10n.scheduleCoverageWarning,
            icon: const Icon(Icons.warning_amber_rounded, size: 20),
            onPressed: () => unawaited(
              showScheduleCoverage(
                context,
                () => ref
                    .read(scheduleRepositoryProvider)
                    .retryCloudCoverage(displayedRange, coverageFilters),
                openSettings: () => unawaited(
                  Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => const AndroidSettingsScreen(
                        category: AndroidSettingsCategory.accounts,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          )
        : null;
    return PopScope(
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _searching) {
          _closeSearch();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: _searching
                ? context.l10n.searchFiltersAction
                : context.l10n.collectionSettings,
            icon: const Icon(Icons.view_sidebar_outlined),
            onPressed: () {
              if (_persistentSourcesAvailable) {
                setState(() {
                  if (_searching) {
                    _searchFiltersVisible = !_searchFiltersVisible;
                  } else {
                    _sidebarVisible = !_sidebarVisible;
                  }
                });
              } else if (_searching) {
                _showSearchFilters();
              } else {
                _showSources(context);
              }
            },
          ),
          bottom: _searching
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(52),
                  child: _navigationRow(context, mode, coverageWarning),
                ),
          title: BusyMaxBinaryPresentation(
            alternateActive: _searching,
            child: _searching
                ? TextField(
                    controller: _searchController,
                    focusNode: _searchFocusNode,
                    decoration: InputDecoration(
                      hintText: context.l10n.windowsSearch,
                      border: InputBorder.none,
                      prefixIcon: coverageWarning,
                      suffixIcon: IconButton(
                        tooltip: MaterialLocalizations.of(context)
                            .clearButtonTooltip,
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
                    ),
                    onChanged: (value) => setState(() {
                      _query = value;
                      _notificationDate = null;
                    }),
                  )
                : InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: mode == ScheduleViewMode.agenda ? null : _selectDate,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Tooltip(
                            message: androidPeriodLabel(context, _anchor, mode),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Text(
                                androidPeriodLabel(context, _anchor, mode),
                                maxLines: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
          actions: [
            IconButton(
              tooltip: context.l10n.windowsSearch,
              onPressed: _searching ? _closeSearch : _openSearch,
              icon: Icon(_searching ? Icons.close : Icons.search),
            ),
            if (!_searching && MediaQuery.sizeOf(context).width >= 760)
              IconButton(
                tooltip: context.l10n.refreshAll,
                icon: const SyncActivityIcon(
                  scope: allSyncScope,
                  refresh: Icon(Icons.refresh),
                  warning: Icon(Icons.warning_amber_rounded),
                  child: Icon(Icons.refresh),
                ),
                onPressed: () => unawaited(_refreshWorkspace()),
              ),
            PopupMenuButton<String>(
              key: const ValueKey('android-workspace-menu'),
              tooltip: context.l10n.options,
              icon: _searching || MediaQuery.sizeOf(context).width < 760
                  ? const SyncActivityIcon(
                      scope: allSyncScope,
                      refresh: Icon(Icons.refresh),
                      warning: Icon(Icons.warning_amber_rounded),
                      child: Icon(Icons.more_vert),
                    )
                  : null,
              onSelected: (value) async {
                switch (value) {
                  case 'refresh':
                    await _refreshWorkspace();
                  case 'settings':
                    if (context.mounted) {
                      await Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => const AndroidSettingsScreen(),
                        ),
                      );
                    }
                  case 'report':
                    if (context.mounted) {
                      await Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => const AndroidFeedbackScreen(),
                        ),
                      );
                    }
                  case 'about':
                    final info = await PackageInfo.fromPlatform();
                    if (context.mounted) {
                      showAboutDialog(
                        context: context,
                        applicationName: 'BusyMax',
                        applicationVersion: info.version,
                        applicationLegalese: '© BusyStack',
                      );
                    }
                }
              },
              itemBuilder: (context) => [
                if (_searching || MediaQuery.sizeOf(context).width < 760)
                  PopupMenuItem(
                    value: 'refresh',
                    child: Text(context.l10n.refreshAll),
                  ),
                PopupMenuItem(
                  value: 'settings',
                  child: Text(context.l10n.settings),
                ),
                PopupMenuItem(
                  value: 'report',
                  enabled: ref
                      .read(buildConfigProvider)
                      .feedbackEndpoint
                      .isNotEmpty,
                  child: Text(context.l10n.sendFeedback),
                ),
                PopupMenuItem(
                  value: 'about',
                  child: Text(context.l10n.aboutBusyMax),
                ),
              ],
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            _persistentSourcesAvailable =
                constraints.maxWidth >= 980 &&
                constraints.maxHeight >=
                    (_searching
                        ? 240
                        : miniCalendarPreferredHeight(context, 320) + 220);
            return Row(
              children: [
                if (_persistentSourcesAvailable &&
                    (_searching ? _searchFiltersVisible : _sidebarVisible)) ...[
                  SizedBox(
                    width: 320,
                    child: _searching ? _searchFilterPanel() : _sourcesPane(),
                  ),
                  const VerticalDivider(width: 1),
                ],
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: BusyMaxBinaryPresentation(
                          alternateActive: _searching,
                          child: presentation,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildCalendarPresentation({
    required AsyncValue<List<ScheduleItem>> items,
    required ScheduleViewMode mode,
    ScheduleAgendaPage? agendaPage,
    required bool? coverageComplete,
  }) {
    final accounts = ref.watch(accountsStreamProvider);
    final sourceState = ref.watch(calendarSourcesStreamProvider);
    final listState = ref.watch(scheduleTaskListsProvider);
    final visibility = ScheduleSourceVisibility.fromSources(
      calendarSources: sourceState.valueOrNull ?? const [],
      taskLists: listState.valueOrNull ?? const [],
      journals:
          ref.watch(scheduleJournalSourcesProvider).valueOrNull ?? const [],
      settings: ref.watch(appSettingsControllerProvider),
    );
    if (!items.isLoading &&
        !items.hasError &&
        accounts.hasValue &&
        accounts.requireValue.isNotEmpty &&
        sourceState.hasValue &&
        listState.hasValue &&
        !visibility.hasCalendarSources &&
        !visibility.hasTaskLists &&
        visibility.visibleJournalSourceIds.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.calendar_today_outlined),
              const SizedBox(height: 12),
              Text(
                context.l10n.scheduleNoVisibleSources,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                context.l10n.scheduleNoSourcesDescription,
                textAlign: TextAlign.center,
              ),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => const AndroidSettingsScreen(),
                      ),
                    ),
                    child: Text(context.l10n.settings),
                  ),
                  OutlinedButton(
                    onPressed: () => unawaited(_refreshWorkspace()),
                    child: Text(context.l10n.refreshAll),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    // A provider-family key change may be loading for longer than the period
    // motion. Keep the destination calendar mounted with an empty, coherent
    // projection instead of replacing it with the progress indicator.
    final rawItems = items.valueOrNull ?? const <ScheduleItem>[];
    final displayedItems = mode == ScheduleViewMode.agenda
        ? scheduleAgendaItems(
            rawItems,
            ScheduleRange.days(DateTime.now(), count: _agendaDays),
          )
        : rawItems;
    return Stack(
      fit: StackFit.expand,
      children: [
        BusyMaxDirectionalEntrance(
          generation: _navigationGeneration,
          direction: _navigationDirection,
          child: AndroidScheduleBody(
            anchor: _anchor,
            mode: mode,
            items: displayedItems,
            onSelectDate: (date) => setState(() => _anchor = date),
            onModeChanged: (value) => unawaited(
              ref
                  .read(appSettingsControllerProvider.notifier)
                  .setAndroidScheduleViewMode(value),
            ),
            onOpen: (item) => _details.showItem(context, item),
            onTaskCompletionChanged: _setTaskCompleted,
            taskMutationIntent: _mutations.current,
            taskMutationsInFlight: _mutations.pending,
            onTaskMutationConsumed: _mutations.consume,
            agendaPage: agendaPage,
            agendaRange: ScheduleRange.days(DateTime.now(), count: _agendaDays),
            canCreateEvent: _canCreateEvent,
            canCreateTask: _canCreateTask,
            onLoadMore: () => setState(() => _agendaDays += 30),
            onLoadMoreOverdue: () => setState(() => _overdueLimit += 8),
            onLoadMoreNoDate: () => setState(() => _noDateLimit += 8),
            onCreate: (start, end) => end == null
                ? _createItem(context, start: start)
                : _createEvent(context, start: start, end: end),
            onToggleChecklist: _toggleChecklist,
            onReschedule: _details.rescheduleEvent,
            dayStartMinute: ref
                .watch(appSettingsControllerProvider)
                .scheduleDayStartMinute,
            dayEndMinute: ref
                .watch(appSettingsControllerProvider)
                .scheduleDayEndMinute,
            agendaEmptyBuilder: items.isLoading || coverageComplete != true
                ? (context) => const SizedBox.shrink()
                : (context) =>
                      Center(child: Text(context.l10n.noScheduleItems)),
          ),
        ),
        if (items.isLoading)
          IgnorePointer(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 8),
                  Text(context.l10n.scheduleLoading),
                ],
              ),
            ),
          ),
        if (items.hasError && !items.hasValue)
          Positioned.fill(
            child: ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: Column(
                children: [
                  Expanded(
                    child: _Message(
                      icon: Icons.error_outline,
                      title: context.l10n.scheduleUnavailable,
                      detail: '${items.error}',
                    ),
                  ),
                  TextButton(
                    onPressed: _retrySchedule,
                    child: Text(context.l10n.retry),
                  ),
                ],
              ),
            ),
          ),
        if (items.hasError && items.hasValue)
          Align(
            alignment: Alignment.topCenter,
            child: Material(
              child: ListTile(
                title: Text(context.l10n.scheduleUnavailable),
                trailing: TextButton(
                  onPressed: _retrySchedule,
                  child: Text(context.l10n.retry),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSearchPresentation({
    required AsyncValue<List<ScheduleItem>> items,
    required ScheduleSearchCriteria criteria,
    required String query,
    required bool? coverageComplete,
  }) {
    if (items.isLoading && items.valueOrNull == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (items.hasError && items.valueOrNull == null) {
      return Column(
        children: [
          Expanded(
            child: _Message(
              icon: Icons.error_outline,
              title:
                  criteria.type == ScheduleSearchType.tasks ||
                      ref.watch(scheduleTaskListsProvider).hasError
                  ? context.l10n.collectionsLoadFailed
                  : context.l10n.scheduleUnavailable,
              detail: context.l10n.networkOfflineTryAgain,
            ),
          ),
          TextButton(
            onPressed: () => _retrySchedule(),
            child: Text(context.l10n.retry),
          ),
        ],
      );
    }
    return Column(
      children: [
        if (items.hasError)
          ListTile(
            title: Text(context.l10n.scheduleUnavailable),
            trailing: TextButton(
              onPressed: () => _retrySchedule(),
              child: Text(context.l10n.retry),
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () {
              final filters = criteria.filters(query);
              final range = criteria.range;
              if (range == null || !filters.requiresCalendarCoverage) {
                _retrySchedule();
                return Future.value();
              }
              return ref
                  .read(scheduleRepositoryProvider)
                  .retryCloudCoverage(range, filters);
            },
            child: AndroidAgendaList(
              key: const ValueKey('android-search-results'),
              items: items.valueOrNull ?? const [],
              onOpen: (item) => _details.showItem(context, item),
              onTaskCompletionChanged: _setTaskCompleted,
              onToggleChecklist: _toggleChecklist,
              searchCriteria: criteria,
              searchQuery: query,
              taskMutationIntent: _mutations.current,
              taskMutationsInFlight: _mutations.pending,
              onTaskMutationConsumed: _mutations.consume,
              emptyBuilder: (context) => coverageComplete != true
                  ? const SizedBox.shrink()
                  : _Message(
                      icon: Icons.search_off,
                      title: !criteria.hasSources
                          ? context.l10n.searchNoSources
                          : context.l10n.scheduleNoMatchingItems,
                      detail: context.l10n.scheduleNoSearchResultsDescription,
                    ),
            ),
          ),
        ),
      ],
    );
  }

  void _retrySchedule() {
    ref.invalidate(scheduleTaskListsForAccountProvider);
    ref.invalidate(scheduleTaskListsProvider);
    ref.invalidate(calendarSourcesStreamProvider);
    ref.invalidate(schedulePageProvider);
    ref.invalidate(androidScheduleItemsProvider);
  }

  Future<void> _browseTasks({TaskListEntity? list}) async {
    await _openSearch(focus: false);
    if (!mounted || _searchCriteria == null) {
      return;
    }
    List<TaskListEntity> lists;
    try {
      lists = await ref.read(scheduleTaskListsProvider.future);
    } on Object {
      lists = ref.read(scheduleTaskListsProvider).valueOrNull ?? const [];
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _allTaskLists = list == null;
      _creationTaskList = list;
      _searchCriteria = _searchCriteria!.copyWith(
        type: ScheduleSearchType.tasks,
        date: ScheduleSearchDate.any,
        taskListKeys: {
          for (final candidate in lists)
            if (list == null ||
                (candidate.accountId == list.accountId &&
                    candidate.id == list.id))
              ScheduleTaskListKey(
                accountId: candidate.accountId,
                taskListId: candidate.id,
              ),
        },
      );
      _initialSearchCriteria = _searchCriteria;
    });
    _searchFocusNode.unfocus();
  }

  Future<void> _openWorkspaceRequest(AndroidWorkspaceRequest request) async {
    ref.read(androidWorkspaceRequestProvider.notifier).state = null;
    if (_workspaceRoute?.isCurrent == false) {
      _queuedRequest = request;
      return;
    }
    if (request.summary) {
      await _browseTasks();
      if (mounted) {
        setState(() {
          _anchor = request.date;
          _notificationDate = request.date;
        });
      }
      return;
    }
    final repository = ref.read(scheduleRepositoryProvider);
    final accountId = request.accountId;
    final itemId = request.itemId;
    final item = request.task
        ? accountId == null || itemId == null
              ? null
              : await repository.findReminderTask(
                  accountId: accountId,
                  taskListId: request.taskListId!,
                  taskId: itemId,
                )
        : (await repository.listItems(
            range: ScheduleRange.day(request.date),
            filters: ScheduleFilters(
              accountIds: accountId == null ? const {} : {accountId},
              ignoreDateRange: true,
              includeTasks: false,
            ),
          )).where((item) => item.id == itemId).firstOrNull;
    if (!mounted) {
      return;
    }
    if (item == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.notificationItemUnavailable)),
      );
      return;
    }
    if (!request.task && _searching) {
      _closeSearch();
    }
    if (!request.task) {
      setState(() => _anchor = item.start ?? request.date);
      await ref
          .read(appSettingsControllerProvider.notifier)
          .setAndroidScheduleViewMode(ScheduleViewMode.day);
    }
    if (request.task) {
      await _browseTasks();
    }
    if (mounted) {
      await _details.showItem(context, item);
    }
  }

  Future<void> _toggleChecklist(
    TaskScheduleItem parent,
    TaskChecklistItemEntity step,
  ) async {
    try {
      await ref
          .read(tasksRepositoryForAccountProvider(parent.accountId))
          .patchChecklistSubtask(
            taskListId: parent.sourceId,
            parentTaskId: parent.id,
            checklistItemId: step.id,
            completed: !step.completed,
          );
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
    }
  }

  Future<void> _openSearch({bool focus = true}) async {
    final generation = ++_searchRequestGeneration;
    List<CalendarSourceEntity> sources;
    List<TaskListEntity> lists;
    try {
      sources = await ref.read(calendarSourcesStreamProvider.future);
    } on Object {
      sources = ref.read(calendarSourcesStreamProvider).valueOrNull ?? const [];
    }
    try {
      lists = await ref.read(scheduleTaskListsProvider.future);
    } on Object {
      lists = ref.read(scheduleTaskListsProvider).valueOrNull ?? const [];
    }
    if (!mounted || generation != _searchRequestGeneration) {
      return;
    }
    final visibility = ScheduleSourceVisibility.fromSources(
      calendarSources: sources,
      taskLists: lists,
      journals:
          ref.read(scheduleJournalSourcesProvider).valueOrNull ?? const [],
      settings: ref.read(appSettingsControllerProvider),
    );
    final now = DateTime.now();
    setState(() {
      if (!_searching) {
        _searchAnchor = _anchor;
      }
      _initialSearchCriteria = ScheduleSearchCriteria(
        referenceDate: DateTime(now.year, now.month, now.day),
        firstWeekday: androidFirstWeekday(context),
        sourceIds: visibility.visibleCalendarSourceIds,
        taskListKeys: visibility.visibleTaskListKeys,
        journalSourceIds: visibility.visibleJournalSourceIds,
      ).remapTaskLists(ref.read(taskListIdReplacementsProvider));
      _searchCriteria = _initialSearchCriteria;
      _searching = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!focus ||
          !mounted ||
          !_searching ||
          generation != _searchRequestGeneration) {
        return;
      }
      _searchFocusNode.requestFocus();
    });
  }

  void _closeSearch() {
    _searchRequestGeneration += 1;
    _searchFocusNode.unfocus();
    setState(() {
      _searching = false;
      _cachedSearchItems = null;
      _anchor = _searchAnchor ?? _anchor;
      _searchAnchor = null;
      _notificationDate = null;
      _allTaskLists = false;
      _creationTaskList = null;
      _searchCriteria = null;
      _initialSearchCriteria = null;
      _query = '';
      _searchController.clear();
    });
  }

  Future<void> _refreshWorkspace() => refreshAndroidAccounts(context, ref);

  Widget _searchFilterPanel() => AndroidScheduleSearchFilters(
    value: _searchCriteria!,
    accounts: _searchAccounts(
      ref.watch(accountsStreamProvider).valueOrNull ?? const [],
    ),
    sources: ref.watch(calendarSourcesStreamProvider).valueOrNull ?? const [],
    taskLists: ref.watch(scheduleTaskListsProvider).valueOrNull ?? const [],
    journalSources:
        ref.watch(scheduleJournalSourcesProvider).valueOrNull ?? const [],
    onChanged: (value) => setState(() {
      _notificationDate = null;
      _allTaskLists = false;
      _searchCriteria = value;
    }),
    onClear: () => setState(() => _searchCriteria = _initialSearchCriteria),
  );

  List<AccountEntity> _searchAccounts(List<AccountEntity> accounts) {
    final settings = ref.read(appSettingsControllerProvider);
    return [
      for (final account in accounts)
        if (settings.isAccountVisibleInSchedule(account.id)) account,
    ];
  }

  Widget _navigationRow(
    BuildContext context,
    ScheduleViewMode mode,
    Widget? coverageWarning,
  ) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Row(
      children: [
        IconButton(
          tooltip: context.l10n.today,
          icon: const Icon(Icons.today_outlined),
          onPressed: () => setState(() {
            _navigationDirection = 0;
            _anchor = DateTime.now();
          }),
        ),
        if (mode != ScheduleViewMode.agenda) ...[
          IconButton(
            tooltip: MaterialLocalizations.of(context).previousPageTooltip,
            icon: const Icon(Icons.chevron_left),
            onPressed: () => _movePeriod(mode, -1),
          ),
          IconButton(
            tooltip: MaterialLocalizations.of(context).nextPageTooltip,
            icon: const Icon(Icons.chevron_right),
            onPressed: () => _movePeriod(mode, 1),
          ),
        ],
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ?coverageWarning,
                Flexible(
                  child: PopupMenuButton<ScheduleViewMode>(
                    tooltip: context.l10n.viewSelector,
                    onSelected: (value) => unawaited(
                      ref
                          .read(appSettingsControllerProvider.notifier)
                          .setAndroidScheduleViewMode(value),
                    ),
                    itemBuilder: (context) => [
                      for (final value in ScheduleViewMode.values)
                        CheckedPopupMenuItem(
                          value: value,
                          checked: value == mode,
                          child: Text(androidModeLabel(context, value)),
                        ),
                    ],
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              androidModeLabel(context, mode),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const Icon(Icons.arrow_drop_down),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: context.l10n.create,
          icon: const Icon(Icons.add),
          onPressed: _canCreateEvent || _canCreateTask || _canCreateJournal
              ? () => _createItem(context)
              : null,
        ),
      ],
    ),
  );

  bool get _canCreateEvent =>
      (ref.watch(calendarSourcesStreamProvider).valueOrNull ??
              const <CalendarSourceEntity>[])
          .any((source) => source.capabilities.canCreateEvents);
  bool get _canCreateTask =>
      (ref.watch(scheduleTaskListsProvider).valueOrNull ??
              const <TaskListEntity>[])
          .where(
            (list) => ref.watch(scheduleTaskListCreateEligibleProvider(list)),
          )
          .toList()
          .isNotEmpty;

  bool get _canCreateJournal =>
      (ref.watch(scheduleJournalSourcesProvider).valueOrNull ?? const []).any(
        (source) =>
            collectionCapabilitiesFromStored(source).canAttemptCreateJournal,
      );

  void _movePeriod(ScheduleViewMode mode, int direction) {
    setState(() {
      _anchor = adjacentScheduleDate(_anchor, mode, direction);
      _navigationDirection = direction;
      _navigationGeneration += 1;
    });
  }

  Future<void> _showSearchFilters() async {
    if (_searchCriteria == null) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final firstWeekday = androidFirstWeekday(context);
          return SafeArea(
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height * .8,
                child: AndroidScheduleSearchFilters(
                  value: _searchCriteria!.copyWith(firstWeekday: firstWeekday),
                  accounts: _searchAccounts(
                    ref.read(accountsStreamProvider).valueOrNull ?? const [],
                  ),
                  sources:
                      ref.read(calendarSourcesStreamProvider).valueOrNull ??
                      const [],
                  taskLists:
                      ref.read(scheduleTaskListsProvider).valueOrNull ??
                      const [],
                  journalSources:
                      ref.read(scheduleJournalSourcesProvider).valueOrNull ??
                      const [],
                  onChanged: (value) {
                    setState(() {
                      _notificationDate = null;
                      _allTaskLists = false;
                      _searchCriteria = value.copyWith(
                        firstWeekday: androidFirstWeekday(context),
                      );
                    });
                    update(() {});
                  },
                  onClear: () {
                    setState(
                      () => _searchCriteria = _initialSearchCriteria?.copyWith(
                        firstWeekday: androidFirstWeekday(context),
                      ),
                    );
                    update(() {});
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _sourcesPane({bool dismissOnNavigate = false}) => AndroidSourcesPane(
    compact: dismissOnNavigate,
    selectedDate: _anchor,
    onJournalAction: (action, sourceId, accountId) async {
      if (action == JournalPaneAction.createCollection ||
          action == JournalPaneAction.renameCollection ||
          action == JournalPaneAction.removeCollection) {
        final account = await ref
            .read(accountsRepositoryProvider)
            .accountById(accountId);
        if (!mounted ||
            account == null ||
            !await ensureAndroidLocalNetworkAccess(
              context,
              account.authority,
            )) {
          return;
        }
      }
      if (mounted) {
        await _details.journalDialog(
          context,
          action,
          sourceId: sourceId,
          accountId: accountId,
        );
      }
    },
    onNavigate: (date, mode) {
      if (dismissOnNavigate) {
        Navigator.pop(context);
      }
      setState(() => _anchor = date);
      unawaited(
        ref
            .read(appSettingsControllerProvider.notifier)
            .setAndroidScheduleViewMode(mode),
      );
    },
  );

  Future<void> _showSources(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .88,
        child: _sourcesPane(dismissOnNavigate: true),
      ),
    ),
  );

  Future<void> _selectDate() async {
    final selected = await showBusyMaxDatePicker(
      context: context,
      initialDate: _anchor,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (selected != null && mounted) {
      setState(() => _anchor = selected);
    }
  }

  Future<void> _createItem(
    BuildContext context, {
    DateTime? start,
    DateTime? end,
    String? itemType,
  }) async {
    final type =
        itemType ??
        await showModalBottomSheet<String>(
          context: context,
          showDragHandle: true,
          builder: (context) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.event_outlined),
                  title: Text(context.l10n.newEvent),
                  enabled: _canCreateEvent,
                  onTap: _canCreateEvent
                      ? () => Navigator.pop(context, 'event')
                      : null,
                ),
                ListTile(
                  leading: const Icon(Icons.check_circle_outline),
                  title: Text(context.l10n.newTask),
                  enabled: _canCreateTask,
                  onTap: _canCreateTask
                      ? () => Navigator.pop(context, 'task')
                      : null,
                ),
                ListTile(
                  leading: const Icon(Icons.book_outlined),
                  title: Text(context.l10n.newJournalEntry),
                  enabled: _canCreateJournal,
                  onTap: _canCreateJournal
                      ? () => Navigator.pop(context, 'journal')
                      : null,
                ),
              ],
            ),
          ),
        );
    if (!context.mounted || type == null) {
      return;
    }
    if (type == 'journal') {
      await _details.journalDialog(
        context,
        JournalPaneAction.create,
        initialDate: start,
      );
      return;
    }
    if (type == 'event') {
      await _createEvent(context, start: start, end: end);
      return;
    }
    final lists =
        (ref.read(scheduleTaskListsProvider).valueOrNull ??
                const <TaskListEntity>[])
            .where(
              (list) => ref.read(scheduleTaskListCreateEligibleProvider(list)),
            )
            .toList();
    if (lists.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.noTaskListsSynced)));
      return;
    }
    final accounts =
        ref.read(accountsStreamProvider).valueOrNull ?? const <AccountEntity>[];
    final settings = ref.read(appSettingsControllerProvider);
    final list =
        (lists.any(
              (l) =>
                  l.accountId == _creationTaskList?.accountId &&
                  l.id == _creationTaskList?.id,
            )
            ? _creationTaskList
            : null) ??
        preferredCreationDestination(
          lists,
          selected: settings.defaultTaskList,
          lastUsed: settings.lastUsedTaskList,
          destinationOf: (list) =>
              CreationDestination(accountId: list.accountId, id: list.id),
        ) ??
        await selectAndroidTaskList(
          context,
          lists,
          title: context.l10n.newTask,
          accountLabels: {
            for (final account in accounts) account.id: account.selectorLabel,
          },
        );
    if (list == null || !context.mounted) {
      return;
    }
    final account = accounts
        .where((value) => value.id == list.accountId)
        .firstOrNull;
    if (account == null) {
      return;
    }
    final result = await showAndroidTaskEditor(
      context,
      ref,
      creationList: list,
      creationProvider: account.provider,
      initialDue: start ?? DateTime(_anchor.year, _anchor.month, _anchor.day),
      onMutationStarted: _consumeEditorResult,
      onMutationCommitted: _consumeEditorResult,
      onMutationFailed: _mutations.clear,
    );
    if (result == null) {
      return;
    }
  }

  Future<void> _createEvent(
    BuildContext context, {
    DateTime? start,
    DateTime? end,
  }) async {
    final sources =
        (ref.read(calendarSourcesStreamProvider).valueOrNull ??
                const <CalendarSourceEntity>[])
            .where((source) => source.capabilities.canCreateEvents)
            .toList();
    if (sources.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.noWritableCalendars)));
      return;
    }
    final settings = ref.read(appSettingsControllerProvider);
    final source =
        preferredCreationDestination(
          sources,
          selected: settings.defaultCalendar,
          lastUsed: settings.lastUsedCalendar,
          destinationOf: (source) =>
              CreationDestination(accountId: source.accountId, id: source.id),
        ) ??
        (sources.length == 1
            ? sources.single
            : await showModalBottomSheet<CalendarSourceEntity>(
                context: context,
                showDragHandle: true,
                builder: (sheetContext) => SafeArea(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      ListTile(title: Text(context.l10n.newEvent)),
                      for (final candidate in sources)
                        ListTile(
                          leading: const Icon(Icons.calendar_today_outlined),
                          title: Text(candidate.summary),
                          subtitle: Text(
                            '${candidate.provider.displayName} · '
                            '${candidate.authenticatedAccountEmail ?? candidate.accountId}',
                          ),
                          onTap: () => Navigator.pop(sheetContext, candidate),
                        ),
                    ],
                  ),
                ),
              ));
    if (source == null || !context.mounted) {
      return;
    }
    start ??= DateTime(_anchor.year, _anchor.month, _anchor.day, 9);
    final zone = source.provider.isDav
        ? await BusyMaxAndroidPlatform.instance.currentTimeZoneId()
        : null;
    if (!context.mounted) {
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AndroidEventEditor(
          sources: sources,
          draft: EventEditorDraft.newEvent(
            accountId: source.accountId,
            sourceId: source.id,
            providerCalendarId: source.providerCalendarId,
            start: start!,
            end: end ?? start.add(const Duration(hours: 1)),
          ).copyWith(startTimeZone: zone, endTimeZone: zone),
        ),
      ),
    );
  }

  Future<void> _setTaskCompleted(TaskScheduleItem task, bool completed) async {
    if (task.completed == completed) return;
    try {
      await _mutations.setCompleted(task, completed);
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is TaskOccurrenceChangedException
                  ? context.l10n.taskDraftConflict
                  : '$error',
            ),
          ),
        );
      }
    }
  }

  void _consumeEditorResult(AndroidTaskEditorResult result) {
    if (!mounted) {
      return;
    }
    final presentation = switch (result.action) {
      AndroidTaskEditorAction.created => TaskListMutationPresentation.insertion,
      AndroidTaskEditorAction.deleted ||
      AndroidTaskEditorAction.moved => TaskListMutationPresentation.removal,
      AndroidTaskEditorAction.updated =>
        TaskListMutationPresentation.completion,
    };
    final taskListId = result.previousTaskListId ?? result.taskListId;
    _mutations.begin(
      presentation: presentation,
      accountId: result.accountId,
      taskListId: taskListId,
      taskId: result.taskId,
      completed: result.completed,
      occurrenceKey: result.occurrenceKey,
      coalesce: true,
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.detail,
  });
  final IconData icon;
  final String title;
  final String detail;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 52),
          const SizedBox(height: 16),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(detail, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}
