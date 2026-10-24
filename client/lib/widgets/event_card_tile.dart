import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../database/database.dart';
import '../providers/tasks_provider.dart';
import 'task_dropdown_button.dart';

class EventCardTile extends ConsumerWidget {
  final DateTime startTime;
  final DateTime endTime;
  final String title;
  final Color color;
  final bool recurring;
  final bool isRecording;
  final int? projectId;

  // Height of a text line relative to its font size
  static const double _lineHeightFactor = 1.35;
  static const double _minFontSize = 9;
  static const double _maxFontSize = 14;

  const EventCardTile({
    super.key,
    required this.startTime,
    required this.endTime,
    required this.title,
    required this.color,
    this.recurring = false,
    this.isRecording = false,
    this.projectId,
  });

  /// Scales the title font size with the available space of the card.
  static double _fontSizeFor(BoxConstraints constraints) {
    final width = constraints.maxWidth.isFinite ? constraints.maxWidth : 120.0;
    final height = constraints.maxHeight.isFinite ? constraints.maxHeight : double.infinity;
    return min(width / 10, height / 2.6).clamp(_minFontSize, _maxFontSize);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = projectId == null
        ? const <Task>[]
        : ref.watch(tasksForProjectProvider(projectId!)).asData?.value ?? const <Task>[];

    final isDarkColor = ThemeData.estimateBrightnessForColor(color) == Brightness.dark;
    final textColor = isDarkColor ? Colors.white : Colors.black87;
    final subtextColor = isDarkColor
        ? Colors.white.withValues(alpha: 0.85)
        : Colors.black.withValues(alpha: 0.7);

    final timeFormat = DateFormat.Hm();
    final startStr = timeFormat.format(startTime);
    final endStr = timeFormat.format(endTime);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 1, vertical: 1),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(6),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final fontSize = _fontSizeFor(constraints);
          final subFontSize = fontSize - 1;
          final titleHeight = fontSize * _lineHeightFactor;
          final timeHeight = subFontSize * _lineHeightFactor;
          final taskRowHeight = subFontSize + 8;

          // Rows below the time: an "Add Task" button, followed by the tasks.
          // If not everything fits, the last available row becomes a "Show X more" button.
          final availableRows = constraints.maxHeight.isFinite
              ? ((constraints.maxHeight - titleHeight - timeHeight) / taskRowHeight).floor()
              : tasks.length + 1;
          final fitsAll = availableRows >= tasks.length + 1;
          final showAddButton = projectId != null && (fitsAll || availableRows >= 2);
          final visibleTaskCount = fitsAll ? tasks.length : max(0, availableRows - 2);
          final hiddenTasks = tasks.sublist(visibleTaskCount);
          // Without any room for rows, the dropdown is shown next to the time instead
          final showInlineDropdown = projectId != null && availableRows <= 0;

          Widget taskRow(Widget child) => SizedBox(
            height: taskRowHeight,
            child: Align(alignment: Alignment.centerLeft, child: child),
          );

          final column = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: titleHeight,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: textColor,
                          fontWeight: FontWeight.bold,
                          fontSize: fontSize,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                    if (recurring)
                      Padding(
                        padding: const EdgeInsets.only(left: 2),
                        child: Icon(
                          Icons.repeat,
                          size: fontSize,
                          color: subtextColor,
                        ),
                      ),
                    if (isRecording)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Container(
                          width: fontSize * 0.7,
                          height: fontSize * 0.7,
                          decoration: const BoxDecoration(
                            color: Colors.redAccent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: timeHeight,
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        isRecording ? '$startStr - ' : '$startStr - $endStr',
                        style: TextStyle(
                          color: subtextColor,
                          fontSize: subFontSize,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                    if (showInlineDropdown) ...[
                      const SizedBox(width: 4),
                      Flexible(
                        child: tasks.isEmpty
                            ? AddTaskButton(
                                projectId: projectId!,
                                color: subtextColor,
                                fontSize: subFontSize,
                                showLabel: false,
                              )
                            : TaskDropdownButton(
                                projectId: projectId!,
                                tasks: tasks,
                                includeAddButton: true,
                                color: subtextColor,
                                fontSize: subFontSize,
                              ),
                      ),
                    ],
                  ],
                ),
              ),
              if (showAddButton)
                taskRow(AddTaskButton(
                  projectId: projectId!,
                  color: subtextColor,
                  fontSize: subFontSize,
                )),
              for (final task in tasks.take(visibleTaskCount))
                taskRow(TaskEntryRow(
                  task: task,
                  color: subtextColor,
                  fontSize: subFontSize,
                )),
              if (projectId != null && !fitsAll && !showInlineDropdown)
                taskRow(TaskDropdownButton(
                  projectId: projectId!,
                  tasks: hiddenTasks,
                  includeAddButton: !showAddButton,
                  color: subtextColor,
                  fontSize: subFontSize,
                )),
            ],
          );

          if (!constraints.maxHeight.isFinite) {
            return column;
          }
          // Very small cards cannot even fit title and time, so cut them off instead of overflowing
          return ClipRect(
            child: OverflowBox(
              alignment: Alignment.topLeft,
              maxHeight: double.infinity,
              child: column,
            ),
          );
        },
      ),
    );
  }
}
