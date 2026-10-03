import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:kalender/kalender.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/timeblocks_provider.dart';
import '../drawer.dart';
import 'calendar/timeblock_calendar_event.dart';
import '../widgets/timeblock_dialog.dart';

enum CalendarViewType {
  day,
  week,
}

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  late final KalenderController _calendarController;
  late final LazyRecurrenceEventsController _eventsController;

  CalendarViewType _currentViewType = CalendarViewType.week;
  late MultiDayViewConfiguration _dayConfig;
  late MultiDayViewConfiguration _weekConfig;
  late ViewConfiguration _viewConfiguration;

  @override
  void initState() {
    super.initState();
    _calendarController = KalenderController();
    _eventsController = LazyRecurrenceEventsController();

    final now = DateTime.now();
    final initialHour = now.hour > 2 ? now.hour - 1 : 0;
    final initialTimeOfDay = KalenderTime(hour: initialHour, minute: 0);

    _dayConfig = MultiDayViewConfiguration.singleDay(
      firstDayOfWeek: DateTime.monday,
      initialTimeOfDay: initialTimeOfDay,
        initialDateTime: now
    );
    _weekConfig = MultiDayViewConfiguration.week(
      firstDayOfWeek: DateTime.monday,
      initialTimeOfDay: initialTimeOfDay,
        initialDateTime: now
    );
    _viewConfiguration = _currentViewType == CalendarViewType.day
        ? _dayConfig
        : _weekConfig;
  }

  @override
  void dispose() {
    _calendarController.dispose();
    _eventsController.dispose();
    super.dispose();
  }

  static Widget _buildTimeblockTile(BuildContext context, KalenderEvent event, KalenderDateTimeRange tileRange) {
    return _TimeblockTileContent(
      event: event,
      isFeedback: false,
    );
  }

  static Widget _buildFeedbackTile(BuildContext context, KalenderEvent event, Size size) {
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(6),
      color: Colors.transparent,
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: _TimeblockTileContent(
          event: event,
          isFeedback: true,
        ),
      ),
    );
  }

  static Widget _buildTileWhenDragging(BuildContext context, KalenderEvent event) {
    return Opacity(
      opacity: 0.35,
      child: _TimeblockTileContent(
        event: event,
        isFeedback: false,
      ),
    );
  }

  static Widget _buildDropTargetTile(BuildContext context, KalenderEvent event) {
    Color color = Theme.of(context).colorScheme.primary;
    if (event is TimeblockCalendarEvent) {
      color = event.timeblock.color ?? color;
    }
    return Container(
      margin: const EdgeInsets.all(1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: color,
          width: 1.5,
        ),
      ),
    );
  }

  static Widget _buildVerticalResizeHandle() {
    return Container(
      height: 16,
      alignment: Alignment.center,
      color: Colors.transparent,
      child: Container(
        width: 32,
        height: 4,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(2),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _buildResizeHandles(BuildContext context, ResizeHandleDetails details) {
    if (!details.showStart() && !details.showEnd()) {
      return const SizedBox();
    }

    const handleHeight = 16.0;
    final hideStart = (handleHeight * 2) > (details.size.height / 2);

    return Stack(
      fit: StackFit.expand,
      children: [
        if (!hideStart && details.showStart())
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: handleHeight,
            child: details.startResizeDetector,
          ),
        if (details.showEnd())
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: handleHeight,
            child: details.endResizeDetector,
          ),
      ],
    );
  }

  KalenderCallbacks _createCallbackObj(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return KalenderCallbacks(
      onEventTapped: (event) {
        if (event is TimeblockCalendarEvent) {
          TimeblockDialog.show(
            context,
            initialBlock: event.timeblock,
            initialDate: event.timeblock.date,
          );
        }
      },
      onEventChanged: (originalEvent, updatedEvent) async {
        if (originalEvent is TimeblockCalendarEvent) {
          final block = originalEvent.timeblock;
          final oldStart = originalEvent.start.toLocal();
          final newStart = updatedEvent.start.toLocal();
          final newEnd = updatedEvent.end.toLocal();
          final newDate = newStart.day != oldStart.day
              ? DateTime(newStart.year, newStart.month, newStart.day)
              : DateTime(block.date.year, block.date.month, block.date.day);
          final newStartTime = DateTime(
            newDate.year,
            newDate.month,
            newDate.day,
            newStart.hour,
            newStart.minute,
          );
          final newEndTime = DateTime(
            newDate.year,
            newDate.month,
            newDate.day,
            newEnd.hour,
            newEnd.minute,
          );

          final updated = block.copyWith(
            date: newDate,
            startTime: newStartTime,
            endTime: newEndTime,
          );

          await ref.read(timeblocksNotifierProvider).updateTimeblock(updated);

          if (context.mounted) {
            final timeStr = DateFormat('hh:mm a').format(newStartTime);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  l10n.movedTimeblock(
                    block.title.isEmpty ? l10n.timeblock : block.title,
                    DateFormat('MMM d').format(newDate),
                    timeStr,
                  ),
                ),
                duration: const Duration(seconds: 2),
              ),
            );
          }
        }
      },
      onTapped: (date) {
        TimeblockDialog.show(
          context,
          initialDate: date,
          initialStartTime: TimeOfDay.fromDateTime(date),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final timeblocksAsync = ref.watch(allTimeblocksProvider);

    timeblocksAsync.whenData((blocks) {
      _eventsController.setTimeblocks(blocks);
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.calendar),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SegmentedButton<CalendarViewType>(
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              segments: [
                ButtonSegment<CalendarViewType>(
                  value: CalendarViewType.day,
                  label: Text(l10n.day),
                  icon: const Icon(Icons.view_day_outlined, size: 16),
                ),
                ButtonSegment<CalendarViewType>(
                  value: CalendarViewType.week,
                  label: Text(l10n.week),
                  icon: const Icon(Icons.view_week_outlined, size: 16),
                ),
              ],
              selected: {_currentViewType},
              onSelectionChanged: (selected) {
                if (selected.isNotEmpty) {
                  setState(() {
                    _currentViewType = selected.first;
                    _viewConfiguration = _currentViewType == CalendarViewType.day
                        ? _dayConfig
                        : _weekConfig;
                  });
                }
              },
            ),
          ),
          IconButton(
            icon: const Icon(Icons.today),
            tooltip: l10n.jumpToToday,
            onPressed: () {
              _calendarController.jumpToDate(DateTime.now());
            },
          ),
        ],
      ),
      drawer: const CategoriesDrawer(),
      body: timeblocksAsync.when(
        data: (_) => Expanded(
            child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  IconButton(
                    splashRadius: 16.0,
                    padding: EdgeInsetsGeometry.zero,
                    onPressed: () {
                      _calendarController.animateToPreviousPage();
                    },
                    icon: const Icon(Icons.arrow_left_rounded, size: 32.0),
                  ),
                  Expanded(
                      child: KalenderView(
                        eventsController: _eventsController,
                        kalenderController: _calendarController,
                        viewConfiguration: _viewConfiguration,
                        callbacks: _createCallbackObj(context),
                        header: const KalenderHeader(),
                        body: KalenderBody(
                          interaction: KalenderInteraction(
                            allowResizing: true,
                            allowRescheduling: true,
                            allowHorizontalImpreciseResize: true,
                          ),
                          multiDayTileComponents: TileComponents(
                            tileBuilder: _buildTimeblockTile,
                            feedbackTileBuilder: _buildFeedbackTile,
                            tileWhenDraggingBuilder: _buildTileWhenDragging,
                            dropTargetTile: _buildDropTargetTile,
                            verticalResizeHandle: _buildVerticalResizeHandle(),
                            resizeHandlePositioner: _buildResizeHandles,
                          ),
                        ),
                      )
                  ),
                  IconButton(
                    splashRadius: 16.0,
                    padding: EdgeInsetsGeometry.zero,
                    onPressed: () {
                      _calendarController.animateToNextPage();
                    },
                    icon: const Icon(Icons.arrow_right_rounded, size: 32.0),
                  ),
              ]
            )
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text(l10n.errorPrefix(err.toString()))),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          final visibleRange = _calendarController.visibleDateTimeRange.value;
          final initialDate = visibleRange?.start.toLocal() ?? DateTime.now();
          TimeblockDialog.show(
            context,
            initialDate: initialDate,
            initialStartTime: TimeOfDay.now(),
          );
        },
        icon: const Icon(Icons.add),
        label: Text(l10n.addTimeblock),
      ),
    );
  }
}

class _TimeblockTileContent extends StatelessWidget {
  final KalenderEvent event;
  final bool isFeedback;

  const _TimeblockTileContent({
    required this.event,
    this.isFeedback = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final block = event is TimeblockCalendarEvent
        ? (event as TimeblockCalendarEvent).timeblock
        : null;

    final blockColor = block?.color ?? theme.colorScheme.primary;
    final isDarkColor = ThemeData.estimateBrightnessForColor(blockColor) == Brightness.dark;
    final textColor = isDarkColor ? Colors.white : Colors.black87;
    final subtextColor = isDarkColor
        ? Colors.white.withValues(alpha: 0.85)
        : Colors.black.withValues(alpha: 0.7);

    final timeFormat = DateFormat('h:mm a');
    final start = event.start.toLocal();
    final end = event.end.toLocal();
    final startStr = timeFormat.format(start);
    final endStr = timeFormat.format(end);

    final title = block?.title.isNotEmpty == true
        ? block!.title
        : AppLocalizations.of(context)?.timeblock ?? 'Timeblock';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 1, vertical: 1),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: blockColor.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: blockColor,
          width: 1,
        ),
        boxShadow: isFeedback
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 6,
                  offset: const Offset(0, 3),
                )
              ]
            : [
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
              if (block?.recurrence != null && block!.recurrence!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child: Icon(
                    Icons.repeat,
                    size: 11,
                    color: subtextColor,
                  ),
                ),
            ],
          ),
          Text(
            '$startStr - $endStr',
            style: TextStyle(
              color: subtextColor,
              fontSize: 10,
            ),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ],
      ),
    );
  }
}
