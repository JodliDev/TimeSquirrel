import 'dart:math';

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import 'task_list.dart';

/// Button that opens the [TaskList] of [project] in a card floating above it.
/// Tapping outside of the card or going back closes it. Without a [project], the button is disabled.
class TaskListButton extends StatefulWidget {
  final Project? project;

  /// Background color of the button, faded while it is disabled
  final Color color;

  /// Width of the floating card, unless the screen is narrower
  static const double maxWidth = 400;

  /// Height of the floating card, above which its tasks scroll. It is lower if there is less space above the button
  static const double maxHeight = 400;

  const TaskListButton({super.key, required this.project, required this.color});

  @override
  State<TaskListButton> createState() => _TaskListButtonState();
}

class _TaskListButtonState extends State<TaskListButton> {
  /// Distance of the card to the button and the edges of the screen
  static const _margin = 8.0;

  final _controller = OverlayPortalController();

  void _open() => setState(_controller.show);

  void _close() => setState(_controller.hide);

  @override
  Widget build(BuildContext context) {
    final project = widget.project;
    return PopScope(
      canPop: project == null || !_controller.isShowing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _controller.isShowing) _close();
      },
      child: OverlayPortal.overlayChildLayoutBuilder(
        controller: _controller,
        overlayChildBuilder: (context, info) => project == null ? const SizedBox.shrink() : _buildCard(context, info, project),
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: widget.color,
            foregroundColor: Theme.of(context).colorScheme.onPrimary,
            disabledBackgroundColor: widget.color.withValues(alpha: 0.4),
            disabledForegroundColor: Theme.of(context).colorScheme.onPrimary,
            minimumSize: const Size(0, 36),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          icon: const Icon(Icons.checklist, size: 18),
          label: Text(AppLocalizations.of(context)!.tasks, maxLines: 1, overflow: TextOverflow.ellipsis),
          onPressed: project == null ? null : _open,
        ),
      ),
    );
  }

  Widget _buildCard(BuildContext context, OverlayChildLayoutInfo info, Project project) {
    final theme = Theme.of(context);
    final button = MatrixUtils.transformRect(info.childPaintTransform, Offset.zero & info.childSize);
    final overlay = info.overlaySize;
    final width = min(TaskListButton.maxWidth, overlay.width - 2 * _margin);
    // Centered above the button, but kept inside the screen
    final left = (button.center.dx - width / 2).clamp(_margin, max(_margin, overlay.width - width - _margin)).toDouble();
    final spaceAbove = button.top - MediaQuery.viewPaddingOf(context).top - 2 * _margin;

    return Positioned.fill(
      child: Stack(
        children: [
          // Closes the card when tapping outside. The menus and dialogs opened from the card lie above it
          Positioned.fill(
            child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _close),
          ),
          Positioned(
            left: left,
            bottom: overlay.height - button.top + _margin,
            width: width,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: spaceAbove.clamp(0.0, TaskListButton.maxHeight)),
              child: Material(
                elevation: 8,
                color: theme.colorScheme.surfaceContainerLow,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(8),
                  child: TaskList(
                    projectHashId: project.syncIdHash,
                    fontSize: 14,
                    visibleOn: clock.now(),
                    showProjectSelector: true,
                    hideOldDoneTasks: true,
                    hideAssignedToOthers: true,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
