import 'dart:convert';
import 'dart:typed_data';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busymax_android_platform/busymax_android_platform.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers/webcal_providers.dart';
import '../../providers/busy_provider.dart';
import 'android_calendar_color.dart';
import '../../l10n/l10n.dart';
import '../../webcal/webcal_subscription_service.dart';

Future<void> exportAndroidSubscription(
  BuildContext context,
  WidgetRef ref,
  String id,
) async {
  try {
    final snapshot = await ref
        .read(webCalSubscriptionServiceProvider)
        .exportSnapshot(id);
    if (!context.mounted) return;
    final uri = await BusyMaxAndroidPlatform.instance.createDocument(
      suggestedName: 'calendar.ics',
      mimeType: 'text/calendar',
      bytes: Uint8List.fromList(utf8.encode(snapshot)),
    );
    if (uri != null && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.exportedFile(uri))));
    }
  } on Object {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.operationFailed)));
  }
}

Future<void> showAndroidSubscriptionFlow(
  BuildContext context,
  WidgetRef ref, {
  String? initialUrl,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _SubscriptionDialog(
    service: ref.read(webCalSubscriptionServiceProvider),
    initialUrl: initialUrl,
  ),
);

class _SubscriptionDialog extends StatefulWidget {
  const _SubscriptionDialog({required this.service, this.initialUrl});
  final WebCalSubscriptionService service;
  final String? initialUrl;

  @override
  State<_SubscriptionDialog> createState() => _SubscriptionDialogState();
}

class _SubscriptionDialogState extends State<_SubscriptionDialog> {
  late final _url = TextEditingController(text: widget.initialUrl);
  final _name = TextEditingController();
  WebCalSubscriptionPreview? _preview;
  String? _color, _error;
  bool _busy = false;

  @override
  void dispose() {
    _url.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final preview = _preview;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (preview == null) {
        final result = await widget.service.previewSubscription(
          _url.text,
          languageTag: Localizations.localeOf(context).toLanguageTag(),
        );
        if (mounted) setState(() => _preview = result);
      } else {
        await widget.service.confirmSubscription(
          preview,
          localName: _name.text,
          color: _color,
        );
        if (mounted) Navigator.pop(context);
      }
    } on FormatException {
      if (mounted) setState(() => _error = context.l10n.subscriptionUrlInvalid);
    } on Object catch (error) {
      if (mounted) {
        final code = error is WebCalSubscriptionException
            ? error.code
            : context.l10n.operationFailed;
        setState(() => _error = context.l10n.subscriptionOperationFailed(code));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final metadata = _preview?.metadata;
    return AlertDialog(
      title: Text(l10n.subscribeToCalendar),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.subscriptionAutomaticReadOnly),
          TextField(
            controller: _url,
            enabled: !_busy,
            keyboardType: TextInputType.url,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(labelText: l10n.calendarLink),
            onChanged: (_) => setState(() {
              _preview = null;
              _error = null;
            }),
          ),
          TextField(
            controller: _name,
            enabled: !_busy,
            decoration: InputDecoration(
              labelText: l10n.subscriptionName,
              hintText: metadata?.name,
            ),
          ),
          const SizedBox(height: 16),
          ListTile(
            title: Text(l10n.calendarColor),
            leading: Icon(
              Icons.circle,
              color: androidCalendarSwatch(_color ?? metadata?.color),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _busy
                ? null
                : () async {
                    final result = await showAndroidCalendarColor(
                      context,
                      BusyProvider.webCal,
                      l10n.calendarColor,
                      _color ?? metadata?.color,
                    );
                    if (mounted && result != null) {
                      setState(() => _color = result.backgroundColor);
                    }
                  },
          ),
          if (_error case final error?)
            Semantics(liveRegion: true, child: Text(error)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  metadata == null
                      ? l10n.checkCalendarLink
                      : l10n.addSubscriptionAction,
                ),
        ),
      ],
    );
  }
}
