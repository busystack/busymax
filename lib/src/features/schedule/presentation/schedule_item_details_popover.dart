import '../../../journal/presentation/linux_journal_controls.dart';

import 'package:busymax/src/l10n/time_format_scope.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:yaru/yaru.dart';

import '../../../app/busymax_design.dart';
import '../../../dav/ical/ical_attachments.dart';
import '../../../journal/presentation/journal_item_details.dart';
import '../../../l10n/l10n.dart';
import '../../../schedule/schedule_item.dart';
import '../../../providers/busy_provider.dart';
import '../../../ui/common/schedule/schedule_item_style.dart';
import '../../maps/application/external_location_launcher.dart';
import '../../people/presentation/dav_item_people_details.dart';
import '../../attachments/presentation/dav_attachments_section.dart';
import '../application/saved_schedule_location.dart';
import 'schedule_anchored_popover.dart';
import 'schedule_event_block.dart';
import 'schedule_event_details_format.dart';
import 'dav_attachments_section.dart';
import '../../calendar/presentation/google_status_event_labels.dart';

enum ScheduleItemDetailsAction {
  export,
  edit,
  delete,
  joinMeeting,
  attachments,
  acceptInvitation,
  tentativeInvitation,
  declineInvitation,
  openLocation,
  journalReview,
  journalOccurrence,
  journalFuture,
}

Future<ScheduleItemDetailsAction?> showScheduleItemDetailsPopover({
  required BuildContext context,
  required BuildContext anchorContext,
  required ScheduleItem item,
  ExternalLocationDestination? locationDestination,
  Future<ExternalLocationDestination?>? locationDestinationFuture,
  JournalItemDetails? journal,
  Future<String?> Function(IcalAttachment)? saveJournalAttachment,
  Offset? anchorPoint,
}) {
  final supportsLocationOpening = scheduleItemSupportsLocationOpening(item);
  return showScheduleAnchoredPopover<ScheduleItemDetailsAction>(
    context: context,
    anchorContext: anchorContext,
    anchorPoint: anchorPoint,
    semanticLabel: item.title,
    builder: (context, arrowSide, arrowAlignment) {
      return _ScheduleItemDetailsPopoverCard(
        item: item,
        journal: journal,
        saveJournalAttachment: saveJournalAttachment,
        locationDestination: supportsLocationOpening
            ? locationDestination ??
                  projectedScheduleItemLocationDestination(item)
            : null,
        locationDestinationFuture: supportsLocationOpening
            ? locationDestinationFuture
            : null,
        arrowSide: arrowSide,
        arrowAlignment: arrowAlignment,
      );
    },
  );
}

class _ScheduleItemDetailsPopoverCard extends StatelessWidget {
  const _ScheduleItemDetailsPopoverCard({
    required this.item,
    required this.locationDestination,
    required this.locationDestinationFuture,
    required this.arrowSide,
    required this.arrowAlignment,
    required this.journal,
    required this.saveJournalAttachment,
  });

  final ScheduleItem item;
  final ExternalLocationDestination? locationDestination;
  final Future<ExternalLocationDestination?>? locationDestinationFuture;
  final BusyMaxPopoverArrowSide arrowSide;
  final double arrowAlignment;
  final JournalItemDetails? journal;
  final Future<String?> Function(IcalAttachment)? saveJournalAttachment;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: BusyMaxContentPopoverSurface(
        arrowSide: arrowSide,
        arrowAlignment: arrowAlignment,
        child: SelectionArea(
          child: LayoutBuilder(
            builder: (context, constraints) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    BusyMaxSpacing.md,
                    BusyMaxSpacing.md,
                    BusyMaxSpacing.md,
                    0,
                  ),
                  child: _ScheduleDetailsHeader(
                    item: item,
                    journal: journal,
                    maximumTitleHeight: constraints.maxHeight / 2,
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    key: const ValueKey('schedule-item-details-scroll'),
                    padding: const EdgeInsets.fromLTRB(
                      BusyMaxSpacing.md,
                      0,
                      BusyMaxSpacing.md,
                      BusyMaxSpacing.md,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (item case final CalendarScheduleItem event
                            when event.joinMeetingUrl != null) ...[
                          const SizedBox(height: BusyMaxSpacing.md),
                          SizedBox(
                            width: double.infinity,
                            child: BusyMaxPushButton.suggested(
                              onPressed: () => Navigator.of(context)
                                  .pop(ScheduleItemDetailsAction.joinMeeting),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(YaruIcons.video),
                                  const SizedBox(width: BusyMaxSpacing.xs),
                                  Flexible(
                                    child: Text(context.l10n.joinMeeting),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (item case final CalendarScheduleItem event
                            when event.provider == BusyProvider.microsoft &&
                                event.providerEventId != null) ...[
                          const SizedBox(height: BusyMaxSpacing.xs),
                          BusyMaxPushButton.standard(
                            onPressed: () =>
                                Navigator.of(context)
                                    .pop(ScheduleItemDetailsAction.attachments),
                            child: Text(context.l10n.attachments),
                          ),
                        ],
                        if (item case final CalendarScheduleItem event
                            when event.canRespondToInvitation) ...[
                          const SizedBox(height: BusyMaxSpacing.md),
                          _InvitationResponseActions(item: event),
                        ],
                        const SizedBox(height: BusyMaxSpacing.sm),
                        _ScheduleItemDetails(
                          item: item,
                          journal: journal,
                          saveJournalAttachment: saveJournalAttachment,
                          locationDestination: locationDestination,
                          locationDestinationFuture: locationDestinationFuture,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ScheduleDetailsHeader extends StatelessWidget {
  const _ScheduleDetailsHeader({
    required this.item,
    required this.journal,
    required this.maximumTitleHeight,
  });

  final ScheduleItem item;
  final JournalItemDetails? journal;
  final double maximumTitleHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = journal?.title ?? item.title;
    final title = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: BusyMaxSpacing.sm,
      children: [
        Container(
          width: BusyMaxSizes.iconSm,
          height: BusyMaxSizes.iconSm,
          margin: const EdgeInsets.only(top: BusyMaxSpacing.xs),
          decoration: BoxDecoration(
            color: ScheduleItemStyle.colorForItem(item, theme.brightness),
            shape: BoxShape.circle,
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: BusyMaxSpacing.xxs,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maximumTitleHeight),
                child: SingleChildScrollView(
                  primary: false,
                  child: Text(
                    item is JournalScheduleItem && summary.trim().isEmpty
                        ? context.l10n.untitledJournal
                        : summary,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ),
              Text(
                _kindLabel(context, item),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final actions = _PopoverActions(item: item, journal: journal);
    return LayoutBuilder(
      builder: (context, constraints) {
        final titleWidth = MediaQuery.textScalerOf(context).scale(120);
        if (constraints.maxWidth <
            titleWidth + actions.preferredWidth + BusyMaxSpacing.sm) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: BusyMaxSpacing.xs,
            children: [
              Align(alignment: AlignmentDirectional.topEnd, child: actions),
              title,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: BusyMaxSpacing.sm,
          children: [
            Expanded(child: title),
            actions,
          ],
        );
      },
    );
  }
}

class _InvitationResponseActions extends StatelessWidget {
  const _InvitationResponseActions({required this.item});

  final CalendarScheduleItem item;

  @override
  Widget build(BuildContext context) {
    final selected = _selectedResponse(item.currentUserResponse);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.respond,
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: BusyMaxSpacing.xs),
        Wrap(
          spacing: BusyMaxSpacing.xs,
          runSpacing: BusyMaxSpacing.xs,
          children: [
            _responseButton(
              context,
              selected: selected == ScheduleItemDetailsAction.acceptInvitation,
              action: ScheduleItemDetailsAction.acceptInvitation,
              label: context.l10n.acceptInvitation,
            ),
            _responseButton(
              context,
              selected:
                  selected == ScheduleItemDetailsAction.tentativeInvitation,
              action: ScheduleItemDetailsAction.tentativeInvitation,
              label: context.l10n.tentativeInvitation,
            ),
            _responseButton(
              context,
              selected: selected == ScheduleItemDetailsAction.declineInvitation,
              action: ScheduleItemDetailsAction.declineInvitation,
              label: context.l10n.declineInvitation,
            ),
          ],
        ),
      ],
    );
  }

  Widget _responseButton(
    BuildContext context, {
    required bool selected,
    required ScheduleItemDetailsAction action,
    required String label,
  }) {
    void onPressed() => Navigator.of(context).pop(action);
    return selected
        ? BusyMaxPushButton.suggested(onPressed: onPressed, child: Text(label))
        : BusyMaxPushButton.standard(onPressed: onPressed, child: Text(label));
  }
}

ScheduleItemDetailsAction? _selectedResponse(String? response) {
  return switch (response?.toLowerCase()) {
    'accepted' => ScheduleItemDetailsAction.acceptInvitation,
    'tentative' ||
    'tentativelyaccepted' => ScheduleItemDetailsAction.tentativeInvitation,
    'declined' => ScheduleItemDetailsAction.declineInvitation,
    _ => null,
  };
}

class _PopoverActions extends StatelessWidget {
  const _PopoverActions({required this.item, required this.journal});

  final ScheduleItem item;
  final JournalItemDetails? journal;

  bool get canEdit => journal?.canEdit ?? item.capabilities.canEdit;
  bool get canDelete => journal?.canDelete ?? item.capabilities.canDelete;
  double get preferredWidth {
    final count = 2 + (canEdit ? 1 : 0) + (canDelete ? 1 : 0);
    return count * BusyMaxSizes.popoverActionButton +
        (count - 1) * BusyMaxSpacing.xs;
  }

  @override
  Widget build(BuildContext context) {
    final actions = <Widget>[
      BusyMaxPopoverIconButton(
        icon: YaruIcons.share,
        tooltip: context.l10n.export,
        onPressed: journal?.canExport == false
            ? null
            : () => Navigator.of(context).pop(ScheduleItemDetailsAction.export),
      ),
      if (canEdit)
        BusyMaxPopoverIconButton(
          icon: YaruIcons.pen,
          tooltip: _editLabel(context, item),
          onPressed: () =>
              Navigator.of(context).pop(ScheduleItemDetailsAction.edit),
        ),
      if (canDelete)
        BusyMaxPopoverIconButton(
          icon: YaruIcons.trash,
          tooltip: switch (item) {
            CalendarScheduleItem(isDavSchedulingAttendee: true) =>
              context.l10n.nextcloudDeclineAndRemove,
            CalendarScheduleItem(
              isDavScheduledMeeting: true,
              isOrganizer: true,
            ) =>
              context.l10n.nextcloudCancelMeeting,
            _ => context.l10n.delete,
          },
          onPressed: () =>
              Navigator.of(context).pop(ScheduleItemDetailsAction.delete),
        ),
      BusyMaxPopoverIconButton(
        icon: YaruIcons.window_close,
        tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
        onPressed: () => Navigator.of(context).pop(),
      ),
    ];
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: BusyMaxSpacing.xs,
      runSpacing: BusyMaxSpacing.xs,
      children: actions,
    );
  }
}

class _ScheduleItemDetails extends StatelessWidget {
  const _ScheduleItemDetails({
    required this.item,
    required this.locationDestination,
    required this.locationDestinationFuture,
    required this.journal,
    required this.saveJournalAttachment,
  });

  final ScheduleItem item;
  final ExternalLocationDestination? locationDestination;
  final Future<ExternalLocationDestination?>? locationDestinationFuture;
  final JournalItemDetails? journal;
  final Future<String?> Function(IcalAttachment)? saveJournalAttachment;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ExternalLocationDestination?>(
      future: locationDestinationFuture,
      initialData: locationDestination,
      builder: (context, snapshot) => _details(
        context,
        snapshot.connectionState == ConnectionState.done
            ? snapshot.data
            : locationDestination,
      ),
    );
  }

  Widget _details(
    BuildContext context,
    ExternalLocationDestination? destination,
  ) {
    final attachments = journal?.attachments;
    final details = <Widget>[
      _ScheduleDetailRow(
        icon: YaruIcons.clock,
        text: item is CalendarScheduleItem
            ? scheduleEventIntervalLabel(context, item as CalendarScheduleItem)
            : _dateTimeLabel(context, item),
      ),
      _ScheduleDetailRow(
        icon: switch (item) {
          JournalScheduleItem() => YaruIcons.book,
          TaskScheduleItem() => YaruIcons.task_list,
          _ => YaruIcons.calendar,
        },
        text:
            journal?.sourceName ??
            ScheduleItemStyle.sourceLabelForScheduleItem(item),
      ),
      if (item.provider == BusyProvider.webCal)
        _ScheduleDetailRow(
          icon: YaruIcons.lock,
          text: context.l10n.readOnlySharedCollection,
        )
      else if (_accountLabel(item) case final account? when account.isNotEmpty)
        _ScheduleDetailRow(icon: YaruIcons.user, text: account),
      DavSchedulePeopleDetails(
        item: item,
        layout: const LinuxJournalControls(),
        controls: const LinuxJournalControls(),
        journal: journal?.people,
      ),
      if (item is CalendarScheduleItem)
        ..._eventDetails(context, item as CalendarScheduleItem, destination),
      if (item is TaskScheduleItem)
        ..._taskDetails(context, item as TaskScheduleItem, destination),
      if (item case final JournalScheduleItem item)
        if (journal case final details?) ...[
          if (details.url case final url?) _associatedUrl(context, url),
          if (details.status(context) case final status?)
            _ScheduleDetailRow(icon: YaruIcons.information, text: status),
          for (final description in details.descriptions)
            _ScheduleDetailRow(icon: YaruIcons.text_editor, text: description),
          for (final message in details.messages(context))
            _ScheduleDetailRow(icon: YaruIcons.information, text: message),
          if (attachments == null)
            _ScheduleDetailRow(
              icon: YaruIcons.document,
              text: context.l10n.attachmentsNotLoaded,
            )
          else if (attachments.isNotEmpty)
            CalDavAttachmentsSection.draft(
              layout: const LinuxJournalControls(),
              attachments: attachments,
              saveInline: saveJournalAttachment,
              buttonBuilder: (text, onPressed) => BusyMaxPushButton.standard(
                onPressed: onPressed,
                child: Text(text),
              ),
            ),
          if (details.canReview || (details.canEdit && item.occurrence != null))
            Wrap(
              spacing: BusyMaxSpacing.xs,
              runSpacing: BusyMaxSpacing.xs,
              children: [
                if (details.canReview)
                  _journalDetailsButton(
                    context,
                    context.l10n.journalDetails,
                    ScheduleItemDetailsAction.journalReview,
                  ),
                if (details.canEdit && item.occurrence != null) ...[
                  _journalDetailsButton(
                    context,
                    context.l10n.journalEditOccurrence,
                    ScheduleItemDetailsAction.journalOccurrence,
                  ),
                  _journalDetailsButton(
                    context,
                    context.l10n.journalEditFuture,
                    ScheduleItemDetailsAction.journalFuture,
                  ),
                ],
              ],
            ),
        ],
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: BusyMaxSpacing.xs,
      children: details,
    );
  }
}

Widget _journalDetailsButton(
  BuildContext context,
  String label,
  ScheduleItemDetailsAction action,
) => BusyMaxPushButton.standard(
  onPressed: () => Navigator.of(context).pop(action),
  child: Text(label),
);

class _ScheduleDetailRow extends StatelessWidget {
  const _ScheduleDetailRow({required this.icon, required String this.text})
    : description = null;

  const _ScheduleDetailRow.rich({
    required this.icon,
    required TextSpan this.description,
  }) : text = null;

  final IconData icon;
  final String? text;
  final TextSpan? description;

  @override
  Widget build(BuildContext context) {
    final span = description;
    if ((span?.toPlainText() ?? text!).trim().isEmpty) {
      return const SizedBox.shrink();
    }
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: color);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: BusyMaxSizes.iconSm, color: color),
        const SizedBox(width: BusyMaxSpacing.sm),
        Expanded(
          child: span == null
              ? Text(text!, style: style)
              : Text.rich(span, style: style),
        ),
      ],
    );
  }
}

class _ScheduleLocationDetailRow extends StatelessWidget {
  const _ScheduleLocationDetailRow({
    required this.item,
    required this.destination,
  });

  final ScheduleItem item;
  final ExternalLocationDestination destination;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final text = savedScheduleLocationDisplayText(item, destination);
    final action = BusyMaxPushButton.standard(
      key: const ValueKey('saved-location-open'),
      onPressed: () =>
          Navigator.of(context).pop(ScheduleItemDetailsAction.openLocation),
      child: Text(
        destination.kind == ExternalLocationDestinationKind.link
            ? context.l10n.openLink
            : context.l10n.mapsShow,
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          YaruIcons.location,
          size: BusyMaxSizes.iconSm,
          color: colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: BusyMaxSpacing.sm),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final locationText = Text(
                text,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: colorScheme.onSurfaceVariant),
              );
              if (constraints.maxWidth <
                  MediaQuery.textScalerOf(context).scale(320)) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    locationText,
                    const SizedBox(height: BusyMaxSpacing.xs),
                    action,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: locationText),
                  const SizedBox(width: BusyMaxSpacing.sm),
                  action,
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

List<Widget> _eventDetails(
  BuildContext context,
  CalendarScheduleItem item,
  ExternalLocationDestination? locationDestination,
) {
  final organizer = _organizerName(item.organizer);
  final attendeeResponses = [
    for (final attendee in item.attendees)
      if (attendee['organizer'] != true && attendee['self'] != true)
        _attendeeResponseLabel(context, attendee),
  ];
  return [
    for (final line in googleStatusDetailLines(
      context.l10n,
      item.eventType,
      item.googleStatusProperties,
    ))
      _ScheduleDetailRow(icon: YaruIcons.document, text: line),
    if (locationDestination != null)
      _ScheduleLocationDetailRow(item: item, destination: locationDestination)
    else if (scheduleItemLocationText(item).trim().isNotEmpty)
      _ScheduleDetailRow(
        icon: YaruIcons.location,
        text: scheduleItemLocationText(item),
      ),
    if (!item.hasDavResource && organizer != null)
      _ScheduleDetailRow(
        icon: YaruIcons.user,
        text: '${context.l10n.organizer}: $organizer',
      ),
    if (item.currentUserResponse case final response?)
      _ScheduleDetailRow(
        icon: YaruIcons.user,
        text:
            '${context.l10n.yourResponse}: '
            '${_responseStatusLabel(context, response)}',
      ),
    if (item.canSendReply)
      _ScheduleDetailRow(
        icon: YaruIcons.information,
        text: context.l10n.nextcloudAttendeeRestrictions,
      ),
    if (!item.hasDavResource)
      for (final attendee in item.attendees)
        if (attendee['scheduleStatus'] != null)
          _ScheduleDetailRow(
            icon: YaruIcons.mail_ok,
            text:
                '${context.l10n.nextcloudSchedulingStatus}: ${attendee['email'] ?? ''} · ${attendee['scheduleStatus']}',
          ),
    if (!item.hasDavResource && attendeeResponses.isNotEmpty)
      _ScheduleDetailRow(
        icon: YaruIcons.users,
        text:
            '${context.l10n.guestResponses}:\n'
            '${attendeeResponses.join('\n')}',
      ),
    if (item.reminderMinutesBeforeStart.isNotEmpty)
      _ScheduleDetailRow(
        icon: YaruIcons.notification,
        text:
            '${context.l10n.reminder}: '
            '${item.reminderMinutesBeforeStart.map((minutes) => _reminderBeforeLabel(context, minutes)).join(', ')}',
      ),
    if (item.categories.isNotEmpty)
      _ScheduleDetailRow(
        icon: YaruIcons.tag,
        text: '${context.l10n.categories}: ${item.categories.join(', ')}',
      ),
    if (scheduleEventDetailsDescription(item) case final description?)
      _ScheduleDetailRow.rich(
        icon: YaruIcons.text_editor,
        description: description,
      ),
    for (final uri in calendarEventDescriptionLinks(item))
      _ScheduleWebLinkButton(label: uri.toString(), url: uri.toString()),
    if (item.eventLinkUrl case final link?)
      if (item.provider.isDav)
        _associatedUrl(context, link)
      else
        _ScheduleWebLinkButton(label: context.l10n.eventLink, url: link),
    if (item.attachmentsMayExist || item.attachmentLinks.isNotEmpty)
      _ScheduleDetailRow(
        icon: Icons.attach_file,
        text: context.l10n.attachments,
      ),
    for (final attachment in item.attachmentLinks)
      _ScheduleWebLinkButton(label: attachment.name, url: attachment.url),
    if (item.provider.isDav && item.attachmentsLoaded)
      DavAttachmentsSection.event(
        eventId: item.id,
        showHeading: !item.attachmentsMayExist && item.attachmentLinks.isEmpty,
      ),
    if (item.attachmentsMayExist && !item.attachmentsLoaded)
      _ScheduleDetailRow(
        icon: YaruIcons.information,
        text: context.l10n.attachmentsNotLoaded,
      ),
  ];
}

Widget _associatedUrl(BuildContext context, String url) =>
    ScheduleAssociatedUrlRow(
      url: url,
      linkButton: (label, open) => YaruIconButton(
        tooltip: label,
        icon: const Icon(YaruIcons.external_link),
        onPressed: open,
      ),
      onOpen: () async {
        if (await openScheduleWebLink(url) || !context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.eventLinkOpenFailed)),
        );
      },
    );

class _ScheduleWebLinkButton extends StatelessWidget {
  const _ScheduleWebLinkButton({required this.label, required this.url});

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: BusyMaxPushButton.standard(
      onPressed: () async {
        if (await openScheduleWebLink(url) || !context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.eventLinkOpenFailed)),
        );
      },
      child: Text(label),
    ),
  );
}

String? _organizerName(Map<String, Object?>? organizer) {
  if (organizer == null) return null;
  final emailAddress = organizer['emailAddress'];
  final nested = emailAddress is Map ? emailAddress : const {};
  for (final value in [
    organizer['displayName'],
    nested['name'],
    organizer['email'],
    nested['address'],
  ]) {
    final text = value?.toString().trim();
    if (text != null && text.isNotEmpty) return text;
  }
  return null;
}

String _attendeeResponseLabel(
  BuildContext context,
  Map<String, Object?> attendee,
) {
  final emailAddress = attendee['emailAddress'];
  final nested = emailAddress is Map ? emailAddress : const {};
  final name =
      [
            attendee['displayName'],
            nested['name'],
            attendee['email'],
            nested['address'],
          ]
          .map((value) => value?.toString().trim())
          .whereType<String>()
          .firstWhere((value) => value.isNotEmpty, orElse: () => '—');
  final statusObject = attendee['status'];
  final status =
      attendee['responseStatus']?.toString() ??
      (statusObject is Map ? statusObject['response']?.toString() : null);
  final optional =
      attendee['optional'] == true ||
      attendee['type']?.toString().toLowerCase() == 'optional';
  return '$name — ${_responseStatusLabel(context, status)}'
      '${optional ? ' · ${context.l10n.attendeeOptional}' : ''}';
}

String _responseStatusLabel(BuildContext context, String? response) {
  return switch (response?.toLowerCase()) {
    'accepted' => context.l10n.responseAccepted,
    'tentative' || 'tentativelyaccepted' => context.l10n.responseTentative,
    'declined' => context.l10n.responseDeclined,
    'needsaction' => context.l10n.responseNeedsAction,
    'organizer' => context.l10n.responseOrganizer,
    'none' || 'notresponded' || null => context.l10n.responseNotResponded,
    final value => value,
  };
}

List<Widget> _taskDetails(
  BuildContext context,
  TaskScheduleItem item,
  ExternalLocationDestination? locationDestination,
) {
  final notes = item.notes;
  return [
    _ScheduleDetailRow(
      icon: item.completed ? YaruIcons.checkmark : Icons.radio_button_unchecked,
      text: item.cancelled
          ? context.l10n.taskStatusCancelled
          : item.completed
          ? context.l10n.completed
          : context.l10n.openStatus,
    ),
    if (item.reminder != null)
      _ScheduleDetailRow(
        icon: YaruIcons.notification,
        text:
            '${context.l10n.reminder}: '
            '${formatClockDateTime(context, item.reminder!, DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag()).format(item.reminder!))}',
      ),
    if (item.categories.isNotEmpty)
      _ScheduleDetailRow(
        icon: YaruIcons.tag,
        text: '${context.l10n.categories}: ${item.categories.join(', ')}',
      ),
    if (locationDestination != null)
      _ScheduleLocationDetailRow(item: item, destination: locationDestination)
    else if (scheduleItemLocationText(item).trim().isNotEmpty)
      _ScheduleDetailRow(
        icon: YaruIcons.location,
        text: scheduleItemLocationText(item),
      ),
    if (notes != null && notes.trim().isNotEmpty)
      _ScheduleDetailRow(icon: YaruIcons.text_editor, text: notes),
    if (item.taskUrl case final url?) _associatedUrl(context, url),
    if (item.hasDavResource)
      DavAttachmentsSection.task(
        target: (
          accountId: item.accountId,
          taskListId: item.sourceId,
          taskId: item.id,
        ),
      ),
    for (final link in item.availableSourceLinks)
      _ScheduleWebLinkButton(
        label: link.label?.isNotEmpty == true
            ? link.label!
            : context.l10n.openInProvider,
        url: link.url,
      ),
  ];
}

String _reminderBeforeLabel(BuildContext context, int minutes) {
  return switch (minutes) {
    0 => context.l10n.reminderAtStart,
    < 60 => context.l10n.reminderMinutesBefore(minutes),
    < 1440 when minutes % 60 == 0 => context.l10n.reminderHoursBefore(
      minutes ~/ 60,
    ),
    >= 1440 when minutes % 1440 == 0 => context.l10n.reminderDaysBefore(
      minutes ~/ 1440,
    ),
    _ => context.l10n.reminderMinutesBefore(minutes),
  };
}

String _kindLabel(BuildContext context, ScheduleItem item) => switch (item) {
  CalendarScheduleItem() => context.l10n.createEventAtTime,
  TaskScheduleItem() => context.l10n.createTaskAtDate,
  JournalScheduleItem() => context.l10n.journalEntry,
};

String _editLabel(BuildContext context, ScheduleItem item) => switch (item) {
  CalendarScheduleItem() => context.l10n.editEvent,
  TaskScheduleItem() => context.l10n.editTask,
  JournalScheduleItem() => context.l10n.editJournalEntry,
};

String _dateTimeLabel(BuildContext context, ScheduleItem item) {
  if (item is JournalScheduleItem) return journalItemDateLabel(context, item);
  if (item.start == null) {
    return context.l10n.noDate;
  }
  final locale = Localizations.localeOf(context).toLanguageTag();
  final dateFormat = DateFormat.yMMMd(locale);
  final day = dateFormat.format(item.start!);
  if (item.allDay) {
    return '$day · ${context.l10n.allDay}';
  }
  return '$day · ${scheduleTimeRange(context, item)}';
}

String? _accountLabel(ScheduleItem item) {
  final name = item.accountDisplayName?.trim();
  final email = item.accountEmail?.trim();
  if (name != null && name.isNotEmpty && email != null && email.isNotEmpty) {
    if (name.toLowerCase() == email.toLowerCase()) {
      return email;
    }
    return '$name · $email';
  }
  if (name != null && name.isNotEmpty) {
    return name;
  }
  if (email != null && email.isNotEmpty) {
    return email;
  }
  return item is JournalScheduleItem ? item.provider.displayName : null;
}
