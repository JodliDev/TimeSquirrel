import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/tasks_provider.dart';
import 'task_list_sheet.dart';

/// Content levels of [EventCardTile], depending on the available space.
enum _TileSize {
  /// Only the (wrapping) title and an icon to open the tasks
  tiny,
  /// Adds the recurrence / recording indicators and the task progress
  compact,
  /// Adds the duration
  regular,
}

/// Card of a timeblock or recording that adapts its content to the available space.
/// The Task entries of [projectId] are opened in a [TaskListSheet].
class EventCardTile extends StatelessWidget {
  final DateTime startTime;
  final DateTime endTime;
  final String title;
  final Color color;
  final bool recurring;
  final bool isRecording;
  final int projectId;

  // Height of a text line relative to its font size
  static const double _lineHeightFactor = 1.2;
  static const double _stripeWidth = 3;

  const EventCardTile({
    super.key,
    required this.startTime,
    required this.endTime,
    required this.title,
    required this.color,
    required this.projectId,
    this.recurring = false,
    this.isRecording = false,
  });

  static _TileSize _sizeFor(BoxConstraints constraints) {
    if (constraints.maxWidth < 60 || constraints.maxHeight < 32) {
      return _TileSize.tiny;
    }
    if (constraints.maxWidth < 140) {
      return _TileSize.compact;
    }
    return _TileSize.regular;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final textScaler = MediaQuery.textScalerOf(context);
    final timeFormat = DateFormat.Hm();
    final startStr = timeFormat.format(startTime);
    final endStr = timeFormat.format(endTime);

    return Container(
      margin: const EdgeInsets.all(1),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withValues(alpha: 0.3), theme.colorScheme.surface),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(width: _stripeWidth, color: color),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = _sizeFor(constraints);
                final padding = size == _TileSize.tiny
                    ? const EdgeInsets.fromLTRB(3, 1, 1, 1)
                    : const EdgeInsets.fromLTRB(5, 3, 4, 3);
                final titleStyle = (size == _TileSize.tiny ? theme.textTheme.labelSmall : theme.textTheme.labelMedium)!
                    .copyWith(color: theme.colorScheme.onSurface, fontWeight: FontWeight.bold, height: _lineHeightFactor);
                final subStyle = theme.textTheme.labelSmall!
                    .copyWith(color: theme.colorScheme.onSurfaceVariant, height: _lineHeightFactor);

                // Let the title wrap over as many lines as fit next to the task badge
                final titleLineHeight = textScaler.scale(titleStyle.fontSize!) * _lineHeightFactor;
                final badgeHeight = textScaler.scale(subStyle.fontSize!) * _lineHeightFactor;
                final innerHeight = constraints.maxHeight - padding.vertical;
                final showBadge = innerHeight >= titleLineHeight + badgeHeight;
                final titleLines = max(1, ((innerHeight - (showBadge ? badgeHeight : 0)) / titleLineHeight).floor());

                return Padding(
                  padding: padding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Tooltip(
                                message: isRecording ? '$startStr - ' : '$startStr - $endStr',
                                child: Text(
                                  title,
                                  style: titleStyle,
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: titleLines,
                                ),
                              ),
                            ),
                            if (size == _TileSize.regular)
                              Padding(
                                padding: const EdgeInsets.only(left: 4),
                                child: Text(
                                  formatHours(l10n, endTime.difference(startTime)),
                                  style: titleStyle.copyWith(fontWeight: FontWeight.normal),
                                  maxLines: 1,
                                ),
                              ),
                            if (recurring && size != _TileSize.tiny)
                              Padding(
                                padding: const EdgeInsets.only(left: 2),
                                child: Icon(
                                  Icons.repeat,
                                  size: titleLineHeight,
                                  color: subStyle.color,
                                ),
                              ),
                            if (isRecording)
                              Padding(
                                padding: EdgeInsets.only(left: 4, top: titleLineHeight * 0.15),
                                child: Container(
                                  width: titleLineHeight * 0.7,
                                  height: titleLineHeight * 0.7,
                                  decoration: const BoxDecoration(
                                    color: Colors.redAccent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (showBadge)
                        _TaskBadge(
                          projectId: projectId,
                          title: title,
                          style: subStyle,
                          size: size,
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows the task progress of [projectId] (depending on [size]) and opens the [TaskListSheet] when tapped.
class _TaskBadge extends ConsumerWidget {
  final int projectId;
  final String title;
  final TextStyle style;
  final _TileSize size;

  const _TaskBadge({
    required this.projectId,
    required this.title,
    required this.style,
    required this.size,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final textScaler = MediaQuery.textScalerOf(context);
    final tasks = ref.watch(tasksForProjectProvider(projectId)).asData?.value ?? const <Task>[];
    final done = tasks.where((task) => task.isDone).length;

    final label = switch (size) {
      _TileSize.tiny => null,
      _TileSize.compact => tasks.isEmpty ? null : '$done/${tasks.length}',
      _TileSize.regular => tasks.isEmpty ? l10n.noTasks : l10n.tasksDone(done, tasks.length),
    };

    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: () => TaskListSheet.show(context, projectId: projectId, title: title),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.checklist, size: textScaler.scale(style.fontSize!), color: style.color),
          if (label != null)
            Flexible(
              child: Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Text(label, style: style, overflow: TextOverflow.ellipsis, maxLines: 1),
              ),
            ),
        ],
      ),
    );
  }
}
