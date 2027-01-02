import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:yaru/yaru.dart';

import '../../../app/busymax_design.dart';
import '../../../l10n/l10n.dart';
import '../../../schedule/schedule_filters.dart';
import '../../../schedule/schedule_search_criteria.dart';
import '../../tasks/presentation/desktop_date_time_fields.dart';
import 'schedule_search_labels.dart';

class ScheduleFilterControls extends StatelessWidget {
  const ScheduleFilterControls({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onClear,
    required this.applicableTypes,
    required this.searching,
  });

  final ScheduleSearchCriteria value;
  final ValueChanged<ScheduleSearchCriteria> onChanged;
  final VoidCallback onClear;
  final Set<ScheduleSearchType> applicableTypes;
  final bool searching;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final selectedTypes = applicableTypes.intersection(value.contentTypes);
    final typeSummary = selectedTypes.isEmpty
        ? l10n.noneValue
        : selectedTypes.length == applicableTypes.length
        ? l10n.all
        : selectedTypes.map((type) => searchTypeLabel(l10n, type)).join(' · ');
    final children = <Widget>[
      BusyMaxGroupedList(
        filled: true,
        children: [
          BusyMaxMenuButton<ScheduleSearchType>(
            key: const ValueKey('schedule-content-type-filter'),
            tooltip: l10n.searchType,
            entries: [
              for (final type in applicableTypes)
                BusyMaxMenuEntry(
                  value: type,
                  label: searchTypeLabel(l10n, type),
                  role: BusyMaxMenuEntryRole.toggle,
                  selected: selectedTypes.contains(type),
                ),
            ],
            onSelected: (type) => onChanged(
              value.toggleContentType(type, !selectedTypes.contains(type)),
            ),
            triggerBuilder: (context, trigger) => BusyMaxActionRow(
              title: l10n.searchType,
              subtitle: typeSummary,
              focusNode: trigger.focusNode,
              onTap: trigger.onPressed,
              trailing: trigger.anchor(child: const Icon(YaruIcons.pan_down)),
            ),
          ),
          BusyMaxComboRow<ScheduleSearchDate>(
            title: l10n.searchDate,
            wrapSelectedValue: true,
            values: ScheduleSearchDate.values,
            selected: value.date,
            labelFor: (date) => date == ScheduleSearchDate.any && !searching
                ? l10n.all
                : searchDateLabel(l10n, date),
            onSelected: (date) => onChanged(value.copyWith(date: date)),
          ),
          if (value.date == ScheduleSearchDate.custom) ...[
            _dateRow(
              l10n.startDate,
              value.customStart ?? value.referenceDate,
              start: true,
            ),
            _dateRow(
              l10n.endDate,
              value.customEnd ?? value.referenceDate,
              start: false,
            ),
          ],
          if (value.includesTasks) ...[
            BusyMaxComboRow<ScheduleTaskCompletion>(
              title: l10n.searchTaskStatus,
              values: ScheduleTaskCompletion.values,
              selected: value.taskCompletion,
              labelFor: (completion) => searchCompletionLabel(l10n, completion),
              onSelected: (completion) =>
                  onChanged(value.copyWith(taskCompletion: completion)),
            ),
            BusyMaxComboRow<ScheduleTaskDueState>(
              title: l10n.searchTaskDue,
              values: ScheduleTaskDueState.values,
              selected: value.taskDueState,
              labelFor: (dueState) => searchDueLabel(l10n, dueState),
              onSelected: (dueState) =>
                  onChanged(value.copyWith(taskDueState: dueState)),
            ),
          ],
        ],
      ),
      if (value.includesEvents || value.includesTasks)
        BusyMaxGroupedList(
          filled: true,
          children: [
            if (value.includesEvents)
              _SearchFilterTextRow(
                key: const ValueKey('schedule-search-person'),
                label: l10n.searchPerson,
                value: value.person,
                icon: YaruIcons.user,
                onChanged: (person) =>
                    onChanged(value.copyWith(person: person)),
              ),
            _SearchFilterTextRow(
              key: const ValueKey('schedule-search-location'),
              label: l10n.location,
              value: value.location,
              icon: YaruIcons.location,
              onChanged: (location) =>
                  onChanged(value.copyWith(location: location)),
            ),
          ],
        ),
      if (value.activeCount(applicableTypes) > 0)
        BusyMaxGroupedList(
          filled: true,
          children: [
            BusyMaxActionRow(
              key: const ValueKey('schedule-search-clear-filters'),
              title: l10n.searchClearFilters,
              leading: const Icon(YaruIcons.refresh),
              onTap: onClear,
            ),
          ],
        ),
      const SizedBox(height: BusyMaxSpacing.lg),
    ];

    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: BusyMaxSpacing.sm,
      ),
      child: Column(
        key: const ValueKey('schedule-search-filters'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _dateRow(String label, DateTime date, {required bool start}) {
    return DesktopDateValueRow(
      label: label,
      date: encodeDateOnly(date),
      onChanged: (date) {
        final picked = DateTime.parse(date);
        final from = start ? picked : value.customStart ?? value.referenceDate;
        final to = start ? value.customEnd ?? value.referenceDate : picked;
        onChanged(
          value.copyWith(
            customStart: from.isAfter(to) ? picked : from,
            customEnd: to.isBefore(from) ? picked : to,
          ),
        );
      },
    );
  }
}

class _SearchFilterTextRow extends StatefulWidget {
  const _SearchFilterTextRow({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.onChanged,
  });

  final String label;
  final String value;
  final IconData icon;
  final ValueChanged<String> onChanged;

  @override
  State<_SearchFilterTextRow> createState() => _SearchFilterTextRowState();
}

class _SearchFilterTextRowState extends State<_SearchFilterTextRow> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );

  @override
  void didUpdateWidget(covariant _SearchFilterTextRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.text == widget.value) {
      return;
    }
    _controller.value = TextEditingValue(
      text: widget.value,
      selection: TextSelection.collapsed(offset: widget.value.length),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return YaruListTile.square(
      leading: Icon(widget.icon),
      title: TextField(
        controller: _controller,
        decoration: busyMaxGroupedTextFieldDecoration(
          context,
          labelText: widget.label,
        ),
        onChanged: widget.onChanged,
      ),
    );
  }
}
