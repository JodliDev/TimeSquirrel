import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/tasks_provider.dart';
import 'task_list_sheet.dart';

/// Content levels of [EventCardTile], depending on the available space.
/// Each level includes the content of the previous ones.
enum _TileSize {
  /// Only the recurrence / recording indicators
  tiny,
  /// Adds the title
  compact,
  /// Adds the duration and the task button (if interactive)
  regular,
  /// Increases the font size
  big,
}

/// Vertical position of the duration of a tile within its day column, in pixels.
/// The tile may be higher than [height] when the calendar enforces a minimum tile height.
typedef TileTimeSpan = ({double top, double height, double dayHeight});

/// Card of a timeblock or recording that adapts its content to the available space.
/// If [interactive] is true, the card shows the time range in a tooltip
/// and has a button to open the Task entries of [projectHashId] in a [TaskListSheet].
/// If [timeSpan] is given, the part of the card that exceeds its duration is hatched.
/// [breaks] are shown as bands in the background of the card and are not counted in the shown duration.
class EventCardTile extends StatelessWidget {
  final DateTime startTime;
  final DateTime endTime;
  final String title;
  final String? description;
  final Color color;
  final bool recurring;
  final bool isRecording;
  final bool interactive;
  final String projectHashId;
  final TileTimeSpan? timeSpan;
  final List<TimeInterval> breaks;

  static const double _margin = 1;
  // Height of a text line relative to its font size
  static const double _lineHeightFactor = 1.2;

  const EventCardTile({
    super.key,
    required this.startTime,
    required this.endTime,
    required this.title,
    required this.color,
    required this.projectHashId,
    this.description,
    this.recurring = false,
    this.isRecording = false,
    this.interactive = false,
    this.timeSpan,
    this.breaks = const [],
  });

  /// The time from [startTime] to [endTime] without [breaks]
  Duration get _duration {
    var duration = endTime.difference(startTime);
    for (final entry in breaks) {
      final start = entry.start.isBefore(startTime) ? startTime : entry.start;
      final end = entry.end.isAfter(endTime) ? endTime : entry.end;
      if (end.isAfter(start)) duration -= end.difference(start);
    }
    return duration;
  }

  /// Vertical positions of [breaks] within the part of the content box from [top] to [bottom] that corresponds to the
  /// time from [startTime] to [endTime]
  List<({double top, double bottom})> _breakPositions(double top, double bottom) {
    final total = endTime.difference(startTime).inSeconds;
    if (total <= 0) return const [];
    double offsetOf(DateTime time) {
      final fraction = (time.difference(startTime).inSeconds / total).clamp(0.0, 1.0);
      return top + fraction * (bottom - top);
    }
    return [
      for (final entry in breaks)
        if (entry.end.isAfter(startTime) && entry.start.isBefore(endTime))
          (top: offsetOf(entry.start), bottom: offsetOf(entry.end)),
    ];
  }

  /// The part of the content box (of [contentHeight]) that corresponds to the duration of the tile,
  /// or null if the duration covers the whole tile
  ({double top, double bottom})? _durationPartOf(double contentHeight) {
    final span = timeSpan;
    if (span == null) {
      return null;
    }
    final tileHeight = contentHeight + 2 * _margin;
    if (span.height >= tileHeight - 0.5) {
      return null;
    }
    // Kalender moves tiles up that would reach beyond the end of the day
    final tileTop = min(span.top, span.dayHeight - tileHeight);
    final top = span.top - tileTop - _margin;
    return (top: top, bottom: top + span.height);
  }

  static _TileSize _sizeFor(BoxConstraints constraints) {
    if (constraints.maxWidth < 36 || constraints.maxHeight < 16) {
      return _TileSize.tiny;
    }
    if (constraints.maxWidth < 120 || constraints.maxHeight < 40) {
      return _TileSize.compact;
    }
    if (constraints.maxWidth < 250 || constraints.maxHeight < 80) {
      return _TileSize.regular;
    }
    return _TileSize.big;
  }

  @override
  Widget build(BuildContext context) {
    final isDarkColor = ThemeData.estimateBrightnessForColor(color) == Brightness.dark;
    final textColor = isDarkColor ? Colors.white : Colors.black87;
    final subtextColor = isDarkColor
        ? Colors.white.withValues(alpha: 0.85)
        : Colors.black.withValues(alpha: 0.7);

    return Container(
      margin: const EdgeInsets.all(_margin),
      clipBehavior: Clip.hardEdge,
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
          final durationPart = _durationPartOf(constraints.maxHeight);
          Widget content = _buildContent(context, constraints, textColor, subtextColor);
          if (breaks.isNotEmpty) {
            final part = durationPart ?? (top: 0.0, bottom: constraints.maxHeight);
            content = CustomPaint(
              painter: _BreaksPainter(
                breaks: _breakPositions(part.top, part.bottom),
                color: textColor.withValues(alpha: 0.18),
              ),
              child: SizedBox.fromSize(size: constraints.biggest, child: content),
            );
          }
          if (durationPart == null) {
            return content;
          }
          return CustomPaint(
            painter: _ExceedingHeightPainter(
              durationTop: durationPart.top,
              durationBottom: durationPart.bottom,
              color: textColor.withValues(alpha: 0.25),
            ),
            child: SizedBox.fromSize(size: constraints.biggest, child: content),
          );
        },
      ),
    );
  }

  Widget _buildContent(BuildContext context, BoxConstraints constraints, Color textColor, Color subtextColor) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final textScaler = MediaQuery.textScalerOf(context);
    final size = _sizeFor(constraints);
    final isBig = size == _TileSize.big;
    final padding = size == _TileSize.tiny
        ? const EdgeInsets.all(1)
        : const EdgeInsets.symmetric(horizontal: 4, vertical: 2);
    final titleStyle = (isBig ? theme.textTheme.titleMedium : theme.textTheme.labelMedium)!
        .copyWith(color: textColor, fontWeight: FontWeight.bold, height: _lineHeightFactor);
    final descriptionStyle = (isBig ? theme.textTheme.titleSmall : theme.textTheme.labelSmall)!
        .copyWith(color: textColor, height: _lineHeightFactor);
    final buttonStyle = (isBig ? theme.textTheme.labelLarge : theme.textTheme.labelSmall)!
        .copyWith(color: textColor, height: _lineHeightFactor);
    final lineHeight = textScaler.scale(titleStyle.fontSize!) * _lineHeightFactor;
    final descriptionLineHeight = textScaler.scale(descriptionStyle.fontSize!) * _lineHeightFactor;

    final indicators = [
      if (recurring)
        Icon(Icons.repeat, size: lineHeight, color: subtextColor),
      if (isRecording)
        Container(
          width: lineHeight * 0.7,
          height: lineHeight * 0.7,
          margin: EdgeInsets.all(lineHeight * 0.15),
          decoration: const BoxDecoration(
            color: Colors.redAccent,
            shape: BoxShape.circle,
          ),
        ),
    ];

    if (size == _TileSize.tiny) {
      return Padding(
        padding: padding,
        child: Wrap(children: indicators),
      );
    }

    // The first title line has priority, then the task button, then the description.
    // The title wraps over as many lines as fit next to them.
    final buttonHeight = _TaskButton.heightFor(textScaler, buttonStyle);
    final innerHeight = constraints.maxHeight - padding.vertical;
    final showButton = interactive
        && size != _TileSize.compact
        && innerHeight >= lineHeight + buttonHeight;
    // Additional space above the button, only if there is room for it
    final buttonGap = innerHeight >= lineHeight + buttonHeight + 10 ? 10.0 : 0.0;
    final buttonSpace = buttonHeight + buttonGap;
    final textHeight = innerHeight - (showButton ? buttonSpace : 0);
    final showDescription = description != null && textHeight >= lineHeight + descriptionLineHeight;
    final titleLines = max(1, ((textHeight - (showDescription ? descriptionLineHeight : 0)) / lineHeight).floor());

    Widget titleText = Text(
      title,
      style: titleStyle,
      overflow: TextOverflow.ellipsis,
      maxLines: titleLines,
    );
    if (interactive) {
      final timeFormat = DateFormat.Hm();
      final startStr = timeFormat.format(startTime);
      final endStr = timeFormat.format(endTime);
      titleText = Tooltip(
        message: isRecording ? '$startStr - ' : '$startStr - $endStr',
        child: titleText,
      );
    }

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Expanded(child: titleText),
              if (size != _TileSize.compact)
                Text(
                  formatHours(l10n, _duration),
                  style: titleStyle.copyWith(fontWeight: FontWeight.normal),
                  maxLines: 1,
                ),
              ...indicators,
            ],
          ),
          if (showDescription)
            // Takes the space the title leaves over
            Flexible(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 5),
                child: LayoutBuilder(
                  builder: (context, descriptionConstraints) => Text(
                    description!,
                    style: descriptionStyle,
                    overflow: TextOverflow.ellipsis,
                    maxLines: max(1, (descriptionConstraints.maxHeight / descriptionLineHeight).floor()),
                  ),
                ),
              ),
            ),
          if (showButton) ... [
            if (buttonGap > 0)
              SizedBox(height: buttonGap),
            _TaskButton(
              projectHashId: projectHashId,
              day: startTime,
              title: title,
              style: buttonStyle,
              color: Color.lerp(color, Colors.black, 0.1)!,
            ),
          ]
        ],
      ),
    );
  }
}

/// Hatches the parts of a tile above [durationTop] and below [durationBottom]
class _ExceedingHeightPainter extends CustomPainter {
  static const double _stripeSpacing = 6;

  final double durationTop;
  final double durationBottom;
  final Color color;

  const _ExceedingHeightPainter({
    required this.durationTop,
    required this.durationBottom,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    void hatch(double top, double bottom) {
      if (bottom <= top) {
        return;
      }
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(0, top, size.width, bottom));
      // Diagonal lines, anchored at the top of the tile so stripes of both parts line up
      for (var x = -size.height; x < size.width; x += _stripeSpacing) {
        canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), paint);
      }
      canvas.restore();
    }
    hatch(0, durationTop);
    hatch(durationBottom, size.height);
  }

  @override
  bool shouldRepaint(_ExceedingHeightPainter oldDelegate) =>
      oldDelegate.durationTop != durationTop
          || oldDelegate.durationBottom != durationBottom
          || oldDelegate.color != color;
}

/// Draws a band for each break (with its vertical position in the tile) in the background
class _BreaksPainter extends CustomPainter {
  // Breaks are at least this high, so even short ones are visible
  static const double _minHeight = 2;

  final List<({double top, double bottom})> breaks;
  final Color color;

  const _BreaksPainter({required this.breaks, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (final entry in breaks) {
      final middle = (entry.top + entry.bottom) / 2;
      final height = max(_minHeight, entry.bottom - entry.top);
      canvas.drawRect(Rect.fromLTRB(0, middle - height / 2, size.width, middle + height / 2), paint);
    }
  }

  @override
  bool shouldRepaint(_BreaksPainter oldDelegate) =>
      oldDelegate.color != color || !_sameBreaks(oldDelegate.breaks, breaks);

  static bool _sameBreaks(List<({double top, double bottom})> a, List<({double top, double bottom})> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Button showing the progress of the tasks of [projectHashId] that have begun on [day]. Opens the [TaskListSheet].
class _TaskButton extends ConsumerWidget {
  static const double _topMargin = 12;
  // Default minimum height of a FilledButton
  static const double _minHeight = 40;

  final String projectHashId;
  final DateTime day;
  final String title;
  final TextStyle style;
  final Color color;

  const _TaskButton({
    required this.projectHashId,
    required this.day,
    required this.title,
    required this.style,
    required this.color,
  });

  static double heightFor(TextScaler textScaler, TextStyle style) =>
      max(_minHeight, textScaler.scale(style.fontSize!) * style.height!) + _topMargin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tasks = ref.watch(visibleTasksForProjectProvider((projectHashId: projectHashId, day: normalizeDate(day)))).asData?.value ?? const <Task>[];
    final done = tasks.where((task) => task.isDone).length;

    return Padding(
      padding: const EdgeInsets.only(top: _topMargin),
      child: FilledButton.icon(
        onPressed: () => TaskListSheet.show(context, projectHashId: projectHashId, title: title, day: day),
        icon: Icon(Icons.checklist, color: style.color),
        label: Text(
          tasks.isEmpty ? l10n.noTasks : l10n.tasksDone(done, tasks.length),
          style: style,
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        style: FilledButton.styleFrom(
          backgroundColor: color,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );
  }
}
