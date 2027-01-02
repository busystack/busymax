// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: text_direction_code_point_in_literal, text_direction_code_point_in_comment
// Flutter 3.50 still generates delegates for the SDK Material and Cupertino types.
// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get deviceCalendars => 'Device calendars';

  @override
  String get deviceCalendarWrite => 'Allow calendar edits';

  @override
  String get deviceCalendarGuide =>
      'Select calendars to cache. Avoid duplicates with connected accounts. Android handles server sync and reminders.';

  @override
  String get deviceCalendarUnavailable =>
      'Check calendar permissions and provider availability in Settings.';

  @override
  String deviceCalendarSavedOutsideWindow(
    DateTime firstDate,
    DateTime endDate,
  ) {
    final intl.DateFormat firstDateDateFormat = intl.DateFormat.yMMMd(
      localeName,
    );
    final String firstDateString = firstDateDateFormat.format(firstDate);
    final intl.DateFormat endDateDateFormat = intl.DateFormat.yMMMd(localeName);
    final String endDateString = endDateDateFormat.format(endDate);

    return 'Saved to your system calendar. BusyMax shows events on or after $firstDateString and before $endDateString (UTC).';
  }

  @override
  String get deviceCalendarCreationUncertain =>
      'BusyMax could not confirm the previous save. Check your system calendar before creating a new event.';

  @override
  String get googleRetired =>
      'Direct Google sync has ended. Export cached events, tasks and pending changes before removal. The JSON contains private data. Device calendars does not transfer pending changes or tasks.';

  @override
  String get registrationPersonalGuide =>
      'Only the Google account that created the Personal project can authorize it. You cannot change it to Internal or External.';

  @override
  String get davCollectionRemovalPartial =>
      'Some items could not be deleted. The collection remains. Refresh before trying again.';

  @override
  String get caldavConflictDuplicationSchedulingWarning =>
      'This item contains attendees. Duplicating it may cause the CalDAV server to send invitations or updates. Allow duplication?';

  @override
  String get caldavTaskDuplicationSchedulingWarning =>
      'This task or its subtasks contain attendees. Duplicating them may cause the CalDAV server to send invitations or task updates. Allow duplication?';

  @override
  String get caldavSchedulingWarning =>
      'This event has attendees. Saving or deleting it may cause your CalDAV server to notify participants when the change synchronizes.';

  @override
  String get caldavNativeImport =>
      'Import complete event and task resources. For items with attendees, the CalDAV server may send invitations or meeting updates. Existing UIDs are skipped unless you choose new copies. Unsupported resources are reported individually.';

  @override
  String get davInsufficientStorage =>
      'The server has insufficient storage to create this collection.';

  @override
  String get davCollectionPropertyRejected =>
      'The server rejected a requested collection property.';

  @override
  String get davCollectionDiscoveryRequired =>
      'Refresh this account to update its server capabilities and permissions.';

  @override
  String get caldavImportSchedulingWarning =>
      'This file contains attendees. I allow this import, which may cause the CalDAV server to send invitations or meeting updates.';

  @override
  String nextcloudCanonicalServerReview(String entered, String canonical) {
    return 'Nextcloud returned $canonical for the server $entered. Allow BusyMax to send the new app password to this address?';
  }

  @override
  String get contactsAccountsUnavailable => 'Could not load contact accounts';

  @override
  String get launchAtLoginManagedExternally =>
      'BusyMax was launched by your desktop\'s startup settings. Remove its entry there, then quit and reopen BusyMax to use this switch.';

  @override
  String get timeFormat => 'Time format';

  @override
  String get firstDayOfWeek => 'First day of the week';

  @override
  String get systemDefault => 'System Default';

  @override
  String systemDefaultResolved(String weekday) {
    return 'System Default ($weekday)';
  }

  @override
  String get timeFormatTwelveHour => '12-hour';

  @override
  String get timeFormatTwentyFourHour => '24-hour';

  @override
  String get timeEndOfDay => 'end of day';

  @override
  String get timePeriod => 'Day period';

  @override
  String get launchAtLoginReadFailed =>
      'Could not determine the launch-at-login state.';

  @override
  String get launchAtLoginUnavailable =>
      'Launch at login is unavailable on this system.';

  @override
  String get windowsStartupEnabledByPolicy =>
      'Startup is enabled by your administrator and cannot be changed here.';

  @override
  String get settingsSaveFailed =>
      'Could not save settings. Your changes may be lost when BusyMax restarts.';

  @override
  String get nextcloudExportCollection => 'Export collection resources';

  @override
  String nextcloudImportItems(int count) {
    return '$count event/task resources found';
  }

  @override
  String get nextcloudSchedulingInbox => 'Scheduling inbox';

  @override
  String get nextcloudInboxExplanation =>
      'Nextcloud processes these messages into your calendars. Acknowledging a message removes only the inbox message, not the event.';

  @override
  String get nextcloudInboxEmpty => 'No scheduling messages.';

  @override
  String get nextcloudAcknowledge => 'Acknowledge message';

  @override
  String get nextcloudAcknowledgeConfirm =>
      'Remove this scheduling message from the inbox? The calendar event will be kept.';

  @override
  String get nextcloudGuestAvailability => 'Check guest availability';

  @override
  String nextcloudTrashRetention(int days) {
    return 'Server trash retention: $days days';
  }

  @override
  String get nextcloudCancelMeeting => 'Cancel meeting';

  @override
  String get nextcloudDeclineAndRemove => 'Decline and remove invitation';

  @override
  String get nextcloudDeclineRemovalWarning =>
      'Removing this invitation sends a decline when synchronized. It does not cancel the organizer’s meeting.';

  @override
  String get nextcloudAvailabilityUnknown => 'Availability unknown';

  @override
  String get nextcloudAvailabilityFree =>
      'No busy periods reported for this interval';

  @override
  String get nextcloudAvailabilityBusy => 'Busy periods';

  @override
  String get nextcloudSchedulingPending =>
      'Nextcloud will send meeting updates when this change synchronizes. Saving locally does not confirm delivery.';

  @override
  String get nextcloudAttendeeRestrictions =>
      'Only the organizer or an authorized delegate can change meeting details. You can respond to this invitation from its details.';

  @override
  String get nextcloudMeetingMoveUnsupported =>
      'This meeting cannot be moved by copying and deleting it. Use a calendar under the same scheduling identity.';

  @override
  String get nextcloudSchedulingStatus => 'Server scheduling status';

  @override
  String get nextcloudImportFollowUp =>
      'The imported resources were saved locally. Reminder refresh is pending; do not import them again.';

  @override
  String get nextcloudNativeImport =>
      'Import complete event and task resources without sending invitations. Existing UIDs are skipped unless you choose new copies. Unsupported resources are reported individually.';

  @override
  String get nextcloudImportMethod =>
      'This file contains scheduling messages. Import stores their content and removes METHOD; it does not process an invitation or reply.';

  @override
  String get nextcloudImportCopies =>
      'Import as new copies with new identities';

  @override
  String get nextcloudCollectionSettings => 'Collection settings';

  @override
  String get nextcloudSharing => 'Sharing';

  @override
  String get nextcloudOwned => 'Owned';

  @override
  String get nextcloudShared => 'Shared';

  @override
  String get nextcloudDelegated => 'Delegated';

  @override
  String get nextcloudSubscription => 'Subscription';

  @override
  String get nextcloudDeleted => 'Deleted';

  @override
  String get nextcloudMetadataEditable =>
      'Calendar contents are read-only; collection properties can be changed.';

  @override
  String get nextcloudServerOrder =>
      'Server order (separate from sidebar order)';

  @override
  String get nextcloudCalendarEnabled => 'Enabled on the server';

  @override
  String get nextcloudAvailability => 'Include this collection in availability';

  @override
  String get nextcloudCalendarTimezone =>
      'Calendar timezone (VTIMEZONE document)';

  @override
  String get nextcloudRefreshPending =>
      'The change was saved on Nextcloud. Refresh is pending; do not repeat the change.';

  @override
  String get davRefreshPending =>
      'The change was saved on the CalDAV server. Refresh is pending; do not repeat the change.';

  @override
  String get davCollectionCreationPending =>
      'Collection creation is pending. Synchronize this account before trying again; do not repeat the operation.';

  @override
  String get davCollectionCreationDenied =>
      'The server did not allow collection creation.';

  @override
  String get nextcloudOutcomeUnknown =>
      'The server outcome could not be confirmed. Refresh before trying again.';

  @override
  String get nextcloudRemoveShared => 'Remove shared calendar/list';

  @override
  String get nextcloudRemoveMixed =>
      'This collection contains events and tasks. Deleting it removes both its events and tasks.';

  @override
  String get nextcloudReadAccess => 'Read-only';

  @override
  String get nextcloudWriteAccess => 'Read and write';

  @override
  String get nextcloudRecipientSearch => 'Find people or groups';

  @override
  String get nextcloudNoRecipients => 'No matching people or groups.';

  @override
  String get nextcloudRevokeShare => 'Revoke access';

  @override
  String get nextcloudPublish => 'Publish link';

  @override
  String get nextcloudUnpublish => 'Stop publishing';

  @override
  String get nextcloudPublishWarning =>
      'Anyone with the published link may be able to read this calendar. Publish it?';

  @override
  String get nextcloudTrash => 'Deleted calendars and tasks';

  @override
  String get nextcloudTrashEmpty => 'No deleted calendar items.';

  @override
  String get nextcloudRestore => 'Restore';

  @override
  String get nextcloudPermanentDelete => 'Permanently delete';

  @override
  String get nextcloudPermanentDeleteWarning =>
      'Permanently delete this item? It cannot be restored from Nextcloud\'s calendar trash.';

  @override
  String get nextcloudDiscoveryRequired =>
      'Refresh this account to update its Nextcloud capabilities and permissions.';

  @override
  String get nextcloudConflict =>
      'The item or its permissions changed. Refresh and review it before trying again.';

  @override
  String get nextcloudItemUnavailable =>
      'This item is no longer available. Refresh to check its current state.';

  @override
  String get nextcloudFederationInvitations => 'Shared calendar invitations';

  @override
  String get nextcloudFederationEmpty =>
      'No pending shared calendar invitations.';

  @override
  String get nextcloudFederationGrant =>
      'Share created on this server. Remote acceptance and synchronization are not confirmed.';

  @override
  String get nextcloudTrashDisabled =>
      'Calendar trash retention is disabled on this server.';

  @override
  String get nextcloudOperationDenied =>
      'Nextcloud did not allow this operation.';

  @override
  String get nextcloudUnsupported =>
      'The server does not support this operation.';

  @override
  String get nextcloudPendingChanges =>
      'Save or discard collection changes before closing.';

  @override
  String get nextcloudServerUnavailable =>
      'Nextcloud could not be reached. Cached items and pending work are unchanged.';

  @override
  String get mapsShow => 'Show on map';

  @override
  String get openLink => 'Open link';

  @override
  String get externalLocationOpenFailed =>
      'The location could not be opened in an external application.';

  @override
  String scheduleProposedRange(String start, String end) {
    return '$start – $end';
  }

  @override
  String get scheduleRescheduleFailed =>
      'The event could not be rescheduled. Its stored time has not been changed.';

  @override
  String get scheduleRescheduleStale =>
      'This event changed while you were dragging. Please try again.';

  @override
  String get scheduleRescheduleNotificationsFailed =>
      'The new time was saved, but reminders could not be refreshed.';

  @override
  String get moveUp => 'Move up';

  @override
  String get moveDown => 'Move down';

  @override
  String get windowsSupport => 'Support';

  @override
  String get windowsThirdPartyLicenses => 'Third-party licenses';

  @override
  String get windowsSearch => 'Search';

  @override
  String get windowsStartupDisabledByUser =>
      'Disabled by the user in Windows Settings.';

  @override
  String get windowsStartupDisabledByPolicy => 'Disabled by Windows policy.';

  @override
  String get windowsStartupUnavailable =>
      'Available after BusyMax is installed from an MSIX package.';

  @override
  String get windowsReminderExitNotice =>
      'Reminders stop when BusyMax is fully quit. Keep it running in the background to receive them.';

  @override
  String get windowsProductVersionLabel => 'Product version';

  @override
  String get windowsPackageVersionLabel => 'Windows package version';

  @override
  String get windowsUnpackaged => 'Unpackaged';

  @override
  String get windowsAgendaLoadMore => 'Load more agenda items';

  @override
  String repeatWeeklyDaySummary(String dayKey, String day) {
    String _temp0 = intl.Intl.selectLogic(dayKey, {
      'MO': 'Monday',
      'TU': 'Tuesday',
      'WE': 'Wednesday',
      'TH': 'Thursday',
      'FR': 'Friday',
      'SA': 'Saturday',
      'SU': 'Sunday',
      'other': '$day',
    });
    return '$_temp0';
  }

  @override
  String repeatOnTwoMonthDaysSummary(String first, String second) {
    return 'on days $first and $second';
  }

  @override
  String repeatYearlyOnTwoMonthDaysSummary(
    String frequency,
    String month,
    String firstDay,
    String secondDay,
  ) {
    return '$frequency on days $firstDay and $secondDay of $month';
  }

  @override
  String repeatYearlyInTwoMonthsOnMonthDaySummary(
    String frequency,
    String firstMonth,
    String secondMonth,
    String day,
  ) {
    return '$frequency on day $day of $firstMonth and $secondMonth';
  }

  @override
  String repeatYearlyInTwoMonthsOnTwoMonthDaysSummary(
    String frequency,
    String firstMonth,
    String secondMonth,
    String firstDay,
    String secondDay,
  ) {
    return '$frequency on days $firstDay and $secondDay of $firstMonth and $secondMonth';
  }

  @override
  String repeatYearlyInTwoMonthsOnMonthDaysSummary(
    String frequency,
    String firstMonth,
    String secondMonth,
    String days,
  ) {
    return '$frequency on days $days of $firstMonth and $secondMonth';
  }

  @override
  String get appTitle => 'BusyMax';

  @override
  String get connectGoogleAccount =>
      'Connect Google, Microsoft, Apple iCloud Calendar, or Nextcloud accounts.';

  @override
  String get googleTasksProvider => 'Google Tasks';

  @override
  String get microsoftTodoProvider => 'Microsoft To Do';

  @override
  String get providerNotConfigured => 'This provider is not configured.';

  @override
  String get waitingForGoogleSignIn => 'Waiting for Google sign-in...';

  @override
  String get waitingForMicrosoftSignIn => 'Waiting for Microsoft sign-in...';

  @override
  String get microsoftSignInNotConfigured =>
      'Microsoft sign-in is not configured. Set MICROSOFT_OAUTH_CLIENT_ID.';

  @override
  String get cancel => 'Cancel';

  @override
  String get close => 'Close';

  @override
  String get windowMinimize => 'Minimize';

  @override
  String get windowMaximize => 'Maximize';

  @override
  String get windowRestore => 'Restore';

  @override
  String get exit => 'Exit';

  @override
  String get options => 'Options';

  @override
  String get showScheduleCalendar => 'Show calendar';

  @override
  String get hideScheduleCalendar => 'Hide calendar';

  @override
  String get showScheduleTaskList => 'Show task list';

  @override
  String get hideScheduleTaskList => 'Hide task list';

  @override
  String get showScheduleAccount => 'Show account';

  @override
  String get hideScheduleAccount => 'Hide account';

  @override
  String get someAccountSourcesVisible => 'Some collections are visible';

  @override
  String get noAccountSourcesVisible =>
      'All collections are individually hidden';

  @override
  String get accountHiddenInSchedule => 'Account hidden from Schedule';

  @override
  String get showAccountToChangeVisibility =>
      'Show the account to change collection visibility';

  @override
  String get scheduleAccountSettings => 'Account settings';

  @override
  String get scheduleAccountUnavailable => 'Account unavailable';

  @override
  String get hide => 'Hide';

  @override
  String get show => 'Show';

  @override
  String get export => 'Export';

  @override
  String get save => 'Save';

  @override
  String get settings => 'Settings';

  @override
  String get all => 'All';

  @override
  String get calendarEvents => 'Events';

  @override
  String get calendarTasks => 'Tasks';

  @override
  String get calendar => 'Calendar';

  @override
  String get calendars => 'Calendars';

  @override
  String get newCalendar => 'New calendar';

  @override
  String get calendarColor => 'Calendar color';

  @override
  String calendarColorOption(int number) {
    final intl.NumberFormat numberNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String numberString = numberNumberFormat.format(number);

    return 'Color $numberString';
  }

  @override
  String get calendarManagementUnsupported =>
      'This provider does not support calendar management in BusyMax.';

  @override
  String get primaryCalendarCannotDelete =>
      'The primary calendar cannot be deleted.';

  @override
  String calendarCreateFailed(String error) {
    return 'Could not create the calendar: $error';
  }

  @override
  String get calendarCreatedRefreshPending =>
      'The calendar was created, but BusyMax could not refresh the account. It will appear after the next sync.';

  @override
  String calendarUpdateFailed(String error) {
    return 'Could not update the calendar: $error';
  }

  @override
  String calendarDeleteFailed(String error) {
    return 'Could not delete the calendar: $error';
  }

  @override
  String get newEvent => 'New event';

  @override
  String get refreshCalendar => 'Refresh calendar';

  @override
  String get openInProvider => 'Open in provider';

  @override
  String get linkedResources => 'Linked resources';

  @override
  String get noLinkedResources => 'No linked resources';

  @override
  String get attachments => 'Attachments';

  @override
  String get attachmentsNotLoaded => 'Attachments not loaded';

  @override
  String get hideFromSchedule => 'Hide from schedule';

  @override
  String get showInSchedule => 'Show in schedule';

  @override
  String get noCalendarsSynced => 'No calendars synced yet.';

  @override
  String get allDay => 'All day';

  @override
  String moreItems(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '+$countString more';
  }

  @override
  String get noEventsOrTasks => 'No events or tasks';

  @override
  String get scheduleLoading => 'Loading schedule...';

  @override
  String get scheduleUnavailable => 'Schedule unavailable';

  @override
  String get scheduleNoSources => 'No visible calendars or task lists';

  @override
  String get scheduleNoSourcesDescription =>
      'Choose what to show in Settings, then refresh.';

  @override
  String get scheduleNoVisibleSources =>
      'No visible calendars, task lists, or journals';

  @override
  String get scheduleNoSearchResults => 'No matching events or tasks';

  @override
  String get scheduleNoMatchingItems =>
      'No matching events, tasks, or journal entries';

  @override
  String get scheduleNoSearchResultsDescription =>
      'Try a different search or clear the current filters.';

  @override
  String get refresh => 'Refresh';

  @override
  String get trayOpenBusyMax => 'Open BusyMax';

  @override
  String get trayShowBusyMax => 'Show BusyMax';

  @override
  String get trayNewEvent => 'New event…';

  @override
  String get trayNewTask => 'New task…';

  @override
  String get trayToday => 'Today';

  @override
  String get trayAllDay => 'All day';

  @override
  String get trayNow => 'Now';

  @override
  String get trayCalendarEvent => 'Calendar event';

  @override
  String get trayUntitledEvent => 'Untitled event';

  @override
  String get trayNothingElseToday => 'Nothing else today';

  @override
  String trayTasksDueToday(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString tasks due today',
      one: '1 task due today',
    );
    return '$_temp0';
  }

  @override
  String get trayOpenTodayAgenda => 'Open today’s agenda';

  @override
  String get traySyncNow => 'Sync now';

  @override
  String get traySyncing => 'Syncing…';

  @override
  String get trayNotConnected => 'Not connected';

  @override
  String get trayNotYetSynced => 'Not yet synced';

  @override
  String get trayLastSyncedJustNow => 'Last synced just now';

  @override
  String trayLastSyncedMinutesAgo(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Last synced $countString minutes ago',
      one: 'Last synced 1 minute ago',
    );
    return '$_temp0';
  }

  @override
  String trayLastSyncedHoursAgo(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Last synced $countString hours ago',
      one: 'Last synced 1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String trayLastSyncedDaysAgo(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Last synced $countString days ago',
      one: 'Last synced 1 day ago',
    );
    return '$_temp0';
  }

  @override
  String get traySettings => 'Settings';

  @override
  String get trayQuitBusyMax => 'Quit BusyMax';

  @override
  String get agendaLoadMoreOverdue => 'Load more overdue tasks';

  @override
  String get agendaLoadMoreNoDate => 'Load more no-date tasks';

  @override
  String get viewDay => 'Day';

  @override
  String get viewWeek => 'Week';

  @override
  String get viewMonth => 'Month';

  @override
  String get viewYear => 'Year';

  @override
  String get viewAgenda => 'Agenda';

  @override
  String get scheduleSettings => 'Schedule';

  @override
  String get scheduleDisplaySettings => 'Schedule display';

  @override
  String get newEventsAndTasks => 'New events and tasks';

  @override
  String get defaultCalendar => 'Default calendar';

  @override
  String get defaultTaskList => 'Default task list';

  @override
  String get lastUsed => 'Last used';

  @override
  String get scheduleDisplayHoursDescription =>
      'Day and Week views open within these hours. Early and late items expand the range when needed.';

  @override
  String get scheduleDayStartsAt => 'Day starts at';

  @override
  String get scheduleDayEndsAt => 'Day ends at';

  @override
  String get sourceCalendar => 'Calendar';

  @override
  String get sourceTaskList => 'Task list';

  @override
  String get createChoiceTitle => 'Create';

  @override
  String get createEventAtTime => 'Event';

  @override
  String get createTaskAtDate => 'Task';

  @override
  String get editEvent => 'Edit event';

  @override
  String get eventTitle => 'Event title';

  @override
  String get location => 'Location';

  @override
  String get timeSlot => 'Time slot';

  @override
  String get startDateTime => 'Start date/time';

  @override
  String get endDateTime => 'End date/time';

  @override
  String get doesNotRepeat => 'Does not repeat';

  @override
  String get defaultReminder => 'Default reminder';

  @override
  String get guests => 'Guests';

  @override
  String get noGuests => 'No guests';

  @override
  String get attendeeRequired => 'Required';

  @override
  String get attendeeOptional => 'Optional';

  @override
  String get meetingSection => 'Meeting';

  @override
  String get addGoogleMeet => 'Add Google Meet';

  @override
  String get addTeamsMeeting => 'Add Microsoft Teams meeting';

  @override
  String get onlineMeetingAdded => 'Online meeting added';

  @override
  String get requestResponses => 'Request responses';

  @override
  String get requestResponsesDescription =>
      'Ask guests to respond to the invitation.';

  @override
  String get hideGuestList => 'Hide guest list';

  @override
  String get hideGuestListDescription =>
      'Guests cannot see who else was invited.';

  @override
  String get allowNewTimeProposals => 'Allow new time proposals';

  @override
  String get allowNewTimeProposalsDescription =>
      'Guests can suggest a different meeting time.';

  @override
  String get notifyGuestsTitle => 'Notify guests?';

  @override
  String get notifyGuestsSaveMessage =>
      'This meeting has guests. Send invitations or event updates when it is saved?';

  @override
  String get notifyGuestsDeleteMessage =>
      'This meeting has guests. Send a cancellation when it is deleted?';

  @override
  String get sendUpdates => 'Send updates';

  @override
  String get sendCancellation => 'Send cancellation';

  @override
  String get doNotSend => 'Don’t send';

  @override
  String get microsoftNotifyGuestsSaveTitle => 'Save meeting?';

  @override
  String get microsoftNotifyGuestsSaveMessage =>
      'Microsoft will send invitations or event updates to guests.';

  @override
  String get microsoftNotifyGuestsDeleteTitle => 'Delete meeting?';

  @override
  String get microsoftNotifyGuestsDeleteMessage =>
      'Microsoft will send a cancellation to guests.';

  @override
  String get organizer => 'Organizer';

  @override
  String get yourResponse => 'Your response';

  @override
  String get guestResponses => 'Guest responses';

  @override
  String get respond => 'Respond';

  @override
  String get acceptInvitation => 'Accept';

  @override
  String get tentativeInvitation => 'Tentative';

  @override
  String get declineInvitation => 'Decline';

  @override
  String get joinMeeting => 'Join meeting';

  @override
  String get responseAccepted => 'Accepted';

  @override
  String get responseTentative => 'Tentative';

  @override
  String get responseDeclined => 'Declined';

  @override
  String get responseNeedsAction => 'Awaiting response';

  @override
  String get responseNotResponded => 'Not responded';

  @override
  String get responseOrganizer => 'Organizer';

  @override
  String invitationResponseFailed(String error) {
    return 'Could not send your response: $error';
  }

  @override
  String get joinMeetingFailed => 'Could not open the meeting link.';

  @override
  String get description => 'Description';

  @override
  String get availabilityShowAs => 'Availability / Show as';

  @override
  String get busy => 'Busy';

  @override
  String get visibility => 'Visibility';

  @override
  String get defaultVisibility => 'Default visibility';

  @override
  String get conference => 'Conference';

  @override
  String get noConference => 'No conference';

  @override
  String get providerCalendar => 'Provider calendar';

  @override
  String get formatBoldShortLabel => 'B';

  @override
  String get formatBoldTooltip => 'Bold';

  @override
  String get formatItalicShortLabel => 'I';

  @override
  String get formatItalicTooltip => 'Italic';

  @override
  String get formatUnderlineShortLabel => 'U';

  @override
  String get formatUnderlineTooltip => 'Underline';

  @override
  String reminderMinutesBefore(int minutes) {
    final intl.NumberFormat minutesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String minutesString = minutesNumberFormat.format(minutes);

    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutesString minutes before',
      one: '1 minute before',
    );
    return '$_temp0';
  }

  @override
  String get reminderAtStart => 'At start';

  @override
  String reminderHoursBefore(int hours) {
    final intl.NumberFormat hoursNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String hoursString = hoursNumberFormat.format(hours);

    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hoursString hours before',
      one: '1 hour before',
    );
    return '$_temp0';
  }

  @override
  String reminderDaysBefore(int days) {
    final intl.NumberFormat daysNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String daysString = daysNumberFormat.format(days);

    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$daysString days before',
      one: '1 day before',
    );
    return '$_temp0';
  }

  @override
  String get availabilityFree => 'Free';

  @override
  String get availabilityTentative => 'Tentative';

  @override
  String get availabilityOutOfOffice => 'Out of office';

  @override
  String get availabilityWorkingElsewhere => 'Working elsewhere';

  @override
  String get visibilityDefault => 'Default';

  @override
  String get visibilityPublic => 'Public';

  @override
  String get visibilityPrivate => 'Private';

  @override
  String get visibilityConfidential => 'Confidential';

  @override
  String get sensitivityNormal => 'Normal';

  @override
  String get sensitivityPersonal => 'Personal';

  @override
  String get tasks => 'Tasks';

  @override
  String get allTasks => 'All tasks';

  @override
  String tasksInList(String title) {
    return 'Tasks in $title';
  }

  @override
  String get taskLists => 'Task lists';

  @override
  String get navigation => 'Navigation';

  @override
  String get mainMenu => 'Main Menu';

  @override
  String get keyboardShortcuts => 'Keyboard Shortcuts';

  @override
  String get shortcutGroupGeneral => 'General';

  @override
  String get shortcutKeyboardShortcutsDescription =>
      'Show this shortcuts reference';

  @override
  String get shortcutGroupNavigation => 'Navigation';

  @override
  String get shortcutNextPeriod => 'Next period';

  @override
  String get shortcutNextPeriodDescription =>
      'Next week in week view, next month in month view, and so on';

  @override
  String get shortcutPreviousPeriod => 'Previous period';

  @override
  String get shortcutPreviousPeriodDescription =>
      'Previous week in week view, previous month in month view, and so on';

  @override
  String get shortcutJumpToToday => 'Jump to today';

  @override
  String get shortcutGroupView => 'View';

  @override
  String get viewSelector => 'View';

  @override
  String get shortcutDayView => 'Day view';

  @override
  String get shortcutWeekView => 'Week view';

  @override
  String get shortcutMonthView => 'Month view';

  @override
  String get shortcutYearView => 'Year view';

  @override
  String get shortcutAgendaView => 'Agenda view';

  @override
  String get shortcutGroupCreateAndEdit => 'Create and Edit';

  @override
  String get shortcutSaveItem => 'Save event or task';

  @override
  String get shortcutDeleteItem => 'Delete event or task';

  @override
  String get shortcutGroupTaskEditing => 'Task editing';

  @override
  String get shortcutCancelEditing => 'Cancel editing';

  @override
  String get shortcutCancelEditingDescription =>
      'Close task editing or task details';

  @override
  String get aboutBusyMax => 'About BusyMax';

  @override
  String get aboutBusyMaxDescription => 'Calendar and tasks';

  @override
  String get aboutAppInformation => 'App information';

  @override
  String get license => 'License';

  @override
  String get apacheLicenseName => 'Apache License 2.0';

  @override
  String get website => 'Website';

  @override
  String get sourceCode => 'Source Code';

  @override
  String get reportAnIssue => 'Report an issue';

  @override
  String get sendFeedback => 'Send feedback';

  @override
  String get feedbackSubmit => 'Submit';

  @override
  String get feedbackCategory => 'Category';

  @override
  String get feedbackSelectCategory => 'Select a category';

  @override
  String get feedbackCategoryProblem => 'Problem or bug';

  @override
  String get feedbackCategoryFeature => 'Feature request';

  @override
  String get feedbackCategoryPrivacySecurity => 'Privacy or security concern';

  @override
  String get feedbackCategoryUsability => 'Usability concern';

  @override
  String get feedbackCategoryOther => 'Other';

  @override
  String get feedbackSubject => 'Subject';

  @override
  String get feedbackDetailedMessage => 'Detailed message';

  @override
  String get feedbackReplyEmail => 'Reply email (optional)';

  @override
  String get feedbackIncludeTechnicalDetails => 'Include technical details';

  @override
  String get feedbackTechnicalDetailsDisclosure =>
      'Adds only your operating-system name and version and application locale. No logs, account data, file names, or other diagnostics are included.';

  @override
  String get feedbackCategoryRequired => 'Select a category.';

  @override
  String get feedbackSubjectLengthError =>
      'Subject must be between 3 and 120 characters.';

  @override
  String get feedbackMessageLengthError =>
      'Message must be between 10 and 5,000 characters.';

  @override
  String get feedbackInvalidEmail => 'Enter a valid email address.';

  @override
  String get feedbackConnectionError =>
      'Could not connect to BusyStack. Check your connection and try again.';

  @override
  String get feedbackTimeoutError =>
      'The request timed out. Your feedback has not been cleared; please try again.';

  @override
  String get feedbackRateLimitedError =>
      'Too many feedback submissions have been sent from this network. Please wait and try again.';

  @override
  String get feedbackRejectedError =>
      'The server rejected the submission. Review the fields and try again.';

  @override
  String get feedbackServerError =>
      'BusyStack could not accept your feedback right now. Your feedback has not been cleared; please try again.';

  @override
  String feedbackSuccess(String id) {
    return 'Feedback sent. Reference: $id';
  }

  @override
  String get toggleSidebar => 'Toggle Sidebar';

  @override
  String get showSidebar => 'Show sidebar panel';

  @override
  String get hideSidebar => 'Hide sidebar panel';

  @override
  String get accounts => 'Accounts';

  @override
  String get currentAccount => 'Current account';

  @override
  String get switchAccount => 'Switch account';

  @override
  String get addGoogleAccount => 'Add Google account';

  @override
  String get addMicrosoftAccount => 'Add Microsoft account';

  @override
  String get googleProvider => 'Google';

  @override
  String get microsoftProvider => 'Microsoft';

  @override
  String get signedInAccount => 'Signed in';

  @override
  String get removeAccount => 'Remove account…';

  @override
  String get removingAccount => 'Removing account…';

  @override
  String get removeAccountDescription =>
      'Stop syncing and remove this account’s data from this device.';

  @override
  String removeAccountTitle(String account) {
    return 'Remove $account from BusyMax?';
  }

  @override
  String get removeAccountConfirmation =>
      'This deletes cached tasks, calendars, events, reminders, and pending offline changes from this device. Unsynced changes will be lost. Provider copies of calendars, events, task lists, and tasks are not deleted.';

  @override
  String get revokeGoogleAccess =>
      'Also revoke BusyMax’s access to this Google Account';

  @override
  String get revokeGoogleAccessDescription =>
      'You will need to grant access again before reconnecting.';

  @override
  String get removeAccountAction => 'Remove account';

  @override
  String get removeAccountFailed =>
      'Could not finish removing the account. Try again.';

  @override
  String get accountRemovedGoogleRevokeFailed =>
      'The account was removed from this device, but BusyMax could not revoke Google access. You can revoke it from your Google Account.';

  @override
  String get newTaskList => 'New task list';

  @override
  String taskListCreateFailed(String error) {
    return 'Could not create the task list: $error';
  }

  @override
  String taskListRenameFailed(String error) {
    return 'Could not rename the task list: $error';
  }

  @override
  String taskListDeleteFailed(String error) {
    return 'Could not delete the task list: $error';
  }

  @override
  String get taskListPendingChangesPreventRemoval =>
      'Synchronize the account, or resolve this task list’s blocked changes in Diagnostics, before deleting or removing the list.';

  @override
  String get signInToViewTaskLists => 'Sign in to view task lists.';

  @override
  String get noTaskListsSynced => 'No task lists synced yet.';

  @override
  String get listActions => 'List actions';

  @override
  String get rename => 'Rename';

  @override
  String get delete => 'Delete';

  @override
  String get renameList => 'Rename list';

  @override
  String get deleteList => 'Delete list';

  @override
  String get unshare => 'Unshare';

  @override
  String get readOnlyTaskListCannotRename =>
      'This task list is read-only and cannot be renamed.';

  @override
  String get taskListCannotDelete =>
      'This task list cannot be deleted with your current permissions.';

  @override
  String get builtInMicrosoftList => 'Built-in';

  @override
  String get builtInMicrosoftListCannotRenameDelete =>
      'Built-in Microsoft To Do lists cannot be renamed or deleted.';

  @override
  String deleteListConfirmation(String title) {
    return 'Delete \"$title\" from Google Tasks?';
  }

  @override
  String deleteTaskListConfirmation(String title) {
    return 'Delete \"$title\" and all of its tasks?';
  }

  @override
  String unshareTaskListConfirmation(String title) {
    return 'Unshare \"$title\" from this account?';
  }

  @override
  String get deleteEvent => 'Delete Event';

  @override
  String get title => 'Title';

  @override
  String get create => 'Create';

  @override
  String get newTask => 'New task';

  @override
  String get clearCompleted => 'Clear completed';

  @override
  String get refreshList => 'Refresh list';

  @override
  String get refreshAll => 'Refresh all';

  @override
  String get refreshAccount => 'Refresh account';

  @override
  String get refreshCollection => 'Refresh collection';

  @override
  String get syncPartiallyCompleted => 'Refresh partially completed';

  @override
  String get syncDeferred => 'Refresh deferred';

  @override
  String get syncPendingChanges => 'Local changes pending';

  @override
  String get syncFailedLocalChanges => 'Some local changes could not sync';

  @override
  String get syncQueued => 'Refresh queued';

  @override
  String get syncNotYetRefreshed => 'Not synced yet';

  @override
  String syncLastRefreshed(String date) {
    return 'Last refreshed $date';
  }

  @override
  String get scheduleCoverageWarning => 'Some events may be missing.';

  @override
  String get listRefreshed => 'List refreshed.';

  @override
  String exportedFile(String path) {
    return 'Exported to $path';
  }

  @override
  String exportFailed(String error) {
    return 'Export failed: $error';
  }

  @override
  String refreshFailed(String error) {
    return 'Refresh failed: $error';
  }

  @override
  String get selectOrCreateTaskList => 'Select or create a task list to begin.';

  @override
  String get signInToViewTasks => 'Sign in to view tasks.';

  @override
  String get noTasks => 'No tasks.';

  @override
  String get noTasksYet => 'No tasks yet';

  @override
  String get noTasksYetMessage =>
      'Create a task or refresh your accounts to get started.';

  @override
  String get noTasksInList => 'No tasks in this list.';

  @override
  String get overdue => 'Overdue';

  @override
  String get today => 'Today';

  @override
  String get tomorrow => 'Tomorrow';

  @override
  String get upcoming => 'Upcoming';

  @override
  String get noDate => 'No date';

  @override
  String get completed => 'Completed';

  @override
  String duePrefix(String date) {
    return 'Due $date';
  }

  @override
  String dateTimeDisplay(String date, String time) {
    return '$date · $time';
  }

  @override
  String get taskDetails => 'Task details';

  @override
  String get editTask => 'Edit Task';

  @override
  String get noTaskSelected => 'No task selected.';

  @override
  String get noTaskSelectedHelper => 'Select a task to view and edit details.';

  @override
  String get taskUnavailable => 'Task unavailable.';

  @override
  String get signInToEditTasks => 'Sign in to edit tasks.';

  @override
  String get refreshTask => 'Refresh task';

  @override
  String get primarySection => 'Primary';

  @override
  String get statusSection => 'Status';

  @override
  String get openStatus => 'Open';

  @override
  String get doneStatus => 'Done';

  @override
  String get taskStatus => 'Status';

  @override
  String get taskStatusNone => 'No status';

  @override
  String get taskStatusNeedsAction => 'Needs action';

  @override
  String get taskStatusInProcess => 'In progress';

  @override
  String get taskStatusCompleted => 'Completed';

  @override
  String get taskStatusCancelled => 'Cancelled';

  @override
  String completionPercent(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString% completed';
  }

  @override
  String get completionDate => 'Completion date';

  @override
  String get priority => 'Priority';

  @override
  String get priorityNone => 'No priority';

  @override
  String priorityHighValue(int priority) {
    final intl.NumberFormat priorityNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String priorityString = priorityNumberFormat.format(priority);

    return 'Priority $priorityString · High';
  }

  @override
  String priorityMediumValue(int priority) {
    final intl.NumberFormat priorityNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String priorityString = priorityNumberFormat.format(priority);

    return 'Priority $priorityString · Medium';
  }

  @override
  String priorityLowValue(int priority) {
    final intl.NumberFormat priorityNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String priorityString = priorityNumberFormat.format(priority);

    return 'Priority $priorityString · Low';
  }

  @override
  String get taskUrl => 'URL';

  @override
  String get invalidTaskUrl => 'Enter an absolute URL, including its scheme.';

  @override
  String get classification => 'Classification';

  @override
  String get classificationPublic => 'When shared, show the full task';

  @override
  String get classificationConfidential => 'When shared, show only busy';

  @override
  String get classificationPrivate => 'When shared, hide this task';

  @override
  String get pinTask => 'Pin task';

  @override
  String get notes => 'Notes';

  @override
  String get dueDate => 'Due date';

  @override
  String get clearDueDate => 'Clear due date';

  @override
  String get dueTime => 'Due time';

  @override
  String get startDate => 'Start date';

  @override
  String get startTime => 'Start time';

  @override
  String get endDate => 'End Date';

  @override
  String get endTime => 'End Time';

  @override
  String get reminderDate => 'Reminder date';

  @override
  String get reminderTime => 'Reminder time';

  @override
  String get reminder => 'Reminder';

  @override
  String get addReminder => 'Add Reminder';

  @override
  String get reminders => 'Reminders';

  @override
  String get noReminders => 'No reminders';

  @override
  String get editReminder => 'Edit reminder';

  @override
  String get beforeTaskStarts => 'Before the task starts';

  @override
  String get beforeTaskDue => 'Before the task is due';

  @override
  String get afterTaskStarts => 'After the task starts';

  @override
  String get afterTaskDue => 'After the task is due';

  @override
  String get relativeToTaskStart => 'Relative to the task start date';

  @override
  String get relativeToTaskDue => 'Relative to the task due date';

  @override
  String get reminderTimeOfDay => 'Time of day';

  @override
  String get absoluteReminder => 'At a date and time';

  @override
  String get reminderAmount => 'Amount';

  @override
  String get reminderUnit => 'Unit';

  @override
  String get reminderUnitSeconds => 'Seconds';

  @override
  String get reminderUnitMinutes => 'Minutes';

  @override
  String get reminderUnitHours => 'Hours';

  @override
  String get reminderUnitDays => 'Days';

  @override
  String get reminderUnitWeeks => 'Weeks';

  @override
  String get reminderAtTaskStart => 'At the task start';

  @override
  String get reminderAtTaskDue => 'At the task due time';

  @override
  String get unsupportedReminder =>
      'This reminder type is preserved but its time cannot be edited.';

  @override
  String get relatedRemindersTitle => 'Keep related reminders?';

  @override
  String relatedRemindersDescription(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'This date has $countString related reminders. Keep them at their current date and time?';
  }

  @override
  String get discardRelatedReminders => 'Discard reminders';

  @override
  String get keepRelatedReminders => 'Keep reminders';

  @override
  String get addGuest => 'Add Guest';

  @override
  String get addGuestEmail => 'Add guest email';

  @override
  String get removeReminder => 'Remove reminder';

  @override
  String get off => 'Off';

  @override
  String get repeat => 'Repeat';

  @override
  String get repeatNone => 'None';

  @override
  String get noneValue => 'None';

  @override
  String get repeatDaily => 'Daily';

  @override
  String get repeatWeekly => 'Weekly';

  @override
  String get repeatMonthly => 'Monthly';

  @override
  String get repeatYearly => 'Yearly';

  @override
  String get repeatEvery => 'Interval';

  @override
  String get repeatOn => 'Repeat on';

  @override
  String get repeatEnd => 'End repeat';

  @override
  String get repeatNever => 'Never';

  @override
  String get repeatUntil => 'On date';

  @override
  String get repeatAfter => 'After a number of occurrences';

  @override
  String get repeatCount => 'Occurrences';

  @override
  String get repeatDayOfMonth => 'Days of month';

  @override
  String get repeatMonths => 'Months';

  @override
  String get repeatOrdinal => 'Weekday position';

  @override
  String get repeatSpecificDays => 'Specific days';

  @override
  String get repeatFirst => 'First';

  @override
  String get repeatSecond => 'Second';

  @override
  String get repeatThird => 'Third';

  @override
  String get repeatFourth => 'Fourth';

  @override
  String get repeatFifth => 'Fifth';

  @override
  String get repeatSecondToLast => 'Second to last';

  @override
  String get repeatLast => 'Last';

  @override
  String get repeatAnyDay => 'Day';

  @override
  String get repeatWeekday => 'Weekday';

  @override
  String get repeatWeekendDay => 'Weekend day';

  @override
  String repeatOrdinalDaySummary(String dayKey, String day) {
    String _temp0 = intl.Intl.selectLogic(dayKey, {
      'MO': 'Monday',
      'TU': 'Tuesday',
      'WE': 'Wednesday',
      'TH': 'Thursday',
      'FR': 'Friday',
      'SA': 'Saturday',
      'SU': 'Sunday',
      'day': 'day',
      'weekday': 'weekday',
      'weekend': 'weekend day',
      'other': '$day',
    });
    return '$_temp0';
  }

  @override
  String repeatEveryDays(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Every $countString days';
  }

  @override
  String repeatEveryWeeks(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Every $countString weeks';
  }

  @override
  String repeatEveryMonths(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Every $countString months';
  }

  @override
  String repeatEveryYears(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Every $countString years';
  }

  @override
  String repeatOnDaysSummary(String days) {
    return 'on $days';
  }

  @override
  String repeatOnMonthDaysSummary(String days) {
    return 'on day $days';
  }

  @override
  String repeatOnOrdinalSummary(String position, String days) {
    String _temp0 = intl.Intl.selectLogic(position, {
      'first': 'on the first $days',
      'second': 'on the second $days',
      'third': 'on the third $days',
      'fourth': 'on the fourth $days',
      'fifth': 'on the fifth $days',
      'secondToLast': 'on the second to last $days',
      'last': 'on the last $days',
      'other': 'on $days',
    });
    return '$_temp0';
  }

  @override
  String repeatInMonthsSummary(String months) {
    return 'in $months';
  }

  @override
  String repeatTimesSummary(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString times',
      one: '$countString time',
    );
    return '$_temp0';
  }

  @override
  String repeatUntilSummary(String date) {
    return 'until $date';
  }

  @override
  String get unsupportedRecurrencePreserved =>
      'This recurrence rule uses options that this editor does not change.';

  @override
  String get taskRecurrenceDestinationUnsupported =>
      'This list cannot use this repeat pattern. Change the pattern or choose another list.';

  @override
  String get taskRecurrenceRequiresDate =>
      'Add a start or due date to use this repeat pattern, or turn off repeat.';

  @override
  String recurrenceUnsupportedByProvider(String provider) {
    return 'This recurrence cannot be used with $provider.';
  }

  @override
  String get importance => 'Importance';

  @override
  String get importanceLow => 'Low';

  @override
  String get importanceNormal => 'Normal';

  @override
  String get importanceHigh => 'High';

  @override
  String get categories => 'Categories';

  @override
  String get scheduleSection => 'Schedule';

  @override
  String get dueGroup => 'Due';

  @override
  String get startGroup => 'Start';

  @override
  String get reminderGroup => 'Reminder';

  @override
  String get organizationSection => 'Organization';

  @override
  String get actionsSection => 'Actions';

  @override
  String get advancedSection => 'Advanced';

  @override
  String get addCategory => 'Add category';

  @override
  String get list => 'List';

  @override
  String get microsoftMoveUnsupported =>
      'Moving between lists is not supported for Microsoft To Do accounts in this version.';

  @override
  String get createSubtask => 'Create subtask';

  @override
  String get subtasks => 'Subtasks';

  @override
  String get duplicateTask => 'Duplicate task';

  @override
  String get taskDuplicated => 'Task duplicated.';

  @override
  String taskDuplicateFailed(String error) {
    return 'Could not duplicate the task: $error';
  }

  @override
  String get hideSubtasks => 'Hide subtasks';

  @override
  String get hideClosedSubtasks => 'Hide closed subtasks';

  @override
  String get moveToTop => 'Move to top';

  @override
  String get deleteTask => 'Delete Task';

  @override
  String get newSubtask => 'New subtask';

  @override
  String deleteTaskConfirmation(String title) {
    return 'Delete \"$title\"?';
  }

  @override
  String get deleteAssignedTaskWarning =>
      'This also deletes the original task in Google Docs or Chat Spaces.';

  @override
  String get metadata => 'Metadata';

  @override
  String get id => 'ID';

  @override
  String get etag => 'ETag';

  @override
  String get updated => 'Updated';

  @override
  String get parent => 'Parent';

  @override
  String get position => 'Position';

  @override
  String get webLink => 'Web link';

  @override
  String get assignment => 'Assignment';

  @override
  String get localState => 'Local state';

  @override
  String get pendingSync => 'Pending sync';

  @override
  String get synced => 'Synced';

  @override
  String get account => 'Account';

  @override
  String get sync => 'Sync';

  @override
  String get forceFullResync => 'Force full resync';

  @override
  String get forceFullResyncDescription =>
      'Rebuild Calendar and Tasks baselines where supported for eligible accounts, and check subscriptions. Use this to troubleshoot synchronization.';

  @override
  String get runInBackgroundWhenClosed =>
      'Continue running when the window is closed';

  @override
  String get showTrayIcon => 'Show tray icon';

  @override
  String get startMinimizedToTray => 'Start minimized to the tray';

  @override
  String get launchAtLogin => 'Launch at login';

  @override
  String get launchAtLoginDescription =>
      'Start BusyMax in the background so reminders work after you sign in.';

  @override
  String get launchAtLoginFailed =>
      'Could not update the launch-at-login setting.';

  @override
  String get requiresTrayIcon => 'Requires the tray icon.';

  @override
  String syncFailed(String error) {
    return 'Sync failed: $error';
  }

  @override
  String get notifySyncFailures => 'Notifications on sync failure';

  @override
  String get notifyConflicts => 'Notifications on conflicts';

  @override
  String get notifyDueToday => 'Due-today notifications';

  @override
  String get eventReminders => 'Event reminders';

  @override
  String get onState => 'On';

  @override
  String get taskReminders => 'Task reminders';

  @override
  String get notificationDetailLevel => 'Notification detail level';

  @override
  String get notificationDetailPrivate => 'Private';

  @override
  String get notificationDetailNormal => 'Normal';

  @override
  String get quietHours => 'Quiet hours';

  @override
  String get quietHoursDescription => 'Pause notifications during this period.';

  @override
  String get quietHoursStart => 'Quiet hours start';

  @override
  String get quietHoursEnd => 'Quiet hours end';

  @override
  String get notifications => 'Notifications';

  @override
  String get windowsNotificationsUnavailable =>
      'Windows notifications are unavailable';

  @override
  String get windowsNotificationsUnpackaged =>
      'This unpackaged development run cannot use Windows notifications. Install the test-signed MSIX to test reminders.';

  @override
  String get windowsNotificationsInstalledFailure =>
      'BusyMax could not initialize Windows notifications. Reminders will not appear until this installation problem is resolved.';

  @override
  String get appearance => 'Appearance';

  @override
  String get theme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get settingsSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeFamily => 'Theme family';

  @override
  String get themeFamilyYaru => 'Native Ubuntu (Yaru)';

  @override
  String get localization => 'Localization';

  @override
  String get currentLocale => 'Current locale';

  @override
  String get privacy => 'Privacy';

  @override
  String get redactTaskContentInDiagnostics =>
      'Redact task content in diagnostics';

  @override
  String get developerDiagnostics => 'Developer diagnostics';

  @override
  String get diagnostics => 'Diagnostics';

  @override
  String get apiInspectorDisabled => 'Show API inspector';

  @override
  String get googleTasksApi => 'Google Tasks API';

  @override
  String discoveryRevision(String revision) {
    return 'Discovery revision: $revision';
  }

  @override
  String get implementedMethods => 'Implemented methods';

  @override
  String get supportsTasksScopes => 'Supports tasks and tasks.readonly scopes';

  @override
  String get requiresTasksScope => 'Requires tasks scope';

  @override
  String get blockedPendingOperations => 'Blocked pending operations';

  @override
  String get signInToInspectPendingOperations =>
      'Sign in to inspect pending operations.';

  @override
  String get noBlockedPendingOperations => 'No blocked pending operations.';

  @override
  String get operationActions => 'Operation actions';

  @override
  String pendingOpListId(String id) {
    return 'list=$id';
  }

  @override
  String pendingOpTaskId(String id) {
    return 'task=$id';
  }

  @override
  String pendingOpAttempts(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'attempts=$countString';
  }

  @override
  String get retry => 'Retry';

  @override
  String get discard => 'Discard';

  @override
  String get discardChangesAction => 'Discard';

  @override
  String get discardChanges => 'Discard changes?';

  @override
  String get discardChangesConfirmation =>
      'This discards unsaved edits to this task.';

  @override
  String get retryCompleted => 'Retry completed.';

  @override
  String get discardPendingOperation => 'Discard pending operation?';

  @override
  String get discardPendingOperationConfirmation =>
      'This removes the blocked local operation. The next sync will refresh from Google Tasks.';

  @override
  String get pendingOperationDiscarded => 'Pending operation discarded.';

  @override
  String get syncFailureNotificationTitle => 'BusyMax sync failed';

  @override
  String syncFailureNotificationBody(String message) {
    return 'Background sync failed. $message';
  }

  @override
  String get conflictNotificationTitle => 'BusyMax sync conflict';

  @override
  String conflictNotificationBody(String summary) {
    return 'A pending local change was blocked. $summary';
  }

  @override
  String get dueTodayNotificationTitle => 'Tasks due today';

  @override
  String dueTodayNotificationBody(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString tasks are due today.',
      one: 'One task is due today.',
    );
    return '$_temp0';
  }

  @override
  String get eventReminderNotificationTitle => 'Event reminder';

  @override
  String get taskReminderNotificationTitle => 'Task reminder';

  @override
  String get eventReminderNotificationBody => 'Event starts soon.';

  @override
  String get taskReminderNotificationBody => 'Task is due soon.';

  @override
  String get notificationOpenAction => 'Open';

  @override
  String get notificationSnoozeAction => 'Snooze 10 minutes';

  @override
  String get notificationDismissAction => 'Dismiss';

  @override
  String get notificationDetailsHidden =>
      'Details are hidden by privacy settings.';

  @override
  String get previousMonth => 'Previous month';

  @override
  String get nextMonth => 'Next month';

  @override
  String get openMonthView => 'Open month view';

  @override
  String get previousYear => 'Previous year';

  @override
  String get nextYear => 'Next year';

  @override
  String get openYearView => 'Open year view';

  @override
  String weekNumberTooltip(int number) {
    final intl.NumberFormat numberNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String numberString = numberNumberFormat.format(number);

    return 'Week $numberString';
  }

  @override
  String get resizeAllDayPanel => 'Resize the all-day panel';

  @override
  String scheduleItemCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String get readOnlyCalendar => 'This calendar is read-only.';

  @override
  String get selectTimeZone => 'Select Timezone';

  @override
  String get searchLocations => 'Search locations';

  @override
  String get noLocationsFound => 'No locations found';

  @override
  String get requiredField => 'This field is required.';

  @override
  String get providerConnectionDescription =>
      'Connect calendars and tasks from one of these providers.';

  @override
  String get appleICloudProvider => 'Apple iCloud Calendar';

  @override
  String get nextcloudProvider => 'Nextcloud';

  @override
  String get appleICloudTasksProvider => 'Apple iCloud';

  @override
  String get nextcloudTasksProvider => 'Nextcloud Tasks';

  @override
  String get addAppleICloudAccount => 'Add Apple iCloud Calendar account';

  @override
  String get addNextcloudAccount => 'Add Nextcloud account';

  @override
  String get waitingForAppleICloud => 'Connecting to Apple iCloud…';

  @override
  String get waitingForNextcloud => 'Waiting for Nextcloud authorization…';

  @override
  String get connectAppleICloudTitle => 'Connect Apple iCloud Calendar';

  @override
  String get appleAccountEmail => 'Apple Account email';

  @override
  String get appleAppSpecificPassword => 'App-specific password';

  @override
  String get appleAppSpecificPasswordHelp =>
      'Create an app-specific password after enabling two-factor authentication for your Apple Account.';

  @override
  String get appleAppSpecificPasswordResetWarning =>
      'Resetting your Apple Account password revokes app-specific passwords.';

  @override
  String get connectNextcloudTitle => 'Connect Nextcloud';

  @override
  String get nextcloudServerUrl => 'Nextcloud server or CalDAV address';

  @override
  String get nextcloudServerUrlHelp =>
      'Enter your Nextcloud server URL, or paste the primary CalDAV address copied from Nextcloud.';

  @override
  String get nextcloudBrowserAuthorizationHelp =>
      'BusyMax will open your browser. Approve access there, then return to BusyMax.';

  @override
  String get connectAccountAction => 'Connect';

  @override
  String get cancelAccountConnection => 'Cancel connection';

  @override
  String get nextcloudAccountRemovedRevokeFailed =>
      'The account was removed locally, but its Nextcloud app password could not be revoked.';

  @override
  String get davReauthenticationRequired =>
      'Reconnect this account to resume synchronization.';

  @override
  String get davTemporarilyUnavailable =>
      'This account is temporarily unavailable.';

  @override
  String get davPermissionChanged =>
      'Server permissions changed. Pending edits are paused.';

  @override
  String get davUnsupportedServer =>
      'This server or provider profile is not supported.';

  @override
  String get collectionSettings => 'Calendars and task lists';

  @override
  String get calendarContent => 'Calendar events';

  @override
  String get taskContent => 'Tasks';

  @override
  String get readOnlySharedCollection => 'Read-only';

  @override
  String get pendingLocally => 'Pending locally';

  @override
  String get conflictBlocked => 'Blocked by conflict';

  @override
  String get authenticationBlocked => 'Blocked until reconnect';

  @override
  String get operationFailed => 'Operation failed';

  @override
  String get keepServerVersion => 'Keep server version';

  @override
  String get reapplyLocalChange => 'Review and reapply local change';

  @override
  String get duplicateLocalItem => 'Duplicate as new item';

  @override
  String get davConnectionState => 'Connection state';

  @override
  String get davConnected => 'Connected';

  @override
  String get davConnecting => 'Connecting…';

  @override
  String get davSignedOut => 'Signed out';

  @override
  String davLastSuccessfulSync(String time) {
    return 'Last successful sync: $time';
  }

  @override
  String get davNeverSynced => 'Not synchronized yet';

  @override
  String get refreshCollections => 'Refresh calendars and task lists';

  @override
  String nextcloudServerHost(String host) {
    return 'Server: $host';
  }

  @override
  String get collectionSupportsEvents => 'Event calendar';

  @override
  String get collectionSupportsTasks => 'Task list';

  @override
  String get collectionSupportsEventsAndTasks => 'Events and tasks';

  @override
  String get writableCollection => 'Writable';

  @override
  String get sharedCollection => 'Shared';

  @override
  String collectionLastSynced(String time) {
    return 'Last synchronized: $time';
  }

  @override
  String collectionSyncError(String code) {
    return 'Sync issue: $code';
  }

  @override
  String get syncConflicts => 'Synchronization conflicts';

  @override
  String remoteChangedAt(String time) {
    return 'Server changed: $time';
  }

  @override
  String localPendingEdit(String summary) {
    return 'Local edit: $summary';
  }

  @override
  String get conflictResolutionFailed => 'The conflict could not be resolved.';

  @override
  String get recurringEventScope => 'Recurring event scope';

  @override
  String get entireSeries => 'Entire series';

  @override
  String get singleOccurrence => 'This event';

  @override
  String get thisAndFollowingEvents => 'This and following events';

  @override
  String get thisAndFutureUnavailable => 'Not supported by this provider.';

  @override
  String get thisAndFutureMoveUnavailable =>
      'This and following events cannot be moved safely. Choose this event or the entire series.';

  @override
  String get entireSeriesMoveUnavailable =>
      'The recurrence rule is not available locally. Move this event instead.';

  @override
  String get copyEventAndDeleteOriginal => 'Copy event and delete original?';

  @override
  String copyEventMoveWarning(String source, String destination) {
    return 'BusyMax cannot move this event directly from $source to $destination. It will create the copy first and delete the original only after the copy succeeds. Event IDs will change; attendee response statuses may reset and invitations or cancellations may be sent; conference links, attachments, reminders, provider-specific fields, and recurrence exceptions may not carry over.';
  }

  @override
  String get copyAndDelete => 'Copy and delete';

  @override
  String get chooseRecurringEventScope =>
      'Choose whether this change applies to the entire series, only this occurrence, or this and following events.';

  @override
  String get taskDueBeforeStart => 'Due must not be before start.';

  @override
  String get taskStartDueTimeModeMismatch =>
      'Set times for both start and due, or make the task all day.';

  @override
  String deleteCalendarConfirmation(String title) {
    return 'Delete \"$title\"?';
  }

  @override
  String get setCustomCalendarName => 'Set custom name';

  @override
  String get setAction => 'Set';

  @override
  String get removeFromMyCalendars => 'Remove from my calendars';

  @override
  String get removeAction => 'Remove';

  @override
  String removeOpenedSharedCalendarConfirmation(String title) {
    return 'Remove \"$title\" from BusyMax? The owner\'s calendar and events will not be deleted.';
  }

  @override
  String get attachmentUploadUnresolved =>
      'The upload may have completed. Refresh attachments to resolve its outcome before uploading again.';

  @override
  String removeCalendarConfirmation(String title) {
    return 'Remove \"$title\" from your Google Calendar list? The shared calendar and its events will not be deleted.';
  }

  @override
  String get calendarCannotRemove =>
      'This calendar cannot be deleted or removed from this account.';

  @override
  String get calendarPendingChangesPreventRemoval =>
      'Wait for this calendar’s pending changes to finish syncing before deleting or removing it.';

  @override
  String get calendarSubscriptions => 'Calendar subscriptions';

  @override
  String get calendarSubscriptionsDescription =>
      'Add read-only calendars that refresh from a secure WebCal URL.';

  @override
  String get addCalendarSubscription => 'Add calendar subscription';

  @override
  String get subscriptionName => 'Local name';

  @override
  String get subscriptionUrl => 'Subscription URL';

  @override
  String get subscriptionUrlHelp =>
      'Enter an HTTPS or webcal URL. BusyMax keeps the complete URL in secure storage.';

  @override
  String get subscriptionUrlInvalid =>
      'Enter a valid HTTPS or webcal URL without user information or a fragment.';

  @override
  String get subscriptionColor => 'Local color';

  @override
  String get subscriptionColorHelp => 'Use a six-digit color such as #3584E4.';

  @override
  String get subscriptionColorInvalid => 'Enter a six-digit hexadecimal color.';

  @override
  String get subscriptionRefreshMode => 'Refresh frequency';

  @override
  String get subscriptionAutomatic => 'Automatic';

  @override
  String get subscriptionHourly => 'Hourly';

  @override
  String get subscriptionSixHours => 'Every six hours';

  @override
  String get subscriptionDaily => 'Daily';

  @override
  String subscriptionSafeOrigin(String origin) {
    return 'Source: $origin';
  }

  @override
  String get subscriptionSafeOriginUnavailable =>
      'Enter a valid URL to preview its safe origin.';

  @override
  String get subscriptionReadOnly => 'Read-only subscription';

  @override
  String get subscriptionNeverRefreshed => 'Not refreshed yet';

  @override
  String subscriptionLastRefresh(String time) {
    return 'Last successful refresh: $time';
  }

  @override
  String subscriptionNextRefresh(String time) {
    return 'Next refresh: $time';
  }

  @override
  String get subscriptionStatusHealthy => 'Up to date';

  @override
  String subscriptionStatusIssue(String code) {
    return 'Refresh issue: $code';
  }

  @override
  String get refreshNow => 'Refresh now';

  @override
  String get unsubscribe => 'Unsubscribe';

  @override
  String unsubscribeCalendarTitle(String name) {
    return 'Unsubscribe from “$name”?';
  }

  @override
  String get unsubscribeCalendarConfirmation =>
      'This removes the local subscription and its cached events. The published calendar is not changed.';

  @override
  String get addSubscriptionAction => 'Add subscription';

  @override
  String subscriptionOperationFailed(String error) {
    return 'Calendar subscription failed: $error';
  }

  @override
  String get subscriptions => 'Subscriptions';

  @override
  String get calendarImport => 'Calendar import';

  @override
  String get calendarImportDescription =>
      'Select a file, review its events, then choose the writable calendar that should receive them.';

  @override
  String get importIcsFile => 'Import .ics file';

  @override
  String get importIcsPreview => 'Import calendar events';

  @override
  String importEventsFound(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Importable event sets: $countString';
  }

  @override
  String importInvalidEvents(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Invalid events: $countString';
  }

  @override
  String importFieldsOmitted(String fields) {
    return 'Intentionally omitted: $fields';
  }

  @override
  String get noWritableCalendars =>
      'No writable destination calendar is available.';

  @override
  String get importDestinationCalendar => 'Destination calendar';

  @override
  String get importIcsConfirm => 'Import events';

  @override
  String get importIcsComplete => 'Import complete';

  @override
  String importQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Imported or queued: $countString';
  }

  @override
  String importDuplicatesSkipped(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Duplicates skipped: $countString';
  }

  @override
  String importUnsupportedSets(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Unsupported recurrence sets: $countString';
  }

  @override
  String importIcsFailed(String error) {
    return 'Could not import the calendar file: $error';
  }

  @override
  String get networkOffline => 'Offline';

  @override
  String get networkOfflineDescription =>
      'Changes will sync when the connection is restored.';

  @override
  String get networkOfflineTryAgain =>
      'You’re offline. Connect to the internet and try again.';

  @override
  String repeatOnMonthDaysSummaryMultiple(String days) {
    return 'on days $days';
  }

  @override
  String get repeatSummarySeparator => ' ';

  @override
  String repeatMonthDayValue(String day) {
    return '$day';
  }

  @override
  String repeatWeekdayListPair(String first, String second) {
    return '$first and $second';
  }

  @override
  String repeatWeekdayListStart(String first, String rest) {
    return '$first, $rest';
  }

  @override
  String repeatMonthDayListPair(String first, String second) {
    return '$first and $second';
  }

  @override
  String repeatMonthDayListStart(String first, String rest) {
    return '$first, $rest';
  }

  @override
  String repeatYearlyMonthValue(String month, String monthKey) {
    String _temp0 = intl.Intl.selectLogic(monthKey, {'other': '$month'});
    return '$_temp0';
  }

  @override
  String repeatYearlyMonthDayListPair(String first, String second) {
    return '$first and $second';
  }

  @override
  String repeatYearlyMonthDayListStart(String first, String rest) {
    return '$first, $rest';
  }

  @override
  String repeatYearlyMonthListPair(String first, String second) {
    return '$first and $second';
  }

  @override
  String repeatYearlyMonthListStart(String first, String rest) {
    return '$first, $rest';
  }

  @override
  String repeatYearlyOnMonthDaySummary(
    String frequency,
    String month,
    String day,
  ) {
    return '$frequency on $month $day';
  }

  @override
  String repeatYearlyOnMonthDaysSummary(
    String frequency,
    String month,
    String days,
  ) {
    return '$frequency on days $days of $month';
  }

  @override
  String repeatYearlyInMonthsOnMonthDaySummary(
    String frequency,
    String months,
    String day,
  ) {
    return '$frequency on day $day of $months';
  }

  @override
  String repeatYearlyInMonthsOnMonthDaysSummary(
    String frequency,
    String months,
    String days,
  ) {
    return '$frequency on days $days of $months';
  }

  @override
  String repeatYearlyOnOrdinalSummary(
    String frequency,
    String month,
    String position,
    String days,
  ) {
    String _temp0 = intl.Intl.selectLogic(position, {
      'first': 'on the first $days of $month',
      'second': 'on the second $days of $month',
      'third': 'on the third $days of $month',
      'fourth': 'on the fourth $days of $month',
      'fifth': 'on the fifth $days of $month',
      'secondToLast': 'on the second to last $days of $month',
      'last': 'on the last $days of $month',
      'other': 'on $days of $month',
    });
    return '$frequency $_temp0';
  }

  @override
  String repeatYearlyInMonthsOnOrdinalSummary(
    String frequency,
    String months,
    String position,
    String days,
  ) {
    String _temp0 = intl.Intl.selectLogic(position, {
      'first': 'on the first $days of $months',
      'second': 'on the second $days of $months',
      'third': 'on the third $days of $months',
      'fourth': 'on the fourth $days of $months',
      'fifth': 'on the fifth $days of $months',
      'secondToLast': 'on the second to last $days of $months',
      'last': 'on the last $days of $months',
      'other': 'on $days of $months',
    });
    return '$frequency $_temp0';
  }

  @override
  String get searchFilters => 'Search filters';

  @override
  String get searchType => 'Type';

  @override
  String get searchDate => 'Date';

  @override
  String get searchAnyDate => 'Any date (downloaded data)';

  @override
  String get eventLink => 'Event link';

  @override
  String get eventLinkOpenFailed => 'Could not open the link.';

  @override
  String get scheduleRangeIncomplete =>
      'Some events could not be checked. Showing downloaded data.';

  @override
  String get searchThisWeek => 'This week';

  @override
  String get searchCustomRange => 'Custom range';

  @override
  String get searchTaskStatus => 'Task status';

  @override
  String get searchTaskDue => 'Task due';

  @override
  String get searchAnyDueState => 'Any due state';

  @override
  String get searchNoDueDate => 'No due date';

  @override
  String get searchPerson => 'Person';

  @override
  String get searchSources => 'Sources';

  @override
  String get searchClearFilters => 'Clear filters';

  @override
  String get searchFiltersAction => 'Filters';

  @override
  String get searchNoSources => 'No sources are visible';

  @override
  String get searchClearText => 'Clear text';

  @override
  String get openSharedCalendar => 'Open shared primary calendar';

  @override
  String get manageCalendarSharing => 'Manage calendar sharing';

  @override
  String get shareRecipientEmail => 'Recipient email';

  @override
  String get shareRole => 'Access role';

  @override
  String get addCalendarShare => 'Add access';

  @override
  String get sharingRefreshFailed =>
      'The sharing change succeeded, but the permission list could not be refreshed. Retry the list before making another change.';

  @override
  String get sharingRateLimited =>
      'Sharing is temporarily rate-limited. Try again when the wait ends.';

  @override
  String get attachmentUploadRateLimited =>
      'Attachment upload is temporarily rate-limited. Try again when the wait ends.';

  @override
  String get sharingPermissionUnavailable =>
      'Sharing permissions are unavailable for this calendar.';

  @override
  String get calendarShareFreeBusy => 'Free/busy only';

  @override
  String get calendarShareLimitedRead => 'Read limited details';

  @override
  String get calendarShareRead => 'Read all details';

  @override
  String get calendarShareWrite => 'Edit events';

  @override
  String get calendarShareWriteWithoutPrivate => 'Edit without private details';

  @override
  String get calendarShareOwner => 'Owner';

  @override
  String get eventLabel => 'Event label';

  @override
  String get loadOutlookCategories => 'Load Outlook categories';

  @override
  String get outlookCategoriesUnavailable =>
      'Outlook categories are unavailable; existing assignments are preserved.';

  @override
  String get googleEventType => 'Event type';

  @override
  String get googleRegularEvent => 'Regular event';

  @override
  String get googleFocusTime => 'Focus time';

  @override
  String get googleOutOfOffice => 'Out of office';

  @override
  String get googleWorkingLocation => 'Working location';

  @override
  String get googleDeclineInvitations => 'Decline overlapping invitations';

  @override
  String get googleDeclineNone => 'Do not decline';

  @override
  String get googleDeclineNew => 'Decline new invitations';

  @override
  String get googleDeclineAll => 'Decline all conflicting invitations';

  @override
  String get googleDeclineMessage => 'Decline message';

  @override
  String get googleChatStatus => 'Chat status';

  @override
  String get googleChatAvailable => 'Available';

  @override
  String get googleChatDoNotDisturb => 'Do not disturb';

  @override
  String get googleWorkAtHome => 'Home';

  @override
  String get googleWorkAtOffice => 'Office';

  @override
  String get googleWorkAtCustomLocation => 'Custom location';

  @override
  String get googleWorkLocationLabel => 'Location label';

  @override
  String get googleStatusPrimaryOnly =>
      'Google status events require your primary Google calendar.';

  @override
  String unknownEventLabel(String id) {
    return 'Unknown label ($id)';
  }

  @override
  String get calendarOwnerEmail => 'Calendar owner email';

  @override
  String registrationSetupTitle(String provider) {
    return 'Set up $provider';
  }

  @override
  String get registrationSetupGuide => 'Setup guide';

  @override
  String get registrationMicrosoftInstructions =>
      'Use a public app registration in an Entra tenant that permits registration. Enter its Application/client ID and supported account audience. No client secret is required.';

  @override
  String get registrationImportGoogle => 'Import Google OAuth credentials';

  @override
  String get registrationValidate => 'Validate registration';

  @override
  String get registrationAuthorize => 'Authorize in browser';

  @override
  String get registrationClientId => 'Application (client) ID';

  @override
  String get registrationTenantId => 'Tenant ID';

  @override
  String get registrationAudience => 'Supported accounts';

  @override
  String get registrationBothAudience => 'Personal and organizational accounts';

  @override
  String get registrationOrganizationAudience => 'Organizational accounts';

  @override
  String get registrationPersonalAudience => 'Personal accounts';

  @override
  String get registrationTenantAudience => 'One organizational tenant';

  @override
  String registrationSummary(String clientId) {
    return 'Registration: $clientId';
  }

  @override
  String get registrationMigrate => 'Migrate now';

  @override
  String get registrationReplace => 'Replace registration';

  @override
  String registrationRetirementNotice(String provider, String setup) {
    return 'This account uses an original $provider registration reserved for existing accounts. To replace it, set up $setup and reconnect this account. Your existing calendars, tasks, and local changes will be preserved.';
  }

  @override
  String get registrationContinue => 'Continue using this account';

  @override
  String get registrationGoogleProject => 'Google Cloud project';

  @override
  String get registrationMicrosoftApp => 'Microsoft app registration';

  @override
  String get registrationUserOwned => 'User-provided registration';

  @override
  String get registrationShared => 'Shared registration (transition)';

  @override
  String get registrationUnresolved =>
      'Registration provenance is unresolved. Account data is preserved.';

  @override
  String get registrationOfficialDocumentation => 'Official documentation';

  @override
  String registrationAndroidIdentity(
    String packageName,
    String signatureHash,
    String redirectUri,
  ) {
    return 'Package: $packageName\nSignature hash: $signatureHash\nRedirect URI: $redirectUri';
  }

  @override
  String get oauthRegistrationRejected =>
      'Check the client type, supported accounts, permissions, and redirect in your registration. Select the configuration again if it was imported.';

  @override
  String get oauthAuthorizationCodeUnusable =>
      'This authorization attempt could not be completed. Start authorization again; your existing connection is preserved.';

  @override
  String get oauthPermissionRefused =>
      'Authorization was refused or required permissions were not granted. Try again and grant the required permissions.';

  @override
  String get oauthProviderThrottled =>
      'The provider is limiting requests. Wait before trying again; your existing connection is preserved.';

  @override
  String get oauthProviderTemporaryFailure =>
      'Authorization could not complete because of a temporary provider problem. Try again; your existing connection is preserved.';

  @override
  String get oauthAuthorizationTimedOut =>
      'Authorization timed out. Try again; select a fresh configuration if it was imported.';

  @override
  String get oauthWrongAccount =>
      'Authorize the account selected for reconnection. Your existing connection is preserved.';

  @override
  String get oauthSecureStorageUnavailable =>
      'Secure storage is unavailable. Restore access to secure storage and try again.';

  @override
  String get oauthRevokedRemovalIncomplete =>
      'Remote authorization was revoked, but account cleanup could not finish. Restart BusyMax to retry local recovery.';

  @override
  String get addAccount => 'Add account';

  @override
  String get registrationConnect => 'Connect';

  @override
  String get registrationBack => 'Back';

  @override
  String get registrationReplaceGoogle => 'Replace Desktop OAuth JSON';

  @override
  String get registrationSelectedConfiguration => 'Selected configuration';

  @override
  String get registrationDirectoryId => 'Directory (tenant) ID';

  @override
  String get registrationInvalidId => 'Enter a valid UUID.';

  @override
  String get registrationExpired =>
      'This configuration expired. Import it again or edit the registration fields before connecting.';

  @override
  String get registrationOwnProjectRequired =>
      'Choose a registration from your own project or tenant.';

  @override
  String get registrationSetupFailed => 'Setup could not complete. Try again.';

  @override
  String get registrationLinkFailed =>
      'Could not open the link. Check your browser and try again.';

  @override
  String get registrationPermissions => 'Permissions';

  @override
  String get registrationDesktopClient => 'Desktop application';

  @override
  String get registrationOpenGoogleConsole => 'Open Google Cloud Console';

  @override
  String get registrationGoogleAudienceHelp =>
      'Google publishing and test-user requirements';

  @override
  String get registrationDesktopHelp => 'Desktop app registration instructions';

  @override
  String get registrationOpenEntra => 'Open Microsoft Entra admin center';

  @override
  String get registrationGuideGoogleProject =>
      'Open Google Cloud Console. Use the project selector at the top to select your own project, or choose New project, enter a name and select Create. Keep that project selected for the remaining steps.';

  @override
  String get registrationGuideGoogleClient =>
      'Desktop application → Desktop app → JSON → Import Google OAuth credentials → Connect';

  @override
  String get registrationGuideMicrosoftApp =>
      'Sign in to Microsoft Entra admin center. Use Settings to select a tenant where you can register applications. Open Entra ID → App registrations → New registration. Enter BusyMax as the Name, then choose the supported account types in the next step. If registration is blocked, ask your tenant administrator for access.';

  @override
  String get registrationGuideMicrosoftRedirect =>
      'In your registration, open Authentication → Add a platform → Mobile and desktop applications. Select or enter the redirect URI below, then select Configure to save it. BusyMax uses your system browser. No client secret is required.';

  @override
  String get registrationGuideMicrosoftPermissions =>
      'Open API permissions → Add a permission → Microsoft Graph → Delegated permissions. Search for and select each scope below, then select Add permissions. Keep User.Read if it is already present. If your organization requires administrator consent, ask an administrator to use Grant admin consent for your tenant.';

  @override
  String get registrationGuideMicrosoftConnect =>
      'Select Back to return to the form. Paste Application (client) ID and select the same Supported accounts as the registration. For One organizational tenant, also paste Directory (tenant) ID. Select Connect and sign in to the intended account in your browser. BusyMax checks the fields locally; Microsoft requests your permission during browser sign-in.';

  @override
  String get registrationGoogleImportFailed =>
      'Could not import this file. Select a valid Desktop OAuth JSON. Any previous valid selection is kept.';

  @override
  String get registrationGoogleSetupInstructions => 'Google setup instructions';

  @override
  String get registrationMicrosoftSetupInstructions =>
      'Microsoft setup instructions';

  @override
  String get registrationDesktopConfiguration => 'Desktop OAuth configuration';

  @override
  String get registrationNoFileSelected => 'No file selected';

  @override
  String get registrationChooseFile => 'Choose file…';

  @override
  String get registrationReplaceFile => 'Replace…';

  @override
  String get registrationGoogleIntroduction =>
      'Choose the Desktop OAuth JSON from your own Google Cloud project.';

  @override
  String get registrationMicrosoftIntroduction =>
      'Enter the details of your own Microsoft app registration.';

  @override
  String get registrationSetupInstructions => 'Setup instructions';

  @override
  String get registrationInstructionsDescription =>
      'Create the configuration needed to connect your account.';

  @override
  String get registrationEnableApis => 'Enable Calendar and Tasks';

  @override
  String get registrationConsentScreen => 'Configure the consent screen';

  @override
  String get registrationAppName => 'App name';

  @override
  String get registrationScopes => 'Scopes';

  @override
  String get registrationRedirectUri => 'Redirect URI';

  @override
  String get registrationOpenApiLibrary => 'Open Google API Library';

  @override
  String get registrationOpenBranding => 'Open Google Auth Platform Branding';

  @override
  String get registrationOpenDataAccess =>
      'Open Google Auth Platform Data Access';

  @override
  String get registrationOpenClients => 'Open Google Auth Platform Clients';

  @override
  String get registrationOpenEntraAuthentication =>
      'Open Entra app registrations for Authentication';

  @override
  String get registrationOpenEntraPermissions =>
      'Open Entra app registrations for API permissions';

  @override
  String get registrationCopy => 'Copy';

  @override
  String get registrationCopyAll => 'Copy all';

  @override
  String get registrationGuideGoogleApis =>
      'Enable the Calendar or Tasks API for each service you select. Approve only the selected scopes.';

  @override
  String get registrationGuideMicrosoftAudience =>
      'Under Supported account types, choose Personal accounts only for a personal account, Multiple Entra ID tenants for organizational accounts, Any Entra ID Tenant + Personal Microsoft accounts for both, or Single tenant only for this directory. Select Register. In Overview, copy Application (client) ID; for one tenant, also copy Directory (tenant) ID. Use the matching Supported accounts choice in BusyMax.';

  @override
  String get registrationConnectBusyMax => 'Connect with BusyMax';

  @override
  String get registrationRecommended => 'Recommended';

  @override
  String get registrationOtherMethods => 'Other connection methods';

  @override
  String get registrationMicrosoftCustom => 'Custom app registration';

  @override
  String get registrationMethodsIntroduction =>
      'Choose how to connect your account.';

  @override
  String get registrationCustomDescription =>
      'Use a registration that you manage.';

  @override
  String get registrationSharedUnavailable =>
      'BusyMax connection is unavailable in this build. You can use another connection method below.';

  @override
  String get registrationBusyMaxManaged => 'BusyMax-managed registration';

  @override
  String get registrationBranding => 'Configure branding and domains';

  @override
  String get registrationPublishing => 'Publish for normal use';

  @override
  String get registrationOpenAudience => 'Open Google Auth Platform Audience';

  @override
  String get registrationGuideWorkspaceProject =>
      'Ask your administrator for the Desktop OAuth JSON, or open Google Cloud Console and select a project owned by your Google Workspace organization. To create one, open Manage resources → Create project, enter Project name, choose your organization or one of its folders in Parent resource and select Create. Select that project for the remaining steps. Creation needs Project Creator access; configuring OAuth needs OAuth Config Editor, and enabling APIs needs Service Usage Admin or equivalent permissions. Ask the administrator if blocked.';

  @override
  String get registrationGuideGoogleBranding =>
      'In Branding → App domain, add your project’s authorized domains before entering its homepage, privacy-policy and terms-of-service URLs, then Save. External production apps need these links. Use domains you own; complete Search Console ownership verification when Google requires brand verification. BusyMax’s product privacy link below does not establish ownership of busystack.org for your project.';

  @override
  String get registrationGuideGooglePublishing =>
      'In Audience, select Publish app and confirm In production. Do not leave normal use in Testing: these Calendar/Tasks authorizations and refresh tokens expire after seven days. Publishing and verification are separate. Personal use with fewer than 100 users can be exempt from verification, with unverified-app warnings and a user cap; broader distribution may require brand and scope approval. Production authorizations can still expire or be revoked.';

  @override
  String get registrationGuideWorkspacePermissions =>
      'Review the scopes below with your administrator. Internal apps do not need a consent-screen scope listing. If your administrator requests one, open Data Access → Add or remove scopes, add these values, then Update and Save. Administrator controls can still restrict authorization.';

  @override
  String get registrationGuideMicrosoftOptionalPermissions =>
      'Shared-calendar and category permissions are requested separately when those optional features are enabled; do not add them to the required setup above.';

  @override
  String get registrationGuideWorkspaceAudience =>
      'Go to Google Auth Platform → Branding. If setup has not started, select Get started. Enter BusyMax as the App name, choose your own User support email and select Next. In Audience, choose Internal. Select Next, enter your email under Contact Information and select Next. Accept the User Data Policy, then select Continue and Create. If already configured, review Branding and Audience.\n\nInternal allows only accounts in the project’s parent organization, subject to administrator controls. No test-user list is needed. BusyMax cannot verify these console settings from the downloaded JSON.';

  @override
  String get contactsTitle => 'Contacts';

  @override
  String get contactsLinkedDescription =>
      'Use cached contacts from this account when adding event guests.';

  @override
  String get contactsEnableSuggestions => 'Enable contact suggestions';

  @override
  String get contactsReadOnlyUse =>
      'Read-only contacts for attendee suggestions';

  @override
  String get contactsReadPermissionDescription =>
      'Requests read-only contact access';

  @override
  String get contactsSuggestionsEnabled => 'Contact suggestions enabled';

  @override
  String get contactsNeedsAttention => 'Contacts need attention';

  @override
  String get contactsDisableForAccount => 'Disable contacts for this account';

  @override
  String get contactsOnlyDescription =>
      'These sources are independent of calendar and task accounts.';

  @override
  String get contactsAddCardDav => 'Add CardDAV contacts';

  @override
  String get contactsAddNextcloud => 'Add Nextcloud contacts';

  @override
  String get contactsUseForAttendees => 'Use for attendee suggestions';

  @override
  String get contactsServerUrlLabel => 'HTTPS server URL';

  @override
  String get contactsUsernameLabel => 'Username';

  @override
  String get contactsPasswordLabel => 'Password';

  @override
  String get accountReconnectRequired =>
      'This account needs to be reconnected to resume synchronization.';

  @override
  String get googleReconnectRequired =>
      'Your Google account needs to be reconnected to resume calendar and task synchronization.';

  @override
  String get reconnectGoogleAccount => 'Reconnect Google account';

  @override
  String get reconnectAccount => 'Reconnect this account';

  @override
  String reconnectSelectedAccount(String account) {
    return 'Reconnect $account. Your calendars, tasks and pending local changes will be preserved.';
  }

  @override
  String get googleIdentityUnverified =>
      'The identity of this older Google connection could not be verified. Its calendars, tasks and pending changes are preserved. Add a separate Google connection to synchronize safely. Pending changes will remain with the original account.';

  @override
  String get addSeparateGoogleAccount => 'Add a separate Google connection';

  @override
  String seriesPatternChangeConfirmation(String before, String after) {
    return 'This changes the recurrence pattern and may add or remove dates.\n\nCurrent: $before\nProposed: $after\n\nSave this pattern?';
  }

  @override
  String get connectedAccounts => 'Connected accounts';

  @override
  String get contactsIndependentAccounts => 'Independent contact accounts';

  @override
  String get contactsNextcloudReuse =>
      'Contact suggestions reuse this account’s existing credential through the read-only contacts integration.';

  @override
  String get contactsRetrySync => 'Retry contacts sync';

  @override
  String get contactsPreferenceFailed =>
      'Could not save contact source preference';

  @override
  String get contactsSuggestionsDisabled => 'Contact suggestions disabled';

  @override
  String get contactsSyncFailed =>
      'Contacts could not sync. Retry, or reconnect if authorization has expired.';

  @override
  String get registrationRecoveryDescription =>
      'The saved registration or its credential binding is unavailable or rejected. Explicitly replace the registration for this account to recover; existing data is preserved.';

  @override
  String get revalidateAccount => 'Revalidate connection';

  @override
  String get openSharedPrimaryDescription =>
      'Opens the specified owner’s primary calendar. Other shared calendars are discovered through ordinary account synchronization.';

  @override
  String get showInBusyMax => 'Show in BusyMax';

  @override
  String get showInGoogleCalendarList => 'Show in Google’s calendar list';

  @override
  String get googleVisibilityHelp =>
      'BusyMax selection is local. Google visibility changes your calendar list on Google; hidden calendars cannot be displayed in BusyMax.';

  @override
  String get primaryCalendarVisibilityExplanation =>
      'Google’s primary calendar stays in its calendar list.';

  @override
  String get accountsLoading => 'Loading accounts…';

  @override
  String get accountsLoadFailed =>
      'Accounts could not be loaded. Retry opening Accounts.';

  @override
  String get collectionsLoading => 'Loading collections…';

  @override
  String get collectionsLoadFailed =>
      'Collections could not be loaded. Cached data is retained; retry synchronization.';

  @override
  String get collectionsNotDiscovered =>
      'Discovery has not completed. Refresh or reconnect this account.';

  @override
  String get collectionsEmpty => 'No collections found.';

  @override
  String get accountReadyToSync => 'Ready to sync';

  @override
  String get accountSyncProblem => 'Synchronization needs attention';

  @override
  String get accountServiceUnreachable => 'Could not reach the service';

  @override
  String get accountSyncDetails => 'Synchronization details';

  @override
  String get accountReconnectStatus => 'Reconnect required';

  @override
  String get accountRegistrationStatus => 'Registration needs attention';

  @override
  String get collectionsUnavailable => 'Collections unavailable';

  @override
  String get accountContactSuggestions =>
      'Suggest guests from this account’s contacts';

  @override
  String get accountLoadingSignInSettings => 'Loading sign-in settings…';

  @override
  String get contactsNoAddressBooks => 'No address books available';

  @override
  String get contactsSourcesUnavailable => 'Could not load address books';

  @override
  String get syncNoRecord => 'No successful sync time recorded';

  @override
  String get cachedSyncError => 'Sync failed; cached data may be out of date.';

  @override
  String get calendarRemotePending => 'Google visibility change pending';

  @override
  String get calendarRemoteFailed =>
      'Google visibility change failed. Google’s last confirmed state is shown. BusyMax still follows the pending change. Retry or discard it.';

  @override
  String discardCalendarSettingsConfirmation(String calendar, String settings) {
    return 'Discard the pending changes to “$calendar”?\n\nThese settings will return to their previous values:\n$settings\n\nYour BusyMax calendar selection is kept. No changes will be sent to Google.';
  }

  @override
  String get sharedCalendarUnavailable =>
      'Access unavailable; showing cached data. Retry synchronization or remove from your calendar list.';

  @override
  String get invalidCollectionColor =>
      'Enter a six- or eight-digit hexadecimal color, starting with #.';

  @override
  String get invalidCollectionOrder => 'Enter a whole number.';

  @override
  String get invalidCollectionTimezone =>
      'Enter a valid calendar timezone document containing VTIMEZONE and TZID.';

  @override
  String get invalidCollectionValue => 'Correct this value before saving.';

  @override
  String get accountAlreadyConnected =>
      'This account is already connected. Use its Reconnect action.';

  @override
  String get nextcloudRemovalAuthorizationDescription =>
      'BusyMax will also try to revoke this account’s Nextcloud app password. Local removal can succeed even if that revocation fails.';

  @override
  String get dailySummaryTime => 'Daily summary time';

  @override
  String get reminderTimeInPast =>
      'Choose the current minute or a future reminder time.';

  @override
  String get notificationsBlocked =>
      'Android is blocking notifications or a notification category. Your reminders are saved. Review system notification settings.';

  @override
  String get notificationsAllowed =>
      'System settings allow BusyMax notifications.';

  @override
  String get notificationsUnknown =>
      'Notification delivery status is unavailable. Review system settings.';

  @override
  String get notificationExactAlarms => 'Exact alarm access is enabled.';

  @override
  String get notificationInexactAlarms =>
      'Exact alarm access is unavailable. Android may deliver reminders later.';

  @override
  String get dailySummaryScope => 'All accounts';

  @override
  String get notificationsSystemBlocked =>
      'System notification settings are blocking BusyMax. Your reminders are saved.';

  @override
  String get notificationItemUnavailable =>
      'This reminder is no longer available. The item may have changed or been removed.';

  @override
  String clearCompletedGoogleConfirmation(
    String list,
    String account,
    int count,
  ) {
    return 'Clear completed tasks in “$list” ($account)?\n\nGoogle Tasks will clear or hide completed items. Currently completed: $count.';
  }

  @override
  String clearCompletedNextcloudConfirmation(
    String list,
    String account,
    int count,
  ) {
    return 'Delete $count closed root task trees from “$list” ($account)?\n\nTheir descendants will also be deleted.';
  }

  @override
  String get taskMoveAfterSaveFailed =>
      'Your edits were saved, but the task could not be moved. Retry the move.';

  @override
  String get taskDraftConflict =>
      'This task changed since you opened it. Your edits are retained. Review the latest task before retrying.';

  @override
  String get taskUnavailableDraftRetained =>
      'This task is unavailable. Your unsaved changes are retained.';

  @override
  String get taskDurationRequiresStart =>
      'Set a deadline before removing the start of a task with a duration.';

  @override
  String get privateServerCertificates => 'Private server certificates';

  @override
  String get reviewServerCertificate => 'Review server certificate';

  @override
  String get certificateStandard => 'Standard HTTPS';

  @override
  String get certificatePrivateCa => 'Private certificate authority';

  @override
  String get certificatePinnedLeaf => 'Pinned self-signed certificate';

  @override
  String get certificateImportCa => 'Import private CA';

  @override
  String get certificateReplacePin => 'Review a replacement pin';

  @override
  String get certificateUseStandard => 'Return to standard HTTPS';

  @override
  String get certificateApprove => 'Approve this certificate policy';

  @override
  String get certificateReject => 'Reject';

  @override
  String get certificatePrevious => 'Previously approved certificates';

  @override
  String get certificateInvalid =>
      'Invalid certificate or private CA configuration';

  @override
  String get certificateFirstUseWarning =>
      'Encryption alone does not establish server identity on first use. Compare the SHA-256 fingerprint through an independently trusted administrator channel before approval.';

  @override
  String get certificateRenewalHelp =>
      'Prefer a private CA: server certificates may renew under it. A pinned leaf requires explicit review for every certificate change, even with the same key. Public certificates renew normally.';

  @override
  String get certificateBrowserBoundary =>
      'Browser authorization remains external. BusyMax approval does not configure browser trust; your browser must trust the server separately.';

  @override
  String certificateDetails(
    String subject,
    String issuer,
    String notBefore,
    String notAfter,
    String fingerprint,
  ) {
    return 'Subject: $subject\nIssuer: $issuer\nValid from: $notBefore\nValid until: $notAfter\nSHA-256 fingerprint: $fingerprint';
  }

  @override
  String certificateFailure(String reason) {
    String _temp0 = intl.Intl.selectLogic(reason, {
      'approvalRequired': 'Approval required',
      'pinMismatch': 'Pinned certificate changed',
      'expired': 'Certificate expired',
      'notYetValid': 'Certificate not yet valid',
      'hostnameMismatch': 'Certificate hostname mismatch',
      'invalidPolicy': 'Invalid private CA configuration',
      'ineligible': 'Certificate is ineligible',
      'verificationFailed': 'TLS verification failed',
      'other': 'TLS verification failed',
    });
    return '$_temp0';
  }

  @override
  String get addCalDavAccount => 'Add CalDAV account';

  @override
  String get caldavServerUrl => 'Server URL';

  @override
  String get caldavUsername => 'Username';

  @override
  String get caldavPassword => 'Password or app password';

  @override
  String get caldavInvalidServerUrl =>
      'Enter an HTTPS URL without credentials, query, or fragment.';

  @override
  String get caldavHttpsHelp =>
      'Enter the HTTPS server URL or a direct CalDAV endpoint. Your password is stored securely.';

  @override
  String get davPermissionsUnknown =>
      'The server has not advertised permissions. Requested changes will be checked by the server.';

  @override
  String get localNetworkAccessRequired => 'Local network access required';

  @override
  String get localNetworkAccessRecovery =>
      'To reach this server, allow BusyMax access to nearby devices in Android Settings, then try again.';

  @override
  String get taskReminderRequiresAnchor =>
      'Adjust the relative reminder before removing its start or deadline.';

  @override
  String get attachmentInvalidOrTooLarge =>
      'This attachment is invalid or exceeds the size limit.';

  @override
  String get moveEvent => 'Move event';

  @override
  String get agendaLoadMoreDays => 'Load more days';

  @override
  String get journals => 'Journals';

  @override
  String get newJournalEntry => 'New journal entry';

  @override
  String get newJournalSource => 'New journal';

  @override
  String get editJournalEntry => 'Edit journal entry';

  @override
  String get noScheduleItems => 'No events, tasks, or journal entries';

  @override
  String get newJournal => 'New entry';

  @override
  String get newJournalCollection => 'New journal collection';

  @override
  String get journalEditorSource => 'Journal';

  @override
  String get journalCollection => 'Journal collection';

  @override
  String get untitledJournal => 'Untitled entry';

  @override
  String get journalNoEntries => 'No journal entries found.';

  @override
  String get journalOperationFailed => 'The journal operation failed.';

  @override
  String get journalPendingRecovery =>
      'This pending journal contains competing versions of the same occurrence. Choose one version for each occurrence before sending. You can export the original request as a recovery bundle.';

  @override
  String get journalRecoveryUncertain =>
      'The original request may have reached the server. Repair is available once the server confirms that the original request is safe to replace. You can still export the recovery bundle.';

  @override
  String get journalCheckRecovery => 'Check server before repair';

  @override
  String get journalExportRecovery => 'Export recovery bundle (JSON)';

  @override
  String get journalReapplyReviewedUpdate => 'Queue reviewed journal';

  @override
  String get journalCollectionExportRecovery =>
      'Entries awaiting recovery were left out of the calendar export. Find an affected journal entry in Search to review or export its pending request.';

  @override
  String get journalDraftSaved => 'Draft saved on this device';

  @override
  String get journalDraftWriteFailed =>
      'The journal draft could not be saved on this device.';

  @override
  String get journalDraftStale =>
      'The journal changed after you started this draft. You can copy your edits before discarding the draft and reopening the entry.';

  @override
  String get journalEditOccurrence => 'Edit this occurrence';

  @override
  String get journalEditFuture => 'Edit this and future occurrences';

  @override
  String get journalDeleteOccurrence => 'Delete this occurrence';

  @override
  String get journalCancelFuture => 'Cancel this and future occurrences';

  @override
  String get journalDeleteFuture => 'Delete this and future occurrences';

  @override
  String get journalMove => 'Move journal entry';

  @override
  String get journalExportCollection => 'Export journal collection';

  @override
  String get journalDeleteCollection => 'Delete collection';

  @override
  String get journalDeleteCollectionConfirmation =>
      'Permanently delete this collection and all its contents?';

  @override
  String get journalCollectionHasDrafts =>
      'Save or discard the journal drafts in this collection before deleting it.';

  @override
  String get journalDetails => 'Journal details';

  @override
  String get journalDetailField => 'Journal field';

  @override
  String get journalAddField => 'Add field';

  @override
  String get journalAddParameter => 'Add parameter';

  @override
  String get journalParameterName => 'Parameter name';

  @override
  String get journalParameterValues => 'Parameter values, one per line';

  @override
  String get journalPickDate => 'Pick date';

  @override
  String get journalPickTime => 'Pick time';

  @override
  String get journalDated => 'Dated entries';

  @override
  String get journalDate => 'Date';

  @override
  String get journalSeriesDateModeNotice =>
      'Changing a series time mode keeps its local dates and clock times. For an all-day series, the chosen time is applied to every original date.';

  @override
  String get journalEntry => 'Journal Entry';

  @override
  String get journalStatusDraft => 'Draft';

  @override
  String get journalStatusFinal => 'Final';

  @override
  String get journalEditingUnavailable =>
      'Editing is unavailable for this entry.';

  @override
  String get journalStatus => 'Status';

  @override
  String get journalAddDescription => 'Add description';

  @override
  String get journalRemoveDescription => 'Remove description';

  @override
  String get journalDuplicate => 'Duplicate entry';

  @override
  String get journalDeleteSeries =>
      'Delete the entire entry and its recurrence?';

  @override
  String get journalFloatingTime => 'Local time';

  @override
  String get journalZonedTime => 'Time with a time zone';

  @override
  String get journalRetainedDrafts => 'Local journal drafts';

  @override
  String get journalDiscardConfirmation =>
      'This discards unsaved edits to this journal entry.';

  @override
  String get journalActionUsesSavedEntry =>
      'This action uses the saved entry. Your unsaved edits will be kept in the local draft.';

  @override
  String get journalStatusUnspecified => 'Not specified';

  @override
  String get journalStatusCancelled => 'Cancelled';

  @override
  String get journalDescriptionSettings => 'Description settings';

  @override
  String get journalDescriptionLanguage => 'Language';

  @override
  String get journalAlternateRepresentation => 'Alternate representation';

  @override
  String get journalRelatedItems => 'Related items';

  @override
  String get journalInspectOccurrences => 'Find an occurrence';

  @override
  String get journalTechnicalDetails => 'Technical details';

  @override
  String get journalStoredProperties => 'Stored properties';

  @override
  String get journalAdditionalProperties => 'Additional properties';

  @override
  String get journalAdditionalComponents => 'Additional structured components';

  @override
  String get journalPropertyType => 'Property type';

  @override
  String get journalComponentType => 'Component type';

  @override
  String get journalAddProperty => 'Add property';

  @override
  String get journalAddComponent => 'Add component';

  @override
  String get journalPersonSearch => 'Name or email';

  @override
  String get journalParticipants => 'Participants';

  @override
  String get participantName => 'Participant name';

  @override
  String get participantDescription => 'Participant description';

  @override
  String get participantUrl => 'Participant URL';

  @override
  String get reportAssignmentProgress => 'Report progress';

  @override
  String get assignmentProgressPercent => 'Progress (0–100%)';

  @override
  String get participantCalendarAddress => 'Calendar address';

  @override
  String get participantType => 'Participant type';

  @override
  String get invalidCalendarAddress =>
      'Enter a calendar address or an email address.';

  @override
  String get attendeeRole => 'Participation role';

  @override
  String get attendeeChair => 'Chair';

  @override
  String get attendeeNonParticipant => 'Non-participant';

  @override
  String get journalEditParticipant => 'Edit participant';

  @override
  String get journalAddParticipant => 'Add participant';

  @override
  String get journalTimeReference => 'Time reference';

  @override
  String get refreshJournal => 'Refresh journal';

  @override
  String get journalColor => 'Journal color';

  @override
  String get journalAddRelatedItem => 'Add related item';

  @override
  String get journalChangeRelatedItem => 'Change related item';

  @override
  String get journalResumeImport => 'Resume import';

  @override
  String get registrationPersonalOnboarding =>
      'For individual use, start on the Personal mode onboarding page. Choose Create a new project if the project picker appears. Google names the new project automatically.';

  @override
  String get registrationPersonalClientForm =>
      'Choose Desktop app, enter a client name, leave Use this client for an AI-powered agent unchecked, accept the applicable policy, and select Continue.';

  @override
  String get registrationGoogleDownloadJson =>
      'In OAuth client created, click Download JSON before closing the dialog. Keep the file private and outside source control. Google will not show the full secret again after you close it.';

  @override
  String get registrationGoogleApiChoices =>
      'In the API Library, enable Google Calendar API for Calendar and Google Tasks API for Tasks. Enable People API only for optional read-only Contacts.';

  @override
  String get registrationGoogleScopeSelection =>
      'Open Data Access → Add or remove scopes. Keep openid, email and profile (email and profile may appear as userinfo.email and userinfo.profile). Add the exact Calendar and Tasks scopes for the services you want. Add contacts.readonly only for Contacts. Filter matches partial names, so compare the full scope and select only exact matches. Click Update, then Save on Data Access.';

  @override
  String get registrationGoogleConnectServices =>
      'Back in BusyMax, choose Import Google OAuth credentials and select the JSON. Choose Calendar, Tasks or both, then Connect and approve those services in your browser. Enable read-only Contacts separately in account settings.';

  @override
  String get registrationGoogleAlternativeConfigurations =>
      'Alternative setups';

  @override
  String get registrationPersonalAccounts =>
      'To connect multiple Google accounts, create a separate Personal project and Desktop OAuth JSON while signed into each Google account. In BusyMax, use Add Google account to import each file and sign in as that project\'s creator.';

  @override
  String get registrationPersonalExemptions =>
      'Personal mode requires no OAuth verification, External publishing or test-user registration. The seven-day External Testing expiration does not apply. If Data Access shows a verification warning, check the project selector, then open Google Auth Platform → Audience and confirm the user type is Personal.';

  @override
  String get accountsAndSubscriptions => 'Accounts and Subscriptions';

  @override
  String get contactAccountsHeading => 'Contact Accounts';

  @override
  String get addContactAccount => 'Add Contact Account';

  @override
  String get subscribedCalendars => 'Subscribed Calendars';

  @override
  String get subscribeToCalendar => 'Subscribe to Calendar';

  @override
  String get calendarLink => 'Calendar link';

  @override
  String get showAllSources => 'Show all';

  @override
  String get hideAllSources => 'Hide all';

  @override
  String get generalSection => 'General';

  @override
  String get exportIcsFile => 'Export .ics file…';

  @override
  String get checkCalendarLink => 'Check link';

  @override
  String get subscriptionAutomaticReadOnly =>
      'Subscribed calendars update automatically. Their contents are read-only.';

  @override
  String get calendarColorCustom => 'Custom color…';
}
