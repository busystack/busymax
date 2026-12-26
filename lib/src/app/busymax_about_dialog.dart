import 'dart:async';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yaru/yaru.dart';

import '../l10n/l10n.dart';
import 'busymax_design.dart';
import 'busymax_dialog_identity.dart';
import 'busymax_dialogs.dart';

const _busyMaxWebsiteUrl = 'https://busystack.org';
const _busyMaxRepositoryUrl = 'https://github.com/busystack/busymax/';
const _apacheLicenseUrl = 'https://www.apache.org/licenses/LICENSE-2.0';

Future<void> showBusyMaxAboutDialog(BuildContext context) {
  return showBusyMaxModalDialog<void>(
    context,
    builder: (dialogContext) => const BusyMaxAboutDialog(),
  );
}

class BusyMaxAboutDialog extends StatelessWidget {
  const BusyMaxAboutDialog({super.key});

  // The package versions are the Git releases locked in pubspec.lock.
  static const _sharedLibraries = {
    'busystack_contacts': '0.1.0',
    'busystack_dav': '0.1.0',
    'busystack_graph': '0.1.0',
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return BusyMaxInformationalDialog(
      closeLabel: l10n.close,
      maxWidth: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BusyMaxDialogIdentity(
            visual: const _BusyMaxLogo(),
            title: l10n.appTitle,
          ),
          const SizedBox(height: BusyMaxSpacing.xs),
          Text(
            l10n.aboutBusyMaxDescription,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: BusyMaxSpacing.sm),
          FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (context, snapshot) {
              final info = snapshot.data;
              final version = info == null ? '' : _formatVersion(info);
              return _VersionTag(version: version);
            },
          ),
          const SizedBox(height: BusyMaxSpacing.md),
          BusyMaxGroupedList(
            filled: true,
            children: [
              BusyMaxActionRow(
                title: l10n.license,
                subtitle: l10n.apacheLicenseName,
                leading: const Icon(YaruIcons.information),
                trailing: const Icon(YaruIcons.external_link),
                onTap: () =>
                    unawaited(_openExternalUri(Uri.parse(_apacheLicenseUrl))),
              ),
              BusyMaxActionRow(
                title: l10n.website,
                subtitle: _busyMaxWebsiteUrl,
                leading: const Icon(YaruIcons.home),
                trailing: const Icon(YaruIcons.external_link),
                onTap: () =>
                    unawaited(_openExternalUri(Uri.parse(_busyMaxWebsiteUrl))),
              ),
              BusyMaxActionRow(
                title: l10n.sourceCode,
                subtitle: _busyMaxRepositoryUrl,
                leading: const Icon(YaruIcons.code),
                trailing: const Icon(YaruIcons.external_link),
                onTap: () => unawaited(
                  _openExternalUri(Uri.parse(_busyMaxRepositoryUrl)),
                ),
              ),
              ..._sharedLibraries.entries.map((library) {
                final url = 'https://github.com/busystack/${library.key}';
                return BusyMaxActionRow(
                  title: '${library.key} · v${library.value}',
                  subtitle: url,
                  leading: const Icon(YaruIcons.code),
                  trailing: const Icon(YaruIcons.external_link),
                  onTap: () => unawaited(_openExternalUri(Uri.parse(url))),
                );
              }),
            ],
          ),
        ],
      ),
    );
  }
}

class _BusyMaxLogo extends StatelessWidget {
  const _BusyMaxLogo();

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/branding/busymax-logo.png',
      width: BusyMaxDialogIdentity.visualExtent,
      height: BusyMaxDialogIdentity.visualExtent,
      filterQuality: FilterQuality.high,
      errorBuilder: (context, error, stackTrace) =>
          const SizedBox.square(dimension: BusyMaxDialogIdentity.visualExtent),
    );
  }
}

String _formatVersion(PackageInfo info) {
  final version = info.version.trim();
  if (version.isEmpty) {
    return '';
  }
  return version.startsWith('v') ? version : 'v$version';
}

class _VersionTag extends StatelessWidget {
  const _VersionTag({required this.version});

  final String version;

  @override
  Widget build(BuildContext context) {
    if (version.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Center(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.primary,
          borderRadius: BorderRadius.circular(BusyMaxRadius.pill),
          border: Border.all(color: colorScheme.primary),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: BusyMaxSpacing.md,
            vertical: BusyMaxSpacing.xs,
          ),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              version,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colorScheme.onPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _openExternalUri(Uri uri) {
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}
