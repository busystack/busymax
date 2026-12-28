import 'dart:async';

import 'package:busymax/src/ui/common/flutter_material.dart';

import '../../../app/busymax_design.dart';
import '../../../app/busymax_dialogs.dart';
import '../../../app/busymax_shortcuts.dart';
import '../../../app/busymax_window_close.dart';
import '../../../l10n/l10n.dart';
import '../../../schedule/schedule_repository.dart';
import '../../tasks/presentation/task_details_pane.dart';

class ScheduleTaskDetailsOverlay extends StatefulWidget {
  const ScheduleTaskDetailsOverlay({
    super.key,
    required this.child,
    required this.target,
    required this.closeWhenUnavailable,
    required this.onClose,
    required this.onWindowCloseRequested,
    required this.onDirtyChanged,
    required this.onMutationCommitted,
  });

  final Widget child;
  final ScheduleTaskTarget? target;
  final bool closeWhenUnavailable;
  final VoidCallback onClose;
  final BusyMaxWindowCloseHandler onWindowCloseRequested;
  final ValueChanged<bool> onDirtyChanged;
  final ValueChanged<TaskMutationResult> onMutationCommitted;

  @override
  State<ScheduleTaskDetailsOverlay> createState() =>
      ScheduleTaskDetailsOverlayState();
}

class ScheduleTaskDetailsOverlayState extends State<ScheduleTaskDetailsOverlay>
    with SingleTickerProviderStateMixin {
  final _modalFocusNode = FocusNode(debugLabel: 'scheduleTaskDetails');
  FocusNode? _previousFocus;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
    value: widget.target == null ? 0 : 1,
  );
  ScheduleTaskTarget? _displayedTarget;
  bool _exiting = false;
  bool _disableAnimations = false;

  @override
  void initState() {
    super.initState();
    if (widget.target != null) {
      _displayedTarget = widget.target;
      _previousFocus = FocusManager.instance.primaryFocus;
      _requestEditorFocus();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disabled = MediaQuery.disableAnimationsOf(context);
    if (disabled != _disableAnimations) {
      _disableAnimations = disabled;
      if (disabled) {
        _controller.value = _exiting || widget.target == null ? 0 : 1;
      }
    }
  }

  @override
  void didUpdateWidget(covariant ScheduleTaskDetailsOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target == null && widget.target != null) {
      _displayedTarget = widget.target;
      _exiting = false;
      _previousFocus = FocusManager.instance.primaryFocus;
      _requestEditorFocus();
      present();
    } else if (oldWidget.target != widget.target && widget.target != null) {
      _displayedTarget = widget.target;
      _exiting = false;
      _requestEditorFocus();
      present();
    } else if (oldWidget.target != null && widget.target == null) {
      _displayedTarget = null;
      _exiting = false;
      final previousFocus = _previousFocus;
      _previousFocus = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            widget.target == null &&
            (previousFocus?.context?.mounted ?? false)) {
          previousFocus!.requestFocus();
        }
      });
    }
  }

  void _requestEditorFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.target != null && !_exiting) {
        _modalFocusNode.requestFocus();
      }
    });
  }

  void present() {
    _exiting = false;
    // A reversal before the first animation tick still needs to cancel
    // the previous animation, even when the value is already at its goal.
    if (_disableAnimations || _controller.value == 1) {
      _controller.value = 1;
      return;
    }
    final distance = (1 - _controller.value).abs();
    _controller.animateTo(
      1,
      duration: BusyMaxMotion.taskEditorOpen * distance,
      curve: BusyMaxMotion.presentationCurve,
    );
  }

  Future<void> dismiss() async {
    if (_displayedTarget == null) return;
    if (mounted) setState(() => _exiting = true);
    if (_disableAnimations || _controller.value == 0) {
      _controller.value = 0;
      return;
    }
    final distance = _controller.value.abs();
    try {
      await _controller
          .animateBack(
            0,
            duration: BusyMaxMotion.taskEditorClose * distance,
            curve: BusyMaxMotion.presentationCurve,
          )
          .orCancel;
    } on TickerCanceled {
      // A new editor request reversed the dismissal from its current value.
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _modalFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final target = _displayedTarget ?? widget.target;
    final modalActive = target != null;
    final editor = target == null
        ? const SizedBox.shrink()
        : BlockSemantics(
            child: Semantics(
              scopesRoute: true,
              namesRoute: true,
              label: context.l10n.editTask,
              explicitChildNodes: true,
              child: BusyMaxModalShortcutBoundary(
                child: Shortcuts(
                  shortcuts: const {
                    BusyMaxShortcutActivators.dismiss: DismissIntent(),
                  },
                  child: Actions(
                    actions: {
                      DismissIntent: CallbackAction<DismissIntent>(
                        onInvoke: (_) {
                          widget.onClose();
                          return null;
                        },
                      ),
                    },
                    child: FocusTraversalGroup(
                      policy: WidgetOrderTraversalPolicy(),
                      child: Focus(
                        autofocus: true,
                        focusNode: _modalFocusNode,
                        child: Center(
                          child: BusyMaxModalEditorSurface(
                            maxWidth: BusyMaxSizes.compactDetailsWidth,
                            maxHeight: 760,
                            child: BusyMaxWindowCloseGuard(
                              onCloseRequested: widget.onWindowCloseRequested,
                              child: TaskDetailsPane(
                                key: ValueKey(target),
                                accountId: target.accountId,
                                taskListId: target.taskListId,
                                taskId: target.taskId,
                                onClose: widget.onClose,
                                closeWhenUnavailable:
                                    widget.closeWhenUnavailable,
                                onDirtyChanged: widget.onDirtyChanged,
                                onTaskMutationCommitted:
                                    widget.onMutationCommitted,
                                dialogBarrierColor: Colors.transparent,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) => Stack(
        children: [
          ExcludeFocus(
            excluding: modalActive,
            child: ExcludeSemantics(excluding: modalActive, child: child!),
          ),
          if (modalActive) ...[
            ModalBarrier(
              color: busyMaxModalBarrierColor(context).withValues(
                alpha: busyMaxModalBarrierColor(context).a * _controller.value,
              ),
              dismissible: false,
            ),
            IgnorePointer(
              ignoring: _exiting,
              child: ExcludeFocus(
                excluding: _exiting,
                child: ExcludeSemantics(
                  excluding: _exiting,
                  child: Opacity(
                    opacity: _controller.value,
                    child: Transform.scale(
                      scale: .985 + .015 * _controller.value,
                      child: editor,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
