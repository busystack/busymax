import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:intl/intl.dart';

import '../../l10n/l10n.dart';
import '../../schedule/schedule_search_criteria.dart';
import '../../schedule/schedule_filters.dart';
import '../../features/schedule/presentation/schedule_search_labels.dart';
import 'android_date_picker.dart';

class AndroidScheduleSearchFilters extends StatelessWidget {
  const AndroidScheduleSearchFilters({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onClear,
    this.embedded = false,
    required this.searching,
  });
  final ScheduleSearchCriteria value;
  final ValueChanged<ScheduleSearchCriteria> onChanged;
  final VoidCallback onClear;
  final bool embedded, searching;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return ListView(
      key: const ValueKey('schedule-search-filters'),
      padding: const EdgeInsetsDirectional.all(16),
      shrinkWrap: embedded,
      primary: false,
      physics: embedded ? const NeverScrollableScrollPhysics() : null,
      children: [
        if (!embedded) Text(l.searchFiltersAction),
        Text(l.searchType),
        for (final type in ScheduleSearchCriteria.allContentTypes)
          CheckboxListTile(
            title: Text(searchTypeLabel(l, type)),
            contentPadding: EdgeInsets.zero,
            value: value.contentTypes.contains(type),
            onChanged: (selected) =>
                onChanged(value.toggleContentType(type, selected == true)),
          ),
        _select(
          l.searchDate,
          value.date,
          ScheduleSearchDate.values,
          (v) => !searching && v == ScheduleSearchDate.any
              ? l.all
              : searchDateLabel(l, v),
          (v) => onChanged(value.copyWith(date: v)),
        ),
        if (value.date == ScheduleSearchDate.custom) ...[
          _date(
            context,
            l.startDate,
            value.customStart ?? value.referenceDate,
            true,
          ),
          _date(
            context,
            l.endDate,
            value.customEnd ?? value.referenceDate,
            false,
          ),
        ],
        if (value.includesTasks) ...[
          _select(
            l.searchTaskStatus,
            value.taskCompletion,
            ScheduleTaskCompletion.values,
            (v) => searchCompletionLabel(l, v),
            (v) => onChanged(value.copyWith(taskCompletion: v)),
          ),
          _select(
            l.searchTaskDue,
            value.taskDueState,
            ScheduleTaskDueState.values,
            (v) => searchDueLabel(l, v),
            (v) => onChanged(value.copyWith(taskDueState: v)),
          ),
        ],
        if (value.includesEvents)
          _text(
            l.searchPerson,
            value.person,
            (v) => onChanged(value.copyWith(person: v)),
          ),
        if (value.includesEvents || value.includesTasks)
          _text(
            l.location,
            value.location,
            (v) => onChanged(value.copyWith(location: v)),
          ),
        if (value.activeCount(ScheduleSearchCriteria.allContentTypes) > 0)
          TextButton(onPressed: onClear, child: Text(l.searchClearFilters)),
      ],
    );
  }

  Widget _select<T>(
    String label,
    T selected,
    List<T> values,
    String Function(T) name,
    ValueChanged<T> changed,
  ) => Padding(
    padding: const EdgeInsetsDirectional.only(bottom: 12),
    child: DropdownButtonFormField<T>(
      key: ValueKey((label, selected)),
      initialValue: selected,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final v in values)
          DropdownMenuItem(value: v, child: Text(name(v))),
      ],
      onChanged: (v) {
        if (v != null) {
          changed(v);
        }
      },
    ),
  );

  Widget _text(String label, String text, ValueChanged<String> changed) =>
      Padding(
        padding: const EdgeInsetsDirectional.only(bottom: 16),
        child: _SearchFilterText(label: label, value: text, onChanged: changed),
      );

  Widget _date(
    BuildContext context,
    String label,
    DateTime date,
    bool start,
  ) => Padding(
    padding: const EdgeInsetsDirectional.only(bottom: 8),
    child: OutlinedButton(
      onPressed: () async {
        final picked = await showBusyMaxDatePicker(
          context: context,
          initialDate: date,
          firstDate: DateTime(1900),
          lastDate: DateTime(2200),
        );
        if (picked == null) {
          return;
        }
        final from = start ? picked : value.customStart ?? value.referenceDate;
        final to = start ? value.customEnd ?? value.referenceDate : picked;
        onChanged(
          value.copyWith(
            customStart: from.isAfter(to) ? picked : from,
            customEnd: to.isBefore(from) ? picked : to,
          ),
        );
      },
      child: Text(
        '$label: ${DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag()).format(date)}',
      ),
    ),
  );
}

class _SearchFilterText extends StatefulWidget {
  const _SearchFilterText({
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  @override
  State<_SearchFilterText> createState() => _SearchFilterTextState();
}

class _SearchFilterTextState extends State<_SearchFilterText> {
  late final _controller = TextEditingController(text: widget.value);
  @override
  void didUpdateWidget(covariant _SearchFilterText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.text != widget.value) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    decoration: InputDecoration(labelText: widget.label),
    onChanged: widget.onChanged,
  );
}
