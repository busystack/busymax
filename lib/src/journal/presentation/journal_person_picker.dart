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
    required this.onCancel,
    required this.layout,
    required this.group,
    required this.onSelected,
    this.initialEmail,
  });

  final String accountId;
  final List<String> existingEmails;
  final String? initialEmail;
  final VoidCallback onCancel;
  final JournalEditorLayout layout;
  final Widget Function(List<Widget>) group;
  final void Function(String email, String? name) onSelected;

  @override
  ConsumerState<JournalPersonPicker> createState() =>
      _JournalPersonPickerState();
}

class _JournalPersonPickerState extends ConsumerState<JournalPersonPicker> {
  late final _query = TextEditingController(text: widget.initialEmail);
  final _lookup = AttendeeSuggestionSession();
  List<BusyMaxContactSuggestion> _suggestions = const [];
  bool _invalid = false;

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
    setState(() {
      _suggestions = const [];
      _invalid = false;
    });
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
    return widget.group([
      widget.layout.inlineInput(
        l10n.journalPersonSearch,
        _query,
        _invalid ? l10n.requiredField : null,
        () {
          if (validEmail) {
            widget.onSelected(email, null);
          } else {
            setState(() => _invalid = true);
          }
        },
        widget.onCancel,
        onChanged: _search,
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
