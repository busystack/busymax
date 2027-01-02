// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: text_direction_code_point_in_literal, text_direction_code_point_in_comment
// Flutter 3.50 still generates delegates for the SDK Material and Cupertino types.
// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_et.dart';
import 'app_localizations_fa.dart';
import 'app_localizations_fi.dart';
import 'app_localizations_fr.dart';
import 'app_localizations_hi.dart';
import 'app_localizations_it.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_ko.dart';
import 'app_localizations_pl.dart';
import 'app_localizations_pt.dart';
import 'app_localizations_ru.dart';
import 'app_localizations_vi.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('de'),
    Locale('en'),
    Locale('es'),
    Locale('et'),
    Locale('fa'),
    Locale('fi'),
    Locale('fr'),
    Locale('hi'),
    Locale('it'),
    Locale('ja'),
    Locale('ko'),
    Locale('pl'),
    Locale('pt'),
    Locale('pt', 'PT'),
    Locale('ru'),
    Locale('vi'),
    Locale('zh'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  ];

  /// No description provided for @deviceCalendars.
  ///
  /// In en, this message translates to:
  /// **'Device calendars'**
  String get deviceCalendars;

  /// No description provided for @deviceCalendarWrite.
  ///
  /// In en, this message translates to:
  /// **'Allow calendar edits'**
  String get deviceCalendarWrite;

  /// No description provided for @deviceCalendarGuide.
  ///
  /// In en, this message translates to:
  /// **'Select calendars to cache. Avoid duplicates with connected accounts. Android handles server sync and reminders.'**
  String get deviceCalendarGuide;

  /// No description provided for @deviceCalendarUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Check calendar permissions and provider availability in Settings.'**
  String get deviceCalendarUnavailable;

  /// Shown after saving a device calendar event that starts outside the BusyMax projection. The two dates are UTC calendar dates. The first date is included and the end date is excluded.
  ///
  /// In en, this message translates to:
  /// **'Saved to your system calendar. BusyMax shows events on or after {firstDate} and before {endDate} (UTC).'**
  String deviceCalendarSavedOutsideWindow(DateTime firstDate, DateTime endDate);

  /// Shown after an interrupted save when BusyMax cannot tell whether Android Calendar Provider already created the event.
  ///
  /// In en, this message translates to:
  /// **'BusyMax could not confirm the previous save. Check your system calendar before creating a new event.'**
  String get deviceCalendarCreationUncertain;

  /// No description provided for @googleRetired.
  ///
  /// In en, this message translates to:
  /// **'Direct Google sync has ended. Export cached events, tasks and pending changes before removal. The JSON contains private data. Device calendars does not transfer pending changes or tasks.'**
  String get googleRetired;

  /// No description provided for @registrationPersonalGuide.
  ///
  /// In en, this message translates to:
  /// **'Only the Google account that created the Personal project can authorize it. You cannot change it to Internal or External.'**
  String get registrationPersonalGuide;

  /// No description provided for @davCollectionRemovalPartial.
  ///
  /// In en, this message translates to:
  /// **'Some items could not be deleted. The collection remains. Refresh before trying again.'**
  String get davCollectionRemovalPartial;

  /// No description provided for @caldavConflictDuplicationSchedulingWarning.
  ///
  /// In en, this message translates to:
  /// **'This item contains attendees. Duplicating it may cause the CalDAV server to send invitations or updates. Allow duplication?'**
  String get caldavConflictDuplicationSchedulingWarning;

  /// No description provided for @caldavTaskDuplicationSchedulingWarning.
  ///
  /// In en, this message translates to:
  /// **'This task or its subtasks contain attendees. Duplicating them may cause the CalDAV server to send invitations or task updates. Allow duplication?'**
  String get caldavTaskDuplicationSchedulingWarning;

  /// No description provided for @caldavSchedulingWarning.
  ///
  /// In en, this message translates to:
  /// **'This event has attendees. Saving or deleting it may cause your CalDAV server to notify participants when the change synchronizes.'**
  String get caldavSchedulingWarning;

  /// No description provided for @caldavNativeImport.
  ///
  /// In en, this message translates to:
  /// **'Import complete event and task resources. For items with attendees, the CalDAV server may send invitations or meeting updates. Existing UIDs are skipped unless you choose new copies. Unsupported resources are reported individually.'**
  String get caldavNativeImport;

  /// No description provided for @davInsufficientStorage.
  ///
  /// In en, this message translates to:
  /// **'The server has insufficient storage to create this collection.'**
  String get davInsufficientStorage;

  /// No description provided for @davCollectionPropertyRejected.
  ///
  /// In en, this message translates to:
  /// **'The server rejected a requested collection property.'**
  String get davCollectionPropertyRejected;

  /// No description provided for @davCollectionDiscoveryRequired.
  ///
  /// In en, this message translates to:
  /// **'Refresh this account to update its server capabilities and permissions.'**
  String get davCollectionDiscoveryRequired;

  /// No description provided for @caldavImportSchedulingWarning.
  ///
  /// In en, this message translates to:
  /// **'This file contains attendees. I allow this import, which may cause the CalDAV server to send invitations or meeting updates.'**
  String get caldavImportSchedulingWarning;

  /// No description provided for @nextcloudCanonicalServerReview.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud returned {canonical} for the server {entered}. Allow BusyMax to send the new app password to this address?'**
  String nextcloudCanonicalServerReview(String entered, String canonical);

  /// No description provided for @contactsAccountsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Could not load contact accounts'**
  String get contactsAccountsUnavailable;

  /// No description provided for @launchAtLoginManagedExternally.
  ///
  /// In en, this message translates to:
  /// **'BusyMax was launched by your desktop\'s startup settings. Remove its entry there, then quit and reopen BusyMax to use this switch.'**
  String get launchAtLoginManagedExternally;

  /// No description provided for @timeFormat.
  ///
  /// In en, this message translates to:
  /// **'Time format'**
  String get timeFormat;

  /// No description provided for @firstDayOfWeek.
  ///
  /// In en, this message translates to:
  /// **'First day of the week'**
  String get firstDayOfWeek;

  /// No description provided for @systemDefault.
  ///
  /// In en, this message translates to:
  /// **'System Default'**
  String get systemDefault;

  /// No description provided for @systemDefaultResolved.
  ///
  /// In en, this message translates to:
  /// **'System Default ({weekday})'**
  String systemDefaultResolved(String weekday);

  /// No description provided for @timeFormatTwelveHour.
  ///
  /// In en, this message translates to:
  /// **'12-hour'**
  String get timeFormatTwelveHour;

  /// No description provided for @timeFormatTwentyFourHour.
  ///
  /// In en, this message translates to:
  /// **'24-hour'**
  String get timeFormatTwentyFourHour;

  /// No description provided for @timeEndOfDay.
  ///
  /// In en, this message translates to:
  /// **'end of day'**
  String get timeEndOfDay;

  /// No description provided for @timePeriod.
  ///
  /// In en, this message translates to:
  /// **'Day period'**
  String get timePeriod;

  /// No description provided for @launchAtLoginReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not determine the launch-at-login state.'**
  String get launchAtLoginReadFailed;

  /// No description provided for @launchAtLoginUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Launch at login is unavailable on this system.'**
  String get launchAtLoginUnavailable;

  /// No description provided for @windowsStartupEnabledByPolicy.
  ///
  /// In en, this message translates to:
  /// **'Startup is enabled by your administrator and cannot be changed here.'**
  String get windowsStartupEnabledByPolicy;

  /// No description provided for @settingsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save settings. Your changes may be lost when BusyMax restarts.'**
  String get settingsSaveFailed;

  /// No description provided for @nextcloudExportCollection.
  ///
  /// In en, this message translates to:
  /// **'Export collection resources'**
  String get nextcloudExportCollection;

  /// No description provided for @nextcloudImportItems.
  ///
  /// In en, this message translates to:
  /// **'{count} event/task resources found'**
  String nextcloudImportItems(int count);

  /// No description provided for @nextcloudSchedulingInbox.
  ///
  /// In en, this message translates to:
  /// **'Scheduling inbox'**
  String get nextcloudSchedulingInbox;

  /// No description provided for @nextcloudInboxExplanation.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud processes these messages into your calendars. Acknowledging a message removes only the inbox message, not the event.'**
  String get nextcloudInboxExplanation;

  /// No description provided for @nextcloudInboxEmpty.
  ///
  /// In en, this message translates to:
  /// **'No scheduling messages.'**
  String get nextcloudInboxEmpty;

  /// No description provided for @nextcloudAcknowledge.
  ///
  /// In en, this message translates to:
  /// **'Acknowledge message'**
  String get nextcloudAcknowledge;

  /// No description provided for @nextcloudAcknowledgeConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove this scheduling message from the inbox? The calendar event will be kept.'**
  String get nextcloudAcknowledgeConfirm;

  /// No description provided for @nextcloudGuestAvailability.
  ///
  /// In en, this message translates to:
  /// **'Check guest availability'**
  String get nextcloudGuestAvailability;

  /// No description provided for @nextcloudTrashRetention.
  ///
  /// In en, this message translates to:
  /// **'Server trash retention: {days} days'**
  String nextcloudTrashRetention(int days);

  /// No description provided for @nextcloudCancelMeeting.
  ///
  /// In en, this message translates to:
  /// **'Cancel meeting'**
  String get nextcloudCancelMeeting;

  /// No description provided for @nextcloudDeclineAndRemove.
  ///
  /// In en, this message translates to:
  /// **'Decline and remove invitation'**
  String get nextcloudDeclineAndRemove;

  /// No description provided for @nextcloudDeclineRemovalWarning.
  ///
  /// In en, this message translates to:
  /// **'Removing this invitation sends a decline when synchronized. It does not cancel the organizer’s meeting.'**
  String get nextcloudDeclineRemovalWarning;

  /// No description provided for @nextcloudAvailabilityUnknown.
  ///
  /// In en, this message translates to:
  /// **'Availability unknown'**
  String get nextcloudAvailabilityUnknown;

  /// No description provided for @nextcloudAvailabilityFree.
  ///
  /// In en, this message translates to:
  /// **'No busy periods reported for this interval'**
  String get nextcloudAvailabilityFree;

  /// No description provided for @nextcloudAvailabilityBusy.
  ///
  /// In en, this message translates to:
  /// **'Busy periods'**
  String get nextcloudAvailabilityBusy;

  /// No description provided for @nextcloudSchedulingPending.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud will send meeting updates when this change synchronizes. Saving locally does not confirm delivery.'**
  String get nextcloudSchedulingPending;

  /// No description provided for @nextcloudAttendeeRestrictions.
  ///
  /// In en, this message translates to:
  /// **'Only the organizer or an authorized delegate can change meeting details. You can respond to this invitation from its details.'**
  String get nextcloudAttendeeRestrictions;

  /// No description provided for @nextcloudMeetingMoveUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This meeting cannot be moved by copying and deleting it. Use a calendar under the same scheduling identity.'**
  String get nextcloudMeetingMoveUnsupported;

  /// No description provided for @nextcloudSchedulingStatus.
  ///
  /// In en, this message translates to:
  /// **'Server scheduling status'**
  String get nextcloudSchedulingStatus;

  /// No description provided for @nextcloudImportFollowUp.
  ///
  /// In en, this message translates to:
  /// **'The imported resources were saved locally. Reminder refresh is pending; do not import them again.'**
  String get nextcloudImportFollowUp;

  /// No description provided for @nextcloudNativeImport.
  ///
  /// In en, this message translates to:
  /// **'Import complete event and task resources without sending invitations. Existing UIDs are skipped unless you choose new copies. Unsupported resources are reported individually.'**
  String get nextcloudNativeImport;

  /// No description provided for @nextcloudImportMethod.
  ///
  /// In en, this message translates to:
  /// **'This file contains scheduling messages. Import stores their content and removes METHOD; it does not process an invitation or reply.'**
  String get nextcloudImportMethod;

  /// No description provided for @nextcloudImportCopies.
  ///
  /// In en, this message translates to:
  /// **'Import as new copies with new identities'**
  String get nextcloudImportCopies;

  /// No description provided for @nextcloudCollectionSettings.
  ///
  /// In en, this message translates to:
  /// **'Collection settings'**
  String get nextcloudCollectionSettings;

  /// No description provided for @nextcloudSharing.
  ///
  /// In en, this message translates to:
  /// **'Sharing'**
  String get nextcloudSharing;

  /// No description provided for @nextcloudOwned.
  ///
  /// In en, this message translates to:
  /// **'Owned'**
  String get nextcloudOwned;

  /// No description provided for @nextcloudShared.
  ///
  /// In en, this message translates to:
  /// **'Shared'**
  String get nextcloudShared;

  /// No description provided for @nextcloudDelegated.
  ///
  /// In en, this message translates to:
  /// **'Delegated'**
  String get nextcloudDelegated;

  /// No description provided for @nextcloudSubscription.
  ///
  /// In en, this message translates to:
  /// **'Subscription'**
  String get nextcloudSubscription;

  /// No description provided for @nextcloudDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get nextcloudDeleted;

  /// No description provided for @nextcloudMetadataEditable.
  ///
  /// In en, this message translates to:
  /// **'Calendar contents are read-only; collection properties can be changed.'**
  String get nextcloudMetadataEditable;

  /// No description provided for @nextcloudServerOrder.
  ///
  /// In en, this message translates to:
  /// **'Server order (separate from sidebar order)'**
  String get nextcloudServerOrder;

  /// No description provided for @nextcloudCalendarEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled on the server'**
  String get nextcloudCalendarEnabled;

  /// No description provided for @nextcloudAvailability.
  ///
  /// In en, this message translates to:
  /// **'Include this collection in availability'**
  String get nextcloudAvailability;

  /// No description provided for @nextcloudCalendarTimezone.
  ///
  /// In en, this message translates to:
  /// **'Calendar timezone (VTIMEZONE document)'**
  String get nextcloudCalendarTimezone;

  /// No description provided for @nextcloudRefreshPending.
  ///
  /// In en, this message translates to:
  /// **'The change was saved on Nextcloud. Refresh is pending; do not repeat the change.'**
  String get nextcloudRefreshPending;

  /// No description provided for @davRefreshPending.
  ///
  /// In en, this message translates to:
  /// **'The change was saved on the CalDAV server. Refresh is pending; do not repeat the change.'**
  String get davRefreshPending;

  /// No description provided for @davCollectionCreationPending.
  ///
  /// In en, this message translates to:
  /// **'Collection creation is pending. Synchronize this account before trying again; do not repeat the operation.'**
  String get davCollectionCreationPending;

  /// No description provided for @davCollectionCreationDenied.
  ///
  /// In en, this message translates to:
  /// **'The server did not allow collection creation.'**
  String get davCollectionCreationDenied;

  /// No description provided for @nextcloudOutcomeUnknown.
  ///
  /// In en, this message translates to:
  /// **'The server outcome could not be confirmed. Refresh before trying again.'**
  String get nextcloudOutcomeUnknown;

  /// No description provided for @nextcloudRemoveShared.
  ///
  /// In en, this message translates to:
  /// **'Remove shared calendar/list'**
  String get nextcloudRemoveShared;

  /// No description provided for @nextcloudRemoveMixed.
  ///
  /// In en, this message translates to:
  /// **'This collection contains events and tasks. Deleting it removes both its events and tasks.'**
  String get nextcloudRemoveMixed;

  /// No description provided for @nextcloudReadAccess.
  ///
  /// In en, this message translates to:
  /// **'Read-only'**
  String get nextcloudReadAccess;

  /// No description provided for @nextcloudWriteAccess.
  ///
  /// In en, this message translates to:
  /// **'Read and write'**
  String get nextcloudWriteAccess;

  /// No description provided for @nextcloudRecipientSearch.
  ///
  /// In en, this message translates to:
  /// **'Find people or groups'**
  String get nextcloudRecipientSearch;

  /// No description provided for @nextcloudNoRecipients.
  ///
  /// In en, this message translates to:
  /// **'No matching people or groups.'**
  String get nextcloudNoRecipients;

  /// No description provided for @nextcloudRevokeShare.
  ///
  /// In en, this message translates to:
  /// **'Revoke access'**
  String get nextcloudRevokeShare;

  /// No description provided for @nextcloudPublish.
  ///
  /// In en, this message translates to:
  /// **'Publish link'**
  String get nextcloudPublish;

  /// No description provided for @nextcloudUnpublish.
  ///
  /// In en, this message translates to:
  /// **'Stop publishing'**
  String get nextcloudUnpublish;

  /// No description provided for @nextcloudPublishWarning.
  ///
  /// In en, this message translates to:
  /// **'Anyone with the published link may be able to read this calendar. Publish it?'**
  String get nextcloudPublishWarning;

  /// No description provided for @nextcloudTrash.
  ///
  /// In en, this message translates to:
  /// **'Deleted calendars and tasks'**
  String get nextcloudTrash;

  /// No description provided for @nextcloudTrashEmpty.
  ///
  /// In en, this message translates to:
  /// **'No deleted calendar items.'**
  String get nextcloudTrashEmpty;

  /// No description provided for @nextcloudRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get nextcloudRestore;

  /// No description provided for @nextcloudPermanentDelete.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete'**
  String get nextcloudPermanentDelete;

  /// No description provided for @nextcloudPermanentDeleteWarning.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete this item? It cannot be restored from Nextcloud\'s calendar trash.'**
  String get nextcloudPermanentDeleteWarning;

  /// No description provided for @nextcloudDiscoveryRequired.
  ///
  /// In en, this message translates to:
  /// **'Refresh this account to update its Nextcloud capabilities and permissions.'**
  String get nextcloudDiscoveryRequired;

  /// No description provided for @nextcloudConflict.
  ///
  /// In en, this message translates to:
  /// **'The item or its permissions changed. Refresh and review it before trying again.'**
  String get nextcloudConflict;

  /// No description provided for @nextcloudItemUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This item is no longer available. Refresh to check its current state.'**
  String get nextcloudItemUnavailable;

  /// No description provided for @nextcloudFederationInvitations.
  ///
  /// In en, this message translates to:
  /// **'Shared calendar invitations'**
  String get nextcloudFederationInvitations;

  /// No description provided for @nextcloudFederationEmpty.
  ///
  /// In en, this message translates to:
  /// **'No pending shared calendar invitations.'**
  String get nextcloudFederationEmpty;

  /// No description provided for @nextcloudFederationGrant.
  ///
  /// In en, this message translates to:
  /// **'Share created on this server. Remote acceptance and synchronization are not confirmed.'**
  String get nextcloudFederationGrant;

  /// No description provided for @nextcloudTrashDisabled.
  ///
  /// In en, this message translates to:
  /// **'Calendar trash retention is disabled on this server.'**
  String get nextcloudTrashDisabled;

  /// No description provided for @nextcloudOperationDenied.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud did not allow this operation.'**
  String get nextcloudOperationDenied;

  /// No description provided for @nextcloudUnsupported.
  ///
  /// In en, this message translates to:
  /// **'The server does not support this operation.'**
  String get nextcloudUnsupported;

  /// No description provided for @nextcloudPendingChanges.
  ///
  /// In en, this message translates to:
  /// **'Save or discard collection changes before closing.'**
  String get nextcloudPendingChanges;

  /// No description provided for @nextcloudServerUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud could not be reached. Cached items and pending work are unchanged.'**
  String get nextcloudServerUnavailable;

  /// No description provided for @mapsShow.
  ///
  /// In en, this message translates to:
  /// **'Show on map'**
  String get mapsShow;

  /// No description provided for @openLink.
  ///
  /// In en, this message translates to:
  /// **'Open link'**
  String get openLink;

  /// No description provided for @externalLocationOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'The location could not be opened in an external application.'**
  String get externalLocationOpenFailed;

  /// Proposed event interval while dragging.
  ///
  /// In en, this message translates to:
  /// **'{start} – {end}'**
  String scheduleProposedRange(String start, String end);

  /// No description provided for @scheduleRescheduleFailed.
  ///
  /// In en, this message translates to:
  /// **'The event could not be rescheduled. Its stored time has not been changed.'**
  String get scheduleRescheduleFailed;

  /// No description provided for @scheduleRescheduleStale.
  ///
  /// In en, this message translates to:
  /// **'This event changed while you were dragging. Please try again.'**
  String get scheduleRescheduleStale;

  /// No description provided for @scheduleRescheduleNotificationsFailed.
  ///
  /// In en, this message translates to:
  /// **'The new time was saved, but reminders could not be refreshed.'**
  String get scheduleRescheduleNotificationsFailed;

  /// No description provided for @moveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get moveUp;

  /// No description provided for @moveDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get moveDown;

  /// No description provided for @windowsSupport.
  ///
  /// In en, this message translates to:
  /// **'Support'**
  String get windowsSupport;

  /// No description provided for @windowsThirdPartyLicenses.
  ///
  /// In en, this message translates to:
  /// **'Third-party licenses'**
  String get windowsThirdPartyLicenses;

  /// No description provided for @windowsSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get windowsSearch;

  /// No description provided for @windowsStartupDisabledByUser.
  ///
  /// In en, this message translates to:
  /// **'Disabled by the user in Windows Settings.'**
  String get windowsStartupDisabledByUser;

  /// No description provided for @windowsStartupDisabledByPolicy.
  ///
  /// In en, this message translates to:
  /// **'Disabled by Windows policy.'**
  String get windowsStartupDisabledByPolicy;

  /// No description provided for @windowsStartupUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Available after BusyMax is installed from an MSIX package.'**
  String get windowsStartupUnavailable;

  /// No description provided for @windowsReminderExitNotice.
  ///
  /// In en, this message translates to:
  /// **'Reminders stop when BusyMax is fully quit. Keep it running in the background to receive them.'**
  String get windowsReminderExitNotice;

  /// No description provided for @windowsProductVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'Product version'**
  String get windowsProductVersionLabel;

  /// No description provided for @windowsPackageVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'Windows package version'**
  String get windowsPackageVersionLabel;

  /// No description provided for @windowsUnpackaged.
  ///
  /// In en, this message translates to:
  /// **'Unpackaged'**
  String get windowsUnpackaged;

  /// No description provided for @windowsAgendaLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more agenda items'**
  String get windowsAgendaLoadMore;

  /// Sentence-form weekday used inside a weekly recurrence summary. {dayKey} is MO through SU; {day} is the locale-formatted fallback.
  ///
  /// In en, this message translates to:
  /// **'{dayKey, select, MO{Monday} TU{Tuesday} WE{Wednesday} TH{Thursday} FR{Friday} SA{Saturday} SU{Sunday} other{{day}}}'**
  String repeatWeeklyDaySummary(String dayKey, String day);

  /// Sentence fragment for a monthly recurrence on exactly two dates.
  ///
  /// In en, this message translates to:
  /// **'on days {first} and {second}'**
  String repeatOnTwoMonthDaysSummary(String first, String second);

  /// Complete yearly recurrence summary for exactly two dates in one month.
  ///
  /// In en, this message translates to:
  /// **'{frequency} on days {firstDay} and {secondDay} of {month}'**
  String repeatYearlyOnTwoMonthDaysSummary(
    String frequency,
    String month,
    String firstDay,
    String secondDay,
  );

  /// Complete yearly recurrence summary for one date in exactly two months.
  ///
  /// In en, this message translates to:
  /// **'{frequency} on day {day} of {firstMonth} and {secondMonth}'**
  String repeatYearlyInTwoMonthsOnMonthDaySummary(
    String frequency,
    String firstMonth,
    String secondMonth,
    String day,
  );

  /// Complete yearly recurrence summary for exactly two dates in exactly two months.
  ///
  /// In en, this message translates to:
  /// **'{frequency} on days {firstDay} and {secondDay} of {firstMonth} and {secondMonth}'**
  String repeatYearlyInTwoMonthsOnTwoMonthDaysSummary(
    String frequency,
    String firstMonth,
    String secondMonth,
    String firstDay,
    String secondDay,
  );

  /// Complete yearly recurrence summary for three or more dates in exactly two months.
  ///
  /// In en, this message translates to:
  /// **'{frequency} on days {days} of {firstMonth} and {secondMonth}'**
  String repeatYearlyInTwoMonthsOnMonthDaysSummary(
    String frequency,
    String firstMonth,
    String secondMonth,
    String days,
  );

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'BusyMax'**
  String get appTitle;

  /// Shown in account settings; names the supported account providers.
  ///
  /// In en, this message translates to:
  /// **'Connect Google, Microsoft, Apple iCloud Calendar, or Nextcloud accounts.'**
  String get connectGoogleAccount;

  /// No description provided for @googleTasksProvider.
  ///
  /// In en, this message translates to:
  /// **'Google Tasks'**
  String get googleTasksProvider;

  /// No description provided for @microsoftTodoProvider.
  ///
  /// In en, this message translates to:
  /// **'Microsoft To Do'**
  String get microsoftTodoProvider;

  /// No description provided for @providerNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'This provider is not configured.'**
  String get providerNotConfigured;

  /// No description provided for @waitingForGoogleSignIn.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Google sign-in...'**
  String get waitingForGoogleSignIn;

  /// No description provided for @waitingForMicrosoftSignIn.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Microsoft sign-in...'**
  String get waitingForMicrosoftSignIn;

  /// No description provided for @microsoftSignInNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Microsoft sign-in is not configured. Set MICROSOFT_OAUTH_CLIENT_ID.'**
  String get microsoftSignInNotConfigured;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @windowMinimize.
  ///
  /// In en, this message translates to:
  /// **'Minimize'**
  String get windowMinimize;

  /// No description provided for @windowMaximize.
  ///
  /// In en, this message translates to:
  /// **'Maximize'**
  String get windowMaximize;

  /// No description provided for @windowRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get windowRestore;

  /// No description provided for @exit.
  ///
  /// In en, this message translates to:
  /// **'Exit'**
  String get exit;

  /// No description provided for @options.
  ///
  /// In en, this message translates to:
  /// **'Options'**
  String get options;

  /// No description provided for @showScheduleCalendar.
  ///
  /// In en, this message translates to:
  /// **'Show calendar'**
  String get showScheduleCalendar;

  /// No description provided for @hideScheduleCalendar.
  ///
  /// In en, this message translates to:
  /// **'Hide calendar'**
  String get hideScheduleCalendar;

  /// No description provided for @showScheduleTaskList.
  ///
  /// In en, this message translates to:
  /// **'Show task list'**
  String get showScheduleTaskList;

  /// No description provided for @hideScheduleTaskList.
  ///
  /// In en, this message translates to:
  /// **'Hide task list'**
  String get hideScheduleTaskList;

  /// No description provided for @showScheduleAccount.
  ///
  /// In en, this message translates to:
  /// **'Show account'**
  String get showScheduleAccount;

  /// No description provided for @hideScheduleAccount.
  ///
  /// In en, this message translates to:
  /// **'Hide account'**
  String get hideScheduleAccount;

  /// No description provided for @someAccountSourcesVisible.
  ///
  /// In en, this message translates to:
  /// **'Some collections are visible'**
  String get someAccountSourcesVisible;

  /// No description provided for @noAccountSourcesVisible.
  ///
  /// In en, this message translates to:
  /// **'All collections are individually hidden'**
  String get noAccountSourcesVisible;

  /// No description provided for @accountHiddenInSchedule.
  ///
  /// In en, this message translates to:
  /// **'Account hidden from Schedule'**
  String get accountHiddenInSchedule;

  /// No description provided for @showAccountToChangeVisibility.
  ///
  /// In en, this message translates to:
  /// **'Show the account to change collection visibility'**
  String get showAccountToChangeVisibility;

  /// No description provided for @scheduleAccountSettings.
  ///
  /// In en, this message translates to:
  /// **'Account settings'**
  String get scheduleAccountSettings;

  /// No description provided for @scheduleAccountUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Account unavailable'**
  String get scheduleAccountUnavailable;

  /// No description provided for @hide.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get hide;

  /// No description provided for @show.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get show;

  /// No description provided for @export.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get export;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// No description provided for @calendarEvents.
  ///
  /// In en, this message translates to:
  /// **'Events'**
  String get calendarEvents;

  /// No description provided for @calendarTasks.
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get calendarTasks;

  /// No description provided for @calendar.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get calendar;

  /// No description provided for @calendars.
  ///
  /// In en, this message translates to:
  /// **'Calendars'**
  String get calendars;

  /// No description provided for @newCalendar.
  ///
  /// In en, this message translates to:
  /// **'New calendar'**
  String get newCalendar;

  /// No description provided for @calendarColor.
  ///
  /// In en, this message translates to:
  /// **'Calendar color'**
  String get calendarColor;

  /// No description provided for @calendarColorOption.
  ///
  /// In en, this message translates to:
  /// **'Color {number}'**
  String calendarColorOption(int number);

  /// No description provided for @calendarManagementUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This provider does not support calendar management in BusyMax.'**
  String get calendarManagementUnsupported;

  /// No description provided for @primaryCalendarCannotDelete.
  ///
  /// In en, this message translates to:
  /// **'The primary calendar cannot be deleted.'**
  String get primaryCalendarCannotDelete;

  /// No description provided for @calendarCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create the calendar: {error}'**
  String calendarCreateFailed(String error);

  /// No description provided for @calendarCreatedRefreshPending.
  ///
  /// In en, this message translates to:
  /// **'The calendar was created, but BusyMax could not refresh the account. It will appear after the next sync.'**
  String get calendarCreatedRefreshPending;

  /// No description provided for @calendarUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update the calendar: {error}'**
  String calendarUpdateFailed(String error);

  /// No description provided for @calendarDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the calendar: {error}'**
  String calendarDeleteFailed(String error);

  /// No description provided for @newEvent.
  ///
  /// In en, this message translates to:
  /// **'New event'**
  String get newEvent;

  /// No description provided for @refreshCalendar.
  ///
  /// In en, this message translates to:
  /// **'Refresh calendar'**
  String get refreshCalendar;

  /// No description provided for @openInProvider.
  ///
  /// In en, this message translates to:
  /// **'Open in provider'**
  String get openInProvider;

  /// No description provided for @linkedResources.
  ///
  /// In en, this message translates to:
  /// **'Linked resources'**
  String get linkedResources;

  /// No description provided for @noLinkedResources.
  ///
  /// In en, this message translates to:
  /// **'No linked resources'**
  String get noLinkedResources;

  /// No description provided for @attachments.
  ///
  /// In en, this message translates to:
  /// **'Attachments'**
  String get attachments;

  /// No description provided for @attachmentsNotLoaded.
  ///
  /// In en, this message translates to:
  /// **'Attachments not loaded'**
  String get attachmentsNotLoaded;

  /// No description provided for @hideFromSchedule.
  ///
  /// In en, this message translates to:
  /// **'Hide from schedule'**
  String get hideFromSchedule;

  /// No description provided for @showInSchedule.
  ///
  /// In en, this message translates to:
  /// **'Show in schedule'**
  String get showInSchedule;

  /// No description provided for @noCalendarsSynced.
  ///
  /// In en, this message translates to:
  /// **'No calendars synced yet.'**
  String get noCalendarsSynced;

  /// No description provided for @allDay.
  ///
  /// In en, this message translates to:
  /// **'All day'**
  String get allDay;

  /// No description provided for @moreItems.
  ///
  /// In en, this message translates to:
  /// **'+{count} more'**
  String moreItems(int count);

  /// No description provided for @noEventsOrTasks.
  ///
  /// In en, this message translates to:
  /// **'No events or tasks'**
  String get noEventsOrTasks;

  /// No description provided for @scheduleLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading schedule...'**
  String get scheduleLoading;

  /// No description provided for @scheduleUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Schedule unavailable'**
  String get scheduleUnavailable;

  /// No description provided for @scheduleNoSources.
  ///
  /// In en, this message translates to:
  /// **'No visible calendars or task lists'**
  String get scheduleNoSources;

  /// No description provided for @scheduleNoSourcesDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose what to show in Settings, then refresh.'**
  String get scheduleNoSourcesDescription;

  /// No description provided for @scheduleNoVisibleSources.
  ///
  /// In en, this message translates to:
  /// **'No visible calendars, task lists, or journals'**
  String get scheduleNoVisibleSources;

  /// No description provided for @scheduleNoSearchResults.
  ///
  /// In en, this message translates to:
  /// **'No matching events or tasks'**
  String get scheduleNoSearchResults;

  /// No description provided for @scheduleNoMatchingItems.
  ///
  /// In en, this message translates to:
  /// **'No matching events, tasks, or journal entries'**
  String get scheduleNoMatchingItems;

  /// No description provided for @scheduleNoSearchResultsDescription.
  ///
  /// In en, this message translates to:
  /// **'Try a different search or clear the current filters.'**
  String get scheduleNoSearchResultsDescription;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @trayOpenBusyMax.
  ///
  /// In en, this message translates to:
  /// **'Open BusyMax'**
  String get trayOpenBusyMax;

  /// No description provided for @trayShowBusyMax.
  ///
  /// In en, this message translates to:
  /// **'Show BusyMax'**
  String get trayShowBusyMax;

  /// No description provided for @trayNewEvent.
  ///
  /// In en, this message translates to:
  /// **'New event…'**
  String get trayNewEvent;

  /// No description provided for @trayNewTask.
  ///
  /// In en, this message translates to:
  /// **'New task…'**
  String get trayNewTask;

  /// No description provided for @trayToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get trayToday;

  /// No description provided for @trayAllDay.
  ///
  /// In en, this message translates to:
  /// **'All day'**
  String get trayAllDay;

  /// No description provided for @trayNow.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get trayNow;

  /// No description provided for @trayCalendarEvent.
  ///
  /// In en, this message translates to:
  /// **'Calendar event'**
  String get trayCalendarEvent;

  /// No description provided for @trayUntitledEvent.
  ///
  /// In en, this message translates to:
  /// **'Untitled event'**
  String get trayUntitledEvent;

  /// No description provided for @trayNothingElseToday.
  ///
  /// In en, this message translates to:
  /// **'Nothing else today'**
  String get trayNothingElseToday;

  /// No description provided for @trayTasksDueToday.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 task due today} other{{count} tasks due today}}'**
  String trayTasksDueToday(int count);

  /// No description provided for @trayOpenTodayAgenda.
  ///
  /// In en, this message translates to:
  /// **'Open today’s agenda'**
  String get trayOpenTodayAgenda;

  /// No description provided for @traySyncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get traySyncNow;

  /// No description provided for @traySyncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing…'**
  String get traySyncing;

  /// No description provided for @trayNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get trayNotConnected;

  /// No description provided for @trayNotYetSynced.
  ///
  /// In en, this message translates to:
  /// **'Not yet synced'**
  String get trayNotYetSynced;

  /// No description provided for @trayLastSyncedJustNow.
  ///
  /// In en, this message translates to:
  /// **'Last synced just now'**
  String get trayLastSyncedJustNow;

  /// No description provided for @trayLastSyncedMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Last synced 1 minute ago} other{Last synced {count} minutes ago}}'**
  String trayLastSyncedMinutesAgo(int count);

  /// No description provided for @trayLastSyncedHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Last synced 1 hour ago} other{Last synced {count} hours ago}}'**
  String trayLastSyncedHoursAgo(int count);

  /// No description provided for @trayLastSyncedDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Last synced 1 day ago} other{Last synced {count} days ago}}'**
  String trayLastSyncedDaysAgo(int count);

  /// No description provided for @traySettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get traySettings;

  /// No description provided for @trayQuitBusyMax.
  ///
  /// In en, this message translates to:
  /// **'Quit BusyMax'**
  String get trayQuitBusyMax;

  /// No description provided for @agendaLoadMoreOverdue.
  ///
  /// In en, this message translates to:
  /// **'Load more overdue tasks'**
  String get agendaLoadMoreOverdue;

  /// No description provided for @agendaLoadMoreNoDate.
  ///
  /// In en, this message translates to:
  /// **'Load more no-date tasks'**
  String get agendaLoadMoreNoDate;

  /// No description provided for @viewDay.
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get viewDay;

  /// No description provided for @viewWeek.
  ///
  /// In en, this message translates to:
  /// **'Week'**
  String get viewWeek;

  /// No description provided for @viewMonth.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get viewMonth;

  /// No description provided for @viewYear.
  ///
  /// In en, this message translates to:
  /// **'Year'**
  String get viewYear;

  /// No description provided for @viewAgenda.
  ///
  /// In en, this message translates to:
  /// **'Agenda'**
  String get viewAgenda;

  /// No description provided for @scheduleSettings.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get scheduleSettings;

  /// No description provided for @scheduleDisplaySettings.
  ///
  /// In en, this message translates to:
  /// **'Schedule display'**
  String get scheduleDisplaySettings;

  /// No description provided for @newEventsAndTasks.
  ///
  /// In en, this message translates to:
  /// **'New events and tasks'**
  String get newEventsAndTasks;

  /// No description provided for @defaultCalendar.
  ///
  /// In en, this message translates to:
  /// **'Default calendar'**
  String get defaultCalendar;

  /// No description provided for @defaultTaskList.
  ///
  /// In en, this message translates to:
  /// **'Default task list'**
  String get defaultTaskList;

  /// No description provided for @lastUsed.
  ///
  /// In en, this message translates to:
  /// **'Last used'**
  String get lastUsed;

  /// No description provided for @scheduleDisplayHoursDescription.
  ///
  /// In en, this message translates to:
  /// **'Day and Week views open within these hours. Early and late items expand the range when needed.'**
  String get scheduleDisplayHoursDescription;

  /// No description provided for @scheduleDayStartsAt.
  ///
  /// In en, this message translates to:
  /// **'Day starts at'**
  String get scheduleDayStartsAt;

  /// No description provided for @scheduleDayEndsAt.
  ///
  /// In en, this message translates to:
  /// **'Day ends at'**
  String get scheduleDayEndsAt;

  /// No description provided for @sourceCalendar.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get sourceCalendar;

  /// No description provided for @sourceTaskList.
  ///
  /// In en, this message translates to:
  /// **'Task list'**
  String get sourceTaskList;

  /// No description provided for @createChoiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get createChoiceTitle;

  /// No description provided for @createEventAtTime.
  ///
  /// In en, this message translates to:
  /// **'Event'**
  String get createEventAtTime;

  /// No description provided for @createTaskAtDate.
  ///
  /// In en, this message translates to:
  /// **'Task'**
  String get createTaskAtDate;

  /// No description provided for @editEvent.
  ///
  /// In en, this message translates to:
  /// **'Edit event'**
  String get editEvent;

  /// No description provided for @eventTitle.
  ///
  /// In en, this message translates to:
  /// **'Event title'**
  String get eventTitle;

  /// No description provided for @location.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get location;

  /// No description provided for @timeSlot.
  ///
  /// In en, this message translates to:
  /// **'Time slot'**
  String get timeSlot;

  /// No description provided for @startDateTime.
  ///
  /// In en, this message translates to:
  /// **'Start date/time'**
  String get startDateTime;

  /// No description provided for @endDateTime.
  ///
  /// In en, this message translates to:
  /// **'End date/time'**
  String get endDateTime;

  /// No description provided for @doesNotRepeat.
  ///
  /// In en, this message translates to:
  /// **'Does not repeat'**
  String get doesNotRepeat;

  /// No description provided for @defaultReminder.
  ///
  /// In en, this message translates to:
  /// **'Default reminder'**
  String get defaultReminder;

  /// No description provided for @guests.
  ///
  /// In en, this message translates to:
  /// **'Guests'**
  String get guests;

  /// No description provided for @noGuests.
  ///
  /// In en, this message translates to:
  /// **'No guests'**
  String get noGuests;

  /// No description provided for @attendeeRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get attendeeRequired;

  /// No description provided for @attendeeOptional.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get attendeeOptional;

  /// No description provided for @meetingSection.
  ///
  /// In en, this message translates to:
  /// **'Meeting'**
  String get meetingSection;

  /// No description provided for @addGoogleMeet.
  ///
  /// In en, this message translates to:
  /// **'Add Google Meet'**
  String get addGoogleMeet;

  /// No description provided for @addTeamsMeeting.
  ///
  /// In en, this message translates to:
  /// **'Add Microsoft Teams meeting'**
  String get addTeamsMeeting;

  /// No description provided for @onlineMeetingAdded.
  ///
  /// In en, this message translates to:
  /// **'Online meeting added'**
  String get onlineMeetingAdded;

  /// No description provided for @requestResponses.
  ///
  /// In en, this message translates to:
  /// **'Request responses'**
  String get requestResponses;

  /// No description provided for @requestResponsesDescription.
  ///
  /// In en, this message translates to:
  /// **'Ask guests to respond to the invitation.'**
  String get requestResponsesDescription;

  /// No description provided for @hideGuestList.
  ///
  /// In en, this message translates to:
  /// **'Hide guest list'**
  String get hideGuestList;

  /// No description provided for @hideGuestListDescription.
  ///
  /// In en, this message translates to:
  /// **'Guests cannot see who else was invited.'**
  String get hideGuestListDescription;

  /// No description provided for @allowNewTimeProposals.
  ///
  /// In en, this message translates to:
  /// **'Allow new time proposals'**
  String get allowNewTimeProposals;

  /// No description provided for @allowNewTimeProposalsDescription.
  ///
  /// In en, this message translates to:
  /// **'Guests can suggest a different meeting time.'**
  String get allowNewTimeProposalsDescription;

  /// No description provided for @notifyGuestsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notify guests?'**
  String get notifyGuestsTitle;

  /// No description provided for @notifyGuestsSaveMessage.
  ///
  /// In en, this message translates to:
  /// **'This meeting has guests. Send invitations or event updates when it is saved?'**
  String get notifyGuestsSaveMessage;

  /// No description provided for @notifyGuestsDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'This meeting has guests. Send a cancellation when it is deleted?'**
  String get notifyGuestsDeleteMessage;

  /// No description provided for @sendUpdates.
  ///
  /// In en, this message translates to:
  /// **'Send updates'**
  String get sendUpdates;

  /// No description provided for @sendCancellation.
  ///
  /// In en, this message translates to:
  /// **'Send cancellation'**
  String get sendCancellation;

  /// No description provided for @doNotSend.
  ///
  /// In en, this message translates to:
  /// **'Don’t send'**
  String get doNotSend;

  /// No description provided for @microsoftNotifyGuestsSaveTitle.
  ///
  /// In en, this message translates to:
  /// **'Save meeting?'**
  String get microsoftNotifyGuestsSaveTitle;

  /// No description provided for @microsoftNotifyGuestsSaveMessage.
  ///
  /// In en, this message translates to:
  /// **'Microsoft will send invitations or event updates to guests.'**
  String get microsoftNotifyGuestsSaveMessage;

  /// No description provided for @microsoftNotifyGuestsDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete meeting?'**
  String get microsoftNotifyGuestsDeleteTitle;

  /// No description provided for @microsoftNotifyGuestsDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'Microsoft will send a cancellation to guests.'**
  String get microsoftNotifyGuestsDeleteMessage;

  /// No description provided for @organizer.
  ///
  /// In en, this message translates to:
  /// **'Organizer'**
  String get organizer;

  /// No description provided for @yourResponse.
  ///
  /// In en, this message translates to:
  /// **'Your response'**
  String get yourResponse;

  /// No description provided for @guestResponses.
  ///
  /// In en, this message translates to:
  /// **'Guest responses'**
  String get guestResponses;

  /// No description provided for @respond.
  ///
  /// In en, this message translates to:
  /// **'Respond'**
  String get respond;

  /// No description provided for @acceptInvitation.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get acceptInvitation;

  /// No description provided for @tentativeInvitation.
  ///
  /// In en, this message translates to:
  /// **'Tentative'**
  String get tentativeInvitation;

  /// No description provided for @declineInvitation.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get declineInvitation;

  /// No description provided for @joinMeeting.
  ///
  /// In en, this message translates to:
  /// **'Join meeting'**
  String get joinMeeting;

  /// No description provided for @responseAccepted.
  ///
  /// In en, this message translates to:
  /// **'Accepted'**
  String get responseAccepted;

  /// No description provided for @responseTentative.
  ///
  /// In en, this message translates to:
  /// **'Tentative'**
  String get responseTentative;

  /// No description provided for @responseDeclined.
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get responseDeclined;

  /// No description provided for @responseNeedsAction.
  ///
  /// In en, this message translates to:
  /// **'Awaiting response'**
  String get responseNeedsAction;

  /// No description provided for @responseNotResponded.
  ///
  /// In en, this message translates to:
  /// **'Not responded'**
  String get responseNotResponded;

  /// No description provided for @responseOrganizer.
  ///
  /// In en, this message translates to:
  /// **'Organizer'**
  String get responseOrganizer;

  /// No description provided for @invitationResponseFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not send your response: {error}'**
  String invitationResponseFailed(String error);

  /// No description provided for @joinMeetingFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open the meeting link.'**
  String get joinMeetingFailed;

  /// No description provided for @description.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get description;

  /// No description provided for @availabilityShowAs.
  ///
  /// In en, this message translates to:
  /// **'Availability / Show as'**
  String get availabilityShowAs;

  /// No description provided for @busy.
  ///
  /// In en, this message translates to:
  /// **'Busy'**
  String get busy;

  /// No description provided for @visibility.
  ///
  /// In en, this message translates to:
  /// **'Visibility'**
  String get visibility;

  /// No description provided for @defaultVisibility.
  ///
  /// In en, this message translates to:
  /// **'Default visibility'**
  String get defaultVisibility;

  /// No description provided for @conference.
  ///
  /// In en, this message translates to:
  /// **'Conference'**
  String get conference;

  /// No description provided for @noConference.
  ///
  /// In en, this message translates to:
  /// **'No conference'**
  String get noConference;

  /// No description provided for @providerCalendar.
  ///
  /// In en, this message translates to:
  /// **'Provider calendar'**
  String get providerCalendar;

  /// No description provided for @formatBoldShortLabel.
  ///
  /// In en, this message translates to:
  /// **'B'**
  String get formatBoldShortLabel;

  /// No description provided for @formatBoldTooltip.
  ///
  /// In en, this message translates to:
  /// **'Bold'**
  String get formatBoldTooltip;

  /// No description provided for @formatItalicShortLabel.
  ///
  /// In en, this message translates to:
  /// **'I'**
  String get formatItalicShortLabel;

  /// No description provided for @formatItalicTooltip.
  ///
  /// In en, this message translates to:
  /// **'Italic'**
  String get formatItalicTooltip;

  /// No description provided for @formatUnderlineShortLabel.
  ///
  /// In en, this message translates to:
  /// **'U'**
  String get formatUnderlineShortLabel;

  /// No description provided for @formatUnderlineTooltip.
  ///
  /// In en, this message translates to:
  /// **'Underline'**
  String get formatUnderlineTooltip;

  /// No description provided for @reminderMinutesBefore.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, =1{1 minute before} other{{minutes} minutes before}}'**
  String reminderMinutesBefore(int minutes);

  /// No description provided for @reminderAtStart.
  ///
  /// In en, this message translates to:
  /// **'At start'**
  String get reminderAtStart;

  /// No description provided for @reminderHoursBefore.
  ///
  /// In en, this message translates to:
  /// **'{hours, plural, =1{1 hour before} other{{hours} hours before}}'**
  String reminderHoursBefore(int hours);

  /// No description provided for @reminderDaysBefore.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day before} other{{days} days before}}'**
  String reminderDaysBefore(int days);

  /// No description provided for @availabilityFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get availabilityFree;

  /// No description provided for @availabilityTentative.
  ///
  /// In en, this message translates to:
  /// **'Tentative'**
  String get availabilityTentative;

  /// No description provided for @availabilityOutOfOffice.
  ///
  /// In en, this message translates to:
  /// **'Out of office'**
  String get availabilityOutOfOffice;

  /// No description provided for @availabilityWorkingElsewhere.
  ///
  /// In en, this message translates to:
  /// **'Working elsewhere'**
  String get availabilityWorkingElsewhere;

  /// No description provided for @visibilityDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get visibilityDefault;

  /// No description provided for @visibilityPublic.
  ///
  /// In en, this message translates to:
  /// **'Public'**
  String get visibilityPublic;

  /// No description provided for @visibilityPrivate.
  ///
  /// In en, this message translates to:
  /// **'Private'**
  String get visibilityPrivate;

  /// No description provided for @visibilityConfidential.
  ///
  /// In en, this message translates to:
  /// **'Confidential'**
  String get visibilityConfidential;

  /// No description provided for @sensitivityNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get sensitivityNormal;

  /// No description provided for @sensitivityPersonal.
  ///
  /// In en, this message translates to:
  /// **'Personal'**
  String get sensitivityPersonal;

  /// No description provided for @tasks.
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get tasks;

  /// No description provided for @allTasks.
  ///
  /// In en, this message translates to:
  /// **'All tasks'**
  String get allTasks;

  /// No description provided for @tasksInList.
  ///
  /// In en, this message translates to:
  /// **'Tasks in {title}'**
  String tasksInList(String title);

  /// No description provided for @taskLists.
  ///
  /// In en, this message translates to:
  /// **'Task lists'**
  String get taskLists;

  /// No description provided for @navigation.
  ///
  /// In en, this message translates to:
  /// **'Navigation'**
  String get navigation;

  /// No description provided for @mainMenu.
  ///
  /// In en, this message translates to:
  /// **'Main Menu'**
  String get mainMenu;

  /// No description provided for @keyboardShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Keyboard Shortcuts'**
  String get keyboardShortcuts;

  /// No description provided for @shortcutGroupGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get shortcutGroupGeneral;

  /// No description provided for @shortcutKeyboardShortcutsDescription.
  ///
  /// In en, this message translates to:
  /// **'Show this shortcuts reference'**
  String get shortcutKeyboardShortcutsDescription;

  /// No description provided for @shortcutGroupNavigation.
  ///
  /// In en, this message translates to:
  /// **'Navigation'**
  String get shortcutGroupNavigation;

  /// No description provided for @shortcutNextPeriod.
  ///
  /// In en, this message translates to:
  /// **'Next period'**
  String get shortcutNextPeriod;

  /// No description provided for @shortcutNextPeriodDescription.
  ///
  /// In en, this message translates to:
  /// **'Next week in week view, next month in month view, and so on'**
  String get shortcutNextPeriodDescription;

  /// No description provided for @shortcutPreviousPeriod.
  ///
  /// In en, this message translates to:
  /// **'Previous period'**
  String get shortcutPreviousPeriod;

  /// No description provided for @shortcutPreviousPeriodDescription.
  ///
  /// In en, this message translates to:
  /// **'Previous week in week view, previous month in month view, and so on'**
  String get shortcutPreviousPeriodDescription;

  /// No description provided for @shortcutJumpToToday.
  ///
  /// In en, this message translates to:
  /// **'Jump to today'**
  String get shortcutJumpToToday;

  /// No description provided for @shortcutGroupView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get shortcutGroupView;

  /// No description provided for @viewSelector.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get viewSelector;

  /// No description provided for @shortcutDayView.
  ///
  /// In en, this message translates to:
  /// **'Day view'**
  String get shortcutDayView;

  /// No description provided for @shortcutWeekView.
  ///
  /// In en, this message translates to:
  /// **'Week view'**
  String get shortcutWeekView;

  /// No description provided for @shortcutMonthView.
  ///
  /// In en, this message translates to:
  /// **'Month view'**
  String get shortcutMonthView;

  /// No description provided for @shortcutYearView.
  ///
  /// In en, this message translates to:
  /// **'Year view'**
  String get shortcutYearView;

  /// No description provided for @shortcutAgendaView.
  ///
  /// In en, this message translates to:
  /// **'Agenda view'**
  String get shortcutAgendaView;

  /// No description provided for @shortcutGroupCreateAndEdit.
  ///
  /// In en, this message translates to:
  /// **'Create and Edit'**
  String get shortcutGroupCreateAndEdit;

  /// No description provided for @shortcutSaveItem.
  ///
  /// In en, this message translates to:
  /// **'Save event or task'**
  String get shortcutSaveItem;

  /// No description provided for @shortcutDeleteItem.
  ///
  /// In en, this message translates to:
  /// **'Delete event or task'**
  String get shortcutDeleteItem;

  /// No description provided for @shortcutGroupTaskEditing.
  ///
  /// In en, this message translates to:
  /// **'Task editing'**
  String get shortcutGroupTaskEditing;

  /// No description provided for @shortcutCancelEditing.
  ///
  /// In en, this message translates to:
  /// **'Cancel editing'**
  String get shortcutCancelEditing;

  /// No description provided for @shortcutCancelEditingDescription.
  ///
  /// In en, this message translates to:
  /// **'Close task editing or task details'**
  String get shortcutCancelEditingDescription;

  /// No description provided for @aboutBusyMax.
  ///
  /// In en, this message translates to:
  /// **'About BusyMax'**
  String get aboutBusyMax;

  /// No description provided for @aboutBusyMaxDescription.
  ///
  /// In en, this message translates to:
  /// **'Calendar and tasks'**
  String get aboutBusyMaxDescription;

  /// No description provided for @aboutAppInformation.
  ///
  /// In en, this message translates to:
  /// **'App information'**
  String get aboutAppInformation;

  /// No description provided for @license.
  ///
  /// In en, this message translates to:
  /// **'License'**
  String get license;

  /// No description provided for @apacheLicenseName.
  ///
  /// In en, this message translates to:
  /// **'Apache License 2.0'**
  String get apacheLicenseName;

  /// No description provided for @website.
  ///
  /// In en, this message translates to:
  /// **'Website'**
  String get website;

  /// No description provided for @sourceCode.
  ///
  /// In en, this message translates to:
  /// **'Source Code'**
  String get sourceCode;

  /// No description provided for @reportAnIssue.
  ///
  /// In en, this message translates to:
  /// **'Report an issue'**
  String get reportAnIssue;

  /// No description provided for @sendFeedback.
  ///
  /// In en, this message translates to:
  /// **'Send feedback'**
  String get sendFeedback;

  /// No description provided for @feedbackSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get feedbackSubmit;

  /// No description provided for @feedbackCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get feedbackCategory;

  /// No description provided for @feedbackSelectCategory.
  ///
  /// In en, this message translates to:
  /// **'Select a category'**
  String get feedbackSelectCategory;

  /// No description provided for @feedbackCategoryProblem.
  ///
  /// In en, this message translates to:
  /// **'Problem or bug'**
  String get feedbackCategoryProblem;

  /// No description provided for @feedbackCategoryFeature.
  ///
  /// In en, this message translates to:
  /// **'Feature request'**
  String get feedbackCategoryFeature;

  /// No description provided for @feedbackCategoryPrivacySecurity.
  ///
  /// In en, this message translates to:
  /// **'Privacy or security concern'**
  String get feedbackCategoryPrivacySecurity;

  /// No description provided for @feedbackCategoryUsability.
  ///
  /// In en, this message translates to:
  /// **'Usability concern'**
  String get feedbackCategoryUsability;

  /// No description provided for @feedbackCategoryOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get feedbackCategoryOther;

  /// No description provided for @feedbackSubject.
  ///
  /// In en, this message translates to:
  /// **'Subject'**
  String get feedbackSubject;

  /// No description provided for @feedbackDetailedMessage.
  ///
  /// In en, this message translates to:
  /// **'Detailed message'**
  String get feedbackDetailedMessage;

  /// No description provided for @feedbackReplyEmail.
  ///
  /// In en, this message translates to:
  /// **'Reply email (optional)'**
  String get feedbackReplyEmail;

  /// No description provided for @feedbackIncludeTechnicalDetails.
  ///
  /// In en, this message translates to:
  /// **'Include technical details'**
  String get feedbackIncludeTechnicalDetails;

  /// No description provided for @feedbackTechnicalDetailsDisclosure.
  ///
  /// In en, this message translates to:
  /// **'Adds only your operating-system name and version and application locale. No logs, account data, file names, or other diagnostics are included.'**
  String get feedbackTechnicalDetailsDisclosure;

  /// No description provided for @feedbackCategoryRequired.
  ///
  /// In en, this message translates to:
  /// **'Select a category.'**
  String get feedbackCategoryRequired;

  /// No description provided for @feedbackSubjectLengthError.
  ///
  /// In en, this message translates to:
  /// **'Subject must be between 3 and 120 characters.'**
  String get feedbackSubjectLengthError;

  /// No description provided for @feedbackMessageLengthError.
  ///
  /// In en, this message translates to:
  /// **'Message must be between 10 and 5,000 characters.'**
  String get feedbackMessageLengthError;

  /// No description provided for @feedbackInvalidEmail.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get feedbackInvalidEmail;

  /// No description provided for @feedbackConnectionError.
  ///
  /// In en, this message translates to:
  /// **'Could not connect to BusyStack. Check your connection and try again.'**
  String get feedbackConnectionError;

  /// No description provided for @feedbackTimeoutError.
  ///
  /// In en, this message translates to:
  /// **'The request timed out. Your feedback has not been cleared; please try again.'**
  String get feedbackTimeoutError;

  /// No description provided for @feedbackRateLimitedError.
  ///
  /// In en, this message translates to:
  /// **'Too many feedback submissions have been sent from this network. Please wait and try again.'**
  String get feedbackRateLimitedError;

  /// No description provided for @feedbackRejectedError.
  ///
  /// In en, this message translates to:
  /// **'The server rejected the submission. Review the fields and try again.'**
  String get feedbackRejectedError;

  /// No description provided for @feedbackServerError.
  ///
  /// In en, this message translates to:
  /// **'BusyStack could not accept your feedback right now. Your feedback has not been cleared; please try again.'**
  String get feedbackServerError;

  /// No description provided for @feedbackSuccess.
  ///
  /// In en, this message translates to:
  /// **'Feedback sent. Reference: {id}'**
  String feedbackSuccess(String id);

  /// No description provided for @toggleSidebar.
  ///
  /// In en, this message translates to:
  /// **'Toggle Sidebar'**
  String get toggleSidebar;

  /// No description provided for @showSidebar.
  ///
  /// In en, this message translates to:
  /// **'Show sidebar panel'**
  String get showSidebar;

  /// No description provided for @hideSidebar.
  ///
  /// In en, this message translates to:
  /// **'Hide sidebar panel'**
  String get hideSidebar;

  /// No description provided for @accounts.
  ///
  /// In en, this message translates to:
  /// **'Accounts'**
  String get accounts;

  /// No description provided for @currentAccount.
  ///
  /// In en, this message translates to:
  /// **'Current account'**
  String get currentAccount;

  /// No description provided for @switchAccount.
  ///
  /// In en, this message translates to:
  /// **'Switch account'**
  String get switchAccount;

  /// No description provided for @addGoogleAccount.
  ///
  /// In en, this message translates to:
  /// **'Add Google account'**
  String get addGoogleAccount;

  /// No description provided for @addMicrosoftAccount.
  ///
  /// In en, this message translates to:
  /// **'Add Microsoft account'**
  String get addMicrosoftAccount;

  /// No description provided for @googleProvider.
  ///
  /// In en, this message translates to:
  /// **'Google'**
  String get googleProvider;

  /// No description provided for @microsoftProvider.
  ///
  /// In en, this message translates to:
  /// **'Microsoft'**
  String get microsoftProvider;

  /// No description provided for @signedInAccount.
  ///
  /// In en, this message translates to:
  /// **'Signed in'**
  String get signedInAccount;

  /// No description provided for @removeAccount.
  ///
  /// In en, this message translates to:
  /// **'Remove account…'**
  String get removeAccount;

  /// No description provided for @removingAccount.
  ///
  /// In en, this message translates to:
  /// **'Removing account…'**
  String get removingAccount;

  /// No description provided for @removeAccountDescription.
  ///
  /// In en, this message translates to:
  /// **'Stop syncing and remove this account’s data from this device.'**
  String get removeAccountDescription;

  /// No description provided for @removeAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove {account} from BusyMax?'**
  String removeAccountTitle(String account);

  /// No description provided for @removeAccountConfirmation.
  ///
  /// In en, this message translates to:
  /// **'This deletes cached tasks, calendars, events, reminders, and pending offline changes from this device. Unsynced changes will be lost. Provider copies of calendars, events, task lists, and tasks are not deleted.'**
  String get removeAccountConfirmation;

  /// No description provided for @revokeGoogleAccess.
  ///
  /// In en, this message translates to:
  /// **'Also revoke BusyMax’s access to this Google Account'**
  String get revokeGoogleAccess;

  /// No description provided for @revokeGoogleAccessDescription.
  ///
  /// In en, this message translates to:
  /// **'You will need to grant access again before reconnecting.'**
  String get revokeGoogleAccessDescription;

  /// No description provided for @removeAccountAction.
  ///
  /// In en, this message translates to:
  /// **'Remove account'**
  String get removeAccountAction;

  /// No description provided for @removeAccountFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not finish removing the account. Try again.'**
  String get removeAccountFailed;

  /// No description provided for @accountRemovedGoogleRevokeFailed.
  ///
  /// In en, this message translates to:
  /// **'The account was removed from this device, but BusyMax could not revoke Google access. You can revoke it from your Google Account.'**
  String get accountRemovedGoogleRevokeFailed;

  /// No description provided for @newTaskList.
  ///
  /// In en, this message translates to:
  /// **'New task list'**
  String get newTaskList;

  /// No description provided for @taskListCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create the task list: {error}'**
  String taskListCreateFailed(String error);

  /// No description provided for @taskListRenameFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not rename the task list: {error}'**
  String taskListRenameFailed(String error);

  /// No description provided for @taskListDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the task list: {error}'**
  String taskListDeleteFailed(String error);

  /// No description provided for @taskListPendingChangesPreventRemoval.
  ///
  /// In en, this message translates to:
  /// **'Synchronize the account, or resolve this task list’s blocked changes in Diagnostics, before deleting or removing the list.'**
  String get taskListPendingChangesPreventRemoval;

  /// No description provided for @signInToViewTaskLists.
  ///
  /// In en, this message translates to:
  /// **'Sign in to view task lists.'**
  String get signInToViewTaskLists;

  /// No description provided for @noTaskListsSynced.
  ///
  /// In en, this message translates to:
  /// **'No task lists synced yet.'**
  String get noTaskListsSynced;

  /// No description provided for @listActions.
  ///
  /// In en, this message translates to:
  /// **'List actions'**
  String get listActions;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @renameList.
  ///
  /// In en, this message translates to:
  /// **'Rename list'**
  String get renameList;

  /// No description provided for @deleteList.
  ///
  /// In en, this message translates to:
  /// **'Delete list'**
  String get deleteList;

  /// No description provided for @unshare.
  ///
  /// In en, this message translates to:
  /// **'Unshare'**
  String get unshare;

  /// No description provided for @readOnlyTaskListCannotRename.
  ///
  /// In en, this message translates to:
  /// **'This task list is read-only and cannot be renamed.'**
  String get readOnlyTaskListCannotRename;

  /// No description provided for @taskListCannotDelete.
  ///
  /// In en, this message translates to:
  /// **'This task list cannot be deleted with your current permissions.'**
  String get taskListCannotDelete;

  /// No description provided for @builtInMicrosoftList.
  ///
  /// In en, this message translates to:
  /// **'Built-in'**
  String get builtInMicrosoftList;

  /// No description provided for @builtInMicrosoftListCannotRenameDelete.
  ///
  /// In en, this message translates to:
  /// **'Built-in Microsoft To Do lists cannot be renamed or deleted.'**
  String get builtInMicrosoftListCannotRenameDelete;

  /// No description provided for @deleteListConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{title}\" from Google Tasks?'**
  String deleteListConfirmation(String title);

  /// No description provided for @deleteTaskListConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{title}\" and all of its tasks?'**
  String deleteTaskListConfirmation(String title);

  /// No description provided for @unshareTaskListConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Unshare \"{title}\" from this account?'**
  String unshareTaskListConfirmation(String title);

  /// No description provided for @deleteEvent.
  ///
  /// In en, this message translates to:
  /// **'Delete Event'**
  String get deleteEvent;

  /// No description provided for @title.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get title;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @newTask.
  ///
  /// In en, this message translates to:
  /// **'New task'**
  String get newTask;

  /// No description provided for @clearCompleted.
  ///
  /// In en, this message translates to:
  /// **'Clear completed'**
  String get clearCompleted;

  /// No description provided for @refreshList.
  ///
  /// In en, this message translates to:
  /// **'Refresh list'**
  String get refreshList;

  /// No description provided for @refreshAll.
  ///
  /// In en, this message translates to:
  /// **'Refresh all'**
  String get refreshAll;

  /// No description provided for @refreshAccount.
  ///
  /// In en, this message translates to:
  /// **'Refresh account'**
  String get refreshAccount;

  /// No description provided for @refreshCollection.
  ///
  /// In en, this message translates to:
  /// **'Refresh collection'**
  String get refreshCollection;

  /// No description provided for @syncPartiallyCompleted.
  ///
  /// In en, this message translates to:
  /// **'Refresh partially completed'**
  String get syncPartiallyCompleted;

  /// No description provided for @syncDeferred.
  ///
  /// In en, this message translates to:
  /// **'Refresh deferred'**
  String get syncDeferred;

  /// No description provided for @syncPendingChanges.
  ///
  /// In en, this message translates to:
  /// **'Local changes pending'**
  String get syncPendingChanges;

  /// No description provided for @syncFailedLocalChanges.
  ///
  /// In en, this message translates to:
  /// **'Some local changes could not sync'**
  String get syncFailedLocalChanges;

  /// No description provided for @syncQueued.
  ///
  /// In en, this message translates to:
  /// **'Refresh queued'**
  String get syncQueued;

  /// No description provided for @syncNotYetRefreshed.
  ///
  /// In en, this message translates to:
  /// **'Not synced yet'**
  String get syncNotYetRefreshed;

  /// No description provided for @syncLastRefreshed.
  ///
  /// In en, this message translates to:
  /// **'Last refreshed {date}'**
  String syncLastRefreshed(String date);

  /// No description provided for @scheduleCoverageWarning.
  ///
  /// In en, this message translates to:
  /// **'Some events may be missing.'**
  String get scheduleCoverageWarning;

  /// No description provided for @listRefreshed.
  ///
  /// In en, this message translates to:
  /// **'List refreshed.'**
  String get listRefreshed;

  /// No description provided for @exportedFile.
  ///
  /// In en, this message translates to:
  /// **'Exported to {path}'**
  String exportedFile(String path);

  /// No description provided for @exportFailed.
  ///
  /// In en, this message translates to:
  /// **'Export failed: {error}'**
  String exportFailed(String error);

  /// No description provided for @refreshFailed.
  ///
  /// In en, this message translates to:
  /// **'Refresh failed: {error}'**
  String refreshFailed(String error);

  /// No description provided for @selectOrCreateTaskList.
  ///
  /// In en, this message translates to:
  /// **'Select or create a task list to begin.'**
  String get selectOrCreateTaskList;

  /// No description provided for @signInToViewTasks.
  ///
  /// In en, this message translates to:
  /// **'Sign in to view tasks.'**
  String get signInToViewTasks;

  /// No description provided for @noTasks.
  ///
  /// In en, this message translates to:
  /// **'No tasks.'**
  String get noTasks;

  /// No description provided for @noTasksYet.
  ///
  /// In en, this message translates to:
  /// **'No tasks yet'**
  String get noTasksYet;

  /// No description provided for @noTasksYetMessage.
  ///
  /// In en, this message translates to:
  /// **'Create a task or refresh your accounts to get started.'**
  String get noTasksYetMessage;

  /// No description provided for @noTasksInList.
  ///
  /// In en, this message translates to:
  /// **'No tasks in this list.'**
  String get noTasksInList;

  /// No description provided for @overdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get overdue;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @tomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get tomorrow;

  /// No description provided for @upcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get upcoming;

  /// No description provided for @noDate.
  ///
  /// In en, this message translates to:
  /// **'No date'**
  String get noDate;

  /// No description provided for @completed.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get completed;

  /// No description provided for @duePrefix.
  ///
  /// In en, this message translates to:
  /// **'Due {date}'**
  String duePrefix(String date);

  /// No description provided for @dateTimeDisplay.
  ///
  /// In en, this message translates to:
  /// **'{date} · {time}'**
  String dateTimeDisplay(String date, String time);

  /// No description provided for @taskDetails.
  ///
  /// In en, this message translates to:
  /// **'Task details'**
  String get taskDetails;

  /// No description provided for @editTask.
  ///
  /// In en, this message translates to:
  /// **'Edit Task'**
  String get editTask;

  /// No description provided for @noTaskSelected.
  ///
  /// In en, this message translates to:
  /// **'No task selected.'**
  String get noTaskSelected;

  /// No description provided for @noTaskSelectedHelper.
  ///
  /// In en, this message translates to:
  /// **'Select a task to view and edit details.'**
  String get noTaskSelectedHelper;

  /// No description provided for @taskUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Task unavailable.'**
  String get taskUnavailable;

  /// No description provided for @signInToEditTasks.
  ///
  /// In en, this message translates to:
  /// **'Sign in to edit tasks.'**
  String get signInToEditTasks;

  /// No description provided for @refreshTask.
  ///
  /// In en, this message translates to:
  /// **'Refresh task'**
  String get refreshTask;

  /// No description provided for @primarySection.
  ///
  /// In en, this message translates to:
  /// **'Primary'**
  String get primarySection;

  /// No description provided for @statusSection.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get statusSection;

  /// No description provided for @openStatus.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get openStatus;

  /// No description provided for @doneStatus.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get doneStatus;

  /// No description provided for @taskStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get taskStatus;

  /// No description provided for @taskStatusNone.
  ///
  /// In en, this message translates to:
  /// **'No status'**
  String get taskStatusNone;

  /// No description provided for @taskStatusNeedsAction.
  ///
  /// In en, this message translates to:
  /// **'Needs action'**
  String get taskStatusNeedsAction;

  /// No description provided for @taskStatusInProcess.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get taskStatusInProcess;

  /// No description provided for @taskStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get taskStatusCompleted;

  /// No description provided for @taskStatusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get taskStatusCancelled;

  /// No description provided for @completionPercent.
  ///
  /// In en, this message translates to:
  /// **'{percent}% completed'**
  String completionPercent(int percent);

  /// No description provided for @completionDate.
  ///
  /// In en, this message translates to:
  /// **'Completion date'**
  String get completionDate;

  /// No description provided for @priority.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get priority;

  /// No description provided for @priorityNone.
  ///
  /// In en, this message translates to:
  /// **'No priority'**
  String get priorityNone;

  /// No description provided for @priorityHighValue.
  ///
  /// In en, this message translates to:
  /// **'Priority {priority} · High'**
  String priorityHighValue(int priority);

  /// No description provided for @priorityMediumValue.
  ///
  /// In en, this message translates to:
  /// **'Priority {priority} · Medium'**
  String priorityMediumValue(int priority);

  /// No description provided for @priorityLowValue.
  ///
  /// In en, this message translates to:
  /// **'Priority {priority} · Low'**
  String priorityLowValue(int priority);

  /// No description provided for @taskUrl.
  ///
  /// In en, this message translates to:
  /// **'URL'**
  String get taskUrl;

  /// No description provided for @invalidTaskUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter an absolute URL, including its scheme.'**
  String get invalidTaskUrl;

  /// No description provided for @classification.
  ///
  /// In en, this message translates to:
  /// **'Classification'**
  String get classification;

  /// No description provided for @classificationPublic.
  ///
  /// In en, this message translates to:
  /// **'When shared, show the full task'**
  String get classificationPublic;

  /// No description provided for @classificationConfidential.
  ///
  /// In en, this message translates to:
  /// **'When shared, show only busy'**
  String get classificationConfidential;

  /// No description provided for @classificationPrivate.
  ///
  /// In en, this message translates to:
  /// **'When shared, hide this task'**
  String get classificationPrivate;

  /// No description provided for @pinTask.
  ///
  /// In en, this message translates to:
  /// **'Pin task'**
  String get pinTask;

  /// No description provided for @notes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get notes;

  /// No description provided for @dueDate.
  ///
  /// In en, this message translates to:
  /// **'Due date'**
  String get dueDate;

  /// No description provided for @clearDueDate.
  ///
  /// In en, this message translates to:
  /// **'Clear due date'**
  String get clearDueDate;

  /// No description provided for @dueTime.
  ///
  /// In en, this message translates to:
  /// **'Due time'**
  String get dueTime;

  /// No description provided for @startDate.
  ///
  /// In en, this message translates to:
  /// **'Start date'**
  String get startDate;

  /// No description provided for @startTime.
  ///
  /// In en, this message translates to:
  /// **'Start time'**
  String get startTime;

  /// No description provided for @endDate.
  ///
  /// In en, this message translates to:
  /// **'End Date'**
  String get endDate;

  /// No description provided for @endTime.
  ///
  /// In en, this message translates to:
  /// **'End Time'**
  String get endTime;

  /// No description provided for @reminderDate.
  ///
  /// In en, this message translates to:
  /// **'Reminder date'**
  String get reminderDate;

  /// No description provided for @reminderTime.
  ///
  /// In en, this message translates to:
  /// **'Reminder time'**
  String get reminderTime;

  /// No description provided for @reminder.
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get reminder;

  /// No description provided for @addReminder.
  ///
  /// In en, this message translates to:
  /// **'Add Reminder'**
  String get addReminder;

  /// No description provided for @reminders.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get reminders;

  /// No description provided for @noReminders.
  ///
  /// In en, this message translates to:
  /// **'No reminders'**
  String get noReminders;

  /// No description provided for @editReminder.
  ///
  /// In en, this message translates to:
  /// **'Edit reminder'**
  String get editReminder;

  /// No description provided for @beforeTaskStarts.
  ///
  /// In en, this message translates to:
  /// **'Before the task starts'**
  String get beforeTaskStarts;

  /// Reminder timing relative to the task's due time/deadline, not task completion.
  ///
  /// In en, this message translates to:
  /// **'Before the task is due'**
  String get beforeTaskDue;

  /// No description provided for @afterTaskStarts.
  ///
  /// In en, this message translates to:
  /// **'After the task starts'**
  String get afterTaskStarts;

  /// No description provided for @afterTaskDue.
  ///
  /// In en, this message translates to:
  /// **'After the task is due'**
  String get afterTaskDue;

  /// No description provided for @relativeToTaskStart.
  ///
  /// In en, this message translates to:
  /// **'Relative to the task start date'**
  String get relativeToTaskStart;

  /// No description provided for @relativeToTaskDue.
  ///
  /// In en, this message translates to:
  /// **'Relative to the task due date'**
  String get relativeToTaskDue;

  /// No description provided for @reminderTimeOfDay.
  ///
  /// In en, this message translates to:
  /// **'Time of day'**
  String get reminderTimeOfDay;

  /// No description provided for @absoluteReminder.
  ///
  /// In en, this message translates to:
  /// **'At a date and time'**
  String get absoluteReminder;

  /// No description provided for @reminderAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get reminderAmount;

  /// No description provided for @reminderUnit.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get reminderUnit;

  /// No description provided for @reminderUnitSeconds.
  ///
  /// In en, this message translates to:
  /// **'Seconds'**
  String get reminderUnitSeconds;

  /// No description provided for @reminderUnitMinutes.
  ///
  /// In en, this message translates to:
  /// **'Minutes'**
  String get reminderUnitMinutes;

  /// No description provided for @reminderUnitHours.
  ///
  /// In en, this message translates to:
  /// **'Hours'**
  String get reminderUnitHours;

  /// No description provided for @reminderUnitDays.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get reminderUnitDays;

  /// No description provided for @reminderUnitWeeks.
  ///
  /// In en, this message translates to:
  /// **'Weeks'**
  String get reminderUnitWeeks;

  /// No description provided for @reminderAtTaskStart.
  ///
  /// In en, this message translates to:
  /// **'At the task start'**
  String get reminderAtTaskStart;

  /// No description provided for @reminderAtTaskDue.
  ///
  /// In en, this message translates to:
  /// **'At the task due time'**
  String get reminderAtTaskDue;

  /// No description provided for @unsupportedReminder.
  ///
  /// In en, this message translates to:
  /// **'This reminder type is preserved but its time cannot be edited.'**
  String get unsupportedReminder;

  /// No description provided for @relatedRemindersTitle.
  ///
  /// In en, this message translates to:
  /// **'Keep related reminders?'**
  String get relatedRemindersTitle;

  /// No description provided for @relatedRemindersDescription.
  ///
  /// In en, this message translates to:
  /// **'This date has {count} related reminders. Keep them at their current date and time?'**
  String relatedRemindersDescription(int count);

  /// No description provided for @discardRelatedReminders.
  ///
  /// In en, this message translates to:
  /// **'Discard reminders'**
  String get discardRelatedReminders;

  /// No description provided for @keepRelatedReminders.
  ///
  /// In en, this message translates to:
  /// **'Keep reminders'**
  String get keepRelatedReminders;

  /// No description provided for @addGuest.
  ///
  /// In en, this message translates to:
  /// **'Add Guest'**
  String get addGuest;

  /// No description provided for @addGuestEmail.
  ///
  /// In en, this message translates to:
  /// **'Add guest email'**
  String get addGuestEmail;

  /// No description provided for @removeReminder.
  ///
  /// In en, this message translates to:
  /// **'Remove reminder'**
  String get removeReminder;

  /// No description provided for @off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get off;

  /// No description provided for @repeat.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get repeat;

  /// No description provided for @repeatNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get repeatNone;

  /// No description provided for @noneValue.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get noneValue;

  /// No description provided for @repeatDaily.
  ///
  /// In en, this message translates to:
  /// **'Daily'**
  String get repeatDaily;

  /// No description provided for @repeatWeekly.
  ///
  /// In en, this message translates to:
  /// **'Weekly'**
  String get repeatWeekly;

  /// No description provided for @repeatMonthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get repeatMonthly;

  /// No description provided for @repeatYearly.
  ///
  /// In en, this message translates to:
  /// **'Yearly'**
  String get repeatYearly;

  /// Standalone label for the numeric interval used by daily, weekly, monthly, and yearly recurrence.
  ///
  /// In en, this message translates to:
  /// **'Interval'**
  String get repeatEvery;

  /// Recurrence editor label introducing the selected weekdays, month days, or ordinal weekday.
  ///
  /// In en, this message translates to:
  /// **'Repeat on'**
  String get repeatOn;

  /// No description provided for @repeatEnd.
  ///
  /// In en, this message translates to:
  /// **'End repeat'**
  String get repeatEnd;

  /// No description provided for @repeatNever.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get repeatNever;

  /// No description provided for @repeatUntil.
  ///
  /// In en, this message translates to:
  /// **'On date'**
  String get repeatUntil;

  /// No description provided for @repeatAfter.
  ///
  /// In en, this message translates to:
  /// **'After a number of occurrences'**
  String get repeatAfter;

  /// No description provided for @repeatCount.
  ///
  /// In en, this message translates to:
  /// **'Occurrences'**
  String get repeatCount;

  /// No description provided for @repeatDayOfMonth.
  ///
  /// In en, this message translates to:
  /// **'Days of month'**
  String get repeatDayOfMonth;

  /// No description provided for @repeatMonths.
  ///
  /// In en, this message translates to:
  /// **'Months'**
  String get repeatMonths;

  /// No description provided for @repeatOrdinal.
  ///
  /// In en, this message translates to:
  /// **'Weekday position'**
  String get repeatOrdinal;

  /// No description provided for @repeatSpecificDays.
  ///
  /// In en, this message translates to:
  /// **'Specific days'**
  String get repeatSpecificDays;

  /// No description provided for @repeatFirst.
  ///
  /// In en, this message translates to:
  /// **'First'**
  String get repeatFirst;

  /// No description provided for @repeatSecond.
  ///
  /// In en, this message translates to:
  /// **'Second'**
  String get repeatSecond;

  /// No description provided for @repeatThird.
  ///
  /// In en, this message translates to:
  /// **'Third'**
  String get repeatThird;

  /// No description provided for @repeatFourth.
  ///
  /// In en, this message translates to:
  /// **'Fourth'**
  String get repeatFourth;

  /// No description provided for @repeatFifth.
  ///
  /// In en, this message translates to:
  /// **'Fifth'**
  String get repeatFifth;

  /// No description provided for @repeatSecondToLast.
  ///
  /// In en, this message translates to:
  /// **'Second to last'**
  String get repeatSecondToLast;

  /// No description provided for @repeatLast.
  ///
  /// In en, this message translates to:
  /// **'Last'**
  String get repeatLast;

  /// No description provided for @repeatAnyDay.
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get repeatAnyDay;

  /// No description provided for @repeatWeekday.
  ///
  /// In en, this message translates to:
  /// **'Weekday'**
  String get repeatWeekday;

  /// No description provided for @repeatWeekendDay.
  ///
  /// In en, this message translates to:
  /// **'Weekend day'**
  String get repeatWeekendDay;

  /// Sentence-form day label used inside ordinal recurrence summaries. {dayKey} is MO through SU, day, weekday, or weekend; {day} is the locale-formatted weekday fallback.
  ///
  /// In en, this message translates to:
  /// **'{dayKey, select, MO{Monday} TU{Tuesday} WE{Wednesday} TH{Thursday} FR{Friday} SA{Saturday} SU{Sunday} day{day} weekday{weekday} weekend{weekend day} other{{day}}}'**
  String repeatOrdinalDaySummary(String dayKey, String day);

  /// No description provided for @repeatEveryDays.
  ///
  /// In en, this message translates to:
  /// **'Every {count} days'**
  String repeatEveryDays(int count);

  /// No description provided for @repeatEveryWeeks.
  ///
  /// In en, this message translates to:
  /// **'Every {count} weeks'**
  String repeatEveryWeeks(int count);

  /// No description provided for @repeatEveryMonths.
  ///
  /// In en, this message translates to:
  /// **'Every {count} months'**
  String repeatEveryMonths(int count);

  /// No description provided for @repeatEveryYears.
  ///
  /// In en, this message translates to:
  /// **'Every {count} years'**
  String repeatEveryYears(int count);

  /// Sentence fragment appended to a recurrence summary; {days} is a localized list of weekdays.
  ///
  /// In en, this message translates to:
  /// **'on {days}'**
  String repeatOnDaysSummary(String days);

  /// Sentence fragment appended to a recurrence summary; {days} is a localized list of day-of-month numbers.
  ///
  /// In en, this message translates to:
  /// **'on day {days}'**
  String repeatOnMonthDaysSummary(String days);

  /// Complete sentence fragment for ordinal recurrence. {position} is one of first, second, third, fourth, fifth, secondToLast, or last; {days} is a localized weekday.
  ///
  /// In en, this message translates to:
  /// **'{position, select, first{on the first {days}} second{on the second {days}} third{on the third {days}} fourth{on the fourth {days}} fifth{on the fifth {days}} secondToLast{on the second to last {days}} last{on the last {days}} other{on {days}}}'**
  String repeatOnOrdinalSummary(String position, String days);

  /// Sentence fragment for selected recurrence months; {months} is a localized list of month names.
  ///
  /// In en, this message translates to:
  /// **'in {months}'**
  String repeatInMonthsSummary(String months);

  /// Sentence fragment summarizing a finite recurrence count.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} time} other{{count} times}}'**
  String repeatTimesSummary(int count);

  /// Sentence fragment for the recurrence end date.
  ///
  /// In en, this message translates to:
  /// **'until {date}'**
  String repeatUntilSummary(String date);

  /// No description provided for @unsupportedRecurrencePreserved.
  ///
  /// In en, this message translates to:
  /// **'This recurrence rule uses options that this editor does not change.'**
  String get unsupportedRecurrencePreserved;

  /// No description provided for @taskRecurrenceDestinationUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This list cannot use this repeat pattern. Change the pattern or choose another list.'**
  String get taskRecurrenceDestinationUnsupported;

  /// No description provided for @taskRecurrenceRequiresDate.
  ///
  /// In en, this message translates to:
  /// **'Add a start or due date to use this repeat pattern, or turn off repeat.'**
  String get taskRecurrenceRequiresDate;

  /// No description provided for @recurrenceUnsupportedByProvider.
  ///
  /// In en, this message translates to:
  /// **'This recurrence cannot be used with {provider}.'**
  String recurrenceUnsupportedByProvider(String provider);

  /// No description provided for @importance.
  ///
  /// In en, this message translates to:
  /// **'Importance'**
  String get importance;

  /// No description provided for @importanceLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get importanceLow;

  /// No description provided for @importanceNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get importanceNormal;

  /// No description provided for @importanceHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get importanceHigh;

  /// No description provided for @categories.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get categories;

  /// No description provided for @scheduleSection.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get scheduleSection;

  /// No description provided for @dueGroup.
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get dueGroup;

  /// No description provided for @startGroup.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get startGroup;

  /// No description provided for @reminderGroup.
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get reminderGroup;

  /// No description provided for @organizationSection.
  ///
  /// In en, this message translates to:
  /// **'Organization'**
  String get organizationSection;

  /// No description provided for @actionsSection.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get actionsSection;

  /// No description provided for @advancedSection.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get advancedSection;

  /// No description provided for @addCategory.
  ///
  /// In en, this message translates to:
  /// **'Add category'**
  String get addCategory;

  /// No description provided for @list.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get list;

  /// No description provided for @microsoftMoveUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Moving between lists is not supported for Microsoft To Do accounts in this version.'**
  String get microsoftMoveUnsupported;

  /// No description provided for @createSubtask.
  ///
  /// In en, this message translates to:
  /// **'Create subtask'**
  String get createSubtask;

  /// No description provided for @subtasks.
  ///
  /// In en, this message translates to:
  /// **'Subtasks'**
  String get subtasks;

  /// No description provided for @duplicateTask.
  ///
  /// In en, this message translates to:
  /// **'Duplicate task'**
  String get duplicateTask;

  /// No description provided for @taskDuplicated.
  ///
  /// In en, this message translates to:
  /// **'Task duplicated.'**
  String get taskDuplicated;

  /// No description provided for @taskDuplicateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not duplicate the task: {error}'**
  String taskDuplicateFailed(String error);

  /// No description provided for @hideSubtasks.
  ///
  /// In en, this message translates to:
  /// **'Hide subtasks'**
  String get hideSubtasks;

  /// No description provided for @hideClosedSubtasks.
  ///
  /// In en, this message translates to:
  /// **'Hide closed subtasks'**
  String get hideClosedSubtasks;

  /// No description provided for @moveToTop.
  ///
  /// In en, this message translates to:
  /// **'Move to top'**
  String get moveToTop;

  /// No description provided for @deleteTask.
  ///
  /// In en, this message translates to:
  /// **'Delete Task'**
  String get deleteTask;

  /// No description provided for @newSubtask.
  ///
  /// In en, this message translates to:
  /// **'New subtask'**
  String get newSubtask;

  /// No description provided for @deleteTaskConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{title}\"?'**
  String deleteTaskConfirmation(String title);

  /// No description provided for @deleteAssignedTaskWarning.
  ///
  /// In en, this message translates to:
  /// **'This also deletes the original task in Google Docs or Chat Spaces.'**
  String get deleteAssignedTaskWarning;

  /// No description provided for @metadata.
  ///
  /// In en, this message translates to:
  /// **'Metadata'**
  String get metadata;

  /// No description provided for @id.
  ///
  /// In en, this message translates to:
  /// **'ID'**
  String get id;

  /// No description provided for @etag.
  ///
  /// In en, this message translates to:
  /// **'ETag'**
  String get etag;

  /// No description provided for @updated.
  ///
  /// In en, this message translates to:
  /// **'Updated'**
  String get updated;

  /// Metadata label for the immediate parent task of a subtask.
  ///
  /// In en, this message translates to:
  /// **'Parent'**
  String get parent;

  /// No description provided for @position.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get position;

  /// No description provided for @webLink.
  ///
  /// In en, this message translates to:
  /// **'Web link'**
  String get webLink;

  /// No description provided for @assignment.
  ///
  /// In en, this message translates to:
  /// **'Assignment'**
  String get assignment;

  /// No description provided for @localState.
  ///
  /// In en, this message translates to:
  /// **'Local state'**
  String get localState;

  /// No description provided for @pendingSync.
  ///
  /// In en, this message translates to:
  /// **'Pending sync'**
  String get pendingSync;

  /// No description provided for @synced.
  ///
  /// In en, this message translates to:
  /// **'Synced'**
  String get synced;

  /// No description provided for @account.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// No description provided for @sync.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get sync;

  /// Troubleshooting action that forces a complete resynchronization of every connected account.
  ///
  /// In en, this message translates to:
  /// **'Force full resync'**
  String get forceFullResync;

  /// Explanation shown above the force-full-resync troubleshooting action in Diagnostics.
  ///
  /// In en, this message translates to:
  /// **'Rebuild Calendar and Tasks baselines where supported for eligible accounts, and check subscriptions. Use this to troubleshoot synchronization.'**
  String get forceFullResyncDescription;

  /// No description provided for @runInBackgroundWhenClosed.
  ///
  /// In en, this message translates to:
  /// **'Continue running when the window is closed'**
  String get runInBackgroundWhenClosed;

  /// No description provided for @showTrayIcon.
  ///
  /// In en, this message translates to:
  /// **'Show tray icon'**
  String get showTrayIcon;

  /// No description provided for @startMinimizedToTray.
  ///
  /// In en, this message translates to:
  /// **'Start minimized to the tray'**
  String get startMinimizedToTray;

  /// No description provided for @launchAtLogin.
  ///
  /// In en, this message translates to:
  /// **'Launch at login'**
  String get launchAtLogin;

  /// No description provided for @launchAtLoginDescription.
  ///
  /// In en, this message translates to:
  /// **'Start BusyMax in the background so reminders work after you sign in.'**
  String get launchAtLoginDescription;

  /// No description provided for @launchAtLoginFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update the launch-at-login setting.'**
  String get launchAtLoginFailed;

  /// No description provided for @requiresTrayIcon.
  ///
  /// In en, this message translates to:
  /// **'Requires the tray icon.'**
  String get requiresTrayIcon;

  /// No description provided for @syncFailed.
  ///
  /// In en, this message translates to:
  /// **'Sync failed: {error}'**
  String syncFailed(String error);

  /// No description provided for @notifySyncFailures.
  ///
  /// In en, this message translates to:
  /// **'Notifications on sync failure'**
  String get notifySyncFailures;

  /// No description provided for @notifyConflicts.
  ///
  /// In en, this message translates to:
  /// **'Notifications on conflicts'**
  String get notifyConflicts;

  /// No description provided for @notifyDueToday.
  ///
  /// In en, this message translates to:
  /// **'Due-today notifications'**
  String get notifyDueToday;

  /// No description provided for @eventReminders.
  ///
  /// In en, this message translates to:
  /// **'Event reminders'**
  String get eventReminders;

  /// No description provided for @onState.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get onState;

  /// No description provided for @taskReminders.
  ///
  /// In en, this message translates to:
  /// **'Task reminders'**
  String get taskReminders;

  /// No description provided for @notificationDetailLevel.
  ///
  /// In en, this message translates to:
  /// **'Notification detail level'**
  String get notificationDetailLevel;

  /// No description provided for @notificationDetailPrivate.
  ///
  /// In en, this message translates to:
  /// **'Private'**
  String get notificationDetailPrivate;

  /// No description provided for @notificationDetailNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get notificationDetailNormal;

  /// No description provided for @quietHours.
  ///
  /// In en, this message translates to:
  /// **'Quiet hours'**
  String get quietHours;

  /// No description provided for @quietHoursDescription.
  ///
  /// In en, this message translates to:
  /// **'Pause notifications during this period.'**
  String get quietHoursDescription;

  /// No description provided for @quietHoursStart.
  ///
  /// In en, this message translates to:
  /// **'Quiet hours start'**
  String get quietHoursStart;

  /// No description provided for @quietHoursEnd.
  ///
  /// In en, this message translates to:
  /// **'Quiet hours end'**
  String get quietHoursEnd;

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// No description provided for @windowsNotificationsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Windows notifications are unavailable'**
  String get windowsNotificationsUnavailable;

  /// No description provided for @windowsNotificationsUnpackaged.
  ///
  /// In en, this message translates to:
  /// **'This unpackaged development run cannot use Windows notifications. Install the test-signed MSIX to test reminders.'**
  String get windowsNotificationsUnpackaged;

  /// No description provided for @windowsNotificationsInstalledFailure.
  ///
  /// In en, this message translates to:
  /// **'BusyMax could not initialize Windows notifications. Reminders will not appear until this installation problem is resolved.'**
  String get windowsNotificationsInstalledFailure;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// Standalone noun used for the System section in the Settings sidebar and page heading.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeFamily.
  ///
  /// In en, this message translates to:
  /// **'Theme family'**
  String get themeFamily;

  /// No description provided for @themeFamilyYaru.
  ///
  /// In en, this message translates to:
  /// **'Native Ubuntu (Yaru)'**
  String get themeFamilyYaru;

  /// No description provided for @localization.
  ///
  /// In en, this message translates to:
  /// **'Localization'**
  String get localization;

  /// No description provided for @currentLocale.
  ///
  /// In en, this message translates to:
  /// **'Current locale'**
  String get currentLocale;

  /// No description provided for @privacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get privacy;

  /// No description provided for @redactTaskContentInDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Redact task content in diagnostics'**
  String get redactTaskContentInDiagnostics;

  /// No description provided for @developerDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Developer diagnostics'**
  String get developerDiagnostics;

  /// No description provided for @diagnostics.
  ///
  /// In en, this message translates to:
  /// **'Diagnostics'**
  String get diagnostics;

  /// No description provided for @apiInspectorDisabled.
  ///
  /// In en, this message translates to:
  /// **'Show API inspector'**
  String get apiInspectorDisabled;

  /// No description provided for @googleTasksApi.
  ///
  /// In en, this message translates to:
  /// **'Google Tasks API'**
  String get googleTasksApi;

  /// No description provided for @discoveryRevision.
  ///
  /// In en, this message translates to:
  /// **'Discovery revision: {revision}'**
  String discoveryRevision(String revision);

  /// No description provided for @implementedMethods.
  ///
  /// In en, this message translates to:
  /// **'Implemented methods'**
  String get implementedMethods;

  /// No description provided for @supportsTasksScopes.
  ///
  /// In en, this message translates to:
  /// **'Supports tasks and tasks.readonly scopes'**
  String get supportsTasksScopes;

  /// No description provided for @requiresTasksScope.
  ///
  /// In en, this message translates to:
  /// **'Requires tasks scope'**
  String get requiresTasksScope;

  /// No description provided for @blockedPendingOperations.
  ///
  /// In en, this message translates to:
  /// **'Blocked pending operations'**
  String get blockedPendingOperations;

  /// No description provided for @signInToInspectPendingOperations.
  ///
  /// In en, this message translates to:
  /// **'Sign in to inspect pending operations.'**
  String get signInToInspectPendingOperations;

  /// No description provided for @noBlockedPendingOperations.
  ///
  /// In en, this message translates to:
  /// **'No blocked pending operations.'**
  String get noBlockedPendingOperations;

  /// No description provided for @operationActions.
  ///
  /// In en, this message translates to:
  /// **'Operation actions'**
  String get operationActions;

  /// No description provided for @pendingOpListId.
  ///
  /// In en, this message translates to:
  /// **'list={id}'**
  String pendingOpListId(String id);

  /// No description provided for @pendingOpTaskId.
  ///
  /// In en, this message translates to:
  /// **'task={id}'**
  String pendingOpTaskId(String id);

  /// No description provided for @pendingOpAttempts.
  ///
  /// In en, this message translates to:
  /// **'attempts={count}'**
  String pendingOpAttempts(int count);

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @discard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// Destructive confirmation button that throws away unsaved edits. Translate it distinctly from Cancel.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discardChangesAction;

  /// No description provided for @discardChanges.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get discardChanges;

  /// No description provided for @discardChangesConfirmation.
  ///
  /// In en, this message translates to:
  /// **'This discards unsaved edits to this task.'**
  String get discardChangesConfirmation;

  /// No description provided for @retryCompleted.
  ///
  /// In en, this message translates to:
  /// **'Retry completed.'**
  String get retryCompleted;

  /// No description provided for @discardPendingOperation.
  ///
  /// In en, this message translates to:
  /// **'Discard pending operation?'**
  String get discardPendingOperation;

  /// No description provided for @discardPendingOperationConfirmation.
  ///
  /// In en, this message translates to:
  /// **'This removes the blocked local operation. The next sync will refresh from Google Tasks.'**
  String get discardPendingOperationConfirmation;

  /// No description provided for @pendingOperationDiscarded.
  ///
  /// In en, this message translates to:
  /// **'Pending operation discarded.'**
  String get pendingOperationDiscarded;

  /// No description provided for @syncFailureNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'BusyMax sync failed'**
  String get syncFailureNotificationTitle;

  /// No description provided for @syncFailureNotificationBody.
  ///
  /// In en, this message translates to:
  /// **'Background sync failed. {message}'**
  String syncFailureNotificationBody(String message);

  /// No description provided for @conflictNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'BusyMax sync conflict'**
  String get conflictNotificationTitle;

  /// No description provided for @conflictNotificationBody.
  ///
  /// In en, this message translates to:
  /// **'A pending local change was blocked. {summary}'**
  String conflictNotificationBody(String summary);

  /// No description provided for @dueTodayNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Tasks due today'**
  String get dueTodayNotificationTitle;

  /// No description provided for @dueTodayNotificationBody.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{One task is due today.} other{{count} tasks are due today.}}'**
  String dueTodayNotificationBody(int count);

  /// No description provided for @eventReminderNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Event reminder'**
  String get eventReminderNotificationTitle;

  /// No description provided for @taskReminderNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Task reminder'**
  String get taskReminderNotificationTitle;

  /// No description provided for @eventReminderNotificationBody.
  ///
  /// In en, this message translates to:
  /// **'Event starts soon.'**
  String get eventReminderNotificationBody;

  /// No description provided for @taskReminderNotificationBody.
  ///
  /// In en, this message translates to:
  /// **'Task is due soon.'**
  String get taskReminderNotificationBody;

  /// No description provided for @notificationOpenAction.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get notificationOpenAction;

  /// No description provided for @notificationSnoozeAction.
  ///
  /// In en, this message translates to:
  /// **'Snooze 10 minutes'**
  String get notificationSnoozeAction;

  /// Non-destructive action that closes or dismisses a desktop notification. Translate distinctly from reject, discard, or cancel.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get notificationDismissAction;

  /// No description provided for @notificationDetailsHidden.
  ///
  /// In en, this message translates to:
  /// **'Details are hidden by privacy settings.'**
  String get notificationDetailsHidden;

  /// No description provided for @previousMonth.
  ///
  /// In en, this message translates to:
  /// **'Previous month'**
  String get previousMonth;

  /// No description provided for @nextMonth.
  ///
  /// In en, this message translates to:
  /// **'Next month'**
  String get nextMonth;

  /// No description provided for @openMonthView.
  ///
  /// In en, this message translates to:
  /// **'Open month view'**
  String get openMonthView;

  /// No description provided for @previousYear.
  ///
  /// In en, this message translates to:
  /// **'Previous year'**
  String get previousYear;

  /// No description provided for @nextYear.
  ///
  /// In en, this message translates to:
  /// **'Next year'**
  String get nextYear;

  /// No description provided for @openYearView.
  ///
  /// In en, this message translates to:
  /// **'Open year view'**
  String get openYearView;

  /// No description provided for @weekNumberTooltip.
  ///
  /// In en, this message translates to:
  /// **'Week {number}'**
  String weekNumberTooltip(int number);

  /// No description provided for @resizeAllDayPanel.
  ///
  /// In en, this message translates to:
  /// **'Resize the all-day panel'**
  String get resizeAllDayPanel;

  /// No description provided for @scheduleItemCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String scheduleItemCount(int count);

  /// No description provided for @readOnlyCalendar.
  ///
  /// In en, this message translates to:
  /// **'This calendar is read-only.'**
  String get readOnlyCalendar;

  /// No description provided for @selectTimeZone.
  ///
  /// In en, this message translates to:
  /// **'Select Timezone'**
  String get selectTimeZone;

  /// No description provided for @searchLocations.
  ///
  /// In en, this message translates to:
  /// **'Search locations'**
  String get searchLocations;

  /// No description provided for @noLocationsFound.
  ///
  /// In en, this message translates to:
  /// **'No locations found'**
  String get noLocationsFound;

  /// No description provided for @requiredField.
  ///
  /// In en, this message translates to:
  /// **'This field is required.'**
  String get requiredField;

  /// No description provided for @providerConnectionDescription.
  ///
  /// In en, this message translates to:
  /// **'Connect calendars and tasks from one of these providers.'**
  String get providerConnectionDescription;

  /// No description provided for @appleICloudProvider.
  ///
  /// In en, this message translates to:
  /// **'Apple iCloud Calendar'**
  String get appleICloudProvider;

  /// No description provided for @nextcloudProvider.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud'**
  String get nextcloudProvider;

  /// No description provided for @appleICloudTasksProvider.
  ///
  /// In en, this message translates to:
  /// **'Apple iCloud'**
  String get appleICloudTasksProvider;

  /// No description provided for @nextcloudTasksProvider.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud Tasks'**
  String get nextcloudTasksProvider;

  /// No description provided for @addAppleICloudAccount.
  ///
  /// In en, this message translates to:
  /// **'Add Apple iCloud Calendar account'**
  String get addAppleICloudAccount;

  /// No description provided for @addNextcloudAccount.
  ///
  /// In en, this message translates to:
  /// **'Add Nextcloud account'**
  String get addNextcloudAccount;

  /// No description provided for @waitingForAppleICloud.
  ///
  /// In en, this message translates to:
  /// **'Connecting to Apple iCloud…'**
  String get waitingForAppleICloud;

  /// No description provided for @waitingForNextcloud.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Nextcloud authorization…'**
  String get waitingForNextcloud;

  /// No description provided for @connectAppleICloudTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect Apple iCloud Calendar'**
  String get connectAppleICloudTitle;

  /// No description provided for @appleAccountEmail.
  ///
  /// In en, this message translates to:
  /// **'Apple Account email'**
  String get appleAccountEmail;

  /// No description provided for @appleAppSpecificPassword.
  ///
  /// In en, this message translates to:
  /// **'App-specific password'**
  String get appleAppSpecificPassword;

  /// No description provided for @appleAppSpecificPasswordHelp.
  ///
  /// In en, this message translates to:
  /// **'Create an app-specific password after enabling two-factor authentication for your Apple Account.'**
  String get appleAppSpecificPasswordHelp;

  /// No description provided for @appleAppSpecificPasswordResetWarning.
  ///
  /// In en, this message translates to:
  /// **'Resetting your Apple Account password revokes app-specific passwords.'**
  String get appleAppSpecificPasswordResetWarning;

  /// No description provided for @connectNextcloudTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect Nextcloud'**
  String get connectNextcloudTitle;

  /// No description provided for @nextcloudServerUrl.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud server or CalDAV address'**
  String get nextcloudServerUrl;

  /// No description provided for @nextcloudServerUrlHelp.
  ///
  /// In en, this message translates to:
  /// **'Enter your Nextcloud server URL, or paste the primary CalDAV address copied from Nextcloud.'**
  String get nextcloudServerUrlHelp;

  /// No description provided for @nextcloudBrowserAuthorizationHelp.
  ///
  /// In en, this message translates to:
  /// **'BusyMax will open your browser. Approve access there, then return to BusyMax.'**
  String get nextcloudBrowserAuthorizationHelp;

  /// No description provided for @connectAccountAction.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connectAccountAction;

  /// No description provided for @cancelAccountConnection.
  ///
  /// In en, this message translates to:
  /// **'Cancel connection'**
  String get cancelAccountConnection;

  /// No description provided for @nextcloudAccountRemovedRevokeFailed.
  ///
  /// In en, this message translates to:
  /// **'The account was removed locally, but its Nextcloud app password could not be revoked.'**
  String get nextcloudAccountRemovedRevokeFailed;

  /// No description provided for @davReauthenticationRequired.
  ///
  /// In en, this message translates to:
  /// **'Reconnect this account to resume synchronization.'**
  String get davReauthenticationRequired;

  /// No description provided for @davTemporarilyUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This account is temporarily unavailable.'**
  String get davTemporarilyUnavailable;

  /// No description provided for @davPermissionChanged.
  ///
  /// In en, this message translates to:
  /// **'Server permissions changed. Pending edits are paused.'**
  String get davPermissionChanged;

  /// No description provided for @davUnsupportedServer.
  ///
  /// In en, this message translates to:
  /// **'This server or provider profile is not supported.'**
  String get davUnsupportedServer;

  /// No description provided for @collectionSettings.
  ///
  /// In en, this message translates to:
  /// **'Calendars and task lists'**
  String get collectionSettings;

  /// No description provided for @calendarContent.
  ///
  /// In en, this message translates to:
  /// **'Calendar events'**
  String get calendarContent;

  /// No description provided for @taskContent.
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get taskContent;

  /// No description provided for @readOnlySharedCollection.
  ///
  /// In en, this message translates to:
  /// **'Read-only'**
  String get readOnlySharedCollection;

  /// No description provided for @pendingLocally.
  ///
  /// In en, this message translates to:
  /// **'Pending locally'**
  String get pendingLocally;

  /// No description provided for @conflictBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked by conflict'**
  String get conflictBlocked;

  /// No description provided for @authenticationBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked until reconnect'**
  String get authenticationBlocked;

  /// No description provided for @operationFailed.
  ///
  /// In en, this message translates to:
  /// **'Operation failed'**
  String get operationFailed;

  /// No description provided for @keepServerVersion.
  ///
  /// In en, this message translates to:
  /// **'Keep server version'**
  String get keepServerVersion;

  /// No description provided for @reapplyLocalChange.
  ///
  /// In en, this message translates to:
  /// **'Review and reapply local change'**
  String get reapplyLocalChange;

  /// No description provided for @duplicateLocalItem.
  ///
  /// In en, this message translates to:
  /// **'Duplicate as new item'**
  String get duplicateLocalItem;

  /// No description provided for @davConnectionState.
  ///
  /// In en, this message translates to:
  /// **'Connection state'**
  String get davConnectionState;

  /// No description provided for @davConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get davConnected;

  /// No description provided for @davConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get davConnecting;

  /// No description provided for @davSignedOut.
  ///
  /// In en, this message translates to:
  /// **'Signed out'**
  String get davSignedOut;

  /// No description provided for @davLastSuccessfulSync.
  ///
  /// In en, this message translates to:
  /// **'Last successful sync: {time}'**
  String davLastSuccessfulSync(String time);

  /// No description provided for @davNeverSynced.
  ///
  /// In en, this message translates to:
  /// **'Not synchronized yet'**
  String get davNeverSynced;

  /// No description provided for @refreshCollections.
  ///
  /// In en, this message translates to:
  /// **'Refresh calendars and task lists'**
  String get refreshCollections;

  /// No description provided for @nextcloudServerHost.
  ///
  /// In en, this message translates to:
  /// **'Server: {host}'**
  String nextcloudServerHost(String host);

  /// No description provided for @collectionSupportsEvents.
  ///
  /// In en, this message translates to:
  /// **'Event calendar'**
  String get collectionSupportsEvents;

  /// No description provided for @collectionSupportsTasks.
  ///
  /// In en, this message translates to:
  /// **'Task list'**
  String get collectionSupportsTasks;

  /// No description provided for @collectionSupportsEventsAndTasks.
  ///
  /// In en, this message translates to:
  /// **'Events and tasks'**
  String get collectionSupportsEventsAndTasks;

  /// No description provided for @writableCollection.
  ///
  /// In en, this message translates to:
  /// **'Writable'**
  String get writableCollection;

  /// No description provided for @sharedCollection.
  ///
  /// In en, this message translates to:
  /// **'Shared'**
  String get sharedCollection;

  /// No description provided for @collectionLastSynced.
  ///
  /// In en, this message translates to:
  /// **'Last synchronized: {time}'**
  String collectionLastSynced(String time);

  /// No description provided for @collectionSyncError.
  ///
  /// In en, this message translates to:
  /// **'Sync issue: {code}'**
  String collectionSyncError(String code);

  /// No description provided for @syncConflicts.
  ///
  /// In en, this message translates to:
  /// **'Synchronization conflicts'**
  String get syncConflicts;

  /// No description provided for @remoteChangedAt.
  ///
  /// In en, this message translates to:
  /// **'Server changed: {time}'**
  String remoteChangedAt(String time);

  /// No description provided for @localPendingEdit.
  ///
  /// In en, this message translates to:
  /// **'Local edit: {summary}'**
  String localPendingEdit(String summary);

  /// No description provided for @conflictResolutionFailed.
  ///
  /// In en, this message translates to:
  /// **'The conflict could not be resolved.'**
  String get conflictResolutionFailed;

  /// No description provided for @recurringEventScope.
  ///
  /// In en, this message translates to:
  /// **'Recurring event scope'**
  String get recurringEventScope;

  /// No description provided for @entireSeries.
  ///
  /// In en, this message translates to:
  /// **'Entire series'**
  String get entireSeries;

  /// No description provided for @singleOccurrence.
  ///
  /// In en, this message translates to:
  /// **'This event'**
  String get singleOccurrence;

  /// No description provided for @thisAndFollowingEvents.
  ///
  /// In en, this message translates to:
  /// **'This and following events'**
  String get thisAndFollowingEvents;

  /// No description provided for @thisAndFutureUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Not supported by this provider.'**
  String get thisAndFutureUnavailable;

  /// No description provided for @thisAndFutureMoveUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This and following events cannot be moved safely. Choose this event or the entire series.'**
  String get thisAndFutureMoveUnavailable;

  /// No description provided for @entireSeriesMoveUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The recurrence rule is not available locally. Move this event instead.'**
  String get entireSeriesMoveUnavailable;

  /// No description provided for @copyEventAndDeleteOriginal.
  ///
  /// In en, this message translates to:
  /// **'Copy event and delete original?'**
  String get copyEventAndDeleteOriginal;

  /// No description provided for @copyEventMoveWarning.
  ///
  /// In en, this message translates to:
  /// **'BusyMax cannot move this event directly from {source} to {destination}. It will create the copy first and delete the original only after the copy succeeds. Event IDs will change; attendee response statuses may reset and invitations or cancellations may be sent; conference links, attachments, reminders, provider-specific fields, and recurrence exceptions may not carry over.'**
  String copyEventMoveWarning(String source, String destination);

  /// No description provided for @copyAndDelete.
  ///
  /// In en, this message translates to:
  /// **'Copy and delete'**
  String get copyAndDelete;

  /// Explains the three recurring-event scope choices: entire series, one occurrence, or this and following events.
  ///
  /// In en, this message translates to:
  /// **'Choose whether this change applies to the entire series, only this occurrence, or this and following events.'**
  String get chooseRecurringEventScope;

  /// No description provided for @taskDueBeforeStart.
  ///
  /// In en, this message translates to:
  /// **'Due must not be before start.'**
  String get taskDueBeforeStart;

  /// No description provided for @taskStartDueTimeModeMismatch.
  ///
  /// In en, this message translates to:
  /// **'Set times for both start and due, or make the task all day.'**
  String get taskStartDueTimeModeMismatch;

  /// No description provided for @deleteCalendarConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{title}\"?'**
  String deleteCalendarConfirmation(String title);

  /// No description provided for @setCustomCalendarName.
  ///
  /// In en, this message translates to:
  /// **'Set custom name'**
  String get setCustomCalendarName;

  /// No description provided for @setAction.
  ///
  /// In en, this message translates to:
  /// **'Set'**
  String get setAction;

  /// No description provided for @removeFromMyCalendars.
  ///
  /// In en, this message translates to:
  /// **'Remove from my calendars'**
  String get removeFromMyCalendars;

  /// No description provided for @removeAction.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get removeAction;

  /// No description provided for @removeOpenedSharedCalendarConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Remove \"{title}\" from BusyMax? The owner\'s calendar and events will not be deleted.'**
  String removeOpenedSharedCalendarConfirmation(String title);

  /// No description provided for @attachmentUploadUnresolved.
  ///
  /// In en, this message translates to:
  /// **'The upload may have completed. Refresh attachments to resolve its outcome before uploading again.'**
  String get attachmentUploadUnresolved;

  /// No description provided for @removeCalendarConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Remove \"{title}\" from your Google Calendar list? The shared calendar and its events will not be deleted.'**
  String removeCalendarConfirmation(String title);

  /// No description provided for @calendarCannotRemove.
  ///
  /// In en, this message translates to:
  /// **'This calendar cannot be deleted or removed from this account.'**
  String get calendarCannotRemove;

  /// No description provided for @calendarPendingChangesPreventRemoval.
  ///
  /// In en, this message translates to:
  /// **'Wait for this calendar’s pending changes to finish syncing before deleting or removing it.'**
  String get calendarPendingChangesPreventRemoval;

  /// No description provided for @calendarSubscriptions.
  ///
  /// In en, this message translates to:
  /// **'Calendar subscriptions'**
  String get calendarSubscriptions;

  /// No description provided for @calendarSubscriptionsDescription.
  ///
  /// In en, this message translates to:
  /// **'Add read-only calendars that refresh from a secure WebCal URL.'**
  String get calendarSubscriptionsDescription;

  /// No description provided for @addCalendarSubscription.
  ///
  /// In en, this message translates to:
  /// **'Add calendar subscription'**
  String get addCalendarSubscription;

  /// No description provided for @subscriptionName.
  ///
  /// In en, this message translates to:
  /// **'Local name'**
  String get subscriptionName;

  /// No description provided for @subscriptionUrl.
  ///
  /// In en, this message translates to:
  /// **'Subscription URL'**
  String get subscriptionUrl;

  /// No description provided for @subscriptionUrlHelp.
  ///
  /// In en, this message translates to:
  /// **'Enter an HTTPS or webcal URL. BusyMax keeps the complete URL in secure storage.'**
  String get subscriptionUrlHelp;

  /// No description provided for @subscriptionUrlInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid HTTPS or webcal URL without user information or a fragment.'**
  String get subscriptionUrlInvalid;

  /// No description provided for @subscriptionColor.
  ///
  /// In en, this message translates to:
  /// **'Local color'**
  String get subscriptionColor;

  /// No description provided for @subscriptionColorHelp.
  ///
  /// In en, this message translates to:
  /// **'Use a six-digit color such as #3584E4.'**
  String get subscriptionColorHelp;

  /// No description provided for @subscriptionColorInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a six-digit hexadecimal color.'**
  String get subscriptionColorInvalid;

  /// No description provided for @subscriptionRefreshMode.
  ///
  /// In en, this message translates to:
  /// **'Refresh frequency'**
  String get subscriptionRefreshMode;

  /// No description provided for @subscriptionAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get subscriptionAutomatic;

  /// No description provided for @subscriptionHourly.
  ///
  /// In en, this message translates to:
  /// **'Hourly'**
  String get subscriptionHourly;

  /// No description provided for @subscriptionSixHours.
  ///
  /// In en, this message translates to:
  /// **'Every six hours'**
  String get subscriptionSixHours;

  /// No description provided for @subscriptionDaily.
  ///
  /// In en, this message translates to:
  /// **'Daily'**
  String get subscriptionDaily;

  /// No description provided for @subscriptionSafeOrigin.
  ///
  /// In en, this message translates to:
  /// **'Source: {origin}'**
  String subscriptionSafeOrigin(String origin);

  /// No description provided for @subscriptionSafeOriginUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid URL to preview its safe origin.'**
  String get subscriptionSafeOriginUnavailable;

  /// No description provided for @subscriptionReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Read-only subscription'**
  String get subscriptionReadOnly;

  /// No description provided for @subscriptionNeverRefreshed.
  ///
  /// In en, this message translates to:
  /// **'Not refreshed yet'**
  String get subscriptionNeverRefreshed;

  /// No description provided for @subscriptionLastRefresh.
  ///
  /// In en, this message translates to:
  /// **'Last successful refresh: {time}'**
  String subscriptionLastRefresh(String time);

  /// No description provided for @subscriptionNextRefresh.
  ///
  /// In en, this message translates to:
  /// **'Next refresh: {time}'**
  String subscriptionNextRefresh(String time);

  /// No description provided for @subscriptionStatusHealthy.
  ///
  /// In en, this message translates to:
  /// **'Up to date'**
  String get subscriptionStatusHealthy;

  /// No description provided for @subscriptionStatusIssue.
  ///
  /// In en, this message translates to:
  /// **'Refresh issue: {code}'**
  String subscriptionStatusIssue(String code);

  /// No description provided for @refreshNow.
  ///
  /// In en, this message translates to:
  /// **'Refresh now'**
  String get refreshNow;

  /// No description provided for @unsubscribe.
  ///
  /// In en, this message translates to:
  /// **'Unsubscribe'**
  String get unsubscribe;

  /// No description provided for @unsubscribeCalendarTitle.
  ///
  /// In en, this message translates to:
  /// **'Unsubscribe from “{name}”?'**
  String unsubscribeCalendarTitle(String name);

  /// No description provided for @unsubscribeCalendarConfirmation.
  ///
  /// In en, this message translates to:
  /// **'This removes the local subscription and its cached events. The published calendar is not changed.'**
  String get unsubscribeCalendarConfirmation;

  /// No description provided for @addSubscriptionAction.
  ///
  /// In en, this message translates to:
  /// **'Add subscription'**
  String get addSubscriptionAction;

  /// No description provided for @subscriptionOperationFailed.
  ///
  /// In en, this message translates to:
  /// **'Calendar subscription failed: {error}'**
  String subscriptionOperationFailed(String error);

  /// No description provided for @subscriptions.
  ///
  /// In en, this message translates to:
  /// **'Subscriptions'**
  String get subscriptions;

  /// No description provided for @calendarImport.
  ///
  /// In en, this message translates to:
  /// **'Calendar import'**
  String get calendarImport;

  /// No description provided for @calendarImportDescription.
  ///
  /// In en, this message translates to:
  /// **'Select a file, review its events, then choose the writable calendar that should receive them.'**
  String get calendarImportDescription;

  /// No description provided for @importIcsFile.
  ///
  /// In en, this message translates to:
  /// **'Import .ics file'**
  String get importIcsFile;

  /// No description provided for @importIcsPreview.
  ///
  /// In en, this message translates to:
  /// **'Import calendar events'**
  String get importIcsPreview;

  /// No description provided for @importEventsFound.
  ///
  /// In en, this message translates to:
  /// **'Importable event sets: {count}'**
  String importEventsFound(int count);

  /// No description provided for @importInvalidEvents.
  ///
  /// In en, this message translates to:
  /// **'Invalid events: {count}'**
  String importInvalidEvents(int count);

  /// No description provided for @importFieldsOmitted.
  ///
  /// In en, this message translates to:
  /// **'Intentionally omitted: {fields}'**
  String importFieldsOmitted(String fields);

  /// No description provided for @noWritableCalendars.
  ///
  /// In en, this message translates to:
  /// **'No writable destination calendar is available.'**
  String get noWritableCalendars;

  /// No description provided for @importDestinationCalendar.
  ///
  /// In en, this message translates to:
  /// **'Destination calendar'**
  String get importDestinationCalendar;

  /// No description provided for @importIcsConfirm.
  ///
  /// In en, this message translates to:
  /// **'Import events'**
  String get importIcsConfirm;

  /// No description provided for @importIcsComplete.
  ///
  /// In en, this message translates to:
  /// **'Import complete'**
  String get importIcsComplete;

  /// No description provided for @importQueued.
  ///
  /// In en, this message translates to:
  /// **'Imported or queued: {count}'**
  String importQueued(int count);

  /// No description provided for @importDuplicatesSkipped.
  ///
  /// In en, this message translates to:
  /// **'Duplicates skipped: {count}'**
  String importDuplicatesSkipped(int count);

  /// No description provided for @importUnsupportedSets.
  ///
  /// In en, this message translates to:
  /// **'Unsupported recurrence sets: {count}'**
  String importUnsupportedSets(int count);

  /// No description provided for @importIcsFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not import the calendar file: {error}'**
  String importIcsFailed(String error);

  /// No description provided for @networkOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get networkOffline;

  /// No description provided for @networkOfflineDescription.
  ///
  /// In en, this message translates to:
  /// **'Changes will sync when the connection is restored.'**
  String get networkOfflineDescription;

  /// No description provided for @networkOfflineTryAgain.
  ///
  /// In en, this message translates to:
  /// **'You’re offline. Connect to the internet and try again.'**
  String get networkOfflineTryAgain;

  /// Sentence fragment for recurrence on multiple days of the month; {days} is a localized list of day numbers.
  ///
  /// In en, this message translates to:
  /// **'on days {days}'**
  String repeatOnMonthDaysSummaryMultiple(String days);

  /// Separator inserted between the base recurrence frequency and a following day or ordinal phrase.
  ///
  /// In en, this message translates to:
  /// **' '**
  String get repeatSummarySeparator;

  /// Localized day-of-month value used when composing a list of recurrence days.
  ///
  /// In en, this message translates to:
  /// **'{day}'**
  String repeatMonthDayValue(String day);

  /// Joins the final two weekday names in a recurrence summary.
  ///
  /// In en, this message translates to:
  /// **'{first} and {second}'**
  String repeatWeekdayListPair(String first, String second);

  /// Prepends a weekday name to an already localized recurrence weekday list.
  ///
  /// In en, this message translates to:
  /// **'{first}, {rest}'**
  String repeatWeekdayListStart(String first, String rest);

  /// Joins the final two day-of-month values in a monthly recurrence summary.
  ///
  /// In en, this message translates to:
  /// **'{first} and {second}'**
  String repeatMonthDayListPair(String first, String second);

  /// Prepends a day-of-month value to an already localized monthly recurrence day list.
  ///
  /// In en, this message translates to:
  /// **'{first}, {rest}'**
  String repeatMonthDayListStart(String first, String rest);

  /// Month value used in yearly recurrence sentences. Locales may select an inflected form with {monthKey}; {month} is the CLDR abbreviated month fallback.
  ///
  /// In en, this message translates to:
  /// **'{monthKey, select, other{{month}}}'**
  String repeatYearlyMonthValue(String month, String monthKey);

  /// Joins the final two localized day-of-month values in a yearly recurrence summary.
  ///
  /// In en, this message translates to:
  /// **'{first} and {second}'**
  String repeatYearlyMonthDayListPair(String first, String second);

  /// Prepends a localized day-of-month value to an already localized yearly recurrence day list.
  ///
  /// In en, this message translates to:
  /// **'{first}, {rest}'**
  String repeatYearlyMonthDayListStart(String first, String rest);

  /// Joins the final two localized month names in a yearly recurrence summary.
  ///
  /// In en, this message translates to:
  /// **'{first} and {second}'**
  String repeatYearlyMonthListPair(String first, String second);

  /// Prepends a localized month name to an already localized yearly recurrence month list.
  ///
  /// In en, this message translates to:
  /// **'{first}, {rest}'**
  String repeatYearlyMonthListStart(String first, String rest);

  /// Complete yearly recurrence summary for one day in one month.
  ///
  /// In en, this message translates to:
  /// **'{frequency} on {month} {day}'**
  String repeatYearlyOnMonthDaySummary(
    String frequency,
    String month,
    String day,
  );

  /// Complete yearly recurrence summary for multiple days in one month.
  ///
  /// In en, this message translates to:
  /// **'{frequency} on days {days} of {month}'**
  String repeatYearlyOnMonthDaysSummary(
    String frequency,
    String month,
    String days,
  );

  /// Complete yearly recurrence summary for one day in multiple months.
  ///
  /// In en, this message translates to:
  /// **'{frequency} on day {day} of {months}'**
  String repeatYearlyInMonthsOnMonthDaySummary(
    String frequency,
    String months,
    String day,
  );

  /// Complete yearly recurrence summary for multiple days in multiple months.
  ///
  /// In en, this message translates to:
  /// **'{frequency} on days {days} of {months}'**
  String repeatYearlyInMonthsOnMonthDaysSummary(
    String frequency,
    String months,
    String days,
  );

  /// Complete yearly ordinal recurrence summary; {position} selects the ordinal wording and placeholders may be reordered by locale.
  ///
  /// In en, this message translates to:
  /// **'{frequency} {position, select, first{on the first {days} of {month}} second{on the second {days} of {month}} third{on the third {days} of {month}} fourth{on the fourth {days} of {month}} fifth{on the fifth {days} of {month}} secondToLast{on the second to last {days} of {month}} last{on the last {days} of {month}} other{on {days} of {month}}}'**
  String repeatYearlyOnOrdinalSummary(
    String frequency,
    String month,
    String position,
    String days,
  );

  /// Complete yearly ordinal-weekday recurrence summary for multiple months.
  ///
  /// In en, this message translates to:
  /// **'{frequency} {position, select, first{on the first {days} of {months}} second{on the second {days} of {months}} third{on the third {days} of {months}} fourth{on the fourth {days} of {months}} fifth{on the fifth {days} of {months}} secondToLast{on the second to last {days} of {months}} last{on the last {days} of {months}} other{on {days} of {months}}}'**
  String repeatYearlyInMonthsOnOrdinalSummary(
    String frequency,
    String months,
    String position,
    String days,
  );

  /// No description provided for @searchFilters.
  ///
  /// In en, this message translates to:
  /// **'Search filters'**
  String get searchFilters;

  /// No description provided for @searchType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get searchType;

  /// No description provided for @searchDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get searchDate;

  /// No description provided for @searchAnyDate.
  ///
  /// In en, this message translates to:
  /// **'Any date (downloaded data)'**
  String get searchAnyDate;

  /// No description provided for @eventLink.
  ///
  /// In en, this message translates to:
  /// **'Event link'**
  String get eventLink;

  /// No description provided for @eventLinkOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open the link.'**
  String get eventLinkOpenFailed;

  /// No description provided for @scheduleRangeIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Some events could not be checked. Showing downloaded data.'**
  String get scheduleRangeIncomplete;

  /// No description provided for @searchThisWeek.
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get searchThisWeek;

  /// No description provided for @searchCustomRange.
  ///
  /// In en, this message translates to:
  /// **'Custom range'**
  String get searchCustomRange;

  /// No description provided for @searchTaskStatus.
  ///
  /// In en, this message translates to:
  /// **'Task status'**
  String get searchTaskStatus;

  /// No description provided for @searchTaskDue.
  ///
  /// In en, this message translates to:
  /// **'Task due'**
  String get searchTaskDue;

  /// No description provided for @searchAnyDueState.
  ///
  /// In en, this message translates to:
  /// **'Any due state'**
  String get searchAnyDueState;

  /// No description provided for @searchNoDueDate.
  ///
  /// In en, this message translates to:
  /// **'No due date'**
  String get searchNoDueDate;

  /// No description provided for @searchPerson.
  ///
  /// In en, this message translates to:
  /// **'Person'**
  String get searchPerson;

  /// No description provided for @searchSources.
  ///
  /// In en, this message translates to:
  /// **'Sources'**
  String get searchSources;

  /// No description provided for @searchClearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get searchClearFilters;

  /// No description provided for @searchFiltersAction.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get searchFiltersAction;

  /// No description provided for @searchNoSources.
  ///
  /// In en, this message translates to:
  /// **'No sources are visible'**
  String get searchNoSources;

  /// No description provided for @searchClearText.
  ///
  /// In en, this message translates to:
  /// **'Clear text'**
  String get searchClearText;

  /// No description provided for @openSharedCalendar.
  ///
  /// In en, this message translates to:
  /// **'Open shared primary calendar'**
  String get openSharedCalendar;

  /// No description provided for @manageCalendarSharing.
  ///
  /// In en, this message translates to:
  /// **'Manage calendar sharing'**
  String get manageCalendarSharing;

  /// No description provided for @shareRecipientEmail.
  ///
  /// In en, this message translates to:
  /// **'Recipient email'**
  String get shareRecipientEmail;

  /// No description provided for @shareRole.
  ///
  /// In en, this message translates to:
  /// **'Access role'**
  String get shareRole;

  /// No description provided for @addCalendarShare.
  ///
  /// In en, this message translates to:
  /// **'Add access'**
  String get addCalendarShare;

  /// No description provided for @sharingRefreshFailed.
  ///
  /// In en, this message translates to:
  /// **'The sharing change succeeded, but the permission list could not be refreshed. Retry the list before making another change.'**
  String get sharingRefreshFailed;

  /// No description provided for @sharingRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Sharing is temporarily rate-limited. Try again when the wait ends.'**
  String get sharingRateLimited;

  /// No description provided for @attachmentUploadRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Attachment upload is temporarily rate-limited. Try again when the wait ends.'**
  String get attachmentUploadRateLimited;

  /// No description provided for @sharingPermissionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Sharing permissions are unavailable for this calendar.'**
  String get sharingPermissionUnavailable;

  /// No description provided for @calendarShareFreeBusy.
  ///
  /// In en, this message translates to:
  /// **'Free/busy only'**
  String get calendarShareFreeBusy;

  /// No description provided for @calendarShareLimitedRead.
  ///
  /// In en, this message translates to:
  /// **'Read limited details'**
  String get calendarShareLimitedRead;

  /// No description provided for @calendarShareRead.
  ///
  /// In en, this message translates to:
  /// **'Read all details'**
  String get calendarShareRead;

  /// No description provided for @calendarShareWrite.
  ///
  /// In en, this message translates to:
  /// **'Edit events'**
  String get calendarShareWrite;

  /// No description provided for @calendarShareWriteWithoutPrivate.
  ///
  /// In en, this message translates to:
  /// **'Edit without private details'**
  String get calendarShareWriteWithoutPrivate;

  /// No description provided for @calendarShareOwner.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get calendarShareOwner;

  /// No description provided for @eventLabel.
  ///
  /// In en, this message translates to:
  /// **'Event label'**
  String get eventLabel;

  /// No description provided for @loadOutlookCategories.
  ///
  /// In en, this message translates to:
  /// **'Load Outlook categories'**
  String get loadOutlookCategories;

  /// No description provided for @outlookCategoriesUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Outlook categories are unavailable; existing assignments are preserved.'**
  String get outlookCategoriesUnavailable;

  /// No description provided for @googleEventType.
  ///
  /// In en, this message translates to:
  /// **'Event type'**
  String get googleEventType;

  /// No description provided for @googleRegularEvent.
  ///
  /// In en, this message translates to:
  /// **'Regular event'**
  String get googleRegularEvent;

  /// No description provided for @googleFocusTime.
  ///
  /// In en, this message translates to:
  /// **'Focus time'**
  String get googleFocusTime;

  /// No description provided for @googleOutOfOffice.
  ///
  /// In en, this message translates to:
  /// **'Out of office'**
  String get googleOutOfOffice;

  /// No description provided for @googleWorkingLocation.
  ///
  /// In en, this message translates to:
  /// **'Working location'**
  String get googleWorkingLocation;

  /// No description provided for @googleDeclineInvitations.
  ///
  /// In en, this message translates to:
  /// **'Decline overlapping invitations'**
  String get googleDeclineInvitations;

  /// No description provided for @googleDeclineNone.
  ///
  /// In en, this message translates to:
  /// **'Do not decline'**
  String get googleDeclineNone;

  /// No description provided for @googleDeclineNew.
  ///
  /// In en, this message translates to:
  /// **'Decline new invitations'**
  String get googleDeclineNew;

  /// No description provided for @googleDeclineAll.
  ///
  /// In en, this message translates to:
  /// **'Decline all conflicting invitations'**
  String get googleDeclineAll;

  /// No description provided for @googleDeclineMessage.
  ///
  /// In en, this message translates to:
  /// **'Decline message'**
  String get googleDeclineMessage;

  /// No description provided for @googleChatStatus.
  ///
  /// In en, this message translates to:
  /// **'Chat status'**
  String get googleChatStatus;

  /// No description provided for @googleChatAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get googleChatAvailable;

  /// No description provided for @googleChatDoNotDisturb.
  ///
  /// In en, this message translates to:
  /// **'Do not disturb'**
  String get googleChatDoNotDisturb;

  /// No description provided for @googleWorkAtHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get googleWorkAtHome;

  /// No description provided for @googleWorkAtOffice.
  ///
  /// In en, this message translates to:
  /// **'Office'**
  String get googleWorkAtOffice;

  /// No description provided for @googleWorkAtCustomLocation.
  ///
  /// In en, this message translates to:
  /// **'Custom location'**
  String get googleWorkAtCustomLocation;

  /// No description provided for @googleWorkLocationLabel.
  ///
  /// In en, this message translates to:
  /// **'Location label'**
  String get googleWorkLocationLabel;

  /// No description provided for @googleStatusPrimaryOnly.
  ///
  /// In en, this message translates to:
  /// **'Google status events require your primary Google calendar.'**
  String get googleStatusPrimaryOnly;

  /// No description provided for @unknownEventLabel.
  ///
  /// In en, this message translates to:
  /// **'Unknown label ({id})'**
  String unknownEventLabel(String id);

  /// No description provided for @calendarOwnerEmail.
  ///
  /// In en, this message translates to:
  /// **'Calendar owner email'**
  String get calendarOwnerEmail;

  /// No description provided for @registrationSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up {provider}'**
  String registrationSetupTitle(String provider);

  /// No description provided for @registrationSetupGuide.
  ///
  /// In en, this message translates to:
  /// **'Setup guide'**
  String get registrationSetupGuide;

  /// No description provided for @registrationMicrosoftInstructions.
  ///
  /// In en, this message translates to:
  /// **'Use a public app registration in an Entra tenant that permits registration. Enter its Application/client ID and supported account audience. No client secret is required.'**
  String get registrationMicrosoftInstructions;

  /// No description provided for @registrationImportGoogle.
  ///
  /// In en, this message translates to:
  /// **'Import Google OAuth credentials'**
  String get registrationImportGoogle;

  /// No description provided for @registrationValidate.
  ///
  /// In en, this message translates to:
  /// **'Validate registration'**
  String get registrationValidate;

  /// No description provided for @registrationAuthorize.
  ///
  /// In en, this message translates to:
  /// **'Authorize in browser'**
  String get registrationAuthorize;

  /// No description provided for @registrationClientId.
  ///
  /// In en, this message translates to:
  /// **'Application (client) ID'**
  String get registrationClientId;

  /// No description provided for @registrationTenantId.
  ///
  /// In en, this message translates to:
  /// **'Tenant ID'**
  String get registrationTenantId;

  /// No description provided for @registrationAudience.
  ///
  /// In en, this message translates to:
  /// **'Supported accounts'**
  String get registrationAudience;

  /// No description provided for @registrationBothAudience.
  ///
  /// In en, this message translates to:
  /// **'Personal and organizational accounts'**
  String get registrationBothAudience;

  /// No description provided for @registrationOrganizationAudience.
  ///
  /// In en, this message translates to:
  /// **'Organizational accounts'**
  String get registrationOrganizationAudience;

  /// No description provided for @registrationPersonalAudience.
  ///
  /// In en, this message translates to:
  /// **'Personal accounts'**
  String get registrationPersonalAudience;

  /// No description provided for @registrationTenantAudience.
  ///
  /// In en, this message translates to:
  /// **'One organizational tenant'**
  String get registrationTenantAudience;

  /// No description provided for @registrationSummary.
  ///
  /// In en, this message translates to:
  /// **'Registration: {clientId}'**
  String registrationSummary(String clientId);

  /// No description provided for @registrationMigrate.
  ///
  /// In en, this message translates to:
  /// **'Migrate now'**
  String get registrationMigrate;

  /// No description provided for @registrationReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace registration'**
  String get registrationReplace;

  /// No description provided for @registrationRetirementNotice.
  ///
  /// In en, this message translates to:
  /// **'This account uses an original {provider} registration reserved for existing accounts. To replace it, set up {setup} and reconnect this account. Your existing calendars, tasks, and local changes will be preserved.'**
  String registrationRetirementNotice(String provider, String setup);

  /// No description provided for @registrationContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue using this account'**
  String get registrationContinue;

  /// No description provided for @registrationGoogleProject.
  ///
  /// In en, this message translates to:
  /// **'Google Cloud project'**
  String get registrationGoogleProject;

  /// No description provided for @registrationMicrosoftApp.
  ///
  /// In en, this message translates to:
  /// **'Microsoft app registration'**
  String get registrationMicrosoftApp;

  /// No description provided for @registrationUserOwned.
  ///
  /// In en, this message translates to:
  /// **'User-provided registration'**
  String get registrationUserOwned;

  /// No description provided for @registrationShared.
  ///
  /// In en, this message translates to:
  /// **'Shared registration (transition)'**
  String get registrationShared;

  /// No description provided for @registrationUnresolved.
  ///
  /// In en, this message translates to:
  /// **'Registration provenance is unresolved. Account data is preserved.'**
  String get registrationUnresolved;

  /// No description provided for @registrationOfficialDocumentation.
  ///
  /// In en, this message translates to:
  /// **'Official documentation'**
  String get registrationOfficialDocumentation;

  /// No description provided for @registrationAndroidIdentity.
  ///
  /// In en, this message translates to:
  /// **'Package: {packageName}\nSignature hash: {signatureHash}\nRedirect URI: {redirectUri}'**
  String registrationAndroidIdentity(
    String packageName,
    String signatureHash,
    String redirectUri,
  );

  /// No description provided for @oauthRegistrationRejected.
  ///
  /// In en, this message translates to:
  /// **'Check the client type, supported accounts, permissions, and redirect in your registration. Select the configuration again if it was imported.'**
  String get oauthRegistrationRejected;

  /// No description provided for @oauthAuthorizationCodeUnusable.
  ///
  /// In en, this message translates to:
  /// **'This authorization attempt could not be completed. Start authorization again; your existing connection is preserved.'**
  String get oauthAuthorizationCodeUnusable;

  /// No description provided for @oauthPermissionRefused.
  ///
  /// In en, this message translates to:
  /// **'Authorization was refused or required permissions were not granted. Try again and grant the required permissions.'**
  String get oauthPermissionRefused;

  /// No description provided for @oauthProviderThrottled.
  ///
  /// In en, this message translates to:
  /// **'The provider is limiting requests. Wait before trying again; your existing connection is preserved.'**
  String get oauthProviderThrottled;

  /// No description provided for @oauthProviderTemporaryFailure.
  ///
  /// In en, this message translates to:
  /// **'Authorization could not complete because of a temporary provider problem. Try again; your existing connection is preserved.'**
  String get oauthProviderTemporaryFailure;

  /// No description provided for @oauthAuthorizationTimedOut.
  ///
  /// In en, this message translates to:
  /// **'Authorization timed out. Try again; select a fresh configuration if it was imported.'**
  String get oauthAuthorizationTimedOut;

  /// No description provided for @oauthWrongAccount.
  ///
  /// In en, this message translates to:
  /// **'Authorize the account selected for reconnection. Your existing connection is preserved.'**
  String get oauthWrongAccount;

  /// No description provided for @oauthSecureStorageUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Secure storage is unavailable. Restore access to secure storage and try again.'**
  String get oauthSecureStorageUnavailable;

  /// No description provided for @oauthRevokedRemovalIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Remote authorization was revoked, but account cleanup could not finish. Restart BusyMax to retry local recovery.'**
  String get oauthRevokedRemovalIncomplete;

  /// No description provided for @addAccount.
  ///
  /// In en, this message translates to:
  /// **'Add account'**
  String get addAccount;

  /// No description provided for @registrationConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get registrationConnect;

  /// No description provided for @registrationBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get registrationBack;

  /// No description provided for @registrationReplaceGoogle.
  ///
  /// In en, this message translates to:
  /// **'Replace Desktop OAuth JSON'**
  String get registrationReplaceGoogle;

  /// No description provided for @registrationSelectedConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Selected configuration'**
  String get registrationSelectedConfiguration;

  /// No description provided for @registrationDirectoryId.
  ///
  /// In en, this message translates to:
  /// **'Directory (tenant) ID'**
  String get registrationDirectoryId;

  /// No description provided for @registrationInvalidId.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid UUID.'**
  String get registrationInvalidId;

  /// No description provided for @registrationExpired.
  ///
  /// In en, this message translates to:
  /// **'This configuration expired. Import it again or edit the registration fields before connecting.'**
  String get registrationExpired;

  /// No description provided for @registrationOwnProjectRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose a registration from your own project or tenant.'**
  String get registrationOwnProjectRequired;

  /// No description provided for @registrationSetupFailed.
  ///
  /// In en, this message translates to:
  /// **'Setup could not complete. Try again.'**
  String get registrationSetupFailed;

  /// No description provided for @registrationLinkFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open the link. Check your browser and try again.'**
  String get registrationLinkFailed;

  /// No description provided for @registrationPermissions.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get registrationPermissions;

  /// No description provided for @registrationDesktopClient.
  ///
  /// In en, this message translates to:
  /// **'Desktop application'**
  String get registrationDesktopClient;

  /// No description provided for @registrationOpenGoogleConsole.
  ///
  /// In en, this message translates to:
  /// **'Open Google Cloud Console'**
  String get registrationOpenGoogleConsole;

  /// No description provided for @registrationGoogleAudienceHelp.
  ///
  /// In en, this message translates to:
  /// **'Google publishing and test-user requirements'**
  String get registrationGoogleAudienceHelp;

  /// No description provided for @registrationDesktopHelp.
  ///
  /// In en, this message translates to:
  /// **'Desktop app registration instructions'**
  String get registrationDesktopHelp;

  /// No description provided for @registrationOpenEntra.
  ///
  /// In en, this message translates to:
  /// **'Open Microsoft Entra admin center'**
  String get registrationOpenEntra;

  /// No description provided for @registrationGuideGoogleProject.
  ///
  /// In en, this message translates to:
  /// **'Open Google Cloud Console. Use the project selector at the top to select your own project, or choose New project, enter a name and select Create. Keep that project selected for the remaining steps.'**
  String get registrationGuideGoogleProject;

  /// No description provided for @registrationGuideGoogleClient.
  ///
  /// In en, this message translates to:
  /// **'Desktop application → Desktop app → JSON → Import Google OAuth credentials → Connect'**
  String get registrationGuideGoogleClient;

  /// No description provided for @registrationGuideMicrosoftApp.
  ///
  /// In en, this message translates to:
  /// **'Sign in to Microsoft Entra admin center. Use Settings to select a tenant where you can register applications. Open Entra ID → App registrations → New registration. Enter BusyMax as the Name, then choose the supported account types in the next step. If registration is blocked, ask your tenant administrator for access.'**
  String get registrationGuideMicrosoftApp;

  /// No description provided for @registrationGuideMicrosoftRedirect.
  ///
  /// In en, this message translates to:
  /// **'In your registration, open Authentication → Add a platform → Mobile and desktop applications. Select or enter the redirect URI below, then select Configure to save it. BusyMax uses your system browser. No client secret is required.'**
  String get registrationGuideMicrosoftRedirect;

  /// No description provided for @registrationGuideMicrosoftPermissions.
  ///
  /// In en, this message translates to:
  /// **'Open API permissions → Add a permission → Microsoft Graph → Delegated permissions. Search for and select each scope below, then select Add permissions. Keep User.Read if it is already present. If your organization requires administrator consent, ask an administrator to use Grant admin consent for your tenant.'**
  String get registrationGuideMicrosoftPermissions;

  /// No description provided for @registrationGuideMicrosoftConnect.
  ///
  /// In en, this message translates to:
  /// **'Select Back to return to the form. Paste Application (client) ID and select the same Supported accounts as the registration. For One organizational tenant, also paste Directory (tenant) ID. Select Connect and sign in to the intended account in your browser. BusyMax checks the fields locally; Microsoft requests your permission during browser sign-in.'**
  String get registrationGuideMicrosoftConnect;

  /// No description provided for @registrationGoogleImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not import this file. Select a valid Desktop OAuth JSON. Any previous valid selection is kept.'**
  String get registrationGoogleImportFailed;

  /// No description provided for @registrationGoogleSetupInstructions.
  ///
  /// In en, this message translates to:
  /// **'Google setup instructions'**
  String get registrationGoogleSetupInstructions;

  /// No description provided for @registrationMicrosoftSetupInstructions.
  ///
  /// In en, this message translates to:
  /// **'Microsoft setup instructions'**
  String get registrationMicrosoftSetupInstructions;

  /// No description provided for @registrationDesktopConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Desktop OAuth configuration'**
  String get registrationDesktopConfiguration;

  /// No description provided for @registrationNoFileSelected.
  ///
  /// In en, this message translates to:
  /// **'No file selected'**
  String get registrationNoFileSelected;

  /// No description provided for @registrationChooseFile.
  ///
  /// In en, this message translates to:
  /// **'Choose file…'**
  String get registrationChooseFile;

  /// No description provided for @registrationReplaceFile.
  ///
  /// In en, this message translates to:
  /// **'Replace…'**
  String get registrationReplaceFile;

  /// No description provided for @registrationGoogleIntroduction.
  ///
  /// In en, this message translates to:
  /// **'Choose the Desktop OAuth JSON from your own Google Cloud project.'**
  String get registrationGoogleIntroduction;

  /// No description provided for @registrationMicrosoftIntroduction.
  ///
  /// In en, this message translates to:
  /// **'Enter the details of your own Microsoft app registration.'**
  String get registrationMicrosoftIntroduction;

  /// No description provided for @registrationSetupInstructions.
  ///
  /// In en, this message translates to:
  /// **'Setup instructions'**
  String get registrationSetupInstructions;

  /// No description provided for @registrationInstructionsDescription.
  ///
  /// In en, this message translates to:
  /// **'Create the configuration needed to connect your account.'**
  String get registrationInstructionsDescription;

  /// No description provided for @registrationEnableApis.
  ///
  /// In en, this message translates to:
  /// **'Enable Calendar and Tasks'**
  String get registrationEnableApis;

  /// No description provided for @registrationConsentScreen.
  ///
  /// In en, this message translates to:
  /// **'Configure the consent screen'**
  String get registrationConsentScreen;

  /// No description provided for @registrationAppName.
  ///
  /// In en, this message translates to:
  /// **'App name'**
  String get registrationAppName;

  /// No description provided for @registrationScopes.
  ///
  /// In en, this message translates to:
  /// **'Scopes'**
  String get registrationScopes;

  /// No description provided for @registrationRedirectUri.
  ///
  /// In en, this message translates to:
  /// **'Redirect URI'**
  String get registrationRedirectUri;

  /// No description provided for @registrationOpenApiLibrary.
  ///
  /// In en, this message translates to:
  /// **'Open Google API Library'**
  String get registrationOpenApiLibrary;

  /// No description provided for @registrationOpenBranding.
  ///
  /// In en, this message translates to:
  /// **'Open Google Auth Platform Branding'**
  String get registrationOpenBranding;

  /// No description provided for @registrationOpenDataAccess.
  ///
  /// In en, this message translates to:
  /// **'Open Google Auth Platform Data Access'**
  String get registrationOpenDataAccess;

  /// No description provided for @registrationOpenClients.
  ///
  /// In en, this message translates to:
  /// **'Open Google Auth Platform Clients'**
  String get registrationOpenClients;

  /// No description provided for @registrationOpenEntraAuthentication.
  ///
  /// In en, this message translates to:
  /// **'Open Entra app registrations for Authentication'**
  String get registrationOpenEntraAuthentication;

  /// No description provided for @registrationOpenEntraPermissions.
  ///
  /// In en, this message translates to:
  /// **'Open Entra app registrations for API permissions'**
  String get registrationOpenEntraPermissions;

  /// No description provided for @registrationCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get registrationCopy;

  /// No description provided for @registrationCopyAll.
  ///
  /// In en, this message translates to:
  /// **'Copy all'**
  String get registrationCopyAll;

  /// No description provided for @registrationGuideGoogleApis.
  ///
  /// In en, this message translates to:
  /// **'Enable the Calendar or Tasks API for each service you select. Approve only the selected scopes.'**
  String get registrationGuideGoogleApis;

  /// No description provided for @registrationGuideMicrosoftAudience.
  ///
  /// In en, this message translates to:
  /// **'Under Supported account types, choose Personal accounts only for a personal account, Multiple Entra ID tenants for organizational accounts, Any Entra ID Tenant + Personal Microsoft accounts for both, or Single tenant only for this directory. Select Register. In Overview, copy Application (client) ID; for one tenant, also copy Directory (tenant) ID. Use the matching Supported accounts choice in BusyMax.'**
  String get registrationGuideMicrosoftAudience;

  /// No description provided for @registrationConnectBusyMax.
  ///
  /// In en, this message translates to:
  /// **'Connect with BusyMax'**
  String get registrationConnectBusyMax;

  /// No description provided for @registrationRecommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get registrationRecommended;

  /// No description provided for @registrationOtherMethods.
  ///
  /// In en, this message translates to:
  /// **'Other connection methods'**
  String get registrationOtherMethods;

  /// No description provided for @registrationMicrosoftCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom app registration'**
  String get registrationMicrosoftCustom;

  /// No description provided for @registrationMethodsIntroduction.
  ///
  /// In en, this message translates to:
  /// **'Choose how to connect your account.'**
  String get registrationMethodsIntroduction;

  /// No description provided for @registrationCustomDescription.
  ///
  /// In en, this message translates to:
  /// **'Use a registration that you manage.'**
  String get registrationCustomDescription;

  /// No description provided for @registrationSharedUnavailable.
  ///
  /// In en, this message translates to:
  /// **'BusyMax connection is unavailable in this build. You can use another connection method below.'**
  String get registrationSharedUnavailable;

  /// No description provided for @registrationBusyMaxManaged.
  ///
  /// In en, this message translates to:
  /// **'BusyMax-managed registration'**
  String get registrationBusyMaxManaged;

  /// No description provided for @registrationBranding.
  ///
  /// In en, this message translates to:
  /// **'Configure branding and domains'**
  String get registrationBranding;

  /// No description provided for @registrationPublishing.
  ///
  /// In en, this message translates to:
  /// **'Publish for normal use'**
  String get registrationPublishing;

  /// No description provided for @registrationOpenAudience.
  ///
  /// In en, this message translates to:
  /// **'Open Google Auth Platform Audience'**
  String get registrationOpenAudience;

  /// No description provided for @registrationGuideWorkspaceProject.
  ///
  /// In en, this message translates to:
  /// **'Ask your administrator for the Desktop OAuth JSON, or open Google Cloud Console and select a project owned by your Google Workspace organization. To create one, open Manage resources → Create project, enter Project name, choose your organization or one of its folders in Parent resource and select Create. Select that project for the remaining steps. Creation needs Project Creator access; configuring OAuth needs OAuth Config Editor, and enabling APIs needs Service Usage Admin or equivalent permissions. Ask the administrator if blocked.'**
  String get registrationGuideWorkspaceProject;

  /// No description provided for @registrationGuideGoogleBranding.
  ///
  /// In en, this message translates to:
  /// **'In Branding → App domain, add your project’s authorized domains before entering its homepage, privacy-policy and terms-of-service URLs, then Save. External production apps need these links. Use domains you own; complete Search Console ownership verification when Google requires brand verification. BusyMax’s product privacy link below does not establish ownership of busystack.org for your project.'**
  String get registrationGuideGoogleBranding;

  /// No description provided for @registrationGuideGooglePublishing.
  ///
  /// In en, this message translates to:
  /// **'In Audience, select Publish app and confirm In production. Do not leave normal use in Testing: these Calendar/Tasks authorizations and refresh tokens expire after seven days. Publishing and verification are separate. Personal use with fewer than 100 users can be exempt from verification, with unverified-app warnings and a user cap; broader distribution may require brand and scope approval. Production authorizations can still expire or be revoked.'**
  String get registrationGuideGooglePublishing;

  /// No description provided for @registrationGuideWorkspacePermissions.
  ///
  /// In en, this message translates to:
  /// **'Review the scopes below with your administrator. Internal apps do not need a consent-screen scope listing. If your administrator requests one, open Data Access → Add or remove scopes, add these values, then Update and Save. Administrator controls can still restrict authorization.'**
  String get registrationGuideWorkspacePermissions;

  /// No description provided for @registrationGuideMicrosoftOptionalPermissions.
  ///
  /// In en, this message translates to:
  /// **'Shared-calendar and category permissions are requested separately when those optional features are enabled; do not add them to the required setup above.'**
  String get registrationGuideMicrosoftOptionalPermissions;

  /// No description provided for @registrationGuideWorkspaceAudience.
  ///
  /// In en, this message translates to:
  /// **'Go to Google Auth Platform → Branding. If setup has not started, select Get started. Enter BusyMax as the App name, choose your own User support email and select Next. In Audience, choose Internal. Select Next, enter your email under Contact Information and select Next. Accept the User Data Policy, then select Continue and Create. If already configured, review Branding and Audience.\n\nInternal allows only accounts in the project’s parent organization, subject to administrator controls. No test-user list is needed. BusyMax cannot verify these console settings from the downloaded JSON.'**
  String get registrationGuideWorkspaceAudience;

  /// No description provided for @contactsTitle.
  ///
  /// In en, this message translates to:
  /// **'Contacts'**
  String get contactsTitle;

  /// No description provided for @contactsLinkedDescription.
  ///
  /// In en, this message translates to:
  /// **'Use cached contacts from this account when adding event guests.'**
  String get contactsLinkedDescription;

  /// No description provided for @contactsEnableSuggestions.
  ///
  /// In en, this message translates to:
  /// **'Enable contact suggestions'**
  String get contactsEnableSuggestions;

  /// No description provided for @contactsReadOnlyUse.
  ///
  /// In en, this message translates to:
  /// **'Read-only contacts for attendee suggestions'**
  String get contactsReadOnlyUse;

  /// No description provided for @contactsReadPermissionDescription.
  ///
  /// In en, this message translates to:
  /// **'Requests read-only contact access'**
  String get contactsReadPermissionDescription;

  /// No description provided for @contactsSuggestionsEnabled.
  ///
  /// In en, this message translates to:
  /// **'Contact suggestions enabled'**
  String get contactsSuggestionsEnabled;

  /// No description provided for @contactsNeedsAttention.
  ///
  /// In en, this message translates to:
  /// **'Contacts need attention'**
  String get contactsNeedsAttention;

  /// No description provided for @contactsDisableForAccount.
  ///
  /// In en, this message translates to:
  /// **'Disable contacts for this account'**
  String get contactsDisableForAccount;

  /// No description provided for @contactsOnlyDescription.
  ///
  /// In en, this message translates to:
  /// **'These sources are independent of calendar and task accounts.'**
  String get contactsOnlyDescription;

  /// No description provided for @contactsAddCardDav.
  ///
  /// In en, this message translates to:
  /// **'Add CardDAV contacts'**
  String get contactsAddCardDav;

  /// No description provided for @contactsAddNextcloud.
  ///
  /// In en, this message translates to:
  /// **'Add Nextcloud contacts'**
  String get contactsAddNextcloud;

  /// No description provided for @contactsUseForAttendees.
  ///
  /// In en, this message translates to:
  /// **'Use for attendee suggestions'**
  String get contactsUseForAttendees;

  /// No description provided for @contactsServerUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'HTTPS server URL'**
  String get contactsServerUrlLabel;

  /// No description provided for @contactsUsernameLabel.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get contactsUsernameLabel;

  /// No description provided for @contactsPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get contactsPasswordLabel;

  /// No description provided for @accountReconnectRequired.
  ///
  /// In en, this message translates to:
  /// **'This account needs to be reconnected to resume synchronization.'**
  String get accountReconnectRequired;

  /// No description provided for @googleReconnectRequired.
  ///
  /// In en, this message translates to:
  /// **'Your Google account needs to be reconnected to resume calendar and task synchronization.'**
  String get googleReconnectRequired;

  /// No description provided for @reconnectGoogleAccount.
  ///
  /// In en, this message translates to:
  /// **'Reconnect Google account'**
  String get reconnectGoogleAccount;

  /// No description provided for @reconnectAccount.
  ///
  /// In en, this message translates to:
  /// **'Reconnect this account'**
  String get reconnectAccount;

  /// No description provided for @reconnectSelectedAccount.
  ///
  /// In en, this message translates to:
  /// **'Reconnect {account}. Your calendars, tasks and pending local changes will be preserved.'**
  String reconnectSelectedAccount(String account);

  /// No description provided for @googleIdentityUnverified.
  ///
  /// In en, this message translates to:
  /// **'The identity of this older Google connection could not be verified. Its calendars, tasks and pending changes are preserved. Add a separate Google connection to synchronize safely. Pending changes will remain with the original account.'**
  String get googleIdentityUnverified;

  /// No description provided for @addSeparateGoogleAccount.
  ///
  /// In en, this message translates to:
  /// **'Add a separate Google connection'**
  String get addSeparateGoogleAccount;

  /// Explicit approval of an ordinary series date edit that changes recurrence semantics. Both patterns include their termination condition.
  ///
  /// In en, this message translates to:
  /// **'This changes the recurrence pattern and may add or remove dates.\n\nCurrent: {before}\nProposed: {after}\n\nSave this pattern?'**
  String seriesPatternChangeConfirmation(String before, String after);

  /// No description provided for @connectedAccounts.
  ///
  /// In en, this message translates to:
  /// **'Connected accounts'**
  String get connectedAccounts;

  /// No description provided for @contactsIndependentAccounts.
  ///
  /// In en, this message translates to:
  /// **'Independent contact accounts'**
  String get contactsIndependentAccounts;

  /// No description provided for @contactsNextcloudReuse.
  ///
  /// In en, this message translates to:
  /// **'Contact suggestions reuse this account’s existing credential through the read-only contacts integration.'**
  String get contactsNextcloudReuse;

  /// No description provided for @contactsRetrySync.
  ///
  /// In en, this message translates to:
  /// **'Retry contacts sync'**
  String get contactsRetrySync;

  /// No description provided for @contactsPreferenceFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save contact source preference'**
  String get contactsPreferenceFailed;

  /// No description provided for @contactsSuggestionsDisabled.
  ///
  /// In en, this message translates to:
  /// **'Contact suggestions disabled'**
  String get contactsSuggestionsDisabled;

  /// No description provided for @contactsSyncFailed.
  ///
  /// In en, this message translates to:
  /// **'Contacts could not sync. Retry, or reconnect if authorization has expired.'**
  String get contactsSyncFailed;

  /// No description provided for @registrationRecoveryDescription.
  ///
  /// In en, this message translates to:
  /// **'The saved registration or its credential binding is unavailable or rejected. Explicitly replace the registration for this account to recover; existing data is preserved.'**
  String get registrationRecoveryDescription;

  /// No description provided for @revalidateAccount.
  ///
  /// In en, this message translates to:
  /// **'Revalidate connection'**
  String get revalidateAccount;

  /// No description provided for @openSharedPrimaryDescription.
  ///
  /// In en, this message translates to:
  /// **'Opens the specified owner’s primary calendar. Other shared calendars are discovered through ordinary account synchronization.'**
  String get openSharedPrimaryDescription;

  /// No description provided for @showInBusyMax.
  ///
  /// In en, this message translates to:
  /// **'Show in BusyMax'**
  String get showInBusyMax;

  /// No description provided for @showInGoogleCalendarList.
  ///
  /// In en, this message translates to:
  /// **'Show in Google’s calendar list'**
  String get showInGoogleCalendarList;

  /// No description provided for @googleVisibilityHelp.
  ///
  /// In en, this message translates to:
  /// **'BusyMax selection is local. Google visibility changes your calendar list on Google; hidden calendars cannot be displayed in BusyMax.'**
  String get googleVisibilityHelp;

  /// No description provided for @primaryCalendarVisibilityExplanation.
  ///
  /// In en, this message translates to:
  /// **'Google’s primary calendar stays in its calendar list.'**
  String get primaryCalendarVisibilityExplanation;

  /// No description provided for @accountsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading accounts…'**
  String get accountsLoading;

  /// No description provided for @accountsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Accounts could not be loaded. Retry opening Accounts.'**
  String get accountsLoadFailed;

  /// No description provided for @collectionsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading collections…'**
  String get collectionsLoading;

  /// No description provided for @collectionsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Collections could not be loaded. Cached data is retained; retry synchronization.'**
  String get collectionsLoadFailed;

  /// No description provided for @collectionsNotDiscovered.
  ///
  /// In en, this message translates to:
  /// **'Discovery has not completed. Refresh or reconnect this account.'**
  String get collectionsNotDiscovered;

  /// No description provided for @collectionsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No collections found.'**
  String get collectionsEmpty;

  /// No description provided for @accountReadyToSync.
  ///
  /// In en, this message translates to:
  /// **'Ready to sync'**
  String get accountReadyToSync;

  /// No description provided for @accountSyncProblem.
  ///
  /// In en, this message translates to:
  /// **'Synchronization needs attention'**
  String get accountSyncProblem;

  /// No description provided for @accountServiceUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the service'**
  String get accountServiceUnreachable;

  /// No description provided for @accountSyncDetails.
  ///
  /// In en, this message translates to:
  /// **'Synchronization details'**
  String get accountSyncDetails;

  /// No description provided for @accountReconnectStatus.
  ///
  /// In en, this message translates to:
  /// **'Reconnect required'**
  String get accountReconnectStatus;

  /// No description provided for @accountRegistrationStatus.
  ///
  /// In en, this message translates to:
  /// **'Registration needs attention'**
  String get accountRegistrationStatus;

  /// No description provided for @collectionsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Collections unavailable'**
  String get collectionsUnavailable;

  /// No description provided for @accountContactSuggestions.
  ///
  /// In en, this message translates to:
  /// **'Suggest guests from this account’s contacts'**
  String get accountContactSuggestions;

  /// No description provided for @accountLoadingSignInSettings.
  ///
  /// In en, this message translates to:
  /// **'Loading sign-in settings…'**
  String get accountLoadingSignInSettings;

  /// No description provided for @contactsNoAddressBooks.
  ///
  /// In en, this message translates to:
  /// **'No address books available'**
  String get contactsNoAddressBooks;

  /// No description provided for @contactsSourcesUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Could not load address books'**
  String get contactsSourcesUnavailable;

  /// No description provided for @syncNoRecord.
  ///
  /// In en, this message translates to:
  /// **'No successful sync time recorded'**
  String get syncNoRecord;

  /// No description provided for @cachedSyncError.
  ///
  /// In en, this message translates to:
  /// **'Sync failed; cached data may be out of date.'**
  String get cachedSyncError;

  /// No description provided for @calendarRemotePending.
  ///
  /// In en, this message translates to:
  /// **'Google visibility change pending'**
  String get calendarRemotePending;

  /// No description provided for @calendarRemoteFailed.
  ///
  /// In en, this message translates to:
  /// **'Google visibility change failed. Google’s last confirmed state is shown. BusyMax still follows the pending change. Retry or discard it.'**
  String get calendarRemoteFailed;

  /// Confirms discarding the entire queued Google calendar settings patch. calendar is the calendar display name; settings is a localized, newline-separated bulleted list of every affected setting. No provider request is sent, and the local calendar selection is preserved.
  ///
  /// In en, this message translates to:
  /// **'Discard the pending changes to “{calendar}”?\n\nThese settings will return to their previous values:\n{settings}\n\nYour BusyMax calendar selection is kept. No changes will be sent to Google.'**
  String discardCalendarSettingsConfirmation(String calendar, String settings);

  /// No description provided for @sharedCalendarUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Access unavailable; showing cached data. Retry synchronization or remove from your calendar list.'**
  String get sharedCalendarUnavailable;

  /// No description provided for @invalidCollectionColor.
  ///
  /// In en, this message translates to:
  /// **'Enter a six- or eight-digit hexadecimal color, starting with #.'**
  String get invalidCollectionColor;

  /// No description provided for @invalidCollectionOrder.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole number.'**
  String get invalidCollectionOrder;

  /// No description provided for @invalidCollectionTimezone.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid calendar timezone document containing VTIMEZONE and TZID.'**
  String get invalidCollectionTimezone;

  /// No description provided for @invalidCollectionValue.
  ///
  /// In en, this message translates to:
  /// **'Correct this value before saving.'**
  String get invalidCollectionValue;

  /// No description provided for @accountAlreadyConnected.
  ///
  /// In en, this message translates to:
  /// **'This account is already connected. Use its Reconnect action.'**
  String get accountAlreadyConnected;

  /// No description provided for @nextcloudRemovalAuthorizationDescription.
  ///
  /// In en, this message translates to:
  /// **'BusyMax will also try to revoke this account’s Nextcloud app password. Local removal can succeed even if that revocation fails.'**
  String get nextcloudRemovalAuthorizationDescription;

  /// No description provided for @dailySummaryTime.
  ///
  /// In en, this message translates to:
  /// **'Daily summary time'**
  String get dailySummaryTime;

  /// No description provided for @reminderTimeInPast.
  ///
  /// In en, this message translates to:
  /// **'Choose the current minute or a future reminder time.'**
  String get reminderTimeInPast;

  /// No description provided for @notificationsBlocked.
  ///
  /// In en, this message translates to:
  /// **'Android is blocking notifications or a notification category. Your reminders are saved. Review system notification settings.'**
  String get notificationsBlocked;

  /// No description provided for @notificationsAllowed.
  ///
  /// In en, this message translates to:
  /// **'System settings allow BusyMax notifications.'**
  String get notificationsAllowed;

  /// No description provided for @notificationsUnknown.
  ///
  /// In en, this message translates to:
  /// **'Notification delivery status is unavailable. Review system settings.'**
  String get notificationsUnknown;

  /// No description provided for @notificationExactAlarms.
  ///
  /// In en, this message translates to:
  /// **'Exact alarm access is enabled.'**
  String get notificationExactAlarms;

  /// No description provided for @notificationInexactAlarms.
  ///
  /// In en, this message translates to:
  /// **'Exact alarm access is unavailable. Android may deliver reminders later.'**
  String get notificationInexactAlarms;

  /// No description provided for @dailySummaryScope.
  ///
  /// In en, this message translates to:
  /// **'All accounts'**
  String get dailySummaryScope;

  /// No description provided for @notificationsSystemBlocked.
  ///
  /// In en, this message translates to:
  /// **'System notification settings are blocking BusyMax. Your reminders are saved.'**
  String get notificationsSystemBlocked;

  /// No description provided for @notificationItemUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This reminder is no longer available. The item may have changed or been removed.'**
  String get notificationItemUnavailable;

  /// No description provided for @clearCompletedGoogleConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Clear completed tasks in “{list}” ({account})?\n\nGoogle Tasks will clear or hide completed items. Currently completed: {count}.'**
  String clearCompletedGoogleConfirmation(
    String list,
    String account,
    int count,
  );

  /// No description provided for @clearCompletedNextcloudConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Delete {count} closed root task trees from “{list}” ({account})?\n\nTheir descendants will also be deleted.'**
  String clearCompletedNextcloudConfirmation(
    String list,
    String account,
    int count,
  );

  /// No description provided for @taskMoveAfterSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Your edits were saved, but the task could not be moved. Retry the move.'**
  String get taskMoveAfterSaveFailed;

  /// No description provided for @taskDraftConflict.
  ///
  /// In en, this message translates to:
  /// **'This task changed since you opened it. Your edits are retained. Review the latest task before retrying.'**
  String get taskDraftConflict;

  /// No description provided for @taskUnavailableDraftRetained.
  ///
  /// In en, this message translates to:
  /// **'This task is unavailable. Your unsaved changes are retained.'**
  String get taskUnavailableDraftRetained;

  /// No description provided for @taskDurationRequiresStart.
  ///
  /// In en, this message translates to:
  /// **'Set a deadline before removing the start of a task with a duration.'**
  String get taskDurationRequiresStart;

  /// No description provided for @privateServerCertificates.
  ///
  /// In en, this message translates to:
  /// **'Private server certificates'**
  String get privateServerCertificates;

  /// No description provided for @reviewServerCertificate.
  ///
  /// In en, this message translates to:
  /// **'Review server certificate'**
  String get reviewServerCertificate;

  /// No description provided for @certificateStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard HTTPS'**
  String get certificateStandard;

  /// No description provided for @certificatePrivateCa.
  ///
  /// In en, this message translates to:
  /// **'Private certificate authority'**
  String get certificatePrivateCa;

  /// No description provided for @certificatePinnedLeaf.
  ///
  /// In en, this message translates to:
  /// **'Pinned self-signed certificate'**
  String get certificatePinnedLeaf;

  /// No description provided for @certificateImportCa.
  ///
  /// In en, this message translates to:
  /// **'Import private CA'**
  String get certificateImportCa;

  /// No description provided for @certificateReplacePin.
  ///
  /// In en, this message translates to:
  /// **'Review a replacement pin'**
  String get certificateReplacePin;

  /// No description provided for @certificateUseStandard.
  ///
  /// In en, this message translates to:
  /// **'Return to standard HTTPS'**
  String get certificateUseStandard;

  /// No description provided for @certificateApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve this certificate policy'**
  String get certificateApprove;

  /// No description provided for @certificateReject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get certificateReject;

  /// No description provided for @certificatePrevious.
  ///
  /// In en, this message translates to:
  /// **'Previously approved certificates'**
  String get certificatePrevious;

  /// No description provided for @certificateInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid certificate or private CA configuration'**
  String get certificateInvalid;

  /// No description provided for @certificateFirstUseWarning.
  ///
  /// In en, this message translates to:
  /// **'Encryption alone does not establish server identity on first use. Compare the SHA-256 fingerprint through an independently trusted administrator channel before approval.'**
  String get certificateFirstUseWarning;

  /// No description provided for @certificateRenewalHelp.
  ///
  /// In en, this message translates to:
  /// **'Prefer a private CA: server certificates may renew under it. A pinned leaf requires explicit review for every certificate change, even with the same key. Public certificates renew normally.'**
  String get certificateRenewalHelp;

  /// No description provided for @certificateBrowserBoundary.
  ///
  /// In en, this message translates to:
  /// **'Browser authorization remains external. BusyMax approval does not configure browser trust; your browser must trust the server separately.'**
  String get certificateBrowserBoundary;

  /// Plain text certificate details derived from X.509; dates are UTC.
  ///
  /// In en, this message translates to:
  /// **'Subject: {subject}\nIssuer: {issuer}\nValid from: {notBefore}\nValid until: {notAfter}\nSHA-256 fingerprint: {fingerprint}'**
  String certificateDetails(
    String subject,
    String issuer,
    String notBefore,
    String notAfter,
    String fingerprint,
  );

  /// No description provided for @certificateFailure.
  ///
  /// In en, this message translates to:
  /// **'{reason, select, approvalRequired{Approval required} pinMismatch{Pinned certificate changed} expired{Certificate expired} notYetValid{Certificate not yet valid} hostnameMismatch{Certificate hostname mismatch} invalidPolicy{Invalid private CA configuration} ineligible{Certificate is ineligible} verificationFailed{TLS verification failed} other{TLS verification failed}}'**
  String certificateFailure(String reason);

  /// No description provided for @addCalDavAccount.
  ///
  /// In en, this message translates to:
  /// **'Add CalDAV account'**
  String get addCalDavAccount;

  /// No description provided for @caldavServerUrl.
  ///
  /// In en, this message translates to:
  /// **'Server URL'**
  String get caldavServerUrl;

  /// No description provided for @caldavUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get caldavUsername;

  /// No description provided for @caldavPassword.
  ///
  /// In en, this message translates to:
  /// **'Password or app password'**
  String get caldavPassword;

  /// No description provided for @caldavInvalidServerUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter an HTTPS URL without credentials, query, or fragment.'**
  String get caldavInvalidServerUrl;

  /// No description provided for @caldavHttpsHelp.
  ///
  /// In en, this message translates to:
  /// **'Enter the HTTPS server URL or a direct CalDAV endpoint. Your password is stored securely.'**
  String get caldavHttpsHelp;

  /// No description provided for @davPermissionsUnknown.
  ///
  /// In en, this message translates to:
  /// **'The server has not advertised permissions. Requested changes will be checked by the server.'**
  String get davPermissionsUnknown;

  /// No description provided for @localNetworkAccessRequired.
  ///
  /// In en, this message translates to:
  /// **'Local network access required'**
  String get localNetworkAccessRequired;

  /// No description provided for @localNetworkAccessRecovery.
  ///
  /// In en, this message translates to:
  /// **'To reach this server, allow BusyMax access to nearby devices in Android Settings, then try again.'**
  String get localNetworkAccessRecovery;

  /// No description provided for @taskReminderRequiresAnchor.
  ///
  /// In en, this message translates to:
  /// **'Adjust the relative reminder before removing its start or deadline.'**
  String get taskReminderRequiresAnchor;

  /// No description provided for @attachmentInvalidOrTooLarge.
  ///
  /// In en, this message translates to:
  /// **'This attachment is invalid or exceeds the size limit.'**
  String get attachmentInvalidOrTooLarge;

  /// No description provided for @moveEvent.
  ///
  /// In en, this message translates to:
  /// **'Move event'**
  String get moveEvent;

  /// No description provided for @agendaLoadMoreDays.
  ///
  /// In en, this message translates to:
  /// **'Load more days'**
  String get agendaLoadMoreDays;

  /// No description provided for @journals.
  ///
  /// In en, this message translates to:
  /// **'Journals'**
  String get journals;

  /// No description provided for @newJournalEntry.
  ///
  /// In en, this message translates to:
  /// **'New journal entry'**
  String get newJournalEntry;

  /// No description provided for @newJournalSource.
  ///
  /// In en, this message translates to:
  /// **'New journal'**
  String get newJournalSource;

  /// No description provided for @editJournalEntry.
  ///
  /// In en, this message translates to:
  /// **'Edit journal entry'**
  String get editJournalEntry;

  /// No description provided for @noScheduleItems.
  ///
  /// In en, this message translates to:
  /// **'No events, tasks, or journal entries'**
  String get noScheduleItems;

  /// No description provided for @newJournal.
  ///
  /// In en, this message translates to:
  /// **'New entry'**
  String get newJournal;

  /// No description provided for @newJournalCollection.
  ///
  /// In en, this message translates to:
  /// **'New journal collection'**
  String get newJournalCollection;

  /// No description provided for @journalEditorSource.
  ///
  /// In en, this message translates to:
  /// **'Journal'**
  String get journalEditorSource;

  /// No description provided for @journalCollection.
  ///
  /// In en, this message translates to:
  /// **'Journal collection'**
  String get journalCollection;

  /// No description provided for @untitledJournal.
  ///
  /// In en, this message translates to:
  /// **'Untitled entry'**
  String get untitledJournal;

  /// No description provided for @journalNoEntries.
  ///
  /// In en, this message translates to:
  /// **'No journal entries found.'**
  String get journalNoEntries;

  /// No description provided for @journalOperationFailed.
  ///
  /// In en, this message translates to:
  /// **'The journal operation failed.'**
  String get journalOperationFailed;

  /// No description provided for @journalPendingRecovery.
  ///
  /// In en, this message translates to:
  /// **'This pending journal contains competing versions of the same occurrence. Choose one version for each occurrence before sending. You can export the original request as a recovery bundle.'**
  String get journalPendingRecovery;

  /// No description provided for @journalRecoveryUncertain.
  ///
  /// In en, this message translates to:
  /// **'The original request may have reached the server. Repair is available once the server confirms that the original request is safe to replace. You can still export the recovery bundle.'**
  String get journalRecoveryUncertain;

  /// No description provided for @journalCheckRecovery.
  ///
  /// In en, this message translates to:
  /// **'Check server before repair'**
  String get journalCheckRecovery;

  /// No description provided for @journalExportRecovery.
  ///
  /// In en, this message translates to:
  /// **'Export recovery bundle (JSON)'**
  String get journalExportRecovery;

  /// No description provided for @journalReapplyReviewedUpdate.
  ///
  /// In en, this message translates to:
  /// **'Queue reviewed journal'**
  String get journalReapplyReviewedUpdate;

  /// No description provided for @journalCollectionExportRecovery.
  ///
  /// In en, this message translates to:
  /// **'Entries awaiting recovery were left out of the calendar export. Find an affected journal entry in Search to review or export its pending request.'**
  String get journalCollectionExportRecovery;

  /// No description provided for @journalDraftSaved.
  ///
  /// In en, this message translates to:
  /// **'Draft saved on this device'**
  String get journalDraftSaved;

  /// No description provided for @journalDraftWriteFailed.
  ///
  /// In en, this message translates to:
  /// **'The journal draft could not be saved on this device.'**
  String get journalDraftWriteFailed;

  /// No description provided for @journalDraftStale.
  ///
  /// In en, this message translates to:
  /// **'The journal changed after you started this draft. You can copy your edits before discarding the draft and reopening the entry.'**
  String get journalDraftStale;

  /// No description provided for @journalEditOccurrence.
  ///
  /// In en, this message translates to:
  /// **'Edit this occurrence'**
  String get journalEditOccurrence;

  /// No description provided for @journalEditFuture.
  ///
  /// In en, this message translates to:
  /// **'Edit this and future occurrences'**
  String get journalEditFuture;

  /// No description provided for @journalDeleteOccurrence.
  ///
  /// In en, this message translates to:
  /// **'Delete this occurrence'**
  String get journalDeleteOccurrence;

  /// No description provided for @journalCancelFuture.
  ///
  /// In en, this message translates to:
  /// **'Cancel this and future occurrences'**
  String get journalCancelFuture;

  /// No description provided for @journalDeleteFuture.
  ///
  /// In en, this message translates to:
  /// **'Delete this and future occurrences'**
  String get journalDeleteFuture;

  /// No description provided for @journalMove.
  ///
  /// In en, this message translates to:
  /// **'Move journal entry'**
  String get journalMove;

  /// No description provided for @journalExportCollection.
  ///
  /// In en, this message translates to:
  /// **'Export journal collection'**
  String get journalExportCollection;

  /// No description provided for @journalDeleteCollection.
  ///
  /// In en, this message translates to:
  /// **'Delete collection'**
  String get journalDeleteCollection;

  /// No description provided for @journalDeleteCollectionConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete this collection and all its contents?'**
  String get journalDeleteCollectionConfirmation;

  /// No description provided for @journalCollectionHasDrafts.
  ///
  /// In en, this message translates to:
  /// **'Save or discard the journal drafts in this collection before deleting it.'**
  String get journalCollectionHasDrafts;

  /// No description provided for @journalDetails.
  ///
  /// In en, this message translates to:
  /// **'Journal details'**
  String get journalDetails;

  /// No description provided for @journalDetailField.
  ///
  /// In en, this message translates to:
  /// **'Journal field'**
  String get journalDetailField;

  /// No description provided for @journalAddField.
  ///
  /// In en, this message translates to:
  /// **'Add field'**
  String get journalAddField;

  /// No description provided for @journalAddParameter.
  ///
  /// In en, this message translates to:
  /// **'Add parameter'**
  String get journalAddParameter;

  /// No description provided for @journalParameterName.
  ///
  /// In en, this message translates to:
  /// **'Parameter name'**
  String get journalParameterName;

  /// No description provided for @journalParameterValues.
  ///
  /// In en, this message translates to:
  /// **'Parameter values, one per line'**
  String get journalParameterValues;

  /// No description provided for @journalPickDate.
  ///
  /// In en, this message translates to:
  /// **'Pick date'**
  String get journalPickDate;

  /// No description provided for @journalPickTime.
  ///
  /// In en, this message translates to:
  /// **'Pick time'**
  String get journalPickTime;

  /// No description provided for @journalDated.
  ///
  /// In en, this message translates to:
  /// **'Dated entries'**
  String get journalDated;

  /// No description provided for @journalDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get journalDate;

  /// No description provided for @journalSeriesDateModeNotice.
  ///
  /// In en, this message translates to:
  /// **'Changing a series time mode keeps its local dates and clock times. For an all-day series, the chosen time is applied to every original date.'**
  String get journalSeriesDateModeNotice;

  /// No description provided for @journalEntry.
  ///
  /// In en, this message translates to:
  /// **'Journal Entry'**
  String get journalEntry;

  /// No description provided for @journalStatusDraft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get journalStatusDraft;

  /// No description provided for @journalStatusFinal.
  ///
  /// In en, this message translates to:
  /// **'Final'**
  String get journalStatusFinal;

  /// No description provided for @journalEditingUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Editing is unavailable for this entry.'**
  String get journalEditingUnavailable;

  /// No description provided for @journalStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get journalStatus;

  /// No description provided for @journalAddDescription.
  ///
  /// In en, this message translates to:
  /// **'Add description'**
  String get journalAddDescription;

  /// No description provided for @journalRemoveDescription.
  ///
  /// In en, this message translates to:
  /// **'Remove description'**
  String get journalRemoveDescription;

  /// No description provided for @journalDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate entry'**
  String get journalDuplicate;

  /// No description provided for @journalDeleteSeries.
  ///
  /// In en, this message translates to:
  /// **'Delete the entire entry and its recurrence?'**
  String get journalDeleteSeries;

  /// No description provided for @journalFloatingTime.
  ///
  /// In en, this message translates to:
  /// **'Local time'**
  String get journalFloatingTime;

  /// No description provided for @journalZonedTime.
  ///
  /// In en, this message translates to:
  /// **'Time with a time zone'**
  String get journalZonedTime;

  /// No description provided for @journalRetainedDrafts.
  ///
  /// In en, this message translates to:
  /// **'Local journal drafts'**
  String get journalRetainedDrafts;

  /// No description provided for @journalDiscardConfirmation.
  ///
  /// In en, this message translates to:
  /// **'This discards unsaved edits to this journal entry.'**
  String get journalDiscardConfirmation;

  /// No description provided for @journalActionUsesSavedEntry.
  ///
  /// In en, this message translates to:
  /// **'This action uses the saved entry. Your unsaved edits will be kept in the local draft.'**
  String get journalActionUsesSavedEntry;

  /// No description provided for @journalStatusUnspecified.
  ///
  /// In en, this message translates to:
  /// **'Not specified'**
  String get journalStatusUnspecified;

  /// No description provided for @journalStatusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get journalStatusCancelled;

  /// No description provided for @journalDescriptionSettings.
  ///
  /// In en, this message translates to:
  /// **'Description settings'**
  String get journalDescriptionSettings;

  /// No description provided for @journalDescriptionLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get journalDescriptionLanguage;

  /// No description provided for @journalAlternateRepresentation.
  ///
  /// In en, this message translates to:
  /// **'Alternate representation'**
  String get journalAlternateRepresentation;

  /// No description provided for @journalRelatedItems.
  ///
  /// In en, this message translates to:
  /// **'Related items'**
  String get journalRelatedItems;

  /// No description provided for @journalInspectOccurrences.
  ///
  /// In en, this message translates to:
  /// **'Find an occurrence'**
  String get journalInspectOccurrences;

  /// No description provided for @journalTechnicalDetails.
  ///
  /// In en, this message translates to:
  /// **'Technical details'**
  String get journalTechnicalDetails;

  /// No description provided for @journalStoredProperties.
  ///
  /// In en, this message translates to:
  /// **'Stored properties'**
  String get journalStoredProperties;

  /// No description provided for @journalAdditionalProperties.
  ///
  /// In en, this message translates to:
  /// **'Additional properties'**
  String get journalAdditionalProperties;

  /// No description provided for @journalAdditionalComponents.
  ///
  /// In en, this message translates to:
  /// **'Additional structured components'**
  String get journalAdditionalComponents;

  /// No description provided for @journalPropertyType.
  ///
  /// In en, this message translates to:
  /// **'Property type'**
  String get journalPropertyType;

  /// No description provided for @journalComponentType.
  ///
  /// In en, this message translates to:
  /// **'Component type'**
  String get journalComponentType;

  /// No description provided for @journalAddProperty.
  ///
  /// In en, this message translates to:
  /// **'Add property'**
  String get journalAddProperty;

  /// No description provided for @journalAddComponent.
  ///
  /// In en, this message translates to:
  /// **'Add component'**
  String get journalAddComponent;

  /// No description provided for @journalPersonSearch.
  ///
  /// In en, this message translates to:
  /// **'Name or email'**
  String get journalPersonSearch;

  /// No description provided for @journalParticipants.
  ///
  /// In en, this message translates to:
  /// **'Participants'**
  String get journalParticipants;

  /// No description provided for @participantName.
  ///
  /// In en, this message translates to:
  /// **'Participant name'**
  String get participantName;

  /// No description provided for @participantDescription.
  ///
  /// In en, this message translates to:
  /// **'Participant description'**
  String get participantDescription;

  /// No description provided for @participantUrl.
  ///
  /// In en, this message translates to:
  /// **'Participant URL'**
  String get participantUrl;

  /// No description provided for @reportAssignmentProgress.
  ///
  /// In en, this message translates to:
  /// **'Report progress'**
  String get reportAssignmentProgress;

  /// No description provided for @assignmentProgressPercent.
  ///
  /// In en, this message translates to:
  /// **'Progress (0–100%)'**
  String get assignmentProgressPercent;

  /// No description provided for @participantCalendarAddress.
  ///
  /// In en, this message translates to:
  /// **'Calendar address'**
  String get participantCalendarAddress;

  /// No description provided for @participantType.
  ///
  /// In en, this message translates to:
  /// **'Participant type'**
  String get participantType;

  /// No description provided for @invalidCalendarAddress.
  ///
  /// In en, this message translates to:
  /// **'Enter a calendar address or an email address.'**
  String get invalidCalendarAddress;

  /// No description provided for @attendeeRole.
  ///
  /// In en, this message translates to:
  /// **'Participation role'**
  String get attendeeRole;

  /// No description provided for @attendeeChair.
  ///
  /// In en, this message translates to:
  /// **'Chair'**
  String get attendeeChair;

  /// No description provided for @attendeeNonParticipant.
  ///
  /// In en, this message translates to:
  /// **'Non-participant'**
  String get attendeeNonParticipant;

  /// No description provided for @journalEditParticipant.
  ///
  /// In en, this message translates to:
  /// **'Edit participant'**
  String get journalEditParticipant;

  /// No description provided for @journalAddParticipant.
  ///
  /// In en, this message translates to:
  /// **'Add participant'**
  String get journalAddParticipant;

  /// No description provided for @journalTimeReference.
  ///
  /// In en, this message translates to:
  /// **'Time reference'**
  String get journalTimeReference;

  /// No description provided for @refreshJournal.
  ///
  /// In en, this message translates to:
  /// **'Refresh journal'**
  String get refreshJournal;

  /// No description provided for @journalColor.
  ///
  /// In en, this message translates to:
  /// **'Journal color'**
  String get journalColor;

  /// No description provided for @journalAddRelatedItem.
  ///
  /// In en, this message translates to:
  /// **'Add related item'**
  String get journalAddRelatedItem;

  /// No description provided for @journalChangeRelatedItem.
  ///
  /// In en, this message translates to:
  /// **'Change related item'**
  String get journalChangeRelatedItem;

  /// No description provided for @journalResumeImport.
  ///
  /// In en, this message translates to:
  /// **'Resume import'**
  String get journalResumeImport;

  /// No description provided for @registrationPersonalOnboarding.
  ///
  /// In en, this message translates to:
  /// **'For individual use, start on the Personal mode onboarding page. Choose Create a new project if the project picker appears. Google names the new project automatically.'**
  String get registrationPersonalOnboarding;

  /// No description provided for @registrationPersonalClientForm.
  ///
  /// In en, this message translates to:
  /// **'Choose Desktop app, enter a client name, leave Use this client for an AI-powered agent unchecked, accept the applicable policy, and select Continue.'**
  String get registrationPersonalClientForm;

  /// No description provided for @registrationGoogleDownloadJson.
  ///
  /// In en, this message translates to:
  /// **'In OAuth client created, click Download JSON before closing the dialog. Keep the file private and outside source control. Google will not show the full secret again after you close it.'**
  String get registrationGoogleDownloadJson;

  /// No description provided for @registrationGoogleApiChoices.
  ///
  /// In en, this message translates to:
  /// **'In the API Library, enable Google Calendar API for Calendar and Google Tasks API for Tasks. Enable People API only for optional read-only Contacts.'**
  String get registrationGoogleApiChoices;

  /// No description provided for @registrationGoogleScopeSelection.
  ///
  /// In en, this message translates to:
  /// **'Open Data Access → Add or remove scopes. Keep openid, email and profile (email and profile may appear as userinfo.email and userinfo.profile). Add the exact Calendar and Tasks scopes for the services you want. Add contacts.readonly only for Contacts. Filter matches partial names, so compare the full scope and select only exact matches. Click Update, then Save on Data Access.'**
  String get registrationGoogleScopeSelection;

  /// No description provided for @registrationGoogleConnectServices.
  ///
  /// In en, this message translates to:
  /// **'Back in BusyMax, choose Import Google OAuth credentials and select the JSON. Choose Calendar, Tasks or both, then Connect and approve those services in your browser. Enable read-only Contacts separately in account settings.'**
  String get registrationGoogleConnectServices;

  /// No description provided for @registrationGoogleAlternativeConfigurations.
  ///
  /// In en, this message translates to:
  /// **'Alternative setups'**
  String get registrationGoogleAlternativeConfigurations;

  /// No description provided for @registrationPersonalAccounts.
  ///
  /// In en, this message translates to:
  /// **'To connect multiple Google accounts, create a separate Personal project and Desktop OAuth JSON while signed into each Google account. In BusyMax, use Add Google account to import each file and sign in as that project\'s creator.'**
  String get registrationPersonalAccounts;

  /// No description provided for @registrationPersonalExemptions.
  ///
  /// In en, this message translates to:
  /// **'Personal mode requires no OAuth verification, External publishing or test-user registration. The seven-day External Testing expiration does not apply. If Data Access shows a verification warning, check the project selector, then open Google Auth Platform → Audience and confirm the user type is Personal.'**
  String get registrationPersonalExemptions;

  /// No description provided for @accountsAndSubscriptions.
  ///
  /// In en, this message translates to:
  /// **'Accounts and Subscriptions'**
  String get accountsAndSubscriptions;

  /// No description provided for @contactAccountsHeading.
  ///
  /// In en, this message translates to:
  /// **'Contact Accounts'**
  String get contactAccountsHeading;

  /// No description provided for @addContactAccount.
  ///
  /// In en, this message translates to:
  /// **'Add Contact Account'**
  String get addContactAccount;

  /// No description provided for @subscribedCalendars.
  ///
  /// In en, this message translates to:
  /// **'Subscribed Calendars'**
  String get subscribedCalendars;

  /// No description provided for @subscribeToCalendar.
  ///
  /// In en, this message translates to:
  /// **'Subscribe to Calendar'**
  String get subscribeToCalendar;

  /// No description provided for @calendarLink.
  ///
  /// In en, this message translates to:
  /// **'Calendar link'**
  String get calendarLink;

  /// No description provided for @showAllSources.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get showAllSources;

  /// No description provided for @hideAllSources.
  ///
  /// In en, this message translates to:
  /// **'Hide all'**
  String get hideAllSources;

  /// No description provided for @generalSection.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get generalSection;

  /// No description provided for @exportIcsFile.
  ///
  /// In en, this message translates to:
  /// **'Export .ics file…'**
  String get exportIcsFile;

  /// No description provided for @checkCalendarLink.
  ///
  /// In en, this message translates to:
  /// **'Check link'**
  String get checkCalendarLink;

  /// No description provided for @subscriptionAutomaticReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Subscribed calendars update automatically. Their contents are read-only.'**
  String get subscriptionAutomaticReadOnly;

  /// No description provided for @calendarColorCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom color…'**
  String get calendarColorCustom;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>[
    'ar',
    'de',
    'en',
    'es',
    'et',
    'fa',
    'fi',
    'fr',
    'hi',
    'it',
    'ja',
    'ko',
    'pl',
    'pt',
    'ru',
    'vi',
    'zh',
  ].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when language+script codes are specified.
  switch (locale.languageCode) {
    case 'zh':
      {
        switch (locale.scriptCode) {
          case 'Hans':
            return AppLocalizationsZhHans();
          case 'Hant':
            return AppLocalizationsZhHant();
        }
        break;
      }
  }

  // Lookup logic when language+country codes are specified.
  switch (locale.languageCode) {
    case 'pt':
      {
        switch (locale.countryCode) {
          case 'PT':
            return AppLocalizationsPtPt();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'et':
      return AppLocalizationsEt();
    case 'fa':
      return AppLocalizationsFa();
    case 'fi':
      return AppLocalizationsFi();
    case 'fr':
      return AppLocalizationsFr();
    case 'hi':
      return AppLocalizationsHi();
    case 'it':
      return AppLocalizationsIt();
    case 'ja':
      return AppLocalizationsJa();
    case 'ko':
      return AppLocalizationsKo();
    case 'pl':
      return AppLocalizationsPl();
    case 'pt':
      return AppLocalizationsPt();
    case 'ru':
      return AppLocalizationsRu();
    case 'vi':
      return AppLocalizationsVi();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
