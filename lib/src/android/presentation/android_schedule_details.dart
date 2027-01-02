import 'dart:async';
import 'dart:convert';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busymax_android_platform/busymax_android_platform.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../app/app_bootstrap.dart';
import '../../calendar_providers/calendar_mutation.dart';
import '../../calendar_providers/calendar_provider_capabilities.dart';
import '../../core/logging/redacting_logger.dart';
import '../../features/attachments/presentation/dav_attachments_section.dart';
import '../../features/calendar/domain/event_editor_draft.dart';
import '../../features/calendar/domain/event_timing_policy.dart';
import '../../features/calendar/presentation/google_status_event_labels.dart';
import '../../features/people/presentation/dav_item_people_details.dart';
import '../../features/schedule/application/saved_schedule_location.dart';
import '../../features/schedule/application/schedule_export.dart';
import '../../features/schedule/presentation/schedule_event_details_format.dart';
import '../../journal/journal_repository.dart';
import '../../journal/presentation/journal_item_details.dart';
import '../../journal/presentation/journal_pane.dart';
import '../../l10n/l10n.dart';
import '../../l10n/nextcloud_collection_error_description.dart';
import '../../l10n/time_format_scope.dart' show formatClockDateTime;
import '../../providers/busy_provider.dart';
import '../../schedule/schedule_commands.dart';
import '../../schedule/schedule_event_rescheduling.dart';
import '../../schedule/schedule_filters.dart';
import '../../schedule/schedule_item.dart';
import '../../ui/common/schedule/schedule_item_style.dart';
import '../../schedule/schedule_range.dart';
import '../android_local_network_access.dart';
import '../device_calendars.dart';
import 'android_dav_attachments_section.dart';
import 'android_event_actions.dart';
import 'android_event_attachments_dialog.dart';
import 'android_event_editor.dart';
import 'android_journal_controls.dart';
import 'android_journal_dialog.dart';
import 'android_location_tile.dart';
import 'android_schedule_format.dart';
import 'android_sync_feedback.dart';
import 'android_tasks_screen.dart';

/// Owns the sheet and the dialogs that can be opened from it. Its lifetime
/// is the schedule route, so a linked item can safely return to its parent.
class AndroidScheduleDetails {
  AndroidScheduleDetails(
    this.ref, {
    required this.onEditorResult,
    required this.onMutationFailed,
  });
  final WidgetRef ref;
  final ValueChanged<AndroidTaskEditorResult> onEditorResult;
  final VoidCallback onMutationFailed;
  final _openDetails = <(String, String, String)>{};
  BuildContext get context => ref.context;

  Future<void> rescheduleEvent(
    ScheduleRescheduleRequest request,
    bool Function() isActive,
  ) async {
    try {
      await ScheduleReschedulingCoordinator(
        repository: ref.read(calendarRepositoryProvider),
        writeDeviceEvent: (draft) => ref
            .read(deviceCalendarsProvider)
            .write(draft, localZone: ref.read(localTimeZoneProvider)),
        chooseScope: (_, following) =>
            showAndroidRecurringScope(context, supportsFollowing: following),
        chooseGuestUpdates: (draft) => showAndroidGuestDeliveryDialog(
          context,
          provider: request.item.provider,
        ),
        confirmSeriesTimingChange: (change, scope) =>
            confirmAndroidSeriesTimingChange(context, change, scope),
        requestSync: (accountId) async => ref
            .read(
              pendingCalendarMutationSyncRequesterForAccountProvider(accountId),
            )
            .request(),
      ).commit(request, isActive: () => context.mounted && isActive());
    } on Object catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${context.l10n.scheduleRescheduleFailed} $error'),
          ),
        );
      }
    }
  }

  Future<void> journalDialog(
    BuildContext context,
    JournalPaneAction action, {
    JournalScheduleItem? item,
    String? sourceId,
    String? accountId,
    DateTime? initialDate,
    bool? initialOccurrenceScope,
  }) => showAndroidJournalDialog(
    context,
    action,
    item: item,
    sourceId: sourceId,
    accountId: accountId,
    initialDate: initialDate,
    initialOccurrenceScope: initialOccurrenceScope,
    openScheduleItem: _openJournalScheduleReference,
    openLinkedJournal: showItem,
    onRefresh: (scope) async {
      final account = await ref
          .read(accountsRepositoryProvider)
          .accountById(scope.accountId!);
      if (!context.mounted || account == null) return;
      if (!await ensureAndroidLocalNetworkAccess(context, account.authority) ||
          !context.mounted) {
        return;
      }
      await refreshFromAndroid(context, ref, scope);
    },
  );

  Future<void> _openJournalScheduleReference(
    BuildContext context,
    ScheduleWorkspaceCommand command,
  ) async {
    final repository = ref.read(scheduleRepositoryProvider);
    final filters = ScheduleFilters(
      accountIds: {if (command.accountId case final account?) account},
      taskCompletion: ScheduleTaskCompletion.all,
      showNoDateTasks: true,
    );
    final items = command.kind == ScheduleWorkspaceCommandKind.openTask
        ? await repository.listAllTasks(filters: filters)
        : await repository.listItems(
            range: ScheduleRange.day(command.date ?? DateTime.now()),
            filters: filters,
          );
    if (!context.mounted) return;
    final item = items.where(command.matchesItem).singleOrNull;
    if (item != null) {
      await showItem(context, item);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.scheduleUnavailable)));
    }
  }

  Future<void> showItem(BuildContext context, ScheduleItem item) async {
    if (item is TaskScheduleItem && androidTaskEditorIsActive(context)) {
      await showAndroidTaskEditor(
        context,
        ref,
        task: item,
        onMutationStarted: onEditorResult,
        onMutationCommitted: onEditorResult,
        onMutationFailed: onMutationFailed,
      );
      return;
    }
    final identity = (item.accountId, item.sourceId, item.id);
    if (!_openDetails.add(identity)) {
      return;
    }
    var editing = false;
    try {
      final journal = item is JournalScheduleItem
          ? await JournalItemDetails.load(
              JournalRepository(ref.read(databaseProvider)),
              item,
              context.l10n.scheduleUnavailable,
            )
          : null;
      if (!context.mounted || !ref.context.mounted) return;
      if (item is JournalScheduleItem && journal?.hasConflict == true) {
        await journalDialog(context, JournalPaneAction.open, item: item);
        return;
      }
      final attachments = journal?.attachments;
      final detailsTitle = journal?.title ?? item.title;
      final location = resolveSavedScheduleLocation(
        item: item,
        repository: ref.read(locationResolutionRepositoryProvider),
      );
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * .82,
            ),
            child: SelectionArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: LayoutBuilder(
                  builder: (_, constraints) => Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            switch (item) {
                              JournalScheduleItem() => Icons.book_outlined,
                              CalendarScheduleItem() =>
                                Icons.calendar_today_outlined,
                              TaskScheduleItem() => Icons.checklist_outlined,
                            },
                            color: ScheduleItemStyle.colorForItem(
                              item,
                              Theme.of(context).brightness,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight: constraints.maxHeight / 3,
                                  ),
                                  child: SingleChildScrollView(
                                    primary: false,
                                    child: Text(
                                      item is JournalScheduleItem &&
                                              detailsTitle.trim().isEmpty
                                          ? context.l10n.untitledJournal
                                          : detailsTitle,
                                      style: Theme.of(sheetContext)
                                          .textTheme
                                          .headlineSmall,
                                    ),
                                  ),
                                ),
                                Text(
                                  switch (item) {
                                    JournalScheduleItem() =>
                                      context.l10n.journalEntry,
                                    CalendarScheduleItem() =>
                                      context.l10n.createEventAtTime,
                                    TaskScheduleItem() =>
                                      context.l10n.createTaskAtDate,
                                  },
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          IconButton(
                            tooltip: context.l10n.export,
                            icon: const Icon(Icons.share_outlined),
                            onPressed: journal?.canExport == false
                                ? null
                                : () {
                                    if (item is JournalScheduleItem) {
                                      unawaited(
                                        _runJournalDetailsAction(
                                          sheetContext,
                                          item,
                                          (actions) => actions.export(),
                                        ),
                                      );
                                    } else {
                                      unawaited(
                                        _exportItem(sheetContext, item),
                                      );
                                    }
                                  },
                          ),
                          if ((journal?.canEdit ?? item.capabilities.canEdit) ||
                              item is TaskScheduleItem)
                            IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              tooltip: switch (item) {
                                JournalScheduleItem() =>
                                  context.l10n.editJournalEntry,
                                CalendarScheduleItem() =>
                                  context.l10n.editEvent,
                                TaskScheduleItem() =>
                                  item.capabilities.canEdit
                                      ? context.l10n.editTask
                                      : context.l10n.taskDetails,
                              },
                              onPressed: () async {
                                if (editing) {
                                  return;
                                }
                                editing = true;
                                Navigator.pop(sheetContext);
                                if (item is CalendarScheduleItem) {
                                  await _editEvent(context, item);
                                } else if (item is JournalScheduleItem) {
                                  await journalDialog(
                                    context,
                                    JournalPaneAction.open,
                                    item: item,
                                  );
                                } else if (item is TaskScheduleItem) {
                                  final result = await showAndroidTaskEditor(
                                    context,
                                    ref,
                                    task: item,
                                    onMutationStarted: onEditorResult,
                                    onMutationCommitted: onEditorResult,
                                    onMutationFailed: onMutationFailed,
                                  );
                                  if (result == null) {
                                    return;
                                  }
                                }
                              },
                            ),
                          if (journal?.canDelete ?? item.capabilities.canDelete)
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              tooltip: switch (item) {
                                CalendarScheduleItem(
                                  isDavSchedulingAttendee: true,
                                ) =>
                                  context.l10n.nextcloudDeclineAndRemove,
                                CalendarScheduleItem(
                                  isDavScheduledMeeting: true,
                                  isOrganizer: true,
                                ) =>
                                  context.l10n.nextcloudCancelMeeting,
                                _ => context.l10n.delete,
                              },
                              onPressed: () async {
                                if (item is JournalScheduleItem &&
                                    journal != null) {
                                  Navigator.pop(sheetContext);
                                  await _deleteJournal(context, item, journal);
                                  return;
                                }
                                if (await _deleteItem(item) &&
                                    sheetContext.mounted) {
                                  Navigator.pop(sheetContext);
                                }
                              },
                            ),
                          IconButton(
                            tooltip: context.l10n.close,
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(sheetContext),
                          ),
                        ],
                      ),
                      Flexible(
                        child: SingleChildScrollView(
                          key: const ValueKey(
                            'android-schedule-details-scroll',
                          ),
                          padding: const EdgeInsets.only(bottom: 24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (item is CalendarScheduleItem &&
                                  item.canReschedule)
                                TextButton.icon(
                                  icon: const Icon(Icons.schedule),
                                  label: Text(context.l10n.moveEvent),
                                  onPressed: () {
                                    Navigator.pop(sheetContext);
                                    unawaited(
                                      showAndroidEventTimingActions(
                                        context,
                                        item,
                                        (request) => rescheduleEvent(
                                          request,
                                          () => context.mounted,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              if (item is CalendarScheduleItem) ...[
                                if (item.joinMeetingUrl case final meetingLink?)
                                  FilledButton.icon(
                                    onPressed: () {
                                      Navigator.pop(sheetContext);
                                      unawaited(
                                        _openEventWebLink(
                                          meetingLink,
                                          meeting: true,
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.video_call_outlined),
                                    label: Text(context.l10n.joinMeeting),
                                  ),
                                if (item.provider == BusyProvider.microsoft &&
                                    item.providerEventId != null)
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      Navigator.pop(sheetContext);
                                      unawaited(
                                        showAndroidEventAttachmentsDialog(
                                          context,
                                          item,
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.attach_file),
                                    label: Text(context.l10n.attachments),
                                  ),
                              ],
                              if (item is CalendarScheduleItem &&
                                  item.canRespondToInvitation) ...[
                                const SizedBox(height: 16),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        backgroundColor:
                                            item.currentUserResponse
                                                    ?.toLowerCase() ==
                                                'accepted'
                                            ? Theme.of(context)
                                                  .colorScheme
                                                  .primaryContainer
                                            : null,
                                      ),
                                      onPressed: () {
                                        Navigator.pop(sheetContext);
                                        unawaited(
                                          _respondToInvitation(
                                            item,
                                            CalendarInvitationResponse.accept,
                                          ),
                                        );
                                      },
                                      child: Text(
                                        context.l10n.acceptInvitation,
                                      ),
                                    ),
                                    OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        backgroundColor:
                                            const [
                                              'tentative',
                                              'tentativelyaccepted',
                                            ].contains(
                                              item.currentUserResponse
                                                  ?.toLowerCase(),
                                            )
                                            ? Theme.of(context)
                                                  .colorScheme
                                                  .primaryContainer
                                            : null,
                                      ),
                                      onPressed: () {
                                        Navigator.pop(sheetContext);
                                        unawaited(
                                          _respondToInvitation(
                                            item,
                                            CalendarInvitationResponse
                                                .tentative,
                                          ),
                                        );
                                      },
                                      child: Text(
                                        context.l10n.tentativeInvitation,
                                      ),
                                    ),
                                    OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        backgroundColor:
                                            item.currentUserResponse
                                                    ?.toLowerCase() ==
                                                'declined'
                                            ? Theme.of(context)
                                                  .colorScheme
                                                  .primaryContainer
                                            : null,
                                      ),
                                      onPressed: () {
                                        Navigator.pop(sheetContext);
                                        unawaited(
                                          _respondToInvitation(
                                            item,
                                            CalendarInvitationResponse.decline,
                                          ),
                                        );
                                      },
                                      child: Text(
                                        context.l10n.declineInvitation,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 8),
                              if (item is CalendarScheduleItem)
                                Text(scheduleEventIntervalLabel(context, item))
                              else if (item is JournalScheduleItem)
                                Text(journalItemDateLabel(context, item))
                              else if (item.start != null)
                                Text(
                                  item.allDay
                                      ? '${DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag()).format(item.start!)} · ${context.l10n.allDay}'
                                      : formatClockDateTime(
                                          context,
                                          item.start!,
                                          DateFormat.yMMMd(
                                            Localizations.localeOf(context)
                                                .toLanguageTag(),
                                          ).format(item.start!),
                                        ),
                                ),
                              if (item.provider == BusyProvider.webCal) ...[
                                if (item.sourceName case final name?)
                                  Text(name),
                                Text(context.l10n.readOnlySharedCollection),
                              ] else
                                Text(
                                  '${item.sourceName ?? item.provider.displayName} · ${item.accountEmail ?? item.accountDisplayName ?? (journal == null ? item.accountId : item.provider.displayName)}',
                                ),
                              DavSchedulePeopleDetails(
                                item: item,
                                layout: const AndroidJournalControls(),
                                controls: const AndroidJournalControls(),
                                journal: journal?.people,
                              ),
                              if (journal != null &&
                                  item is JournalScheduleItem) ...[
                                if (journal.url case final url?)
                                  _associatedUrl(url),
                                if (journal.status(sheetContext)
                                    case final status?)
                                  Text(status),
                                for (final description in journal.descriptions)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: Text(description),
                                  ),
                                for (final message in journal.messages(
                                  sheetContext,
                                ))
                                  Text(message),
                                if (attachments == null)
                                  Text(context.l10n.attachmentsNotLoaded)
                                else if (attachments.isNotEmpty)
                                  CalDavAttachmentsSection.draft(
                                    layout: const AndroidJournalControls(),
                                    attachments: attachments,
                                    saveInline:
                                        androidJournalFiles.saveAttachment,
                                    buttonBuilder: (label, action) =>
                                        OutlinedButton(
                                          onPressed: action,
                                          child: Text(label),
                                        ),
                                  ),
                                if (journal.canReview ||
                                    (journal.canEdit &&
                                        item.occurrence != null))
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      if (journal.canReview)
                                        TextButton(
                                          onPressed: () {
                                            Navigator.pop(sheetContext);
                                            unawaited(
                                              journalDialog(
                                                context,
                                                JournalPaneAction.open,
                                                item: item,
                                              ),
                                            );
                                          },
                                          child: Text(
                                            context.l10n.journalDetails,
                                          ),
                                        ),
                                      if (journal.canEdit &&
                                          item.occurrence != null)
                                        for (final future in [false, true])
                                          TextButton(
                                            onPressed: () {
                                              Navigator.pop(sheetContext);
                                              unawaited(
                                                journalDialog(
                                                  context,
                                                  JournalPaneAction.open,
                                                  item: item,
                                                  initialOccurrenceScope:
                                                      future,
                                                ),
                                              );
                                            },
                                            child: Text(
                                              future
                                                  ? context
                                                        .l10n
                                                        .journalEditFuture
                                                  : context
                                                        .l10n
                                                        .journalEditOccurrence,
                                            ),
                                          ),
                                    ],
                                  ),
                              ],
                              if (item is CalendarScheduleItem) ...[
                                for (final line in googleStatusDetailLines(
                                  context.l10n,
                                  item.eventType,
                                  item.googleStatusProperties,
                                ))
                                  Text(line),
                                AndroidLocationTile(
                                  item: item,
                                  location: location,
                                ),
                                if (!item.hasDavResource &&
                                    item.organizer != null)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(Icons.person_outline),
                                    title: Text(
                                      '${context.l10n.organizer}: '
                                      '${scheduleEventPersonName(item.organizer)}',
                                    ),
                                  ),
                                if (item.currentUserResponse
                                    case final response?)
                                  Text(
                                    '${context.l10n.yourResponse}: '
                                    '${scheduleEventResponseLabel(context, response)}',
                                  ),
                                if (item.isDavSchedulingAttendee)
                                  Text(
                                    context.l10n.nextcloudAttendeeRestrictions,
                                  ),
                                if (item.mayNotifyParticipants)
                                  Text(context.l10n.caldavSchedulingWarning),
                                if (!item.hasDavResource)
                                  for (final attendee in item.attendees)
                                    ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      leading: const Icon(Icons.person_outline),
                                      title: Text(
                                        scheduleEventAttendeeLabel(
                                          context,
                                          attendee,
                                        ),
                                      ),
                                      subtitle:
                                          attendee['scheduleStatus'] == null
                                          ? null
                                          : Text(
                                              '${context.l10n.nextcloudSchedulingStatus}: ${attendee['scheduleStatus']}',
                                            ),
                                    ),
                                for (final minutes
                                    in item.reminderMinutesBeforeStart)
                                  Text(
                                    '${context.l10n.reminder}: ${context.l10n.reminderMinutesBefore(minutes)}',
                                  ),
                                if (item.categories.isNotEmpty)
                                  Text(
                                    '${context.l10n.categories}: ${item.categories.join(', ')}',
                                  ),
                                if (scheduleEventDetailsDescription(item)
                                    case final description?)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: Text.rich(description),
                                  ),
                                if (item.eventLinkUrl case final eventLink?)
                                  if (item.provider.isDav)
                                    _associatedUrl(eventLink)
                                  else
                                    OutlinedButton.icon(
                                      onPressed: () {
                                        Navigator.pop(sheetContext);
                                        unawaited(_openEventWebLink(eventLink));
                                      },
                                      icon: const Icon(Icons.open_in_new),
                                      label: Text(context.l10n.eventLink),
                                    ),
                                for (final uri in calendarEventDescriptionLinks(
                                  item,
                                ))
                                  TextButton(
                                    onPressed: () {
                                      Navigator.pop(sheetContext);
                                      unawaited(
                                        _openEventWebLink(uri.toString()),
                                      );
                                    },
                                    child: Text(uri.toString()),
                                  ),
                                if (item.attachmentsMayExist ||
                                    item.attachmentLinks.isNotEmpty)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(Icons.attach_file),
                                    title: Text(context.l10n.attachments),
                                  ),
                                for (final attachment in item.attachmentLinks)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(Icons.open_in_new),
                                    title: Text(attachment.name),
                                    subtitle: attachment.mimeType == null
                                        ? null
                                        : Text(attachment.mimeType!),
                                    onTap: () {
                                      Navigator.pop(sheetContext);
                                      unawaited(
                                        _openEventWebLink(attachment.url),
                                      );
                                    },
                                  ),
                                if (item.provider.isDav &&
                                    item.attachmentsLoaded)
                                  AndroidDavAttachmentsSection.event(
                                    eventId: item.id,
                                    showHeading:
                                        !item.attachmentsMayExist &&
                                        item.attachmentLinks.isEmpty,
                                  ),
                                if (item.attachmentsMayExist &&
                                    !item.attachmentsLoaded)
                                  Text(context.l10n.attachmentsNotLoaded),
                              ],
                              if (item is TaskScheduleItem) ...[
                                Text(
                                  item.cancelled
                                      ? context.l10n.taskStatusCancelled
                                      : item.completed
                                      ? context.l10n.taskStatusCompleted
                                      : context.l10n.openStatus,
                                ),
                                if (item.due != null)
                                  Text(
                                    '${context.l10n.dueDate}: ${DateFormat.yMMMd().format(item.due!)}',
                                  ),
                                if (item.reminder != null)
                                  Text(
                                    '${context.l10n.reminder}: ${formatClockDateTime(context, item.reminder!, DateFormat.yMMMd().format(item.reminder!))}',
                                  ),
                                if (item.taskUrl case final url?)
                                  _associatedUrl(url),
                                if (item.hasDavResource)
                                  AndroidDavAttachmentsSection.task(
                                    target: (
                                      accountId: item.accountId,
                                      taskListId: item.sourceId,
                                      taskId: item.id,
                                    ),
                                  ),
                                if (item.categories.isNotEmpty)
                                  Text(
                                    '${context.l10n.categories}: ${item.categories.join(', ')}',
                                  ),
                                AndroidLocationTile(
                                  item: item,
                                  location: location,
                                ),
                                if (item case TaskScheduleItem(:final notes?)
                                    when notes.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: Text(notes),
                                  ),
                                for (final link in item.availableSourceLinks)
                                  TextButton.icon(
                                    onPressed: () {
                                      Navigator.pop(sheetContext);
                                      unawaited(_openEventWebLink(link.url));
                                    },
                                    icon: const Icon(Icons.open_in_new),
                                    label: Text(
                                      link.label?.isNotEmpty == true
                                          ? link.label!
                                          : context.l10n.openInProvider,
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    } finally {
      _openDetails.remove(identity);
    }
  }

  Future<void> _runJournalDetailsAction(
    BuildContext context,
    JournalScheduleItem item,
    Future<void> Function(JournalItemDetailsActions) run,
  ) async {
    final actions = JournalItemDetailsActions(
      JournalRepository(ref.read(databaseProvider)),
      item,
      androidJournalFiles,
    );
    try {
      await run(actions);
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.journalOperationFailed)),
        );
      }
    }
  }

  Future<void> _deleteJournal(
    BuildContext context,
    JournalScheduleItem item,
    JournalItemDetails details,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.l10n.delete),
        content: Text(dialogContext.l10n.journalDeleteSeries),
        actions: [
          TextButton(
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
    if (confirmed != true || !context.mounted) return;
    await _runJournalDetailsAction(context, item, (actions) async {
      if (await actions.delete(details.snapshot!) && context.mounted) {
        await journalDialog(context, JournalPaneAction.open, item: item);
      }
    });
  }

  Future<bool> _deleteItem(ScheduleItem item) async {
    if (!item.capabilities.canDelete) {
      return false;
    }
    try {
      RecurringEventMutationScope? scope;
      if (item is CalendarScheduleItem &&
          item.providerRecurringEventId != null) {
        final detail = await ref
            .read(calendarRepositoryProvider)
            .loadEventDetail(item.id);
        if (!context.mounted || detail == null) {
          return false;
        }
        scope = await showAndroidRecurringScope(
          context,
          supportsSingle:
              item.provider != BusyProvider.deviceCalendars ||
              deviceEventAllowsMutation(
                detail.raw,
                delete: true,
                singleOccurrence: true,
              ),
          supportsFollowing:
              item.provider != BusyProvider.deviceCalendars &&
              !item.isDavSchedulingAttendee &&
              eventSupportsThisAndFollowing(detail),
        );
        if (scope == null || !context.mounted) {
          return false;
        }
      }
      var policy = CalendarGuestUpdatePolicy.send;
      if (item is CalendarScheduleItem &&
          (item.mayNotifyParticipants ||
              (item.provider != BusyProvider.caldav &&
                  item.provider != BusyProvider.deviceCalendars &&
                  item.isOrganizer == true &&
                  item.attendees.any(
                    (a) => a['self'] != true && a['organizer'] != true,
                  )))) {
        final result = await showAndroidGuestDeliveryDialog(
          context,
          provider: item.provider,
          deleting: true,
        );
        if (result == null || !context.mounted) {
          return false;
        }
        policy = result;
      } else {
        final attendee =
            item is CalendarScheduleItem && item.isDavSchedulingAttendee;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(
              attendee
                  ? context.l10n.nextcloudDeclineAndRemove
                  : item is TaskScheduleItem
                  ? context.l10n.deleteTask
                  : context.l10n.deleteEvent,
            ),
            content: Text(
              attendee
                  ? context.l10n.nextcloudDeclineRemovalWarning
                  : item is TaskScheduleItem
                  ? '${context.l10n.deleteTaskConfirmation(item.title)}${item.isAssigned ? '\n\n${context.l10n.deleteAssignedTaskWarning}' : ''}'
                  : context.l10n.deleteCalendarConfirmation(item.title),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(context.l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(
                  attendee
                      ? context.l10n.nextcloudDeclineAndRemove
                      : context.l10n.delete,
                ),
              ),
            ],
          ),
        );
        if (confirmed != true || !context.mounted) {
          return false;
        }
      }
      if (item is CalendarScheduleItem) {
        if (item.provider == BusyProvider.deviceCalendars) {
          final service = ref.read(deviceCalendarsProvider);
          final zone = ref.read(localTimeZoneProvider);
          final detail = await ref
              .read(calendarRepositoryProvider)
              .loadEventDetail(item.id);
          if (detail == null) return false;
          await service.write(
            EventEditorDraft.fromEventDetail(detail)
                .copyWith(recurringMutationScope: scope),
            delete: true,
            localZone: zone,
          );
          return true;
        }
        final account = await ref
            .read(calendarRepositoryProvider)
            .deleteLocalEvent(
              item.id,
              recurringScope: scope,
              guestUpdatePolicy: policy,
            );
        ref
            .read(
              pendingCalendarMutationSyncRequesterForAccountProvider(account),
            )
            .request();
      } else if (item is TaskScheduleItem) {
        await ref
            .read(tasksRepositoryForAccountProvider(item.accountId))
            .deleteTask(
              item.sourceId,
              item.id,
              confirmedAssignedSourceDeletion: item.isAssigned,
            );
      }
      return true;
    } on Object catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
      return false;
    }
  }

  Widget _associatedUrl(String url) => ScheduleAssociatedUrlRow(
    url: url,
    linkButton: (label, open) => IconButton(
      tooltip: label,
      icon: const Icon(Icons.link),
      onPressed: open,
    ),
    onOpen: () => unawaited(_openEventWebLink(url)),
  );

  Future<void> _openEventWebLink(String value, {bool meeting = false}) async {
    if (await openScheduleWebLink(value) || !context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          meeting
              ? context.l10n.joinMeetingFailed
              : context.l10n.eventLinkOpenFailed,
        ),
      ),
    );
  }

  Future<void> _exportItem(BuildContext context, ScheduleItem item) async {
    try {
      final raw = await ref
          .read(scheduleExportProvider)
          .prepare(
            item,
            chooseSeries: () async => !context.mounted
                ? null
                : showDialog<bool>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: Text(context.l10n.export),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext, false),
                          child: Text(context.l10n.singleOccurrence),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext, true),
                          child: Text(context.l10n.entireSeries),
                        ),
                      ],
                    ),
                  ),
          );
      if (raw == null || !context.mounted) return;
      final uri = await BusyMaxAndroidPlatform.instance.createDocument(
        suggestedName: item is TaskScheduleItem ? 'task.ics' : 'event.ics',
        mimeType: 'text/calendar',
        bytes: Uint8List.fromList(utf8.encode(raw)),
      );
      if (context.mounted && uri != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l10n.exportedFile(uri))));
      }
    } on Object catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.exportFailed('$error'))),
        );
      }
    }
  }

  Future<void> _editEvent(
    BuildContext context,
    CalendarScheduleItem item,
  ) async {
    await showAndroidEventEditor(context, ref, eventId: item.id);
  }

  Future<void> _respondToInvitation(
    CalendarScheduleItem item,
    CalendarInvitationResponse response,
  ) async {
    if (!item.canRespondToInvitation) {
      return;
    }
    try {
      RecurringEventMutationScope? scope;
      if (item.usesDavScheduling && item.providerRecurringEventId != null) {
        scope = await showModalBottomSheet<RecurringEventMutationScope>(
          context: context,
          showDragHandle: true,
          builder: (sheetContext) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(title: Text(context.l10n.chooseRecurringEventScope)),
                for (final value in RecurringEventMutationScope.values)
                  if (value != RecurringEventMutationScope.thisAndFuture)
                    ListTile(
                      title: Text(androidScopeLabel(context, value)),
                      onTap: () => Navigator.pop(sheetContext, value),
                    ),
              ],
            ),
          ),
        );
        if (scope == null || !context.mounted) {
          return;
        }
      }
      final accountId = await ref
          .read(calendarRepositoryProvider)
          .respondToLocalEvent(item.id, response, recurringScope: scope);
      ref
          .read(
            pendingCalendarMutationSyncRequesterForAccountProvider(accountId),
          )
          .request();
    } on Object catch (error) {
      if (!context.mounted) {
        return;
      }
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
}
