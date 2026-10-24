import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'task_dropdown_button.dart';

class EventCardTile extends StatelessWidget {
  final DateTime startTime;
  final DateTime endTime;
  final String title;
  final Color color;
  final bool recurring;
  final bool isRecording;
  final int? projectId;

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

  @override
  Widget build(BuildContext context) {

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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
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
                    size: 11,
                    color: subtextColor,
                  ),
                ),
              if (isRecording)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Colors.redAccent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
          Row(
            children: [
              Flexible(
                child: Text(
                  isRecording ? '$startStr - ' : '$startStr - $endStr',
                  style: TextStyle(
                    color: subtextColor,
                    fontSize: 10,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              if(projectId != null) ...[
                const SizedBox(width: 4),
                Flexible(
                  child: TaskDropdownButton(
                    projectId: projectId!,
                    color: subtextColor,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}