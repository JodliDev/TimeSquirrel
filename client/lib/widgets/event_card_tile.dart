import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:time_squirrel_client/widgets/task_add_button.dart';
import 'package:time_squirrel_client/widgets/task_entry_row.dart';

import '../database/database.dart';
import '../providers/tasks_provider.dart';
import 'task_dropdown_button.dart';

const todoBoxWidth = 300.0;

class EventCardTile extends ConsumerWidget {
  final DateTime startTime;
  final DateTime endTime;
  final String title;
  final Color color;
  final bool recurring;
  final bool isRecording;
  final int projectId;

  // Height of a text line relative to its font size
  static const double _lineHeightFactor = 1.35;
  static const double _subFontSizeDifference = 2;
  static const double _minFontSize = 10;
  static const double _maxFontSize = 18;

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

  /// Scales the title font size with the available space of the card.
  static double _fontSizeFor(BoxConstraints constraints) {
    final width = constraints.maxWidth.isFinite ? constraints.maxWidth : 120.0;
    final height = constraints.maxHeight.isFinite ? constraints.maxHeight : double.infinity;
    return min(width / 10, height / 2.6).clamp(_minFontSize, _maxFontSize);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksForProjectProvider(projectId)).asData?.value ?? const <Task>[];

    final isDarkColor = ThemeData.estimateBrightnessForColor(color) == Brightness.dark;
    final textColor = isDarkColor ? Colors.white : Colors.black87;
    final subtextColor = isDarkColor
        ? Colors.white.withValues(alpha: 0.85)
        : Colors.black.withValues(alpha: 0.7);

    final timeFormat = DateFormat.Hm();
    final startStr = timeFormat.format(startTime);
    final endStr = timeFormat.format(endTime);
    final duration = endTime.difference(startTime);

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
          final subFontSize = fontSize - _subFontSizeDifference;
          final titleHeight = fontSize * _lineHeightFactor;
          final taskRowHeight = subFontSize + 8;

          // Rows below the time: an "Add Task" button, followed by the tasks.
          // If not everything fits, the last available row becomes a "Show X more" button.
          final availableRows = constraints.maxHeight.isFinite
              ? ((constraints.maxHeight - titleHeight) / taskRowHeight).floor()
              : tasks.length + 1;
          final fitsAll = availableRows >= tasks.length + 1;
          final visibleTaskCount = fitsAll ? tasks.length : max(0, availableRows - 2);
          final hiddenTasks = tasks.sublist(visibleTaskCount);
          // Without any room for rows, the dropdown is shown next to the time instead
          final showButtons = availableRows > 1;
          final showTime = constraints.maxWidth > 100;
          final showButtonLabels = constraints.maxWidth > 100;

          Widget taskRow(Widget child) => SizedBox(
            height: taskRowHeight,
            child: Align(alignment: Alignment.center, child: child),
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
                      child: Tooltip(
                        message: isRecording ? '$startStr - ' : '$startStr - $endStr',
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
                            if(showTime)
                              Text(
                                '(${duration.inHours.toString().padLeft(2, '0')}:${duration.inMinutes.remainder(60).toString().padLeft(2, '0')})',
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: fontSize,
                                ),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                          ],
                        )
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
              LayoutBuilder(
                builder: (context, constraints) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Spacer(),
                    ConstrainedBox(
                      constraints: BoxConstraints(minHeight: 50, maxWidth: min(todoBoxWidth, constraints.maxWidth)),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final task in tasks.take(visibleTaskCount))
                            taskRow(TaskEntryRow(
                              task: task,
                              textColor: subtextColor,
                              fontSize: subFontSize,
                            )),
                          if (!fitsAll && showButtons) ...[
                            taskRow(TaskDropdownButton(
                              projectId: projectId,
                              tasks: hiddenTasks,
                              textColor: subtextColor,
                              color: color,
                              fontSize: subFontSize,
                              showLabel: showButtonLabels,
                            )),
                            SizedBox(height: 1,),
                          ],
                          if (showButtons)
                            taskRow(TaskAddButton(
                              projectId: projectId,
                              textColor: subtextColor,
                              color: color,
                              fontSize: subFontSize,
                              showLabel: showButtonLabels,
                            )),
                        ],
                      ),
                    ),
                    Spacer()
                  ],
                )
              ),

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
