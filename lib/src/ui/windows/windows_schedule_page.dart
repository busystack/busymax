import 'dart:async';
import 'dart:math' as math;

import 'package:busymax/src/l10n/week_preferences_scope.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../app/app_bootstrap.dart';
import '../../app/busymax_shortcuts.dart';
import '../../app/common/busymax_design_values.dart';
import '../../app/common/busymax_motion_widgets.dart';
import '../../calendar_providers/calendar_mutation.dart';
import '../../dav/storage/dav_collection_capabilities.dart';
import '../../features/accounts/data/accounts_repository.dart';
import '../../features/attachments/presentation/dav_attachments_section.dart';
import '../../features/calendar/data/calendar_repository.dart';
import '../../features/calendar/domain/event_editor_draft.dart';
import '../../features/calendar/domain/event_timing_policy.dart';
import '../../features/calendar/presentation/google_status_event_labels.dart';
import '../../features/maps/application/external_location_launcher.dart';
import '../../features/people/presentation/dav_item_people_details.dart';
import '../../features/recurrence/presentation/recurrence_summary.dart';
import '../../features/schedule/application/saved_schedule_location.dart';
import '../../features/schedule/application/schedule_export.dart';
import '../../features/schedule/presentation/schedule_event_details_format.dart';
import '../../features/schedule/presentation/schedule_item_exporter.dart';
import '../../features/sync/sync_activity_icon.dart';
import '../../features/sync/sync_request.dart';
import '../../features/task_lists/data/task_lists_repository.dart';
import '../../features/tasks/domain/task_mutation_result.dart';
import '../../journal/journal_repository.dart';
import '../../journal/presentation/journal_desktop_files.dart';
import '../../journal/presentation/journal_item_details.dart';
import '../../journal/presentation/journal_pane.dart';
import '../../l10n/l10n.dart';
import '../../l10n/localized_formatters.dart';
import '../../l10n/nextcloud_collection_error_description.dart';
import '../../providers/busy_provider.dart';
import '../../schedule/schedule_agenda_query.dart';
import '../../schedule/schedule_commands.dart';
import '../../schedule/schedule_creation_destinations.dart';
import '../../schedule/schedule_event_rescheduling.dart';
import '../../schedule/schedule_filters.dart';
import '../../schedule/schedule_item.dart';
import '../../schedule/schedule_navigation_intent.dart';
import '../../schedule/schedule_projection.dart';
import '../../schedule/schedule_query.dart';
import '../../schedule/schedule_range.dart';
import '../../schedule/schedule_search_criteria.dart';
import '../../schedule/schedule_sidebar_sources.dart'
    show scheduleJournalSourcesProvider;
import '../../schedule/schedule_source_visibility.dart';
import '../../schedule/schedule_view_mode.dart';
import '../../schedule/schedule_task_mutations.dart';
import '../../schedule/task_list_mutation_intent.dart';
import '../common/busymax_glyph.dart';
import 'windows_busymax_glyphs.dart';
import 'windows_calendar_activation_flows.dart';
import 'windows_dav_attachments_section.dart';
import 'windows_event_attachments_dialog.dart';
import 'windows_event_editor_dialog.dart';
import 'windows_guest_update_dialog.dart';
import 'windows_journal_page.dart';
import 'windows_schedule_search_pane.dart';
import 'windows_schedule_source_pane.dart';
import 'windows_schedule_views.dart';
import 'windows_sync_feedback.dart';
import 'windows_task_details_dialog.dart';
import 'windows_task_editor_dialog.dart';

export 'windows_schedule_views.dart'
    show WindowsScheduleMonthView, WindowsScheduleYearView;

class WindowsSchedulePage extends ConsumerStatefulWidget {
  const WindowsSchedulePage({super.key, this.externalLocationLauncher});

  final ExternalLocationLauncher? externalLocationLauncher;

  @override
  ConsumerState<WindowsSchedulePage> createState() =>
      _WindowsSchedulePageState();
}

Widget windowsScheduleDetailButton(
  String label,
  IconData glyph,
  VoidCallback? onPressed,
) => Tooltip(
  message: label,
  child: Semantics(
    label: label,
    child: SizedBox.square(
      dimension: 32,
      child: IconButton(
        icon: Icon(glyph, size: 16),
        style: const ButtonStyle(
          padding: WidgetStatePropertyAll(EdgeInsets.zero),
        ),
        onPressed: onPressed,
      ),
    ),
  ),
);

class _WindowsSchedulePageState extends ConsumerState<WindowsSchedulePage> {
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  final _workspaceFocusNode = FocusNode();
  var _selectedDate = DateTime.now();
  var _query = '';
  bool _searchActive = false;
  bool? _sourcePaneBeforeSearch;
  ScheduleSearchCriteria? _searchCriteria;
  ScheduleSearchCriteria? _initialSearchCriteria;
  var _firstWeekday = DateTime.monday;
  ScheduleSourceVisibility? _latestVisibility;
  late ScheduleViewMode _mode;
  var _agendaDays = 30;
  var _agendaTaskLimit = 100;
  var _sourcePaneCollapsed = false;
  var _accountInventoryResolved = false;
  var _sourcePaneTransitionGeneration = 0;
  Timer? _searchDebounce;
  ScheduleWorkspaceCommand? _pendingCommand;
  bool _resolvingCommand = false;
  bool _commandRefreshPending = false;
  CalendarSourceEntity? _creationCalendar;
  ScheduleTaskListKey? _creationTaskList;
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
    _mode = ref.read(appSettingsControllerProvider).scheduleViewMode;
    _searchFocusNode.addListener(_searchFocusChanged);
    ref.listenManual(scheduleDataRevisionProvider, (previous, next) {
      if (!next.hasValue || !mounted) return;
      unawaited(_revealPendingCommand());
    });
    ref.listenManual(scheduleWorkspaceCommandProvider, (previous, command) {
      if (command == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || ref.read(scheduleWorkspaceCommandProvider) != command) {
          return;
        }
        ref.read(scheduleWorkspaceCommandProvider.notifier).state = null;
        _pendingCommand = null;
        switch (command.kind) {
          case ScheduleWorkspaceCommandKind.today:
            _openDay(DateTime.now());
          case ScheduleWorkspaceCommandKind.agenda:
            _selectDate(command.date ?? DateTime.now());
            _setMode(ScheduleViewMode.agenda);
          case ScheduleWorkspaceCommandKind.newEvent:
            unawaited(_createEvent(start: command.date));
          case ScheduleWorkspaceCommandKind.newTask:
            unawaited(_createTask());
          case ScheduleWorkspaceCommandKind.openDate:
            _openDay(command.date ?? DateTime.now());
          case ScheduleWorkspaceCommandKind.openCalendarEvent:
          case ScheduleWorkspaceCommandKind.openTask:
            _searchDebounce?.cancel();
            _searchController.clear();
            _query = '';
            _searchActive = false;
            _searchCriteria = null;
            _initialSearchCriteria = null;
            _searchFocusNode.unfocus();
            _openDay(command.date ?? DateTime.now());
            _pendingCommand = command;
            unawaited(_revealPendingCommand());
        }
      });
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _searchFocusNode.removeListener(_searchFocusChanged);
    _searchFocusNode.dispose();
    _workspaceFocusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final firstWeekday = BusyMaxWeekPreferencesScope.firstWeekdayOf(context);
    if (_firstWeekday == firstWeekday) return;
    _firstWeekday = firstWeekday;
    _searchCriteria = _searchCriteria?.copyWith(firstWeekday: firstWeekday);
    _initialSearchCriteria = _initialSearchCriteria?.copyWith(
      firstWeekday: firstWeekday,
    );
  }

  Future<void> _revealPendingCommand() async {
    final command = _pendingCommand;
    if (command == null) return;
    if (_resolvingCommand) {
      _commandRefreshPending = true;
      return;
    }
    _commandRefreshPending = false;
    _resolvingCommand = true;
    try {
      final repository = ref.read(scheduleRepositoryProvider);
      final filters = ScheduleFilters(
        accountIds: {if (command.accountId != null) command.accountId!},
        taskCompletion: ScheduleTaskCompletion.all,
        showNoDateTasks: true,
      );
      final items = command.kind == ScheduleWorkspaceCommandKind.openTask
          ? await repository.listAllTasks(filters: filters)
          : await repository.listItems(
              range: ScheduleRange.day(command.date ?? DateTime.now()),
              filters: filters,
            );
      if (!mounted || _pendingCommand != command) return;
      final item = items.where(command.matchesItem).firstOrNull;
      if (item == null) return; // Keep pending while initial sync supplies it.
      _pendingCommand = null;
      await _showItemDetails(item);
    } on Object catch (_) {
      if (mounted) {
        unawaited(
          displayInfoBar(
            context,
            builder: (context, close) => InfoBar(
              title: Text(AppLocalizations.of(context).scheduleUnavailable),
              severity: InfoBarSeverity.error,
              action: Button(
                onPressed: () => unawaited(_revealPendingCommand()),
                child: Text(AppLocalizations.of(context).retry),
              ),
            ),
          ),
        );
      }
    } finally {
      _resolvingCommand = false;
      if (mounted &&
          _pendingCommand != null &&
          (_pendingCommand != command || _commandRefreshPending)) {
        unawaited(_revealPendingCommand());
      }
    }
  }

  void _reload() {
    if (!mounted) return;
    ref.invalidate(scheduleTaskListsForAccountProvider);
    ref.invalidate(schedulePageProvider);
  }

  @override
  Widget build(BuildContext context) {
    final replacements = ref.watch(taskListIdReplacementsProvider);
    _searchCriteria = _searchCriteria?.remapTaskLists(replacements);
    _initialSearchCriteria = _initialSearchCriteria?.remapTaskLists(
      replacements,
    );
    final accountsState = ref.watch(accountsStreamProvider);
    _accountInventoryResolved =
        !accountsState.isLoading && !accountsState.hasError;
    if (accountsState.isLoading && accountsState.valueOrNull == null) {
      return const ScaffoldPage(content: Center(child: ProgressRing()));
    }
    if (accountsState.hasError && accountsState.valueOrNull == null) {
      return ScaffoldPage(
        content: Center(
          child: InfoBar(
            title: Text(AppLocalizations.of(context).scheduleUnavailable),
            severity: InfoBarSeverity.error,
          ),
        ),
      );
    }
    final accounts = accountsState.valueOrNull ?? const <AccountEntity>[];
    final sourcesSnapshot = ref.watch(scheduleCalendarSourcesProvider);
    if (sourcesSnapshot.isLoading && !sourcesSnapshot.hasValue) {
      return const ScaffoldPage(content: Center(child: ProgressRing()));
    }
    if (sourcesSnapshot.hasError && !sourcesSnapshot.hasValue) {
      return ScaffoldPage(
        content: Center(
          child: InfoBar(
            title: Text(AppLocalizations.of(context).scheduleUnavailable),
            severity: InfoBarSeverity.error,
          ),
        ),
      );
    }
    final sources =
        sourcesSnapshot.valueOrNull ?? const <CalendarSourceEntity>[];
    final listsSnapshot = ref.watch(scheduleTaskListsProvider);
    final inventoryComplete = !listsSnapshot.isLoading;
    final taskLists = listsSnapshot.valueOrNull;
    if (taskLists == null && !inventoryComplete) {
      return const ScaffoldPage(content: Center(child: ProgressRing()));
    }
    if (taskLists == null) {
      _latestVisibility = null;
      return ScaffoldPage(content: _scheduleLoadError(context));
    }
    final settings = ref.watch(appSettingsControllerProvider);
    final visibility = ScheduleSourceVisibility.fromSources(
      calendarSources: sources,
      taskLists: taskLists,
      journals:
          ref.watch(scheduleJournalSourcesProvider).valueOrNull ?? const [],
      settings: settings,
    );
    return _buildPage(
      context,
      accounts: accounts,
      sources: sources,
      taskLists: taskLists,
      visibility: visibility,
      taskListsUnavailable: inventoryComplete && listsSnapshot.hasError,
    );
  }

  Widget _buildPage(
    BuildContext context, {
    required List<AccountEntity> accounts,
    required List<CalendarSourceEntity> sources,
    required List<TaskListEntity> taskLists,
    required ScheduleSourceVisibility visibility,
    bool taskListsUnavailable = false,
  }) {
    _latestVisibility = visibility;
    if (_searchActive && _searchCriteria == null) _initializeSearch();
    final settings = ref.read(appSettingsControllerProvider);
    final allCalendars = writableCalendarSources(sources);
    final creationJournal =
        (ref.watch(scheduleJournalSourcesProvider).valueOrNull ?? const [])
            .where(
              (source) =>
                  visibility.visibleJournalSourceIds.contains(source.id) &&
                  collectionCapabilitiesFromStored(source)
                      .canAttemptCreateJournal,
            )
            .firstOrNull;
    final createJournal = creationJournal == null
        ? null
        : () => unawaited(
            showWindowsJournalDialog(
              context,
              JournalPaneAction.create,
              sourceId: creationJournal.id,
            ),
          );
    final visibleCalendars = allCalendars
        .where(
          (source) => visibility.visibleCalendarSourceIds.contains(source.id),
        )
        .toList();
    _creationCalendar =
        preferredCreationDestination(
          allCalendars,
          selected: settings.defaultCalendar,
          lastUsed: settings.lastUsedCalendar,
          destinationOf: (source) =>
              CreationDestination(accountId: source.accountId, id: source.id),
        ) ??
        visibleCalendars.firstOrNull ??
        allCalendars.firstOrNull;
    final eligibleTaskLists = taskLists
        .where(
          (list) => ref.watch(scheduleTaskListCreateEligibleProvider(list)),
        )
        .toList();
    final creationTaskList =
        preferredCreationDestination(
          eligibleTaskLists,
          selected: settings.defaultTaskList,
          lastUsed: settings.lastUsedTaskList,
          destinationOf: (list) =>
              CreationDestination(accountId: list.accountId, id: list.id),
        ) ??
        eligibleTaskLists
            .where(
              (list) => visibility.visibleTaskListKeys.contains(
                ScheduleTaskListKey(
                  accountId: list.accountId,
                  taskListId: list.id,
                ),
              ),
            )
            .firstOrNull ??
        eligibleTaskLists.firstOrNull;
    _creationTaskList = creationTaskList == null
        ? null
        : ScheduleTaskListKey(
            accountId: creationTaskList.accountId,
            taskListId: creationTaskList.id,
          );
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final range = _rangeForMode();
    final presentationMode = _mode;
    final presentationDate = _selectedDate;
    final presentationFirstWeekday = _firstWeekday;
    final presentationNavigationIntent = _navigationIntent;
    final presentationMutationIntent = _mutations.current;
    final searchCriteria = _searchCriteria;
    final searchQuery = _query;
    final coverageRange = _searchActive
        ? searchCriteria?.range ?? range
        : range;
    final effectiveSearch = searchCriteria == null
        ? null
        : visibility.maskSearch(searchCriteria);
    final coverageFilters = _searchActive && effectiveSearch != null
        ? effectiveSearch.filters(searchQuery)
        : ScheduleFilters(
            accountIds: {for (final account in accounts) account.id},
            sourceIds: visibility.visibleCalendarSourceIds,
            sourceFilterActive: true,
          );
    final repository = ref.watch(scheduleRepositoryProvider);
    final coverageComplete = coverageFilters.requiresCalendarCoverage
        ? repository.cloudCoverageCompleteFor(
            coverageRange,
            filters: coverageFilters,
          )
        : true;
    final presentation = _searchActive && effectiveSearch != null
        ? _buildSearchPresentation(
            future: ref.watch(
              schedulePageProvider(
                ScheduleQuery(
                  effectiveSearch.range ?? range,
                  effectiveSearch.filters(searchQuery),
                ),
              ).future,
            ),
            criteria: effectiveSearch,
            hiddenAccountIds: visibility.hiddenAccountIds,
            query: searchQuery,
            locale: locale,
            mutationIntent: presentationMutationIntent,
            coverageComplete: coverageComplete,
          )
        : _buildNormalPresentation(
            future: _normalItemsFor(
              range: range,
              accounts: accounts,
              visibility: visibility,
              mode: presentationMode,
              agendaTaskLimit: _agendaTaskLimit,
            ),
            mode: presentationMode,
            hiddenAccountIds: visibility.hiddenAccountIds,
            selectedDate: presentationDate,
            firstWeekday: presentationFirstWeekday,
            range: range,
            locale: locale,
            sources: sources,
            coverageComplete: coverageComplete,
            navigationIntent: presentationNavigationIntent,
            mutationIntent: presentationMutationIntent,
          );
    return LayoutBuilder(
      builder: (context, constraints) {
        final canShowSourcePane = BusyMaxBreakpoints.showsSourcePane(
          constraints.maxWidth,
        );
        final showSourcePane = canShowSourcePane && !_sourcePaneCollapsed;
        final sourcePane = _searchActive && _searchCriteria != null
            ? _searchPane(accounts, sources, taskLists)
            : WindowsScheduleSourcePane(
                firstWeekday: _firstWeekday,
                selectedDate: _selectedDate,
                accounts: accounts,
                accountInventoryResolved: _accountInventoryResolved,
                calendarSources: sources,
                taskLists: taskLists,
                selectedCalendarSourceIds: {
                  for (final source in sources)
                    if (source.selected) source.id,
                },
                onDateSelected: _openDay,
                onCalendarVisibilityChanged: _setCalendarVisible,
                onTaskListVisibilityChanged: _setTaskListVisible,
                onAccountSettings: _openAccountSettings,
                onAddAccount: () =>
                    unawaited(context.push<void>('/settings?page=accounts')),
                onSourcesChanged: _reload,
              );
        return CallbackShortcuts(
          bindings: {
            BusyMaxShortcutActivators.search: _focusSearch,
            BusyMaxShortcutActivators.sidebar: () {
              if (canShowSourcePane) {
                setState(() {
                  _sourcePaneCollapsed = !showSourcePane;
                  _sourcePaneTransitionGeneration += 1;
                });
              } else {
                unawaited(
                  _showSourcesDialog(
                    accounts: accounts,
                    sources: sources,
                    taskLists: taskLists,
                  ),
                );
              }
            },
            BusyMaxShortcutActivators.dismiss: _dismissSearch,
            const SingleActivator(
              LogicalKeyboardKey.arrowLeft,
              shift: true,
            ): () =>
                _invokeUnmodifiedShortcut(() => _movePeriod(-1)),
            const SingleActivator(
              LogicalKeyboardKey.arrowRight,
              shift: true,
            ): () =>
                _invokeUnmodifiedShortcut(() => _movePeriod(1)),
            const SingleActivator(LogicalKeyboardKey.keyE): () =>
                _invokeUnmodifiedShortcut(() => unawaited(_createEvent())),
            const SingleActivator(LogicalKeyboardKey.keyT): () =>
                _invokeUnmodifiedShortcut(() => unawaited(_createTask())),
            if (createJournal != null)
              BusyMaxShortcutActivators.newJournal: () =>
                  _invokeUnmodifiedShortcut(createJournal),
            const SingleActivator(LogicalKeyboardKey.keyT, shift: true): () =>
                _invokeUnmodifiedShortcut(() => _selectDate(DateTime.now())),
            const SingleActivator(LogicalKeyboardKey.digit1): () =>
                _invokeUnmodifiedShortcut(() => _setMode(ScheduleViewMode.day)),
            const SingleActivator(LogicalKeyboardKey.numpad1): () =>
                _invokeUnmodifiedShortcut(() => _setMode(ScheduleViewMode.day)),
            const SingleActivator(LogicalKeyboardKey.digit2): () =>
                _invokeUnmodifiedShortcut(
                  () => _setMode(ScheduleViewMode.week),
                ),
            const SingleActivator(LogicalKeyboardKey.numpad2): () =>
                _invokeUnmodifiedShortcut(
                  () => _setMode(ScheduleViewMode.week),
                ),
            const SingleActivator(LogicalKeyboardKey.digit3): () =>
                _invokeUnmodifiedShortcut(
                  () => _setMode(ScheduleViewMode.month),
                ),
            const SingleActivator(LogicalKeyboardKey.numpad3): () =>
                _invokeUnmodifiedShortcut(
                  () => _setMode(ScheduleViewMode.month),
                ),
            const SingleActivator(LogicalKeyboardKey.digit4): () =>
                _invokeUnmodifiedShortcut(
                  () => _setMode(ScheduleViewMode.year),
                ),
            const SingleActivator(LogicalKeyboardKey.numpad4): () =>
                _invokeUnmodifiedShortcut(
                  () => _setMode(ScheduleViewMode.year),
                ),
            const SingleActivator(LogicalKeyboardKey.digit5): () =>
                _invokeUnmodifiedShortcut(
                  () => _setMode(ScheduleViewMode.agenda),
                ),
            const SingleActivator(LogicalKeyboardKey.numpad5): () =>
                _invokeUnmodifiedShortcut(
                  () => _setMode(ScheduleViewMode.agenda),
                ),
          },
          child: Focus(
            focusNode: _workspaceFocusNode,
            autofocus: true,
            child: ScaffoldPage(
              header: PageHeader(
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        _periodTitle(l10n, locale, range),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (coverageComplete == false)
                      Tooltip(
                        message: l10n.scheduleCoverageWarning,
                        excludeFromSemantics: true,
                        child: IconButton(
                          key: const ValueKey('schedule-coverage-warning'),
                          icon: Icon(
                            FluentIcons.warning,
                            size: 16,
                            semanticLabel: l10n.scheduleCoverageWarning,
                          ),
                          onPressed: () => unawaited(
                            _showCoverage(
                              () => repository.retryCloudCoverage(
                                coverageRange,
                                coverageFilters,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                commandBar: SizedBox(
                  width: double.infinity,
                  child: CommandBar(
                    key: ValueKey((
                      _searchActive,
                      _mode == ScheduleViewMode.agenda,
                      showSourcePane,
                    )),
                    compactBreakpointWidth: BusyMaxBreakpoints.compact,
                    primaryItems: [
                      if (!showSourcePane)
                        CommandBarButton(
                          icon: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.more)),
                          label: Text(
                            _searchActive
                                ? l10n.searchFiltersAction
                                : l10n.showSidebar,
                          ),
                          onPressed: () {
                            if (canShowSourcePane) {
                              setState(() {
                                _sourcePaneCollapsed = false;
                                _sourcePaneTransitionGeneration += 1;
                              });
                            } else {
                              unawaited(
                                _showSourcesDialog(
                                  accounts: accounts,
                                  sources: sources,
                                  taskLists: taskLists,
                                ),
                              );
                            }
                          },
                        ),
                      if (!_searchActive)
                        CommandBarButton(
                          icon: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.today)),
                          label: Text(l10n.today),
                          onPressed: () => _selectDate(DateTime.now()),
                        ),
                      if (!_searchActive &&
                          _mode != ScheduleViewMode.agenda) ...[
                        CommandBarButton(
                          icon: Icon(
                            windowsBusyMaxGlyph(BusyMaxGlyph.previous),
                          ),
                          tooltip: l10n.shortcutPreviousPeriodDescription,
                          onPressed: () => _movePeriod(-1),
                        ),
                        CommandBarButton(
                          icon: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.next)),
                          tooltip: l10n.shortcutNextPeriodDescription,
                          onPressed: () => _movePeriod(1),
                        ),
                      ],
                      CommandBarBuilderItem(
                        wrappedItem: CommandBarButton(
                          icon: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.add)),
                          label: Text(l10n.create),
                          onPressed: null,
                        ),
                        builder: (context, mode, _) => DropDownButton(
                          key: const ValueKey('windows-create-schedule-item'),
                          leading: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.add)),
                          title: Text(l10n.create),
                          items: [
                            MenuFlyoutItem(
                              leading: Icon(
                                windowsBusyMaxGlyph(BusyMaxGlyph.calendar),
                              ),
                              text: Text(
                                l10n.newEvent,
                                key: const ValueKey('windows-new-event'),
                              ),
                              trailing: const Text(
                                BusyMaxShortcutLabels.newEvent,
                              ),
                              onPressed: _creationCalendar == null
                                  ? null
                                  : () => unawaited(_createEvent()),
                            ),
                            MenuFlyoutItem(
                              leading: Icon(
                                windowsBusyMaxGlyph(BusyMaxGlyph.task),
                              ),
                              text: Text(l10n.newTask),
                              trailing: const Text(
                                BusyMaxShortcutLabels.newTask,
                              ),
                              onPressed: _creationTaskList == null
                                  ? null
                                  : () => unawaited(_createTask()),
                            ),
                            MenuFlyoutItem(
                              leading: Icon(
                                windowsBusyMaxGlyph(BusyMaxGlyph.journal),
                              ),
                              text: Text(l10n.journalEntry),
                              trailing: const Text(
                                BusyMaxShortcutLabels.newJournal,
                              ),
                              onPressed: createJournal,
                            ),
                          ],
                        ),
                      ),
                    ],
                    secondaryItems: [
                      CommandBarButton(
                        icon: SyncActivityIcon(
                          scope: allSyncScope,
                          refresh: Icon(
                            windowsBusyMaxGlyph(BusyMaxGlyph.refresh),
                          ),
                          warning: const Icon(FluentIcons.warning),
                          child: Icon(
                            windowsBusyMaxGlyph(BusyMaxGlyph.refresh),
                          ),
                        ),
                        label: Text(l10n.refreshAll),
                        onPressed: () => unawaited(
                          refreshWindowsScope(context, ref, allSyncScope),
                        ),
                      ),
                      CommandBarButton(
                        icon: Icon(windowsBusyMaxGlyph(BusyMaxGlyph.calendar)),
                        label: Text(l10n.importIcsFile),
                        onPressed: () => unawaited(
                          showWindowsIcsImportFlow(
                            context,
                            ref,
                          ).then((_) => _reload()),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              content: Row(
                children: [
                  BusyMaxHorizontalReveal(
                    visible: showSourcePane,
                    width: BusyMaxDimensions.sourcePaneWidth + 1,
                    transitionGeneration: _sourcePaneTransitionGeneration,
                    child: Row(
                      children: [
                        SizedBox(
                          width: BusyMaxDimensions.sourcePaneWidth,
                          child: BusyMaxBinaryPresentation(
                            alternateActive: _searchActive,
                            child: sourcePane,
                          ),
                        ),
                        const Divider(direction: Axis.vertical, size: 1),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            20,
                            0,
                            20,
                            12,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextBox(
                                  controller: _searchController,
                                  focusNode: _searchFocusNode,
                                  placeholder: l10n.windowsSearch,
                                  suffix: _searchActive
                                      ? Tooltip(
                                          message: l10n.searchClearText,
                                          child: IconButton(
                                            icon: const Icon(FluentIcons.clear),
                                            onPressed: () {
                                              _searchDebounce?.cancel();
                                              _searchController.clear();
                                              setState(() => _query = '');
                                            },
                                          ),
                                        )
                                      : null,
                                  prefix: Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      start: 10,
                                    ),
                                    child: Icon(
                                      windowsBusyMaxGlyph(BusyMaxGlyph.search),
                                    ),
                                  ),
                                  onChanged: (value) {
                                    if (!_searchActive) _activateSearch();
                                    _searchDebounce?.cancel();
                                    _searchDebounce = Timer(
                                      const Duration(milliseconds: 250),
                                      () {
                                        if (!mounted || _query == value) return;
                                        setState(() => _query = value);
                                      },
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(width: 12),
                              if (_searchActive)
                                Tooltip(
                                  message: l10n.close,
                                  child: IconButton(
                                    icon: const Icon(FluentIcons.cancel),
                                    onPressed: _dismissSearch,
                                  ),
                                )
                              else
                                _ViewModeMenu(mode: _mode, onChanged: _setMode),
                            ],
                          ),
                        ),
                        if (taskListsUnavailable)
                          InfoBar(
                            title: Text(l10n.scheduleUnavailable),
                            severity: InfoBarSeverity.error,
                            action: Button(
                              onPressed: _reload,
                              child: Text(l10n.retry),
                            ),
                          ),
                        Expanded(
                          child: BusyMaxBinaryPresentation(
                            alternateActive: _searchActive,
                            child: presentation,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showCoverage(Future<void> Function() retry) async {
    final l10n = AppLocalizations.of(context);
    final router = GoRouter.maybeOf(context);
    final requested = await showDialog<bool>(
      context: context,
      builder: (context) => ContentDialog(
        title: Text(l10n.scheduleCoverageWarning),
        content: Text(l10n.scheduleRangeIncomplete),
        actions: [
          Button(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.close),
          ),
          if (router != null)
            Button(
              onPressed: () {
                Navigator.pop(context);
                router.push<void>('/settings?page=accounts');
              },
              child: Text(l10n.settings),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.retry),
          ),
        ],
      ),
    );
    if (requested == true) await retry();
  }

  Widget _buildSearchPresentation({
    required Future<ScheduleAgendaPage> future,
    required ScheduleSearchCriteria criteria,
    required String query,
    required String locale,
    required bool? coverageComplete,
    required Set<String> hiddenAccountIds,
    required TaskListMutationIntent? mutationIntent,
  }) => FutureBuilder<ScheduleAgendaPage>(
    key: const ValueKey('windows-search-presentation'),
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done &&
          !snapshot.hasData) {
        return const Center(child: ProgressRing());
      }
      if (snapshot.hasError) {
        return _scheduleLoadError(context);
      }
      return Column(
        children: [
          Expanded(
            child: WindowsScheduleAgendaList(
              key: const ValueKey('windows-search-results'),
              items: [
                for (final item
                    in snapshot.data?.items ?? const <ScheduleItem>[])
                  if (!hiddenAccountIds.contains(item.accountId)) item,
              ],
              locale: locale,
              onOpen: _showItemDetails,
              onTaskCompletionChanged: _setTaskCompleted,
              searchCriteria: criteria,
              searchQuery: query,
              taskMutationIntent: mutationIntent,
              onTaskMutationConsumed: _mutations.consume,
              emptyBuilder: (context) => coverageComplete != true
                  ? const SizedBox.shrink()
                  : WindowsScheduleEmptyState(
                      searching: true,
                      noVisibleSources: !criteria.hasSources,
                    ),
            ),
          ),
        ],
      );
    },
  );

  Widget _buildNormalPresentation({
    required Future<List<ScheduleItem>> future,
    required ScheduleViewMode mode,
    required DateTime selectedDate,
    required int firstWeekday,
    required ScheduleRange range,
    required String locale,
    required List<CalendarSourceEntity> sources,
    required bool? coverageComplete,
    required Set<String> hiddenAccountIds,
    required ScheduleNavigationIntent? navigationIntent,
    required TaskListMutationIntent? mutationIntent,
  }) => FutureBuilder<List<ScheduleItem>>(
    key: const ValueKey('windows-normal-presentation'),
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done &&
          !snapshot.hasData) {
        return const Center(child: ProgressRing());
      }
      if (snapshot.hasError) {
        return _scheduleLoadError(context);
      }
      return Column(
        children: [
          Expanded(
            child: BusyMaxKeyedCrossfade(
              transitionKey: mode,
              child: WindowsScheduleModeView(
                firstWeekday: firstWeekday,
                mode: mode,
                selectedDate: selectedDate,
                range: range,
                items: [
                  for (final item in snapshot.data ?? const <ScheduleItem>[])
                    if (!hiddenAccountIds.contains(item.accountId)) item,
                ],
                coverageComplete: coverageComplete,
                locale: locale,
                onOpen: _showItemDetails,
                onSelectDate: _openDay,
                onLoadMoreAgenda: _loadMoreAgenda,
                onVisibleDateChanged: _selectDate,
                navigationIntent: navigationIntent,
                taskMutationIntent: mutationIntent,
                onTaskMutationConsumed: _mutations.consume,
                onEmptySlot: (start) => unawaited(_createEvent(start: start)),
                onRangeCreated: writableCalendarSources(sources).isEmpty
                    ? null
                    : (interval) => unawaited(_createEvent(interval: interval)),
                onReschedule: _rescheduleEvent,
                onTaskCompletionChanged: _setTaskCompleted,
                dayStartMinute: ref
                    .read(appSettingsControllerProvider)
                    .scheduleDayStartMinute,
                dayEndMinute: ref
                    .read(appSettingsControllerProvider)
                    .scheduleDayEndMinute,
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _scheduleLoadError(BuildContext context) => Center(
    child: InfoBar(
      title: Text(AppLocalizations.of(context).scheduleUnavailable),
      severity: InfoBarSeverity.error,
      action: Button(
        onPressed: _reload,
        child: Text(AppLocalizations.of(context).retry),
      ),
    ),
  );

  Future<void> _createEvent({
    DateTime? start,
    ScheduleInterval? interval,
  }) async {
    if (_creationCalendar == null) return;
    final changed = await showWindowsEventEditorDialog(
      context,
      ref,
      initialStart: start ?? _selectedDate,
      initialInterval: interval,
      initialAccountId: _creationCalendar?.accountId,
      initialSourceId: _creationCalendar?.id,
    );
    if (changed && mounted) _reload();
  }

  Future<void> _rescheduleEvent(
    ScheduleRescheduleRequest request,
    bool Function() isActive,
  ) async {
    final l10n = AppLocalizations.of(context);
    try {
      final result = await ScheduleReschedulingCoordinator(
        repository: ref.read(calendarRepositoryProvider),
        confirmSeriesTimingChange: (change, scope) async {
          if (!mounted) return false;
          final following = scope == RecurringEventMutationScope.thisAndFuture;
          return await showDialog<bool>(
                context: context,
                builder: (confirmationContext) => ContentDialog(
                  title: Text(l10n.repeat),
                  content: Text(
                    l10n.seriesPatternChangeConfirmation(
                      recurrenceRuleSummary(
                        confirmationContext,
                        change.previewRule(
                          following: following,
                          original: true,
                        ),
                        timeZone: change.timeZone,
                      ),
                      recurrenceRuleSummary(
                        confirmationContext,
                        change.previewRule(following: following),
                        timeZone: change.timeZone,
                      ),
                    ),
                  ),
                  actions: [
                    Button(
                      onPressed: () =>
                          Navigator.pop(confirmationContext, false),
                      child: Text(l10n.cancel),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(confirmationContext, true),
                      child: Text(l10n.save),
                    ),
                  ],
                ),
              ) ==
              true;
        },
        chooseScope: (detail, following) =>
            showWindowsRecurringEventMutationScope(
              context,
              detail.provider,
              supportsFollowingOverride: following,
            ),
        chooseGuestUpdates: (_) => showWindowsGuestUpdateDialog(
          context,
          provider: request.item.provider,
          action: WindowsGuestUpdateAction.save,
        ),
        requestSync: (accountId) async => ref
            .read(
              pendingCalendarMutationSyncRequesterForAccountProvider(accountId),
            )
            .request(),
      ).commit(request, isActive: () => mounted && isActive());
      if (!mounted) return;
      _reload();
      if (result == ScheduleRescheduleResult.savedWithNotificationFailure) {
        unawaited(
          displayInfoBar(
            context,
            builder: (context, close) => InfoBar(
              title: Text(l10n.scheduleRescheduleNotificationsFailed),
              severity: InfoBarSeverity.warning,
            ),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      _reload();
      unawaited(
        displayInfoBar(
          context,
          builder: (context, close) => InfoBar(
            title: Text(
              error is StaleEventTiming
                  ? l10n.scheduleRescheduleStale
                  : l10n.scheduleRescheduleFailed,
            ),
            severity: InfoBarSeverity.error,
          ),
        ),
      );
    }
  }

  Future<void> _setTaskCompleted(TaskScheduleItem item, bool completed) async {
    try {
      if (await _mutations.setCompleted(item, completed) && mounted) _reload();
    } on Object {
      if (!mounted) return;
      await displayInfoBar(
        context,
        builder: (context, close) => InfoBar(
          title: Text(AppLocalizations.of(context).operationFailed),
          severity: InfoBarSeverity.error,
        ),
      );
    }
  }

  Future<void> _createTask() async {
    if (_creationTaskList == null) return;
    final result = await showWindowsTaskEditorDialog(
      context,
      ref,
      initialDate: _selectedDate,
      initialAccountId: _creationTaskList?.accountId,
      initialTaskListId: _creationTaskList?.taskListId,
    );
    if (result != null && mounted) {
      _mutations.begin(
        presentation: TaskListMutationPresentation.insertion,
        accountId: result.accountId,
        taskListId: result.taskListId,
        taskId: result.taskId,
      );
      _reload();
    }
  }

  void _commitDetailsMutation(TaskMutationResult result) {
    _mutations.fromEditor(result);
    if (mounted) _reload();
  }

  void _initializeSearch() {
    final visibility = _latestVisibility;
    if (visibility == null) return;
    final now = DateTime.now();
    _initialSearchCriteria = ScheduleSearchCriteria(
      referenceDate: DateTime(now.year, now.month, now.day),
      firstWeekday: _firstWeekday,
      sourceIds: visibility.visibleCalendarSourceIds,
      taskListKeys: visibility.visibleTaskListKeys,
      journalSourceIds: visibility.visibleJournalSourceIds,
    ).remapTaskLists(ref.read(taskListIdReplacementsProvider));
    _searchCriteria = _initialSearchCriteria;
  }

  void _activateSearch() {
    if (_searchActive) return;
    setState(() {
      _sourcePaneBeforeSearch = _sourcePaneCollapsed;
      _searchActive = true;
      _initializeSearch();
    });
  }

  void _searchFocusChanged() {
    if (_searchFocusNode.hasFocus) _activateSearch();
  }

  void _focusSearch() {
    _activateSearch();
    _searchFocusNode.requestFocus();
  }

  Widget _searchPane(
    List<AccountEntity> accounts,
    List<CalendarSourceEntity> sources,
    List<TaskListEntity> taskLists, {
    VoidCallback? refresh,
    int? firstWeekday,
  }) {
    final currentFirstWeekday = firstWeekday ?? _firstWeekday;
    final settings = ref.read(appSettingsControllerProvider);
    return WindowsScheduleSearchPane(
      value: _searchCriteria!.copyWith(firstWeekday: currentFirstWeekday),
      accounts: [
        for (final account in accounts)
          if (settings.isAccountVisibleInSchedule(account.id)) account,
      ],
      sources: sources,
      taskLists: taskLists,
      journalSources:
          ref.read(scheduleJournalSourcesProvider).valueOrNull ?? const [],
      onChanged: (value) {
        setState(
          () => _searchCriteria = value.copyWith(
            firstWeekday: currentFirstWeekday,
          ),
        );
        refresh?.call();
      },
      onClear: () {
        setState(
          () => _searchCriteria = _initialSearchCriteria?.copyWith(
            firstWeekday: currentFirstWeekday,
          ),
        );
        refresh?.call();
      },
    );
  }

  void _dismissSearch() {
    if (!_searchActive) return;
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _searchActive = false;
      _sourcePaneCollapsed = _sourcePaneBeforeSearch ?? _sourcePaneCollapsed;
      _sourcePaneBeforeSearch = null;
      _searchCriteria = null;
      _initialSearchCriteria = null;
      _query = '';
    });
    _searchFocusNode.unfocus();
    _workspaceFocusNode.requestFocus();
  }

  void _invokeUnmodifiedShortcut(VoidCallback callback) {
    if (_searchActive) return;
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext != null &&
        (focusContext.widget is EditableText ||
            focusContext.findAncestorWidgetOfExactType<EditableText>() !=
                null)) {
      return;
    }
    callback();
  }

  Future<List<ScheduleItem>> _normalItemsFor({
    required ScheduleRange range,
    required List<AccountEntity> accounts,
    required ScheduleSourceVisibility visibility,
    required ScheduleViewMode mode,
    required int agendaTaskLimit,
  }) {
    final filters = ScheduleFilters(
      query: '',
      accountIds: {for (final account in accounts) account.id},
      sourceIds: visibility.visibleCalendarSourceIds,
      taskListKeys: visibility.visibleTaskListKeys,
      journalSourceIds: visibility.visibleJournalSourceIds,
      sourceFilterActive: true,
      taskListFilterActive: true,
      journalSourceFilterActive: true,
      includeJournals: true,
      includeCalendarEvents: true,
      includeTasks: true,
      taskCompletion: ScheduleTaskCompletion.all,
      showNoDateTasks: mode == ScheduleViewMode.agenda,
    );
    return ref.watch(
      _windowsScheduleItemsProvider(
        ScheduleQuery(
          range,
          filters,
          agenda: mode == ScheduleViewMode.agenda
              ? (overdue: agendaTaskLimit, noDate: agendaTaskLimit)
              : null,
        ),
      ).future,
    );
  }

  ScheduleRange _rangeForMode() => switch (_mode) {
    ScheduleViewMode.day => ScheduleRange.day(_selectedDate),
    ScheduleViewMode.week => ScheduleRange.week(
      _selectedDate,
      firstWeekday: _firstWeekday,
    ),
    ScheduleViewMode.month => ScheduleRange.month(
      _selectedDate,
      firstWeekday: _firstWeekday,
    ),
    ScheduleViewMode.year => ScheduleRange.year(_selectedDate),
    ScheduleViewMode.agenda => ScheduleRange(
      start: ScheduleProjection.day(_selectedDate),
      end: DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day + _agendaDays,
      ),
    ),
  };

  String _periodTitle(
    AppLocalizations l10n,
    String locale,
    ScheduleRange range,
  ) => switch (_mode) {
    ScheduleViewMode.day => DateFormat.yMMMMEEEEd(locale).format(_selectedDate),
    ScheduleViewMode.week => localizedScheduleRangeLabel(locale, range),
    ScheduleViewMode.month => DateFormat.yMMMM(locale).format(_selectedDate),
    ScheduleViewMode.year => DateFormat.y(locale).format(_selectedDate),
    ScheduleViewMode.agenda => l10n.viewAgenda,
  };

  void _selectDate(DateTime date) {
    setState(() {
      _navigationIntent = null;
      _selectedDate = ScheduleProjection.day(date);
    });
  }

  void _openDay(DateTime date) {
    _selectDate(date);
    _setMode(ScheduleViewMode.day);
  }

  void _movePeriod(int direction) {
    if (_mode == ScheduleViewMode.agenda) return;
    final next = adjacentScheduleDate(_selectedDate, _mode, direction);
    setState(() {
      _selectedDate = ScheduleProjection.day(next);
      _navigationIntent = ScheduleNavigationIntent(
        cause: ScheduleNavigationCause.adjacentPeriod,
        target: _selectedDate,
        direction: direction,
        generation: ++_navigationGeneration,
      );
    });
  }

  void _setMode(ScheduleViewMode mode) {
    if (_mode == mode) return;
    setState(() {
      _navigationIntent = null;
      _mode = mode;
    });
    unawaited(
      ref
          .read(appSettingsControllerProvider.notifier)
          .setScheduleViewMode(mode),
    );
  }

  void _loadMoreAgenda() {
    setState(() {
      _agendaDays += 30;
      _agendaTaskLimit += 100;
    });
  }

  void _setCalendarVisible(CalendarSourceEntity source, bool visible) {
    unawaited(
      ref
          .read(calendarRepositoryProvider)
          .setSourceSelected(source.id, visible)
          .then((_) => _reload()),
    );
  }

  void _setTaskListVisible(TaskListEntity list, bool visible) {
    unawaited(
      ref
          .read(appSettingsControllerProvider.notifier)
          .setTaskListVisibleInSchedule(
            accountId: list.accountId,
            taskListId: list.id,
            visible: visible,
          )
          .then((_) => _reload()),
    );
  }

  void _openAccountSettings(String accountId) => unawaited(
    context.push<void>(
      Uri(
        path: '/settings',
        queryParameters: {'page': 'accounts', 'accountDetail': accountId},
      ).toString(),
    ),
  );

  Future<void> _showSourcesDialog({
    required List<AccountEntity> accounts,
    required List<CalendarSourceEntity> sources,
    required List<TaskListEntity> taskLists,
  }) {
    if (_searchActive && _searchCriteria != null) {
      return showDialog<void>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, update) {
            final firstWeekday = BusyMaxWeekPreferencesScope.firstWeekdayOf(
              context,
            );
            return ContentDialog(
              title: Text(AppLocalizations.of(context).searchFilters),
              content: SizedBox(
                width: 360,
                height: math.min(MediaQuery.sizeOf(context).height - 180, 620),
                child: _searchPane(
                  accounts,
                  sources,
                  taskLists,
                  firstWeekday: firstWeekday,
                  refresh: () => update(() {}),
                ),
              ),
              actions: [
                Button(
                  onPressed: () => Navigator.pop(context),
                  child: Text(AppLocalizations.of(context).close),
                ),
              ],
            );
          },
        ),
      );
    }
    final selectedCalendars = {
      for (final source in sources)
        if (source.selected) source.id,
    };
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => ContentDialog(
          title: Text(AppLocalizations.of(context).showSidebar),
          content: SizedBox(
            width: 520,
            height: math.min(MediaQuery.sizeOf(context).height - 180, 620),
            child: WindowsScheduleSourcePane(
              firstWeekday: BusyMaxWeekPreferencesScope.firstWeekdayOf(context),
              selectedDate: _selectedDate,
              accounts: accounts,
              accountInventoryResolved: _accountInventoryResolved,
              calendarSources: sources,
              taskLists: taskLists,
              selectedCalendarSourceIds: selectedCalendars,
              onDateSelected: (date) {
                Navigator.pop(dialogContext);
                _openDay(date);
              },
              onCalendarVisibilityChanged: (source, visible) {
                setDialogState(() {
                  if (visible) {
                    selectedCalendars.add(source.id);
                  } else {
                    selectedCalendars.remove(source.id);
                  }
                });
                _setCalendarVisible(source, visible);
              },
              onTaskListVisibilityChanged: _setTaskListVisible,
              onAccountSettings: (accountId) {
                Navigator.pop(dialogContext);
                _openAccountSettings(accountId);
              },
              onAddAccount: () {
                Navigator.pop(dialogContext);
                unawaited(this.context.push<void>('/settings?page=accounts'));
              },
              onSourcesChanged: _reload,
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(AppLocalizations.of(context).close),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showItemDetails(ScheduleItem item) async {
    final journal = item is JournalScheduleItem
        ? await JournalItemDetails.load(
            JournalRepository(ref.read(databaseProvider)),
            item,
            context.l10n.scheduleUnavailable,
          )
        : null;
    if (!mounted) return;
    if (item is JournalScheduleItem && journal?.hasConflict == true) {
      await _openJournalEditor(item);
      return;
    }
    final locationDestination = await resolveSavedScheduleLocation(
      item: item,
      repository: ref.read(locationResolutionRepositoryProvider),
    );
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final time = switch (item) {
      CalendarScheduleItem() => scheduleEventIntervalLabel(context, item),
      JournalScheduleItem() => journalItemDateLabel(context, item),
      TaskScheduleItem() => windowsItemDateLabel(context, item, locale),
    };
    final attachments = journal?.attachments;
    final detailsTitle = journal?.title ?? item.title;
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => ContentDialog(
        title: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(dialogContext).height / 3,
          ),
          child: SingleChildScrollView(
            primary: false,
            child: SelectableText(
              item is JournalScheduleItem && detailsTitle.trim().isEmpty
                  ? l10n.untitledJournal
                  : detailsTitle,
            ),
          ),
        ),
        content: SelectionArea(
          child: SingleChildScrollView(
            key: const ValueKey('windows-schedule-details-scroll'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  [
                    time,
                    ?(journal?.sourceName ?? item.sourceName),
                    ?(journal == null
                        ? item.accountDisplayName
                        : item.accountDisplayName ??
                              item.accountEmail ??
                              item.provider.displayName),
                    if (journal != null) ...[
                      ?journal.status(dialogContext),
                      ...journal.descriptions,
                      ...journal.messages(dialogContext),
                    ],
                    if (item is CalendarScheduleItem)
                      ...googleStatusDetailLines(
                        l10n,
                        item.eventType,
                        item.googleStatusProperties,
                      ),
                    if (item case TaskScheduleItem(:final notes?)) notes,
                  ].where((value) => value.trim().isNotEmpty).join('\n'),
                ),
                DavSchedulePeopleDetails(
                  item: item,
                  layout: const WindowsJournalControls(),
                  controls: const WindowsJournalControls(),
                  journal: journal?.people,
                ),
                if (item is CalendarScheduleItem &&
                    calendarEventDescription(item).trim().isNotEmpty)
                  Text.rich(scheduleEventDescriptionSpan(item)),
                if (journal != null && item is JournalScheduleItem) ...[
                  if (journal.url case final url?) _associatedUrl(url),
                  if (attachments == null)
                    Text(l10n.attachmentsNotLoaded)
                  else if (attachments.isNotEmpty)
                    CalDavAttachmentsSection.draft(
                      layout: const WindowsJournalControls(),
                      attachments: attachments,
                      saveInline: journalDesktopFiles.saveAttachment,
                      buttonBuilder: (label, action) =>
                          Button(onPressed: action, child: Text(label)),
                    ),
                  if (journal.canReview ||
                      (journal.canEdit && item.occurrence != null))
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (journal.canReview)
                          Button(
                            onPressed: () {
                              Navigator.pop(dialogContext);
                              unawaited(_openJournalEditor(item));
                            },
                            child: Text(l10n.journalDetails),
                          ),
                        if (journal.canEdit && item.occurrence != null)
                          for (final future in [false, true])
                            Button(
                              onPressed: () {
                                Navigator.pop(dialogContext);
                                unawaited(
                                  _openJournalEditor(item, scope: future),
                                );
                              },
                              child: Text(
                                future
                                    ? l10n.journalEditFuture
                                    : l10n.journalEditOccurrence,
                              ),
                            ),
                      ],
                    ),
                ],
                if (locationDestination != null) ...[
                  const SizedBox(height: 12),
                  _buildLocationRow(dialogContext, item, locationDestination),
                ] else if (scheduleItemLocationText(item)
                    .trim()
                    .isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(scheduleItemLocationText(item)),
                ],
                if (item is CalendarScheduleItem) ...[
                  if (item.joinMeetingUrl case final meetingLink?)
                    Button(
                      onPressed: () => unawaited(
                        _openEventWebLink(meetingLink, meeting: true),
                      ),
                      child: Text(l10n.joinMeeting),
                    ),
                  if (item.eventLinkUrl case final eventLink?)
                    if (item.provider.isDav)
                      _associatedUrl(eventLink)
                    else
                      Button(
                        onPressed: () =>
                            unawaited(_openEventWebLink(eventLink)),
                        child: Text(l10n.eventLink),
                      ),
                  if (item.attachmentsMayExist ||
                      item.attachmentLinks.isNotEmpty)
                    Text(l10n.attachments),
                  for (final attachment in item.attachmentLinks)
                    Button(
                      onPressed: () =>
                          unawaited(_openEventWebLink(attachment.url)),
                      child: Text(attachment.name),
                    ),
                  if (item.provider.isDav && item.attachmentsLoaded)
                    WindowsDavAttachmentsSection.event(
                      eventId: item.id,
                      showHeading:
                          !item.attachmentsMayExist &&
                          item.attachmentLinks.isEmpty,
                    ),
                  if (item.attachmentsMayExist && !item.attachmentsLoaded)
                    Text(l10n.attachmentsNotLoaded),
                  if (item.provider == BusyProvider.microsoft &&
                      item.providerEventId != null)
                    Button(
                      onPressed: () {
                        Navigator.pop(dialogContext);
                        unawaited(
                          showWindowsEventAttachmentsDialog(context, item),
                        );
                      },
                      child: Text(l10n.attachments),
                    ),
                  for (final uri in calendarEventDescriptionLinks(item))
                    Button(
                      onPressed: () =>
                          unawaited(_openEventWebLink(uri.toString())),
                      child: Text(uri.toString()),
                    ),
                  if (item.canSendReply)
                    Text(l10n.nextcloudAttendeeRestrictions),
                  if (!item.hasDavResource && item.organizer != null)
                    Text(
                      '${l10n.organizer}: ${scheduleEventPersonName(item.organizer)}',
                    ),
                  if (item.currentUserResponse case final response?)
                    Text(
                      '${l10n.yourResponse}: ${scheduleEventResponseLabel(dialogContext, response)}',
                    ),
                  if (!item.hasDavResource)
                    for (final attendee in item.attendees) ...[
                      Text(scheduleEventAttendeeLabel(dialogContext, attendee)),
                      if (attendee['scheduleStatus'] != null)
                        Text(
                          '${l10n.nextcloudSchedulingStatus}: ${attendee['scheduleStatus']}',
                        ),
                    ],
                  if (item.canRespondToInvitation) ...[
                    if (item.provider == BusyProvider.nextcloud)
                      Text(l10n.nextcloudSchedulingPending),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (response, label) in [
                          (
                            CalendarInvitationResponse.accept,
                            l10n.acceptInvitation,
                          ),
                          (
                            CalendarInvitationResponse.tentative,
                            l10n.tentativeInvitation,
                          ),
                          (
                            CalendarInvitationResponse.decline,
                            l10n.declineInvitation,
                          ),
                        ])
                          Button(
                            onPressed: () {
                              Navigator.pop(dialogContext);
                              unawaited(_respondToInvitation(item, response));
                            },
                            child: Text(label),
                          ),
                      ],
                    ),
                  ],
                ],
                if (item is TaskScheduleItem) ...[
                  if (item.taskUrl case final url?) _associatedUrl(url),
                  if (item.hasDavResource)
                    WindowsDavAttachmentsSection.task(
                      target: (
                        accountId: item.accountId,
                        taskListId: item.sourceId,
                        taskId: item.id,
                      ),
                    ),
                  for (final link in item.availableSourceLinks)
                    Button(
                      onPressed: () => unawaited(_openEventWebLink(link.url)),
                      child: Text(
                        link.label?.isNotEmpty == true
                            ? link.label!
                            : l10n.openInProvider,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          windowsScheduleDetailButton(
            l10n.export,
            FluentIcons.share,
            journal?.canExport == false
                ? null
                : () {
                    Navigator.pop(dialogContext);
                    if (item is JournalScheduleItem) {
                      unawaited(
                        _runJournalDetailsAction(
                          item,
                          (actions) => actions.export(),
                        ),
                      );
                    } else {
                      unawaited(_export(item));
                    }
                  },
          ),
          if (journal?.canEdit ?? item.capabilities.canEdit)
            windowsScheduleDetailButton(
              switch (item) {
                JournalScheduleItem() => l10n.editJournalEntry,
                TaskScheduleItem() => l10n.editTask,
                CalendarScheduleItem() => l10n.editEvent,
              },
              windowsBusyMaxGlyph(BusyMaxGlyph.edit),
              () {
                Navigator.pop(dialogContext);
                unawaited(
                  item is JournalScheduleItem
                      ? _openJournalEditor(item)
                      : _edit(item),
                );
              },
            ),
          if (journal?.canDelete ?? item.capabilities.canDelete)
            windowsScheduleDetailButton(
              switch (item) {
                CalendarScheduleItem(isDavSchedulingAttendee: true) =>
                  l10n.nextcloudDeclineAndRemove,
                CalendarScheduleItem(
                  isDavScheduledMeeting: true,
                  isOrganizer: true,
                ) =>
                  l10n.nextcloudCancelMeeting,
                _ => l10n.delete,
              },
              windowsBusyMaxGlyph(BusyMaxGlyph.delete),
              () {
                Navigator.pop(dialogContext);
                unawaited(
                  item is JournalScheduleItem && journal != null
                      ? _deleteJournal(item, journal)
                      : _delete(item),
                );
              },
            ),
          windowsScheduleDetailButton(
            l10n.close,
            windowsBusyMaxGlyph(BusyMaxGlyph.close),
            () => Navigator.pop(dialogContext),
          ),
        ],
      ),
    );
  }

  Future<void> _openJournalEditor(JournalScheduleItem item, {bool? scope}) =>
      showWindowsJournalDialog(
        context,
        JournalPaneAction.open,
        item: item,
        initialOccurrenceScope: scope,
        openLinkedJournal: (_, linked) => _showItemDetails(linked),
      );

  Future<void> _runJournalDetailsAction(
    JournalScheduleItem item,
    Future<void> Function(JournalItemDetailsActions) run,
  ) async {
    final actions = JournalItemDetailsActions(
      JournalRepository(ref.read(databaseProvider)),
      item,
      journalDesktopFiles,
    );
    try {
      await run(actions);
    } on Object {
      if (!mounted) return;
      await displayInfoBar(
        context,
        builder: (context, close) => InfoBar(
          title: Text(context.l10n.journalOperationFailed),
          severity: InfoBarSeverity.error,
        ),
      );
    }
  }

  Future<void> _deleteJournal(
    JournalScheduleItem item,
    JournalItemDetails details,
  ) async {
    final answer = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => ContentDialog(
        title: Text(dialogContext.l10n.delete),
        content: Text(dialogContext.l10n.journalDeleteSeries),
        actions: [
          Button(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(dialogContext.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(dialogContext.l10n.delete),
          ),
        ],
      ),
    );
    if (answer != true || !mounted) return;
    await _runJournalDetailsAction(item, (actions) async {
      if (await actions.delete(details.snapshot!) && mounted) {
        await _openJournalEditor(item);
      }
    });
  }

  Widget _associatedUrl(String url) => ScheduleAssociatedUrlRow(
    url: url,
    linkButton: (label, open) => Tooltip(
      message: label,
      child: IconButton(icon: const Icon(FluentIcons.link), onPressed: open),
    ),
    onOpen: () => unawaited(_openEventWebLink(url)),
  );

  Future<void> _openEventWebLink(String value, {bool meeting = false}) async {
    if (await openScheduleWebLink(value) || !mounted) return;
    await displayInfoBar(
      context,
      builder: (context, close) => InfoBar(
        title: Text(
          meeting
              ? AppLocalizations.of(context).joinMeetingFailed
              : AppLocalizations.of(context).eventLinkOpenFailed,
        ),
        severity: InfoBarSeverity.error,
      ),
    );
  }

  Widget _buildLocationRow(
    BuildContext dialogContext,
    ScheduleItem item,
    ExternalLocationDestination destination,
  ) {
    final displayedLocation = savedScheduleLocationDisplayText(
      item,
      destination,
    );
    final action = Button(
      key: const ValueKey('windows-saved-location-open'),
      onPressed: () {
        Navigator.pop(dialogContext);
        unawaited(_openSavedLocation(destination));
      },
      child: Text(
        destination.kind == ExternalLocationDestinationKind.link
            ? AppLocalizations.of(dialogContext).openLink
            : AppLocalizations.of(dialogContext).mapsShow,
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final locationText = Text(displayedLocation);
        if (constraints.maxWidth <
            MediaQuery.textScalerOf(context).scale(320)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [locationText, const SizedBox(height: 8), action],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: locationText),
            const SizedBox(width: 8),
            action,
          ],
        );
      },
    );
  }

  Future<void> _openSavedLocation(
    ExternalLocationDestination destination,
  ) async {
    try {
      final launcher =
          widget.externalLocationLauncher ??
          ExternalLocationLauncher(
            platform: () => ExternalLocationPlatform.windows,
          );
      final result = await launcher.open(destination);
      if (result == ExternalLocationLaunchResult.opened) return;
    } on Object {
      // The external handoff is best-effort and never affects saved data.
    }
    if (mounted) {
      unawaited(
        displayInfoBar(
          context,
          builder: (context, close) => InfoBar(
            title: Text(
              AppLocalizations.of(context).externalLocationOpenFailed,
            ),
            severity: InfoBarSeverity.error,
          ),
        ),
      );
    }
  }

  Future<void> _edit(ScheduleItem item) async {
    if (!mounted) return;
    final currentContext = context;
    final bool changed;
    if (item is CalendarScheduleItem) {
      changed = await showWindowsEventEditorDialog(
        currentContext,
        ref,
        eventId: item.id,
      );
    } else if (item is TaskScheduleItem) {
      changed = await showWindowsTaskDetailsDialog(
        currentContext,
        ref,
        item,
        onTaskMutationStarted: _mutations.fromEditor,
        onTaskMutationCommitted: _commitDetailsMutation,
        onTaskMutationFailed: _mutations.clear,
      );
    } else {
      return;
    }
    if (changed && mounted) _reload();
  }

  Future<void> _respondToInvitation(
    CalendarScheduleItem item,
    CalendarInvitationResponse response,
  ) async {
    if (!item.canRespondToInvitation) return;
    final l10n = AppLocalizations.of(context);
    try {
      RecurringEventMutationScope? scope;
      if (item.usesDavScheduling && item.providerRecurringEventId != null) {
        scope = await showWindowsRecurringEventMutationScope(
          context,
          item.provider,
          supportsFollowingOverride: false,
        );
        if (scope == null || !mounted) return;
      }
      final accountId = await ref
          .read(calendarRepositoryProvider)
          .respondToLocalEvent(item.id, response, recurringScope: scope);
      ref
          .read(
            pendingCalendarMutationSyncRequesterForAccountProvider(accountId),
          )
          .request();
      if (mounted) _reload();
    } on Object catch (error) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => ContentDialog(
          content: InfoBar(
            title: Text(
              item.usesDavScheduling
                  ? localizedNextcloudCollectionError(l10n, error)
                  : l10n.operationFailed,
            ),
            severity: InfoBarSeverity.error,
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(l10n.close),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _export(ScheduleItem item) async {
    final l10n = AppLocalizations.of(context);
    try {
      final raw = await ref
          .read(scheduleExportProvider)
          .prepare(
            item,
            chooseSeries: () async => !mounted
                ? null
                : showDialog<bool>(
                    context: context,
                    builder: (dialogContext) => ContentDialog(
                      title: Text(l10n.export),
                      actions: [
                        Button(
                          onPressed: () => Navigator.pop(dialogContext, false),
                          child: Text(l10n.singleOccurrence),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(dialogContext, true),
                          child: Text(l10n.entireSeries),
                        ),
                      ],
                    ),
                  ),
          );
      if (raw == null || !mounted) return;
      final file = await exportICalendarWithSaveDialog(
        suggestedName: scheduleExportFileName(item),
        calendarData: raw,
      );
      if (file == null || !mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => ContentDialog(
          title: Text(l10n.export),
          content: Text(l10n.exportedFile(file.path)),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.close),
            ),
          ],
        ),
      );
    } on Object catch (_) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => ContentDialog(
          title: Text(l10n.export),
          content: InfoBar(
            title: Text(l10n.exportFailed(l10n.operationFailed)),
            severity: InfoBarSeverity.error,
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.close),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _delete(ScheduleItem item) async {
    if (!item.capabilities.canDelete) return;
    final l10n = AppLocalizations.of(context);
    RecurringEventMutationScope? scope;
    if (item is CalendarScheduleItem && item.providerRecurringEventId != null) {
      scope = await showDialog<RecurringEventMutationScope>(
        context: context,
        builder: (context) => ContentDialog(
          title: Text(l10n.deleteEvent),
          content: Text(l10n.chooseRecurringEventScope),
          actions: [
            Button(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.cancel),
            ),
            Button(
              onPressed: () => Navigator.pop(
                context,
                RecurringEventMutationScope.singleOccurrence,
              ),
              child: Text(l10n.singleOccurrence),
            ),
            if (supportsThisAndFollowingEventMutation(item.provider) &&
                !item.isDavSchedulingAttendee)
              Button(
                onPressed: () => Navigator.pop(
                  context,
                  RecurringEventMutationScope.thisAndFuture,
                ),
                child: Text(l10n.thisAndFollowingEvents),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                RecurringEventMutationScope.entireSeries,
              ),
              child: Text(l10n.entireSeries),
            ),
          ],
        ),
      );
      if (scope == null) return;
    }
    var guestUpdatePolicy = CalendarGuestUpdatePolicy.send;
    final hasGuestDeliveryChoice =
        item is CalendarScheduleItem &&
        (item.mayNotifyParticipants ||
            (item.provider != BusyProvider.caldav &&
                item.isOrganizer == true &&
                _calendarItemHasExternalGuests(item)));
    if (hasGuestDeliveryChoice) {
      if (!mounted) return;
      final choice = await showWindowsGuestUpdateDialog(
        context,
        provider: item.provider,
        action: WindowsGuestUpdateAction.delete,
      );
      if (choice == null) return;
      guestUpdatePolicy = choice;
    } else if (scope == null ||
        (item is CalendarScheduleItem && item.isDavSchedulingAttendee)) {
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => ContentDialog(
          title: Text(
            item is CalendarScheduleItem && item.isDavSchedulingAttendee
                ? l10n.nextcloudDeclineAndRemove
                : item is TaskScheduleItem
                ? l10n.deleteTask
                : l10n.deleteEvent,
          ),
          content: Text(
            item is CalendarScheduleItem && item.isDavSchedulingAttendee
                ? l10n.nextcloudDeclineRemovalWarning
                : item is TaskScheduleItem && item.isAssigned
                ? '${l10n.deleteTaskConfirmation(item.title)}\n\n${l10n.deleteAssignedTaskWarning}'
                : item.title,
          ),
          actions: [
            Button(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.delete),
            ),
          ],
        ),
      );
      if (!(confirmed ?? false)) return;
    }
    try {
      switch (item) {
        case JournalScheduleItem():
          return;
        case CalendarScheduleItem():
          final accountId = await ref
              .read(calendarRepositoryProvider)
              .deleteLocalEvent(
                item.id,
                recurringScope: scope,
                guestUpdatePolicy: guestUpdatePolicy,
              );
          ref
              .read(
                pendingCalendarMutationSyncRequesterForAccountProvider(
                  accountId,
                ),
              )
              .request();
        case TaskScheduleItem():
          await _mutations.delete(item);
      }
      if (mounted) _reload();
    } on Object catch (_) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => ContentDialog(
          content: InfoBar(
            title: Text(l10n.operationFailed),
            severity: InfoBarSeverity.error,
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.close),
            ),
          ],
        ),
      );
    }
  }
}

bool _calendarItemHasExternalGuests(CalendarScheduleItem item) =>
    item.attendees.any(
      (attendee) => attendee['self'] != true && attendee['organizer'] != true,
    );

class _ViewModeMenu extends StatelessWidget {
  const _ViewModeMenu({required this.mode, required this.onChanged});

  final ScheduleViewMode mode;
  final ValueChanged<ScheduleViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropDownButton(
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(windowsBusyMaxGlyph(_modeGlyph(mode))),
          const SizedBox(width: 8),
          Text(_modeLabel(AppLocalizations.of(context), mode)),
        ],
      ),
      items: [
        for (final value in ScheduleViewMode.values)
          MenuFlyoutItem(
            leading: Icon(windowsBusyMaxGlyph(_modeGlyph(value))),
            text: Text(_modeLabel(AppLocalizations.of(context), value)),
            onPressed: () => onChanged(value),
          ),
      ],
    );
  }
}

BusyMaxGlyph _modeGlyph(ScheduleViewMode mode) => switch (mode) {
  ScheduleViewMode.day => BusyMaxGlyph.today,
  ScheduleViewMode.week => BusyMaxGlyph.calendar,
  ScheduleViewMode.month => BusyMaxGlyph.month,
  ScheduleViewMode.year => BusyMaxGlyph.calendar,
  ScheduleViewMode.agenda => BusyMaxGlyph.agenda,
};

String _modeLabel(AppLocalizations l10n, ScheduleViewMode mode) =>
    switch (mode) {
      ScheduleViewMode.day => l10n.viewDay,
      ScheduleViewMode.week => l10n.viewWeek,
      ScheduleViewMode.month => l10n.viewMonth,
      ScheduleViewMode.year => l10n.viewYear,
      ScheduleViewMode.agenda => l10n.viewAgenda,
    };

// Windows displays the three agenda buckets in a single sorted list.
final _windowsScheduleItemsProvider = FutureProvider.autoDispose
    .family<List<ScheduleItem>, ScheduleQuery>((ref, query) async {
      final items = (await ref.watch(schedulePageProvider(query).future)).items;
      final unique =
          <(ScheduleItemKind, String, String, String), ScheduleItem>{};
      for (final item in items) {
        unique[(item.kind, item.accountId, item.sourceId, item.id)] = item;
      }
      final result = unique.values.toList()
        ..sort((left, right) {
          final leftStart = left.start;
          final rightStart = right.start;
          if (leftStart == null && rightStart != null) return 1;
          if (leftStart != null && rightStart == null) return -1;
          final dateOrder = leftStart?.compareTo(rightStart!) ?? 0;
          return dateOrder != 0
              ? dateOrder
              : left.title.toLowerCase().compareTo(right.title.toLowerCase());
        });
      return result;
    });
