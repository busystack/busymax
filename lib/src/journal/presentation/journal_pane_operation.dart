import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../dav/dav_errors.dart';

mixin JournalPaneOperation<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  bool busy = false;
  String? operationError;

  Future<void> runOperation(Future<void> Function() operation) async {
    if (busy) return;
    setState(() {
      busy = true;
      operationError = null;
    });
    try {
      await operation();
    } on DavException catch (error) {
      if (mounted) setState(() => operationError = error.safeMessage);
    } on Object {
      if (mounted) {
        setState(
          () =>
              operationError = AppLocalizations.of(context)
                  .journalOperationFailed,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}
