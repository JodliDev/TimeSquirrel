import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:intl/intl.dart';
import 'package:kalender/kalender.dart';
import 'package:material_ui/material_ui.dart';

/// Space that events leave free on both sides of the center of a day with a [CenterTimeline]
const double kCenterTimelineGap = 34;

const double _badgeWidth = 54;
const double _badgeHeight = 22;

/// Overlay of the hour lines of a day column of the calendar with a vertical line in its center that carries the hours
class CenterTimeline extends StatelessWidget {
  final KalenderTimeRange timeOfDayRange;
  final double heightPerMinute;

  const CenterTimeline({super.key, required this.timeOfDayRange, required this.heightPerMinute});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spineColor = theme.colorScheme.outlineVariant.withValues(alpha: 0.6);
    final hourFormat = DateFormat.Hm();
    final startHour = timeOfDayRange.start.hour;
    // The range ends at the last minute of an hour (e.g. 23:59)
    final endHour = timeOfDayRange.end.hour + 1;

    return LayoutBuilder(
      builder: (context, constraints) {
        final centerX = constraints.maxWidth / 2;
        final height = constraints.maxHeight;
        double yOf(int hour, [int minute = 0]) => ((hour - startHour) * 60 + minute) * heightPerMinute;

        return IgnorePointer(
          child: Stack(
            children: [
              // Vertical center spine line
              Positioned(
                top: 0,
                bottom: 0,
                left: centerX - 1,
                width: 2,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        spineColor.withValues(alpha: 0.2),
                        spineColor,
                        spineColor,
                        spineColor.withValues(alpha: 0.2),
                      ],
                    ),
                  ),
                ),
              ),
              for (var hour = startHour; hour <= endHour; hour++) ...[
                // Half-hour tick marker
                if (hour < endHour)
                  Positioned(
                    top: yOf(hour, 30),
                    left: centerX - 8,
                    width: 16,
                    child: Container(
                      height: 1,
                      color: spineColor.withValues(alpha: 0.7),
                    ),
                  ),
                // Center hour marker badge. The ones at the top and bottom edge are moved into the day
                Positioned(
                  top: min(max(0.0, yOf(hour) - _badgeHeight / 2), max(0.0, height - _badgeHeight)),
                  left: centerX - _badgeWidth / 2,
                  width: _badgeWidth,
                  height: _badgeHeight,
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(_badgeHeight / 2),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 2,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Text(
                      hourFormat.format(DateTime(2026, 1, 1, hour % 24)),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Line at the current time across a day column of the calendar, with the time in a badge on a [CenterTimeline]
class CenterTimeIndicator extends StatefulWidget {
  final KalenderTimeRange timeOfDayRange;
  final double heightPerMinute;

  const CenterTimeIndicator({super.key, required this.timeOfDayRange, required this.heightPerMinute});

  @override
  State<CenterTimeIndicator> createState() => _CenterTimeIndicatorState();
}

class _CenterTimeIndicatorState extends State<CenterTimeIndicator> {
  /// Moves the indicator and updates the shown time (with seconds)
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = clock.now();
    final start = widget.timeOfDayRange.start;
    final minutes = (now.hour - start.hour) * 60 + (now.minute - start.minute) + now.second / 60;
    final dayMinutes = widget.timeOfDayRange.duration.inMinutes;
    if (minutes < 0 || minutes > dayMinutes) {
      return const SizedBox.shrink();
    }
    final y = minutes * widget.heightPerMinute;
    final accentColor = Theme.of(context).colorScheme.error;

    // Only shows the time: the events below it stay tappable
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final centerX = constraints.maxWidth / 2;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              // Horizontal line across the day
              Positioned(
                left: 0,
                right: 0,
                top: y - 1,
                height: 2,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        accentColor.withValues(alpha: 0.1),
                        accentColor,
                        accentColor,
                        accentColor.withValues(alpha: 0.1),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: accentColor.withValues(alpha: 0.35),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
              // The current time on the center line, replacing its hour badges
              Positioned(
                left: centerX - 28,
                top: y - 12,
                width: 56,
                height: 24,
                child: Container(
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white, width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: accentColor.withValues(alpha: 0.5),
                        blurRadius: 6,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      DateFormat.Hms().format(now),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
