import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_bootstrap.dart';
import '../../features/calendar/data/calendar_source.dart';
import '../../features/calendar/domain/event_editor_draft.dart';
import '../../features/calendar/domain/google_status_event.dart';
import '../../features/calendar/presentation/google_status_event_labels.dart';
import '../../l10n/l10n.dart';

List<Widget> androidGoogleStatusRows(
  BuildContext context, {
  required EventEditorDraft draft,
  required bool enabled,
  required void Function(EventEditorDraft Function(EventEditorDraft)) onEdit,
}) {
  final l10n = context.l10n;
  final type = draft.eventType ?? 'default';
  final types = <String>['default', ...googleStatusEventTypes];
  final rows = <Widget>[
    DropdownButtonFormField<String>(
      key: const Key('android-google-event-type'),
      isExpanded: true,
      initialValue: types.contains(type) ? type : 'default',
      decoration: InputDecoration(labelText: l10n.googleEventType),
      items: [
        for (final value in types)
          DropdownMenuItem(
            value: value,
            child: Text(googleEventTypeLabel(l10n, value)),
          ),
      ],
      onChanged: !enabled || draft.eventId != null
          ? null
          : (value) {
              if (value == null) {
                return;
              }
              final start = draft.start;
              onEdit(
                (current) => current.copyWith(
                  eventType: value,
                  googleStatusProperties: defaultGoogleStatusProperties(value),
                  showAs: value == 'workingLocation' ? 'transparent' : 'opaque',
                  visibilityOrSensitivity: value == 'workingLocation'
                      ? 'public'
                      : 'default',
                  allDay: value == 'workingLocation' ? draft.allDay : false,
                  end:
                      value == 'workingLocation' &&
                          draft.allDay &&
                          start != null
                      ? DateTime(start.year, start.month, start.day + 1)
                      : draft.end,
                ),
              );
            },
    ),
  ];
  if (!googleStatusEventTypes.contains(type)) {
    return rows;
  }
  final properties = draft.googleStatusProperties;
  if (type == 'focusTime' || type == 'outOfOffice') {
    const modes = [
      'declineNone',
      'declineOnlyNewConflictingInvitations',
      'declineAllConflictingInvitations',
    ];
    final mode = properties['autoDeclineMode']?.toString() ?? modes.first;
    rows.add(
      DropdownButtonFormField<String>(
        isExpanded: true,
        key: const Key('android-google-auto-decline'),
        initialValue: modes.contains(mode) ? mode : modes.first,
        decoration: InputDecoration(labelText: l10n.googleDeclineInvitations),
        items: [
          for (final value in modes)
            DropdownMenuItem(
              value: value,
              child: Text(googleAutoDeclineLabel(l10n, value)),
            ),
        ],
        onChanged: !enabled
            ? null
            : (value) {
                if (value == null) {
                  return;
                }
                onEdit(
                  (current) => current.copyWith(
                    googleStatusProperties: {
                      ...properties,
                      'autoDeclineMode': value,
                    },
                  ),
                );
              },
      ),
    );
    if (type == 'focusTime') {
      rows.add(
        DropdownButtonFormField<String>(
          isExpanded: true,
          key: const Key('android-google-chat-status'),
          initialValue: properties['chatStatus'] == 'doNotDisturb'
              ? 'doNotDisturb'
              : 'available',
          decoration: InputDecoration(labelText: l10n.googleChatStatus),
          items: [
            DropdownMenuItem(
              value: 'available',
              child: Text(l10n.googleChatAvailable),
            ),
            DropdownMenuItem(
              value: 'doNotDisturb',
              child: Text(l10n.googleChatDoNotDisturb),
            ),
          ],
          onChanged: !enabled
              ? null
              : (value) {
                  if (value == null) {
                    return;
                  }
                  onEdit(
                    (current) => current.copyWith(
                      googleStatusProperties: {
                        ...properties,
                        'chatStatus': value,
                      },
                    ),
                  );
                },
        ),
      );
    }
    rows.add(
      TextFormField(
        key: ValueKey('android-google-decline-message-$type'),
        initialValue: properties['declineMessage']?.toString() ?? '',
        enabled: enabled,
        decoration: InputDecoration(labelText: l10n.googleDeclineMessage),
        onChanged: (value) => onEdit(
          (current) => current.copyWith(
            googleStatusProperties: {...properties, 'declineMessage': value},
          ),
        ),
      ),
    );
    return rows;
  }
  const locations = ['homeOffice', 'officeLocation', 'customLocation'];
  final locationType = properties['type']?.toString() ?? locations.first;
  rows.add(
    DropdownButtonFormField<String>(
      isExpanded: true,
      key: const Key('android-google-working-location'),
      initialValue: locations.contains(locationType)
          ? locationType
          : locations.first,
      decoration: InputDecoration(labelText: l10n.googleWorkingLocation),
      items: [
        for (final value in locations)
          DropdownMenuItem(
            value: value,
            child: Text(googleWorkingLocationLabel(l10n, value)),
          ),
      ],
      onChanged: !enabled
          ? null
          : (value) {
              if (value == null) {
                return;
              }
              final next = {...properties}
                ..remove('homeOffice')
                ..remove('officeLocation')
                ..remove('customLocation');
              next['type'] = value;
              next[value] = value == 'homeOffice'
                  ? <String, Object?>{}
                  : (properties[value] is Map
                        ? Map<String, Object?>.from(properties[value] as Map)
                        : <String, Object?>{});
              onEdit(
                (current) => current.copyWith(googleStatusProperties: next),
              );
            },
    ),
  );
  if (locationType != 'homeOffice') {
    final detail = properties[locationType] is Map
        ? Map<String, Object?>.from(properties[locationType] as Map)
        : <String, Object?>{};
    rows.add(
      TextFormField(
        key: ValueKey('android-google-location-label-$locationType'),
        initialValue: detail['label']?.toString() ?? '',
        enabled: enabled,
        decoration: InputDecoration(labelText: l10n.googleWorkLocationLabel),
        onChanged: (value) => onEdit(
          (current) => current.copyWith(
            googleStatusProperties: {
              ...properties,
              locationType: {...detail, 'label': value},
            },
          ),
        ),
      ),
    );
  }
  return rows;
}

class AndroidGoogleEventLabelField extends ConsumerWidget {
  const AndroidGoogleEventLabelField({
    super.key,
    required this.source,
    required this.current,
    required this.enabled,
    required this.onChanged,
  });
  final CalendarSourceEntity source;
  final String? current;
  final bool enabled;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = this.current;
    final labels = ref.watch(
      googleEventLabelsForCalendarProvider((
        accountId: source.accountId,
        calendarId: source.providerCalendarId,
      )),
    );
    return labels.when(
      loading: () => ListTile(
        title: Text(context.l10n.eventLabel),
        subtitle: Text(current ?? context.l10n.noneValue),
      ),
      error: (_, _) => ListTile(
        title: Text(context.l10n.eventLabel),
        subtitle: Text(current ?? context.l10n.noneValue),
        trailing: TextButton(
          onPressed: () => ref.invalidate(
            googleEventLabelsForCalendarProvider((
              accountId: source.accountId,
              calendarId: source.providerCalendarId,
            )),
          ),
          child: Text(context.l10n.retry),
        ),
      ),
      data: (available) {
        final byId = {for (final label in available) label.id: label};
        final ids = <String>[
          '',
          ...byId.keys,
          if (current != null && !byId.containsKey(current)) current,
        ];
        return DropdownButtonFormField<String>(
          key: ValueKey('android-event-label-${source.id}'),
          isExpanded: true,
          initialValue: current ?? '',
          decoration: InputDecoration(labelText: context.l10n.eventLabel),
          items: [
            for (final id in ids)
              DropdownMenuItem(
                key: ValueKey('android-event-label-option-$id'),
                value: id,
                child: Text.rich(
                  TextSpan(
                    children: [
                      if (byId[id] case final label?)
                        TextSpan(
                          text: '● ',
                          style: TextStyle(
                            color: Color(
                              0xff000000 |
                                  int.parse(
                                    label.backgroundColor.substring(1),
                                    radix: 16,
                                  ),
                            ),
                          ),
                        ),
                      TextSpan(
                        text: id.isEmpty
                            ? context.l10n.noneValue
                            : byId[id]?.name ??
                                  context.l10n.unknownEventLabel(id),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: enabled ? onChanged : null,
        );
      },
    );
  }
}
