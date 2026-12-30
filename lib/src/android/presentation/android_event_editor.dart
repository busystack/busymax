import 'dart:async';
import 'dart:convert';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busymax_android_platform/busymax_android_platform.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_bootstrap.dart';
import '../../calendar_providers/calendar_mutation.dart';
import '../../calendar_providers/calendar_provider_capabilities.dart';
import '../../contacts/busymax_contacts_controller.dart';
import '../../dav/ical/ical_attachments.dart';
import '../../dav/mutation/dav_mutation_patch.dart';
import '../../db/creation_receipt_store.dart';
import '../../features/attachments/dav_attachment_providers.dart';
import '../../features/attachments/presentation/dav_attachments_section.dart';
import '../../features/calendar/application/attendee_suggestion_session.dart';
import '../../features/calendar/application/save_event_draft.dart';
import '../../features/calendar/data/calendar_repository.dart';
import '../../features/calendar/domain/event_editor_draft.dart';
import '../../features/calendar/application/event_edit_move.dart';
import '../../features/calendar/domain/event_move_policy.dart';
import '../../features/calendar/domain/event_timing_policy.dart';
import '../../features/people/dav_item_people_providers.dart';
import '../../features/people/presentation/dav_item_participants_editor.dart';
import '../../features/recurrence/domain/event_recurrence_codec.dart';
import '../../features/recurrence/domain/recurrence_editing.dart';
import '../../features/recurrence/domain/recurrence_rule.dart';
import '../../features/recurrence/presentation/recurrence_summary.dart';
import '../../l10n/l10n.dart';
import '../../l10n/nextcloud_collection_error_description.dart';
import '../../providers/busy_provider.dart';
import '../android_creation_recovery.dart';
import '../android_draft_recovery.dart';
import '../android_event_form.dart';
import '../android_event_recovery.dart';
import '../android_notifications.dart';
import 'android_availability_dialog.dart';
import 'android_draft_editor.dart';
import 'android_microsoft_categories.dart';
import 'android_editor_group.dart';
import 'android_event_actions.dart';
import 'android_event_description_editor.dart';
import 'android_event_reminder_editor.dart';
import '../device_calendars.dart';
import 'android_journal_controls.dart';
import 'android_journal_dialog.dart';
import 'android_recurrence_dialog.dart';
import 'android_schedule_format.dart';
import 'android_time_zone_picker.dart';

export '../android_event_form.dart';

class AndroidEventEditor extends ConsumerStatefulWidget {
  const AndroidEventEditor({
    super.key,
    required this.sources,
    required this.draft,
  });
  final List<CalendarSourceEntity> sources;
  final EventEditorDraft draft;
  @override
  ConsumerState<AndroidEventEditor> createState() => _AndroidEventEditorState();
}

class _AndroidEventEditorState
    extends AndroidDraftEditorState<AndroidEventEditor> {
  late EventEditorDraft _draft = widget.draft;
  late final EventEditorDraft _initialDraft;
  final _attachmentsKey = GlobalKey<CalDavAttachmentsSectionState>();
  DavPendingAttachmentLink? _pendingAttachmentLink;
  late final _url = TextEditingController(text: _draft.url);
  int _descriptionGeneration = 0;
  late final TextEditingController _title = TextEditingController(
    text: _draft.title,
  );
  late final TextEditingController _location = TextEditingController(
    text: _draft.location,
  );
  late final TextEditingController _guests = TextEditingController(
    text: _draft.attendees
        .where((a) => !a.self && !a.organizer)
        .map((a) => a.email)
        .join(', '),
  );
  final _guestInput = TextEditingController();
  bool _addingGuest = false;
  String? _guestError;
  final Map<String, bool> _guestOptionalOverrides = {};
  final Map<String, String> _suggestedGuestNames = {};
  List<BusyMaxContactSuggestion> _guestSuggestions = const [];
  final _suggestionSession = AttendeeSuggestionSession();
  StreamSubscription<void>? _contactsChanges;
  int? _reminderMinutes;
  List<AndroidNextcloudReminderRow>? _editedNextcloudReminders;
  late RecurrenceRule _recurrenceRule = EventRecurrenceCodec.decode(
    _provider,
    _draft.recurrence,
    baseDate: _draft.start,
  );
  bool _recurrenceChanged = false;
  String? _creationId;
  Map<String, Object?>? _deviceSubmission;

  @override
  String get recoveryKey =>
      'busymax.android.event-draft.${widget.draft.accountId}.'
      '${widget.draft.eventId ?? 'new-${widget.draft.sourceId}'}';

  @override
  void initState() {
    super.initState();
    if (widget.draft.eventId == null) _creationId = newAndroidCreationId();
    if (_draft.eventId == null &&
        _provider.isDav &&
        !_draft.allDay &&
        _draft.startTimeZone == null) {
      final zone = ref.read(localTimeZoneProvider);
      _draft = _draft.copyWith(
        startTimeZone: zone,
        endTimeZone: _draft.endTimeZone ?? zone,
      );
    }

    _initialDraft = _draft;
    _contactsChanges = ref
        .read(busyMaxContactsControllerProvider)
        .changes
        .listen((_) {
          _suggestionSession.invalidate();
          if (mounted) {
            setState(() => _guestSuggestions = const []);
          }
        });
  }

  @override
  void disposeEditor() {
    _suggestionSession.invalidate();
    unawaited(_contactsChanges?.cancel());
    _title.dispose();
    _location.dispose();
    _url.dispose();
    _guests.dispose();
    _guestInput.dispose();
  }

  BusyProvider get _deliveryProvider =>
      [BusyProvider.microsoft, BusyProvider.nextcloud].contains(_provider)
      ? _provider
      : [BusyProvider.microsoft].contains(_originalSource?.provider)
      ? _originalSource!.provider
      : _provider;

  CalendarSourceEntity? get _originalSource =>
      eventEditorSource(widget.draft, widget.sources);
  bool get _moving =>
      _draft.eventId != null &&
      (_draft.accountId != widget.draft.accountId ||
          _draft.sourceId != widget.draft.sourceId ||
          _draft.providerCalendarId != widget.draft.providerCalendarId);
  bool get _canChangeTiming =>
      _canEdit &&
      (_draft.originalDetail == null ||
          detailAllowsTimingEdit(_draft.originalDetail!));
  CalendarEventMoveStrategy _moveStrategy(EventEditorDraft draft) =>
      eventEditMove(
        initialDraft: widget.draft,
        draft: draft,
        sources: widget.sources,
      )?.strategy ??
      CalendarEventMoveStrategy.none;

  void _setStart(DateTime value) {
    setState(() {
      _draft = _draft.copyWith(start: value).withValidEnd();
      _adjustRecurrenceTiming();
    });
  }

  void _adjustRecurrenceTiming({String? previousTimeZone}) {
    if (_draft.providerRecurringEventId != null ||
        !_recurrenceRule.isSupported ||
        !_recurrenceRule.repeats) {
      return;
    }
    _recurrenceRule = retimeRecurrenceEnd(
      _recurrenceRule,
      previousTimeZone: previousTimeZone ?? _draft.startTimeZone,
      start: _draft.start!,
      timeZone: _draft.startTimeZone,
      allDay: _draft.allDay,
      floating:
          _provider.isDav && (_draft.startTimeZone?.trim().isEmpty ?? true),
    );
    _recurrenceChanged = true;
  }

  void _selectDestination(CalendarSourceEntity source) {
    if (_deviceSubmission != null) return;
    if (!mounted || !_canEdit) return;
    if (_provider != source.provider &&
        (!_recurrenceRule.isSupported ||
            !EventRecurrenceCodec.canEncode(
              source.provider,
              _recurrenceRule,
            )) &&
        _draft.providerRecurringEventId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.recurrenceUnsupportedByProvider(
              source.provider.displayName,
            ),
          ),
        ),
      );
      return;
    }
    final changedProvider = _provider != source.provider;
    final next = _form.forDestination(
      source,
      provider: _provider,
      localTimeZone: ref.read(localTimeZoneProvider),
    );
    setState(() {
      _draft = next;
      if (changedProvider) {
        _recurrenceChanged = true;
        _editedNextcloudReminders = null;
        _reminderMinutes = null;
      }
      _suggestionSession.invalidate();
      _guestSuggestions = const [];
    });
  }

  CalendarSourceEntity? get _source =>
      eventEditorSource(_draft, widget.sources);

  BusyProvider get _provider =>
      _source?.provider ??
      _draft.originalDetail?.provider ??
      BusyProvider.google;

  bool _deviceWritable({bool deleting = false}) {
    if (_provider != BusyProvider.deviceCalendars || _draft.eventId == null) {
      return true;
    }
    return deviceEventAllowsMutation(
      _draft.originalDetail?.raw,
      delete: deleting,
    );
  }

  bool get _canEdit {
    if (!_deviceWritable() ||
        _provider == BusyProvider.google ||
        locked ||
        !recovery.ready) {
      return false;
    }
    final source = _source;
    if (source == null) {
      return false;
    }
    return _draft.eventId == null || _moving
        ? source.capabilities.canCreateEvents
        : source.capabilities.canEditEvents;
  }

  bool get _canManageGuests =>
      _provider != BusyProvider.google &&
      _provider != BusyProvider.deviceCalendars &&
      _draft.canManageAttendees &&
      _provider != BusyProvider.appleICloud &&
      ((_provider != BusyProvider.nextcloud &&
              _provider != BusyProvider.caldav) ||
          _source?.davEffectivePermissions['canInvite'] == true);

  bool get _canDelete =>
      _provider != BusyProvider.google &&
      _deviceWritable(deleting: true) &&
      _draft.eventId != null &&
      (_originalSource?.capabilities.canDeleteEvents ?? false);

  bool get _isNextcloudAttendee =>
      (_originalSource?.provider ?? _provider) == BusyProvider.nextcloud &&
      widget.draft.isOrganizer == false;

  @override
  bool get hasPendingEdits =>
      _deviceSubmission != null ||
      (saving &&
          _draft.eventId == null &&
          _provider == BusyProvider.deviceCalendars) ||
      _draft != _initialDraft ||
      (_pendingAttachmentLink?.text.isNotEmpty ?? false) ||
      _guests.text !=
          widget.draft.attendees
              .where((attendee) => !attendee.self && !attendee.organizer)
              .map((attendee) => attendee.email)
              .join(', ') ||
      _guestOptionalOverrides.isNotEmpty ||
      _reminderMinutes != null ||
      _editedNextcloudReminders != null ||
      _recurrenceChanged;

  AndroidEventForm get _form => AndroidEventForm(
    draft: _draft,
    creationId: _creationId,
    guests: _guests.text,
    guestOptionalOverrides: _guestOptionalOverrides,
    guestDisplayNames: _suggestedGuestNames,
    pendingLink: _pendingAttachmentLink,
    reminderMinutes: _reminderMinutes,
    googleReminders: null,
    davReminders: _editedNextcloudReminders,
    recurrence: _recurrenceRule,
    recurrenceChanged: _recurrenceChanged,
  );

  List<EventAttendeeDraft> _currentAttendees() => _form.attendees(widget.draft);

  Future<void> _loadGuestSuggestions(String query) async {
    final accountId = _draft.accountId;
    final sourceId = _draft.sourceId;
    final suggestions = await _suggestionSession.search(
      contacts: () => ref.read(busyMaxContactsControllerProvider),
      query: query,
      accountId: accountId,
      attendees: _currentAttendees(),
      isCurrent: () =>
          mounted &&
          _draft.accountId == accountId &&
          _draft.sourceId == sourceId &&
          _guestInput.text.trim() == query.trim(),
    );
    if (mounted && suggestions != null) {
      setState(() => _guestSuggestions = suggestions);
    }
  }

  Future<void> _selectGuestSuggestion(
    BusyMaxContactSuggestion suggestion,
  ) async {
    if (!_canManageGuests || !_guestSuggestions.contains(suggestion)) {
      return;
    }
    final accountId = _draft.accountId;
    final sourceId = _draft.sourceId;
    final accepted = await _suggestionSession.accept(
      contacts: () => ref.read(busyMaxContactsControllerProvider),
      accountId: accountId,
      suggestion: suggestion,
      isCurrent: () =>
          mounted &&
          _draft.accountId == accountId &&
          _draft.sourceId == sourceId &&
          _canManageGuests &&
          _guestSuggestions.contains(suggestion),
    );
    if (!accepted || !mounted || !_canEdit) return;
    final emails = _guests.text
        .split(RegExp(r'[,;\n]'))
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    if (!emails.any(
      (email) => email.toLowerCase() == suggestion.email.toLowerCase(),
    )) {
      emails.add(suggestion.email);
    }
    setState(() {
      _guests.text = emails.join(', ');
      _guestInput.clear();
      _addingGuest = false;
      _guestError = null;
      if (suggestion.displayName.isNotEmpty) {
        _suggestedGuestNames[suggestion.email.toLowerCase()] =
            suggestion.displayName;
      }
      _guestSuggestions = const [];
    });
  }

  Future<void> _editRecurrence() async {
    final start = _draft.start;
    if (start == null) {
      return;
    }
    if (_draft.providerRecurringEventId != null &&
        (_draft.recurringMutationScope == null ||
            _draft.recurringMutationScope ==
                RecurringEventMutationScope.singleOccurrence)) {
      final scope = await _selectRecurringScope();
      if (scope == null ||
          scope == RecurringEventMutationScope.singleOccurrence ||
          !mounted ||
          !_canEdit) {
        return;
      }
    }
    final result = await showAndroidRecurrenceDialog(
      context,
      initial: _recurrenceRule,
      baseDate: start,
      allDay: _draft.allDay,
      floating:
          _provider.isDav &&
          (_draft.startTimeZone == null || _draft.startTimeZone!.isEmpty),
      timeZone: _draft.startTimeZone,
      limits: EventRecurrenceCodec.limitsFor(_provider),
      providerLabel: _provider.displayName,
    );
    if (!mounted || !_canEdit || result == null || result == _recurrenceRule) {
      return;
    }
    setState(() {
      _recurrenceRule = result;
      _recurrenceChanged = true;
    });
  }

  bool get _eventOrganizationPopulated =>
      _draft.categories.isNotEmpty ||
      _draft.eventLabelId != null ||
      _draft.conference != null ||
      _draft.createConference ||
      (_draft.importance != null && _draft.importance != 'normal') ||
      (_draft.showAs != null &&
          !const ['opaque', 'busy'].contains(_draft.showAs)) ||
      (_draft.visibilityOrSensitivity != null &&
          !const [
            'default',
            'normal',
            'public',
          ].contains(_draft.visibilityOrSensitivity));

  List<CalendarSourceEntity> get _selectableEventSources => [
    for (final source in widget.sources)
      if (source.provider != BusyProvider.google &&
          (_draft.eventId == null ||
              matchesEventSource(source, _draft) ||
              source.provider != BusyProvider.deviceCalendars &&
                  _originalSource?.provider != BusyProvider.deviceCalendars))
        if (matchesEventSource(source, _draft) ||
            (source.capabilities.canCreateEvents &&
                (_draft.eventId == null || !source.pendingCreate)))
          source,
  ];

  List<Widget> _eventDestinationRows() {
    final accounts = ref.watch(accountsStreamProvider).valueOrNull ?? [];
    final ids = {for (final source in _selectableEventSources) source.accountId}
        .toList();
    String label(String id) =>
        accounts
            .where((account) => account.id == id)
            .firstOrNull
            ?.selectorLabel ??
        widget.sources
            .where((s) => s.accountId == id)
            .first
            .authenticatedAccountEmail ??
        id;
    ids.sort(
      (a, b) => label(a).toLowerCase().compareTo(label(b).toLowerCase()),
    );
    final canSelect =
        _canEdit &&
        _deviceSubmission == null &&
        (_draft.eventId == null ||
            (_originalSource?.capabilities.canDeleteEvents ?? false));
    final calendars =
        _selectableEventSources
            .where((s) => s.accountId == _draft.accountId)
            .toList()
          ..sort(
            (a, b) =>
                a.summary.toLowerCase().compareTo(b.summary.toLowerCase()),
          );
    return [
      DropdownButtonFormField<String>(
        key: ValueKey('android-event-account-${_draft.accountId}'),
        isExpanded: true,
        initialValue: _draft.accountId,
        decoration: InputDecoration(labelText: context.l10n.account),
        items: [
          for (final id in ids)
            DropdownMenuItem(
              value: id,
              child: Text(label(id), overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: canSelect && ids.length > 1
            ? (id) {
                if (id == null) {
                  return;
                }
                final choices =
                    _selectableEventSources
                        .where((s) => s.accountId == id)
                        .toList()
                      ..sort(
                        (a, b) => a.summary.toLowerCase().compareTo(
                          b.summary.toLowerCase(),
                        ),
                      );
                _selectDestination(
                  choices.where((s) => s.primaryCalendar).firstOrNull ??
                      choices.first,
                );
              }
            : null,
      ),
      DropdownButtonFormField<String>(
        key: ValueKey('android-event-calendar-${_draft.sourceId}'),
        isExpanded: true,
        initialValue: _source?.id,
        decoration: InputDecoration(labelText: context.l10n.calendar),
        items: [
          for (final source in calendars)
            DropdownMenuItem(
              value: source.id,
              child: Row(
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    color: androidSourceColor(
                      source,
                      Theme.of(context).brightness,
                    ),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      source.summary,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (!source.capabilities.canCreateEvents)
                    const Icon(Icons.lock_outline, size: 16),
                ],
              ),
            ),
        ],
        onChanged: canSelect && calendars.length > 1
            ? (id) =>
                  _selectDestination(calendars.firstWhere((s) => s.id == id))
            : null,
      ),
    ];
  }

  List<Widget> _eventTimeRows({required bool start}) {
    final value = (start ? _draft.start : _draft.end)!;
    void update(DateTime next) {
      if (!mounted || !_canChangeTiming) return;
      if (start) {
        _setStart(next);
      } else {
        setState(() => _draft = _draft.copyWith(end: next));
      }
    }

    final zone = start ? _draft.startTimeZone : _draft.endTimeZone;
    return [
      AndroidEditorDateRow(
        label: start ? context.l10n.startDate : context.l10n.endDate,
        value: value,
        firstDate: DateTime(1970),
        lastDate: DateTime(2200),
        onChanged: _canChangeTiming
            ? (date) => update(
                DateTime(
                  date.year,
                  date.month,
                  date.day,
                  value.hour,
                  value.minute,
                  value.second,
                  value.millisecond,
                  value.microsecond,
                ),
              )
            : null,
      ),
      if (!_draft.allDay) ...[
        AndroidEditorTimeRow(
          label: start ? context.l10n.startTime : context.l10n.endTime,
          value: TimeOfDay.fromDateTime(value),
          onChanged: _canChangeTiming
              ? (time) => update(
                  DateTime(
                    value.year,
                    value.month,
                    value.day,
                    time.hour,
                    time.minute,
                  ),
                )
              : null,
        ),
        ListTile(
          title: Text(context.l10n.selectTimeZone),
          subtitle: Text(zone ?? ref.read(localTimeZoneProvider)),
          leading: const Icon(Icons.public),
          enabled: _canChangeTiming,
          onTap: !_canChangeTiming
              ? null
              : () async {
                  final selected = await showAndroidTimeZonePicker(
                    context,
                    zone,
                  );
                  if (selected == null || !mounted || !_canChangeTiming) {
                    return;
                  }
                  setState(() {
                    _draft = start
                        ? _draft.copyWith(startTimeZone: selected)
                        : _draft.copyWith(endTimeZone: selected);
                    if (start) {
                      _adjustRecurrenceTiming(previousTimeZone: zone);
                    }
                  });
                },
        ),
      ],
    ];
  }

  void _setEventCategories(List<String> values) => _applyPickerEdit(() {
    _draft = _draft.copyWith(categories: values);
  });

  void _addGuestEmail() {
    final email = _guestInput.text.trim();
    if (!_androidLooksLikeEmail(email)) {
      setState(() => _guestError = context.l10n.feedbackInvalidEmail);
      return;
    }
    final attendees = _currentAttendees();
    setState(() {
      if (!containsEventAttendee(attendees, email)) {
        _guests.text = [
          ...attendees
              .where((a) => !a.self && !a.organizer)
              .map((a) => a.email),
          email,
        ].join(', ');
      }
      _guestInput.clear();
      _guestError = null;
      _addingGuest = false;
      _guestSuggestions = const [];
      _suggestionSession.invalidate();
    });
  }

  List<Widget> _eventGuestRows() => [
    for (final attendee in _currentAttendees())
      ListTile(
        key: ValueKey('android-event-guest-${attendee.email}'),
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.person_outline),
        title: Text(attendee.displayName ?? attendee.email),
        subtitle: Text(
          [
            if (attendee.displayName != null) attendee.email,
            if (attendee.organizer) context.l10n.organizer,
          ].join(' · '),
        ),
        trailing:
            !_canEdit ||
                !_canManageGuests ||
                attendee.self ||
                attendee.organizer
            ? null
            : Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DropdownButton<bool>(
                    value:
                        _guestOptionalOverrides[attendee.email.toLowerCase()] ??
                        attendee.optional,
                    items: [
                      DropdownMenuItem(
                        value: false,
                        child: Text(context.l10n.attendeeRequired),
                      ),
                      DropdownMenuItem(
                        value: true,
                        child: Text(context.l10n.attendeeOptional),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(
                          () =>
                              _guestOptionalOverrides[attendee.email
                                      .toLowerCase()] =
                                  value,
                        );
                      }
                    },
                  ),
                  IconButton(
                    tooltip: context.l10n.delete,
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() {
                      _guests.text = _currentAttendees()
                          .where(
                            (a) =>
                                !a.self &&
                                !a.organizer &&
                                a.email.toLowerCase() !=
                                    attendee.email.toLowerCase(),
                          )
                          .map((a) => a.email)
                          .join(', ');
                      _guestOptionalOverrides.remove(
                        attendee.email.toLowerCase(),
                      );
                      _suggestedGuestNames.remove(attendee.email.toLowerCase());
                    }),
                  ),
                ],
              ),
      ),
    if (_canEdit && _canManageGuests)
      if (!_addingGuest)
        TextButton.icon(
          onPressed: () => setState(() {
            _addingGuest = true;
            _guestError = null;
          }),
          icon: const Icon(Icons.add),
          label: Text(context.l10n.addGuest),
        )
      else ...[
        TextField(
          controller: _guestInput,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: context.l10n.addGuestEmail,
            errorText: _guestError,
          ),
          onChanged: (value) => unawaited(_loadGuestSuggestions(value)),
          onSubmitted: (_) => _addGuestEmail(),
        ),
        Wrap(
          children: [
            TextButton(
              onPressed: _addGuestEmail,
              child: Text(context.l10n.addGuest),
            ),
            TextButton(
              onPressed: () => setState(() {
                _addingGuest = false;
                _guestInput.clear();
                _guestSuggestions = const [];
                _suggestionSession.invalidate();
              }),
              child: Text(context.l10n.cancel),
            ),
          ],
        ),
        for (final suggestion in _guestSuggestions)
          ListTile(
            key: ValueKey('android-guest-contact-${suggestion.email}'),
            title: Text(
              suggestion.displayName.isEmpty
                  ? suggestion.email
                  : suggestion.displayName,
            ),
            subtitle: Text(suggestion.email),
            onTap: () => _selectGuestSuggestion(suggestion),
          ),
      ],
  ];

  void _applyPickerEdit(VoidCallback edit) {
    if (mounted && !locked) setState(edit);
  }

  @override
  String get editorTitle =>
      _draft.eventId == null ? context.l10n.newEvent : context.l10n.editEvent;

  @override
  Widget buildEditor(BuildContext context) {
    final native = _provider.isDav && _source?.davCollectionId != null;
    final storedLinks = native && _draft.eventId != null
        ? ref.watch(
            davEventLinksForScope(
              _draft.eventId!,
              _draft.recurringMutationScope,
            ),
          )
        : null;
    final links = storedLinks?.valueOrNull;
    final canEditLinks =
        _canEdit &&
        !_isNextcloudAttendee &&
        (storedLinks == null || links != null);
    return editorScaffold(
      onSave: _canEdit && _draft.canSave ? _save : null,
      body: Form(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if ((_draft.attendees.isNotEmpty ||
                      widget.draft.attendees.isNotEmpty) &&
                  (_source?.usesImplicitScheduling == true ||
                      _originalSource?.usesImplicitScheduling == true))
                Text(
                  context.l10n.caldavSchedulingWarning,
                  key: const ValueKey('caldav-scheduling-warning'),
                ),
              AndroidEditorGroup(
                children: [
                  androidEditorTitleField(
                    context.l10n.title,
                    _title,
                    enabled: _canEdit,
                    autofocus: _draft.eventId == null,
                    onChanged: (v) =>
                        setState(() => _draft = _draft.copyWith(title: v)),
                  ),
                  TextFormField(
                    controller: _location,
                    enabled: _canEdit,
                    decoration: InputDecoration(
                      labelText: context.l10n.location,
                      prefixIcon: const Icon(Icons.place_outlined),
                    ),
                    onChanged: (v) =>
                        setState(() => _draft = _draft.copyWith(location: v)),
                  ),
                  if (native)
                    TextFormField(
                      key: const ValueKey('android-event-url-field'),
                      controller: _url,
                      readOnly: !canEditLinks || links?.url?.isDerived == true,
                      keyboardType: TextInputType.url,
                      decoration: InputDecoration(
                        labelText: context.l10n.taskUrl,
                        errorText: _draft.hasValidUrl
                            ? null
                            : context.l10n.invalidTaskUrl,
                      ),
                      onChanged: (value) =>
                          setState(() => _draft = _draft.copyWith(url: value)),
                    ),
                ],
              ),
              if (native)
                DavEventParticipantsEditor(
                  target:
                      _draft.eventId == null ||
                          widget.draft.originalDetail?.davCollectionId == null
                      ? null
                      : davEventPeopleTarget(
                          _draft.eventId!,
                          _draft.recurringMutationScope,
                        ),
                  layout: const AndroidJournalControls(),
                  controls: const AndroidJournalControls(),
                  draft: _draft.participants,
                  onChanged:
                      _canEdit &&
                          (widget.draft.originalDetail == null ||
                              detailAllowsTimingEdit(
                                widget.draft.originalDetail!,
                              ))
                      ? (participants) => _applyPickerEdit(
                          () => _draft = _draft.copyWith(
                            participants: participants,
                          ),
                        )
                      : null,
                ),
              if (native && storedLinks?.hasError == true)
                Text(context.l10n.attachmentsNotLoaded)
              else if (native && (storedLinks == null || links != null))
                DavItemAttachmentsEditor(
                  sectionKey: _attachmentsKey,
                  properties:
                      _draft.attachments
                          ?.map((value) => value.toProperty('ATTACH'))
                          .toList() ??
                      editableAttachmentProperties(links),
                  layout: const AndroidJournalControls(),
                  controls: const AndroidJournalControls(),
                  files: androidJournalFiles,
                  pendingLink: _pendingAttachmentLink,
                  onPendingLinkChanged: (pending) =>
                      _applyPickerEdit(() => _pendingAttachmentLink = pending),
                  onChanged: canEditLinks
                      ? (properties) => _applyPickerEdit(() {
                          _draft = _draft.copyWith(
                            attachments: properties
                                .map(DavRawPropertyValue.fromProperty)
                                .toList(),
                            attachmentsBaseline:
                                _draft.attachmentsBaseline ??
                                icalAttachmentInventoryFingerprint(
                                  editableAttachmentProperties(links),
                                ),
                          );
                        })
                      : null,
                ),
              AndroidEditorGroup(children: [..._eventDestinationRows()]),
              AndroidEditorGroup(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.l10n.allDay),
                    value: _draft.allDay,
                    onChanged:
                        !_canChangeTiming ||
                            _draft.eventType == 'focusTime' ||
                            _draft.eventType == 'outOfOffice'
                        ? null
                        : (value) => setState(() {
                            _draft = _draft
                                .copyWith(allDay: value)
                                .withValidEnd();
                            _adjustRecurrenceTiming();
                          }),
                  ),
                ],
              ),
              AndroidEditorGroup(
                title: context.l10n.startDateTime,
                children: [..._eventTimeRows(start: true)],
              ),
              AndroidEditorGroup(
                title: context.l10n.endDateTime,
                children: [..._eventTimeRows(start: false)],
              ),
              AndroidEditorGroup(
                children: [
                  AndroidEventDescriptionEditor(
                    key: ValueKey((
                      'android-event-description',
                      _draft.sourceId,
                      _descriptionGeneration,
                    )),
                    provider: _provider,
                    text: _draft.editableDescription,
                    contentType: _draft.descriptionContentType,
                    html: _draft.editableDescriptionHtml,
                    enabled: _canEdit && !_draft.descriptionEditUnsafe,
                    onChanged: (value) => setState(() {
                      _draft = _draft.copyWith(
                        description: value.text,
                        descriptionContentType: value.contentType,
                        descriptionHtml: value.html,
                      );
                    }),
                  ),
                ],
              ),
              if (_draft.providerRecurringEventId != null)
                AndroidEditorGroup(
                  children: [
                    if (_draft.providerRecurringEventId != null) ...[
                      const SizedBox(height: 12),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.call_split),
                        title: Text(context.l10n.chooseRecurringEventScope),
                        subtitle: _draft.recurringMutationScope == null
                            ? null
                            : Text(
                                androidScopeLabel(
                                  context,
                                  _draft.recurringMutationScope!,
                                ),
                              ),
                        onTap: _canEdit ? _selectRecurringScope : null,
                      ),
                    ],
                  ],
                ),
              if (_draft.providerRecurringEventId == null &&
                  (_provider != BusyProvider.deviceCalendars ||
                      _draft.eventId == null))
                AndroidEditorGroup(
                  children: [
                    ListTile(
                      key: const ValueKey('android-event-recurrence'),
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.repeat),
                      title: Text(context.l10n.repeat),
                      subtitle: Text(
                        _recurrenceRule.isSupported
                            ? _recurrenceRule.repeats
                                  ? recurrenceRuleSummary(
                                      context,
                                      _recurrenceRule,
                                      timeZone: _draft.startTimeZone,
                                    )
                                  : context.l10n.repeatNone
                            : context.l10n.unsupportedRecurrencePreserved,
                      ),
                      enabled: _canEdit,
                      onTap: _canEdit ? _editRecurrence : null,
                    ),
                  ],
                ),
              if (_provider != BusyProvider.deviceCalendars ||
                  _source?.supportsDeviceAlerts == true &&
                      _draft.providerRecurringEventId == null)
                AndroidEventReminderEditor(
                  provider: _provider,
                  form: _form,
                  enabled: _canEdit,
                  onMinutesChanged: (value) =>
                      _applyPickerEdit(() => _reminderMinutes = value),
                  onDavChanged: (value) =>
                      _applyPickerEdit(() => _editedNextcloudReminders = value),
                ),
              if (_canManageGuests || _currentAttendees().isNotEmpty)
                AndroidEditorGroup(
                  title: context.l10n.guests,
                  children: [..._eventGuestRows()],
                ),
              if (_canCheckGuestAvailability) ...[
                const SizedBox(height: 4),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: _showGuestAvailability,
                    icon: const Icon(Icons.event_available_outlined),
                    label: Text(context.l10n.nextcloudGuestAvailability),
                  ),
                ),
              ],
              if (_provider != BusyProvider.deviceCalendars)
                AndroidEditorGroup(
                  title: context.l10n.organizationSection,
                  expanded: _eventOrganizationPopulated,
                  key: const ValueKey('android-event-organization'),
                  children: [
                    if (_provider == BusyProvider.microsoft &&
                        _draft.isOrganizer != false)
                      AndroidEditorGroup(
                        title: context.l10n.meetingSection,
                        children: [
                          if (_draft.conference != null ||
                              (_provider == BusyProvider.microsoft &&
                                  (_source?.allowedConferenceSolutions.contains(
                                        'teamsForBusiness',
                                      ) ??
                                      false)))
                            SwitchListTile(
                              key: const ValueKey(
                                'android-event-create-conference',
                              ),
                              contentPadding: EdgeInsets.zero,
                              title: Text(context.l10n.addTeamsMeeting),
                              subtitle: _draft.conference == null
                                  ? null
                                  : Text(context.l10n.onlineMeetingAdded),
                              value:
                                  _draft.conference != null ||
                                  _draft.createConference,
                              onChanged: _canEdit && _draft.conference == null
                                  ? (value) => setState(
                                      () => _draft = _draft.copyWith(
                                        createConference: value,
                                      ),
                                    )
                                  : null,
                            ),
                          if (_provider == BusyProvider.microsoft)
                            SwitchListTile(
                              title: Text(context.l10n.requestResponses),
                              value: _draft.responseRequested ?? true,
                              onChanged: !_canEdit || !_canManageGuests
                                  ? null
                                  : (value) => setState(
                                      () => _draft = _draft.copyWith(
                                        responseRequested: value,
                                      ),
                                    ),
                            ),
                          SwitchListTile(
                            title: Text(context.l10n.hideGuestList),
                            value: _draft.hideAttendees ?? false,
                            onChanged: !_canEdit || !_canManageGuests
                                ? null
                                : (value) => setState(
                                    () => _draft = _draft.copyWith(
                                      hideAttendees: value,
                                    ),
                                  ),
                          ),
                          if (_provider == BusyProvider.microsoft)
                            SwitchListTile(
                              title: Text(context.l10n.allowNewTimeProposals),
                              value: _draft.allowNewTimeProposals ?? true,
                              onChanged: !_canEdit || !_canManageGuests
                                  ? null
                                  : (value) => setState(
                                      () => _draft = _draft.copyWith(
                                        allowNewTimeProposals: value,
                                      ),
                                    ),
                            ),
                        ],
                      ),
                    if (_provider == BusyProvider.microsoft || _provider.isDav)
                      AndroidCategoryEditor(
                        values: _draft.categories,
                        onChanged: _canEdit ? _setEventCategories : null,
                      ),
                    if (_provider == BusyProvider.microsoft && _source != null)
                      AndroidMicrosoftCategories(
                        accountId: _source!.accountId,
                        values: _draft.categories,
                        onChanged: _canEdit ? _setEventCategories : null,
                      ),
                    if (_provider == BusyProvider.microsoft)
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _draft.importance ?? 'normal',
                        decoration: InputDecoration(
                          labelText: context.l10n.importance,
                        ),
                        items: [
                          for (final value in ['low', 'normal', 'high'])
                            DropdownMenuItem(
                              value: value,
                              child: Text(
                                value == 'low'
                                    ? context.l10n.importanceLow
                                    : value == 'high'
                                    ? context.l10n.importanceHigh
                                    : context.l10n.importanceNormal,
                              ),
                            ),
                        ],
                        onChanged: !_canEdit
                            ? null
                            : (value) => setState(
                                () =>
                                    _draft = _draft.copyWith(importance: value),
                              ),
                      ),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      key: ValueKey('android-event-show-as-${_provider.name}'),
                      initialValue:
                          _eventShowAsValues(_provider).contains(_draft.showAs)
                          ? _draft.showAs
                          : _eventShowAsValues(_provider).first,
                      decoration: InputDecoration(
                        labelText: context.l10n.availabilityShowAs,
                      ),
                      items: [
                        for (final value in _eventShowAsValues(_provider))
                          DropdownMenuItem(
                            value: value,
                            child: Text(
                              _eventAvailabilityLabel(context, value),
                            ),
                          ),
                      ],
                      onChanged: !_canEdit
                          ? null
                          : (value) => setState(
                              () => _draft = _draft.copyWith(showAs: value),
                            ),
                    ),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      key: ValueKey(
                        'android-event-visibility-${_provider.name}',
                      ),
                      initialValue:
                          _eventVisibilityValues(_provider)
                              .contains(_draft.visibilityOrSensitivity)
                          ? _draft.visibilityOrSensitivity
                          : _eventVisibilityValues(_provider).first,
                      decoration: InputDecoration(
                        labelText: context.l10n.visibility,
                      ),
                      items: [
                        for (final value in _eventVisibilityValues(_provider))
                          DropdownMenuItem(
                            value: value,
                            child: Text(_eventVisibilityLabel(context, value)),
                          ),
                      ],
                      onChanged:
                          !_canEdit || _draft.eventType == 'workingLocation'
                          ? null
                          : (value) => setState(
                              () => _draft = _draft.copyWith(
                                visibilityOrSensitivity: value,
                              ),
                            ),
                    ),
                  ],
                ),
              AndroidEditorGroup(
                children: [
                  if (_canDelete) ...[
                    const SizedBox(height: 24),
                    OutlinedButton.icon(
                      onPressed: saving ? null : _delete,
                      icon: const Icon(Icons.delete_outline),
                      label: Text(
                        _isNextcloudAttendee
                            ? context.l10n.nextcloudDeclineAndRemove
                            : context.l10n.deleteEvent,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  void _startSaving() {
    setState(() => saving = true);
    FocusScope.of(context).unfocus();
    _suggestionSession.invalidate();
  }

  Future<void> _save() async {
    if (!_canEdit ||
        !_draft.hasValidUrl ||
        _attachmentsKey.currentState?.finishLink() == false) {
      return;
    }
    final submitted = _form.submission(widget.draft, _provider);
    if (submitted == null) return;
    var draft = submitted;
    _startSaving();
    try {
      if (draft.providerRecurringEventId != null &&
          draft.recurringMutationScope == null) {
        final scope = await _selectRecurringScope(duringSave: true);
        if (scope == null) {
          return;
        }
        draft = draft.copyWith(
          recurringMutationScope: scope,
          url: _draft.url,
          urlBaseline: _draft.urlBaseline,
          attachments: _draft.attachments,
          attachmentsBaseline: _draft.attachmentsBaseline,
          participants: _draft.participants,
          clearParticipantEdits: _draft.participants == null,
          clearAttachmentEdits: _draft.attachments == null,
        );
      }
      if (!mounted) return;
      if (_provider == BusyProvider.deviceCalendars) {
        if (draft.eventId == null) {
          await _saveNewDeviceEvent(draft);
          return;
        }
        await ref
            .read(deviceCalendarsProvider)
            .write(
              draft,
              minutes: _reminderMinutes,
              localZone: ref.read(localTimeZoneProvider),
              creationId: _creationId,
            );
        if (mounted) await finishMutation<void>();
        return;
      }
      if (!mounted) {
        return;
      }
      final strategy = _moveStrategy(draft);
      if (strategy == CalendarEventMoveStrategy.copyThenDelete) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(context.l10n.copyEventAndDeleteOriginal),
            content: Text(
              context.l10n.copyEventMoveWarning(
                '${_originalSource?.authenticatedAccountEmail ?? widget.draft.accountId} · ${_originalSource?.summary}',
                '${_source?.authenticatedAccountEmail ?? draft.accountId} · ${_source?.summary}',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(context.l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(context.l10n.copyAndDelete),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) {
          return;
        }
      }
      if (!mounted) {
        return;
      }
      var guestPolicy = CalendarGuestUpdatePolicy.send;
      final externalGuests = [
        ...draft.attendees,
        ...widget.draft.attendees,
      ].any((a) => !a.self && !a.organizer);
      if ((_source?.usesImplicitScheduling == true &&
              draft.attendees.isNotEmpty) ||
          (draft.isOrganizer == true && externalGuests)) {
        final decision = await showAndroidGuestDeliveryDialog(
          context,
          provider: _deliveryProvider,
        );
        if (decision == null || !mounted) {
          return;
        }
        guestPolicy = decision;
      }
      final approved = await approveEventSeriesTiming(
        repository: () => ref.read(calendarRepositoryProvider),
        draft: draft,
        isActive: () => mounted,
        confirm: (change, following) async =>
            (await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: Text(context.l10n.repeat),
                content: Text(
                  seriesTimingConfirmationMessage(
                    dialogContext,
                    change,
                    following: following,
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: Text(context.l10n.cancel),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: Text(context.l10n.save),
                  ),
                ],
              ),
            )) ==
            true,
      );
      if (approved == null || !mounted) return;
      draft = approved;
      if ((_reminderMinutes ?? -2) >= 0 ||
          (_editedNextcloudReminders?.isNotEmpty ?? false)) {
        final notifications = ref.read(androidNotificationServiceProvider);
        final granted = await notifications.requestNotificationPermission();
        final readiness = notifications.readiness.value;
        if ((!granted || !readiness.remindersReady) && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                !granted ||
                        readiness.notificationsAllowed == false ||
                        readiness.remindersAllowed == false
                    ? context.l10n.notificationsBlocked
                    : context.l10n.notificationsUnknown,
              ),
              action: SnackBarAction(
                label: context.l10n.settingsSystem,
                onPressed: () =>
                    BusyMaxAndroidPlatform.instance.openNotificationSettings(),
              ),
            ),
          );
        }
      }
      final settings = ref.read(appSettingsControllerProvider.notifier);
      final outcome = await saveEventDraft(
        repository: ref.read(calendarRepositoryProvider),
        draft: draft,
        creationId: _creationId,
        guestPolicy: guestPolicy,
        rememberDestination: () => settings.rememberCalendar(
          CreationDestination(accountId: draft.accountId, id: draft.sourceId),
        ),
        requestSync: () {
          for (final id in {draft.accountId, widget.draft.accountId}) {
            ref
                .read(
                  pendingCalendarMutationSyncRequesterForAccountProvider(id),
                )
                .request();
          }
        },
        clearRecovery: recovery.commit,
      );
      if (mounted) {
        if (outcome == EventSaveOutcome.followUpPending) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(context.l10n.pendingLocally)));
        }
        finishEditor();
      }
    } on Object catch (error) {
      if (mounted) {
        final l10n = context.l10n;
        final message = switch (error) {
          PlatformException(code: 'calendar/creation-uncertain') =>
            l10n.deviceCalendarCreationUncertain,
          _
              when _provider == BusyProvider.nextcloud ||
                  _provider == BusyProvider.caldav =>
            localizedNextcloudCollectionError(l10n, error),
          _ => '$error',
        };
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  Future<void> _saveNewDeviceEvent(EventEditorDraft draft) async {
    final id = _creationId!;
    final receipts = CreationReceiptStore(ref.read(databaseProvider));
    final service = ref.read(deviceCalendarsProvider);
    final localZone = ref.read(localTimeZoneProvider);
    final attempted = await receipts.hasExternalEventAttempt(id);
    if (!mounted) return;

    final current = androidEventDraftValues(_form, widget.draft);
    if (!attempted) {
      _deviceSubmission =
          jsonDecode(jsonEncode(current)) as Map<String, Object?>;
    } else {
      // Older drafts have a receipt but no record of the original payload.
      _deviceSubmission ??= {'legacy': true};
    }
    try {
      await recovery.checkpoint();
    } on Object {
      if (!attempted) _deviceSubmission = null;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.oauthSecureStorageUnavailable)),
        );
      }
      return;
    }
    if (!mounted) return;
    final ({DateTime start, DateTime end})? outsideWindow;
    try {
      outsideWindow = await service.write(
        draft,
        minutes: _reminderMinutes,
        localZone: localZone,
        creationId: id,
        recoveryOnly: attempted,
      );
    } on ExternalEventCreationRejected {
      _deviceSubmission = null;
      rethrow;
    }
    if (!mounted) return;
    final original = _deviceSubmission;
    if (original != null && !matchesDeviceSubmission(original, current)) {
      // The provider confirmed only the original insert. Preserve later
      // edits for review without writing over changes in another client.
      recovery.showSavedPreview(draftSnapshot());
      return;
    }
    if (outsideWindow != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.deviceCalendarSavedOutsideWindow(
              outsideWindow.start,
              outsideWindow.end,
            ),
          ),
        ),
      );
    }
    await finishMutation<void>();
  }

  bool get _canCheckGuestAvailability {
    final source = _source;
    if (source == null || !_draft.hasValidInterval) {
      return false;
    }
    final hasGuests = mergeAndroidEventAttendees(
      _draft.attendees,
      _guests.text,
    ).attendees.any((attendee) => !attendee.self && !attendee.organizer);
    if (!hasGuests) {
      return false;
    }
    if (source.provider == BusyProvider.microsoft) {
      final account = ref
          .watch(accountsStreamProvider)
          .valueOrNull
          ?.where((candidate) => candidate.id == source.accountId)
          .firstOrNull;
      return microsoftAvailabilityAccountType(account?.tenantId) ==
          MicrosoftAvailabilityAccountType.workSchool;
    }
    return source.provider == BusyProvider.nextcloud &&
        source.davCollectionId != null &&
        source.davEffectivePermissions['canQueryFreeBusy'] == true;
  }

  Future<void> _showGuestAvailability() async {
    final source = _source;
    if (source == null || !_canCheckGuestAvailability) {
      return;
    }
    final attendees = mergeAndroidEventAttendees(
      _draft.attendees,
      _guests.text,
    ).attendees;
    await showAndroidGuestAvailabilityDialog(
      context,
      accountId: source.accountId,
      provider: source.provider,
      collectionId: source.davCollectionId,
      calendarTimeZone: source.timeZone,
      draft: _draft.copyWith(attendees: attendees),
    );
  }

  Future<void> _delete() async {
    var draft = widget.draft.copyWith(
      recurringMutationScope: _draft.recurringMutationScope,
    );
    if (draft.providerRecurringEventId != null &&
        draft.recurringMutationScope == null) {
      final detail = draft.originalDetail;
      final scope = await showAndroidRecurringScope(
        context,
        supportsSingle:
            _provider != BusyProvider.deviceCalendars ||
            deviceEventAllowsMutation(
              detail?.raw,
              delete: true,
              singleOccurrence: true,
            ),
        supportsFollowing:
            _provider != BusyProvider.deviceCalendars &&
            draft.isOrganizer != false &&
            (detail == null
                ? supportsThisAndFollowingEventMutation(
                    _originalSource?.provider ?? _provider,
                  )
                : eventSupportsThisAndFollowing(detail)),
      );
      if (scope == null) {
        return;
      }
      draft = draft.copyWith(recurringMutationScope: scope);
    }
    if (!mounted) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          (_originalSource?.provider ?? _provider) == BusyProvider.nextcloud &&
                  draft.isOrganizer == false
              ? context.l10n.nextcloudDeclineAndRemove
              : context.l10n.deleteEvent,
        ),
        content: Text(
          (_originalSource?.provider ?? _provider) == BusyProvider.nextcloud &&
                  draft.isOrganizer == false
              ? context.l10n.nextcloudDeclineRemovalWarning
              : _originalSource?.usesImplicitScheduling == true &&
                    draft.attendees.isNotEmpty
              ? '${draft.title}\n\n${context.l10n.caldavSchedulingWarning}'
              : draft.title,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              _isNextcloudAttendee
                  ? context.l10n.nextcloudDeclineAndRemove
                  : context.l10n.delete,
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || _draft.eventId == null || !mounted) {
      return;
    }
    var guestPolicy = CalendarGuestUpdatePolicy.send;
    if ((_originalSource?.usesImplicitScheduling == true &&
            draft.attendees.isNotEmpty) ||
        (_provider != BusyProvider.deviceCalendars &&
            draft.isOrganizer == true &&
            draft.attendees.any((a) => !a.self && !a.organizer))) {
      final decision = await showAndroidGuestDeliveryDialog(
        context,
        provider: _originalSource?.provider ?? _provider,
        deleting: true,
      );
      if (decision == null || !mounted) {
        return;
      }
      guestPolicy = decision;
    }
    _startSaving();
    try {
      if (_provider == BusyProvider.deviceCalendars) {
        await ref
            .read(deviceCalendarsProvider)
            .write(
              draft,
              delete: true,
              localZone: ref.read(localTimeZoneProvider),
            );
        if (mounted) await finishMutation<void>();
        return;
      }
      await ref
          .read(calendarRepositoryProvider)
          .deleteLocalEvent(
            _draft.eventId!,
            recurringScope: draft.recurringMutationScope,
            guestUpdatePolicy: guestPolicy,
          );
      ref
          .read(
            pendingCalendarMutationSyncRequesterForAccountProvider(
              draft.accountId,
            ),
          )
          .request();
      await finishMutation<void>();
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              (_originalSource?.provider ?? _provider) == BusyProvider.nextcloud
                  ? localizedNextcloudCollectionError(context.l10n, error)
                  : '$error',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  bool _scopeAvailable(RecurringEventMutationScope scope) {
    if (_provider == BusyProvider.deviceCalendars) {
      return switch (scope) {
        RecurringEventMutationScope.singleOccurrence =>
          deviceEventAllowsMutation(
            _draft.originalDetail?.raw,
            singleOccurrence: true,
          ),
        RecurringEventMutationScope.entireSeries => true,
        RecurringEventMutationScope.thisAndFuture => false,
      };
    }
    if (scope == RecurringEventMutationScope.singleOccurrence) {
      return true;
    }
    if (!_moving) {
      return scope != RecurringEventMutationScope.thisAndFuture ||
          (_provider != BusyProvider.nextcloud ||
                  _draft.isOrganizer != false) &&
              (_draft.originalDetail == null
                  ? supportsThisAndFollowingEventMutation(_provider)
                  : eventSupportsThisAndFollowing(_draft.originalDetail!));
    }
    if (scope == RecurringEventMutationScope.thisAndFuture) {
      return false;
    }
    return _moveStrategy(_draft.copyWith(recurringMutationScope: scope)) !=
            CalendarEventMoveStrategy.copyThenDelete ||
        (_recurrenceRule.isSupported && _recurrenceRule.repeats);
  }

  Future<RecurringEventMutationScope?> _selectRecurringScope({
    bool duringSave = false,
  }) async {
    if (_attachmentsKey.currentState?.finishLink() == false) return null;
    final scope = await showModalBottomSheet<RecurringEventMutationScope>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(title: Text(context.l10n.chooseRecurringEventScope)),
              for (final value in RecurringEventMutationScope.values)
                if (_provider != BusyProvider.deviceCalendars ||
                    _scopeAvailable(value))
                  ListTile(
                    leading: Icon(
                      _draft.recurringMutationScope == value
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                    ),
                    title: Text(androidScopeLabel(context, value)),
                    enabled: _scopeAvailable(value),
                    subtitle: _scopeAvailable(value)
                        ? null
                        : Text(
                            value == RecurringEventMutationScope.thisAndFuture
                                ? context.l10n.thisAndFutureMoveUnavailable
                                : context.l10n.entireSeriesMoveUnavailable,
                          ),
                    onTap: !_scopeAvailable(value)
                        ? null
                        : () => Navigator.pop(context, value),
                  ),
            ],
          ),
        ),
      ),
    );
    if (scope != null && mounted && (duringSave || !locked)) {
      final before = _draft;
      try {
        final updated = await changeEventLinkScope(
          before,
          scope,
          (value) =>
              ref.read(davEventLinksForScope(before.eventId!, value).future),
          readPeople: (value) => ref.read(
            davEventPeopleProvider(davEventPeopleTarget(before.eventId!, value))
                .future,
          ),
        );
        if (!mounted || (!duringSave && locked) || !identical(before, _draft)) {
          return null;
        }
        setState(() {
          _draft = updated;
          if (_url.text != updated.url) _url.text = updated.url;
        });
      } on Object {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.attachmentsNotLoaded)),
          );
        }
        return null;
      }
    }
    return scope;
  }

  @override
  Future<AndroidDraftCandidate?> loadDraft(AndroidDraftReader read) async {
    final key = recoveryKey;
    final raw = await read(key);
    if (!mounted || raw == null) return null;
    final receipts = CreationReceiptStore(ref.read(databaseProvider));
    return decodeAndroidDraft(() async {
      final result = await readAndroidEventRecovery(
        raw: raw,
        key: key,
        original: widget.draft,
        initial: _form,
        sources: widget.sources,
        hasCommitted: (id) => receipts.hasCommitted(CreationKind.event, id),
        now: DateTime.now(),
      );
      final record = (key: key, raw: raw);
      return switch (result) {
        null => ObsoleteDraft(record),
        RetainedEventDraft(:final values) => DraftPreview(record, values),
        RestorableEventDraft(:final form, :final deviceSubmission) =>
          DraftToRestore(record, () {
            _deviceSubmission = deviceSubmission;
            _restoreForm(form);
          }),
      };
    });
  }

  void _restoreForm(AndroidEventForm form) {
    _draft = form.draft;
    _creationId = form.creationId;
    _title.text = _draft.title;
    _location.text = _draft.location ?? '';
    _url.text = _draft.url;
    _pendingAttachmentLink = form.pendingLink;
    _guests.text = form.guests;
    _guestOptionalOverrides
      ..clear()
      ..addAll(form.guestOptionalOverrides);
    _suggestedGuestNames
      ..clear()
      ..addAll(form.guestDisplayNames);
    _reminderMinutes = form.reminderMinutes;
    _editedNextcloudReminders = form.davReminders;
    _recurrenceRule = form.recurrence;
    _recurrenceChanged = form.recurrenceChanged;
    _descriptionGeneration++;
  }

  @override
  Map<String, Object?> draftSnapshot() => {
    ...androidEventDraftValues(_form, widget.draft),
    if (_deviceSubmission case final submitted?) 'deviceSubmission': submitted,
  };
}

bool _androidLooksLikeEmail(String value) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value);

List<String> _eventShowAsValues(BusyProvider provider) =>
    provider == BusyProvider.microsoft
    ? const ['free', 'tentative', 'busy', 'oof', 'workingElsewhere']
    : const ['opaque', 'transparent'];

String _eventAvailabilityLabel(BuildContext context, String value) =>
    switch (value) {
      'opaque' || 'busy' => context.l10n.busy,
      'transparent' || 'free' => context.l10n.availabilityFree,
      'tentative' => context.l10n.availabilityTentative,
      'oof' => context.l10n.availabilityOutOfOffice,
      'workingElsewhere' => context.l10n.availabilityWorkingElsewhere,
      _ => value,
    };

List<String> _eventVisibilityValues(BusyProvider provider) =>
    provider == BusyProvider.microsoft
    ? const ['normal', 'personal', 'private', 'confidential']
    : const ['default', 'public', 'private', 'confidential'];

String _eventVisibilityLabel(BuildContext context, String value) =>
    switch (value) {
      'default' => context.l10n.visibilityDefault,
      'public' => context.l10n.visibilityPublic,
      'private' => context.l10n.visibilityPrivate,
      'confidential' => context.l10n.visibilityConfidential,
      'normal' => context.l10n.sensitivityNormal,
      'personal' => context.l10n.sensitivityPersonal,
      _ => value,
    };

Future<void> showAndroidEventEditor(
  BuildContext context,
  WidgetRef ref, {
  required String eventId,
}) async {
  final detail = await ref
      .read(calendarRepositoryProvider)
      .loadEventDetail(eventId);
  if (!context.mounted || detail == null) {
    return;
  }
  final sources = await ref.read(calendarSourcesStreamProvider.future);
  if (!context.mounted) {
    return;
  }
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => AndroidEventEditor(
        sources: sources,
        draft: EventEditorDraft.fromEventDetail(detail),
      ),
    ),
  );
}
