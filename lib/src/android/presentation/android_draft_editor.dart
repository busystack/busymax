import 'dart:async';

import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../android_draft_recovery.dart';
import 'android_draft_dialog.dart';

/// Flutter binding for a draft session. Editors supply only their form,
/// validation, and the translation between stored records and editable data.
abstract class AndroidDraftEditorState<W extends ConsumerStatefulWidget>
    extends ConsumerState<W> {
  String get recoveryKey;
  bool get hasPendingEdits;
  Map<String, Object?> draftSnapshot();
  Future<AndroidDraftCandidate?> loadDraft(AndroidDraftReader read);

  String get editorTitle;
  String? get discardMessage => null;
  Widget buildEditor(BuildContext context);
  void disposeEditor();

  late final AndroidDraftRecovery recovery;
  bool saving = false;
  bool get locked => saving || recovery.locked;

  @override
  void initState() {
    super.initState();
    recovery = AndroidDraftRecovery(
      ref.read(androidDraftStoreProvider),
      key: () => recoveryKey,
      dirty: () => hasPendingEdits,
      snapshot: draftSnapshot,
    )..addListener(_refresh);
    unawaited(_restore());
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    // Capture live controls before disposing them. Queued writes own plain data.
    recovery.dispose();
    disposeEditor();
    super.dispose();
  }

  bool get _active => ModalRoute.of(context)?.isActive != false;

  Future<void> _restore() => recovery.restore(load: loadDraft, choose: _choose);

  Future<AndroidDraftChoice> _choose(bool conflict) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_active) return AndroidDraftChoice.cancel;
    final choice = await showAndroidDraftRecoveryDialog(
      context,
      message: conflict ? context.l10n.taskDraftConflict : discardMessage,
    );
    if (!mounted || !_active) return AndroidDraftChoice.cancel;
    if (choice == null) {
      Navigator.pop(context);
      return AndroidDraftChoice.cancel;
    }
    return choice ? AndroidDraftChoice.restore : AndroidDraftChoice.discard;
  }

  Future<bool> confirmDiscard() =>
      confirmAndroidDraftDiscard(context, message: discardMessage);

  Future<bool> discardDraft({bool close = true}) async {
    FocusScope.of(context).unfocus();
    try {
      await recovery.discard(close: close);
      return true;
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.oauthSecureStorageUnavailable)),
        );
      }
      return false;
    }
  }

  Future<bool> confirmClose() async {
    if (locked) return false;
    return !recovery.ready || !hasPendingEdits || await confirmDiscard();
  }

  Future<void> _requestClose() async {
    if (await confirmClose()) await closeAfterConfirmation();
  }

  /// Hierarchy navigation asks all affected editors before closing any of
  /// them. Only pop a route once its own cleanup has succeeded.
  Future<bool> closeAfterConfirmation() async {
    if (!mounted || locked || ModalRoute.of(context)?.isCurrent == false) {
      return false;
    }
    if (!await discardDraft() || !mounted || !_active) return false;
    Navigator.pop(context);
    return true;
  }

  Future<void> _discardPreview() async {
    if (await confirmDiscard() && mounted && _active && !locked) {
      await discardDraft(close: false);
    }
  }

  /// Cleanup failure must never offer to repeat a committed mutation.
  Future<void> finishMutation<R>([R? result]) async {
    try {
      await recovery.commit();
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.l10n.pendingLocally)));
      }
    }
    if (mounted) Navigator.pop(context, result);
  }

  Widget editorScaffold({required Widget body, VoidCallback? onSave}) =>
      Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            onPressed: locked ? null : _requestClose,
            icon: const Icon(Icons.close),
          ),
          title: Text(editorTitle),
          actions: [
            TextButton(
              onPressed: locked ? null : onSave,
              child: Text(context.l10n.save),
            ),
          ],
        ),
        body: body,
      );

  @override
  Widget build(BuildContext context) {
    final content = switch (recovery.phase) {
      AndroidDraftPhase.initial || AndroidDraftPhase.loading => editorScaffold(
        body: Center(child: Text(context.l10n.scheduleLoading)),
      ),
      AndroidDraftPhase.failed => AndroidDraftReadFailure(onRetry: _restore),
      _ when recovery.preview != null => AndroidEventDraftPreview(
        draft: recovery.preview!.values,
        onDiscard: locked ? null : _discardPreview,
      ),
      _ => buildEditor(context),
    };
    return PopScope<void>(
      canPop: recovery.finished || (!locked && !recovery.needsCleanup),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_requestClose());
      },
      child: AbsorbPointer(
        absorbing: locked,
        child: ExcludeFocus(excluding: locked, child: content),
      ),
    );
  }
}
