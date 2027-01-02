import 'package:fluent_ui/fluent_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../features/schedule/presentation/schedule_search_labels.dart';
import '../../schedule/schedule_search_criteria.dart';
import '../../schedule/schedule_filters.dart';

class WindowsScheduleSearchPane extends StatelessWidget {
  const WindowsScheduleSearchPane({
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
    final l = AppLocalizations.of(context);
    return ListView(
      key: const ValueKey('windows-search-filters'),
      padding: const EdgeInsetsDirectional.all(16),
      shrinkWrap: embedded,
      primary: false,
      physics: embedded ? const NeverScrollableScrollPhysics() : null,
      children: [
        if (!embedded) Text(l.searchFiltersAction),
        Text(l.searchType),
        for (final type in ScheduleSearchCriteria.allContentTypes)
          Checkbox(
            checked: value.contentTypes.contains(type),
            content: Text(searchTypeLabel(l, type)),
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
          _date(l.startDate, value.customStart ?? value.referenceDate, true),
          _date(l.endDate, value.customEnd ?? value.referenceDate, false),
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
          Button(onPressed: onClear, child: Text(l.searchClearFilters)),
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
    child: InfoLabel(
      label: label,
      child: ComboBox<T>(
        isExpanded: true,
        value: selected,
        items: [
          for (final v in values) ComboBoxItem(value: v, child: Text(name(v))),
        ],
        onChanged: (v) {
          if (v != null) changed(v);
        },
      ),
    ),
  );
  Widget _text(String label, String text, ValueChanged<String> changed) =>
      Padding(
        padding: const EdgeInsetsDirectional.only(bottom: 16),
        child: _FilterText(label: label, value: text, onChanged: changed),
      );
  Widget _date(String label, DateTime date, bool start) => Padding(
    padding: const EdgeInsetsDirectional.only(bottom: 12),
    child: InfoLabel(
      label: label,
      child: DatePicker(
        startDate: DateTime(1900),
        endDate: DateTime(2200),
        selected: date,
        onChanged: (picked) {
          final day = DateTime(picked.year, picked.month, picked.day);
          final from = start ? day : value.customStart ?? value.referenceDate;
          final to = start ? value.customEnd ?? value.referenceDate : day;
          onChanged(
            value.copyWith(
              customStart: from.isAfter(to) ? day : from,
              customEnd: to.isBefore(from) ? day : to,
            ),
          );
        },
      ),
    ),
  );
}

class _FilterText extends StatefulWidget {
  const _FilterText({
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  @override
  State<_FilterText> createState() => _FilterTextState();
}

class _FilterTextState extends State<_FilterText> {
  late final _controller = TextEditingController(text: widget.value);
  @override
  void didUpdateWidget(covariant _FilterText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.text != widget.value) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InfoLabel(
    label: widget.label,
    child: TextBox(controller: _controller, onChanged: widget.onChanged),
  );
}
