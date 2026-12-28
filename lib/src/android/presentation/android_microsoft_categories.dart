import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_bootstrap.dart';
import '../../core/auth/authorization_attempt.dart';
import '../../l10n/l10n.dart';
import '../../microsoft_calendar/microsoft_calendar_models.dart';

class AndroidMicrosoftCategories extends ConsumerStatefulWidget {
  AndroidMicrosoftCategories({
    required this.accountId,
    required this.values,
    required this.onChanged,
  }) : super(key: ValueKey(accountId));

  final String accountId;
  final List<String> values;
  final ValueChanged<List<String>>? onChanged;

  @override
  ConsumerState<AndroidMicrosoftCategories> createState() =>
      _AndroidMicrosoftCategoriesState();
}

class _AndroidMicrosoftCategoriesState
    extends ConsumerState<AndroidMicrosoftCategories> {
  AuthorizationCancellation? _consent;

  @override
  void dispose() {
    _consent?.cancel();
    super.dispose();
  }

  Future<void> _authorize() async {
    if (_consent != null) return;
    final consent = _consent = AuthorizationCancellation();
    try {
      await ref
          .read(microsoftCategoryAuthorizationProvider)
          ?.authorizeCategoryAccess(widget.accountId, cancellation: consent);
      if (mounted && !consent.isCancelled) {
        ref.invalidate(microsoftMasterCategoriesProvider(widget.accountId));
      }
    } on Object {
      if (mounted && !consent.isCancelled) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.outlookCategoriesUnavailable)),
        );
      }
    } finally {
      consent.cancel();
      _consent = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(
      microsoftMasterCategoriesProvider(widget.accountId),
    );
    return catalog.when(
      loading: () => const LinearProgressIndicator(),
      error: (_, _) => TextButton(
        onPressed: _authorize,
        child: Text(context.l10n.loadOutlookCategories),
      ),
      data: (categories) => Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final category in categories)
            FilterChip(
              label: Text(category.displayName),
              avatar: switch (microsoftCategorySwatchArgb(category.color)) {
                final color? => CircleAvatar(
                  backgroundColor: Color(color),
                  radius: 7,
                ),
                null => null,
              },
              selected: widget.values.contains(category.displayName),
              onSelected: widget.onChanged == null
                  ? null
                  : (selected) => widget.onChanged?.call(
                      withMicrosoftCategory(
                        widget.values,
                        category.displayName,
                        selected,
                      ),
                    ),
            ),
        ],
      ),
    );
  }
}
