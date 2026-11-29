import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_bootstrap.dart' show busyMaxContactsControllerProvider;
import '../../contacts/busymax_contacts_controller.dart';
import '../../features/calendar/application/attendee_suggestion_session.dart';
import '../../features/calendar/domain/event_editor_draft.dart';
import '../../l10n/l10n.dart';
import 'journal_controls.dart';

class JournalPersonPicker extends ConsumerStatefulWidget {
  const JournalPersonPicker({
    super.key,
    required this.accountId,
    required this.existingEmails,
    required this.controls,
    required this.layout,
    required this.onSelected,
  });

  final String accountId;
  final List<String> existingEmails;
  final JournalControls controls;
  final JournalEditorLayout layout;
  final void Function(String email, String? name) onSelected;

  @override
  ConsumerState<JournalPersonPicker> createState() =>
      _JournalPersonPickerState();
}

class _JournalPersonPickerState extends ConsumerState<JournalPersonPicker> {
  final _query = TextEditingController();
  final _lookup = AttendeeSuggestionSession();
  List<BusyMaxContactSuggestion> _suggestions = const [];

  BusyMaxContactsController _contacts() =>
      ref.read(busyMaxContactsControllerProvider);

  @override
  void didUpdateWidget(covariant JournalPersonPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountId != widget.accountId) {
      _lookup.invalidate();
      _suggestions = const [];
    }
  }

  Future<void> _search(String query) async {
    setState(() => _suggestions = const []);
    final account = widget.accountId;
    final suggestions = await _lookup.search(
      contacts: _contacts,
      query: query,
      accountId: account,
      attendees: [
        for (final email in widget.existingEmails)
          EventAttendeeDraft(email: email),
      ],
      isCurrent: () =>
          mounted && widget.accountId == account && query == _query.text,
    );
    if (mounted && suggestions != null) {
      setState(() => _suggestions = suggestions);
    }
  }

  Future<void> _accept(BusyMaxContactSuggestion suggestion) async {
    final account = widget.accountId;
    if (await _lookup.accept(
          contacts: _contacts,
          accountId: account,
          suggestion: suggestion,
          isCurrent: () =>
              mounted &&
              widget.accountId == account &&
              _suggestions.contains(suggestion),
        ) &&
        mounted) {
      widget.onSelected(suggestion.email, suggestion.displayName);
    }
  }

  @override
  void dispose() {
    _lookup.invalidate();
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final email = _query.text.trim();
    final validEmail =
        RegExp(r'^[^\s@]+@[^\s@]+$').hasMatch(email) &&
        !widget.existingEmails.any(
          (existing) => existing.toLowerCase() == email.toLowerCase(),
        );
    return widget.layout.group([
      widget.controls.input(
        l10n.journalPersonSearch,
        controller: _query,
        onChanged: _search,
      ),
      if (validEmail)
        widget.layout.actionRow(
          email,
          () => widget.onSelected(email, null),
          icon: JournalActionIcon.add,
        ),
      for (final suggestion in _suggestions)
        widget.layout.actionRow(
          suggestion.displayName.isEmpty
              ? suggestion.email
              : suggestion.displayName,
          () => _accept(suggestion),
          subtitle: suggestion.displayName.isEmpty ? null : suggestion.email,
          icon: JournalActionIcon.person,
        ),
    ]);
  }
}
