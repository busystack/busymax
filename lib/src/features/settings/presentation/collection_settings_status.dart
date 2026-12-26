import 'package:busymax/src/l10n/time_format_scope.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaru/yaru.dart';

import '../../../app/busymax_design.dart';
import '../../../app/providers/dav_providers.dart';
import '../../../app/providers/sync_providers.dart';
import '../../../l10n/l10n.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../sync/sync_activity_icon.dart';
import '../../sync/sync_request.dart';
import 'account_settings_feedback.dart';
import 'account_settings_labels.dart';

String collectionEmptyMessage(
  BuildContext context,
  WidgetRef ref, {
  required AccountEntity account,
  required bool loading,
  required bool failed,
}) {
  final activity = ref.watch(accountSyncActivityProvider);
  final dav = account.provider.isDav;
  if (failed) return context.l10n.collectionsLoadFailed;
  if (loading || activity.isRunning(account.id, dav ? 'dav' : 'calendar')) {
    return context.l10n.collectionsLoading;
  }
  if (account.hasConnectionIssue) {
    return accountConnectionIssueMessage(context, account);
  }
  final error = activity.failure(account.id, dav ? 'dav' : 'calendar');
  if (error != null) {
    return AccountSettingsFeedback.fromError(context.l10n, error).message;
  }
  final discovery = dav
      ? ref.watch(davAccountDiscoveryProvider(account.id))
      : null;
  if (discovery?.hasError == true ||
      discovery?.valueOrNull?.lastDiscoveryErrorCode != null) {
    return context.l10n.collectionsLoadFailed;
  }
  if (discovery?.isLoading == true) return context.l10n.collectionsLoading;
  final discovered = dav
      ? discovery?.valueOrNull != null
      : ref
                .watch(accountDomainSyncTimesProvider(account.id))
                .valueOrNull?['calendar'] !=
            null;
  return !discovered
      ? context.l10n.collectionsNotDiscovered
      : context.l10n.collectionsEmpty;
}

class DavCollectionIndicator extends StatelessWidget {
  const DavCollectionIndicator({super.key, required this.color, this.scope});

  final String? color;
  final SyncScope? scope;

  @override
  Widget build(BuildContext context) {
    final indicator = ExcludeSemantics(
      child: Container(
        width: BusyMaxSizes.iconSm,
        height: BusyMaxSizes.iconSm,
        decoration: BoxDecoration(
          color: _parseDavColor(color) ?? Theme.of(context).colorScheme.primary,
          shape: BoxShape.circle,
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      ),
    );
    final key = scope;
    if (key == null) return indicator;
    final resolvedColor =
        _parseDavColor(color) ?? Theme.of(context).colorScheme.primary;
    return SyncActivityIcon(
      scope: key,
      refresh: Icon(
        YaruIcons.refresh,
        color: resolvedColor,
        size: BusyMaxSizes.iconSm,
      ),
      warning: Icon(
        YaruIcons.warning,
        color: resolvedColor,
        size: BusyMaxSizes.iconSm,
      ),
      child: indicator,
    );
  }
}

String formatDavDateTime(BuildContext context, DateTime value) {
  final local = value.toLocal();
  final material = MaterialLocalizations.of(context);
  return formatClockDateTime(context, local, material.formatMediumDate(local));
}

Color? _parseDavColor(String? source) {
  final value = source?.trim().replaceFirst('#', '');
  if (value == null) return null;
  final normalized = switch (value.length) {
    6 => 'FF$value',
    // CalDAV calendar-color uses RRGGBBAA, while Flutter expects AARRGGBB.
    8 => '${value.substring(6, 8)}${value.substring(0, 6)}',
    _ => null,
  };
  if (normalized == null) return null;
  final parsed = int.tryParse(normalized, radix: 16);
  return parsed == null ? null : Color(parsed);
}
