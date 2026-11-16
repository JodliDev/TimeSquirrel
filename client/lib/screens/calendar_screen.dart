import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:kalender/kalender.dart';

import '../constants.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/timeblocks_provider.dart';
import '../drawer.dart';
import '../widgets/event_card_tile.dart';
import '../widgets/timeblock_calendar_event.dart';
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


  static Widget _buildEventCardTile(KalenderEvent event) {
    if (event is! TimeblockCalendarEvent) {
      return SizedBox.shrink();
    }
    return EventCardTile(
      startTime: event.start,
      endTime: event.end,
      title: event.project.name,
      description: event.timeblock.description,
      color: event.project.color,
      recurring: event.timeblock.recurrence != recurrenceNone,
      projectId: event.timeblock.projectId,
    );
  }
  static Widget _buildTimeblockTile(BuildContext context, KalenderEvent event, KalenderDateTimeRange tileRange) {
    return _buildEventCardTile(event);
  }

  static Widget _buildFeedbackTile(BuildContext context, KalenderEvent event, Size size) {
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(6),
      color: Colors.transparent,
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: _buildEventCardTile(event),
      ),
    );
  }

  static Widget _buildTileWhenDragging(BuildContext context, KalenderEvent event) {
    return Opacity(
      opacity: 0.35,
      child: _buildEventCardTile(event),
    );
  }

  static Widget _buildDropTargetTile(BuildContext context, KalenderEvent event) {
    Color color = Theme.of(context).colorScheme.primary;
    if (event is TimeblockCalendarEvent) {
      color = event.project.color;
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
            initialDate: event.start,
          );
        }
      },
      onEventChanged: (originalEvent, updatedEvent) async {
        void showError(String message) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(message),
              backgroundColor: Colors.red,
            ),
          );
        }

        if (originalEvent is TimeblockCalendarEvent) {
          final block = originalEvent.timeblock;
          final project = originalEvent.project;
          final oldStart = originalEvent.start.toLocal();
          final oldEnd = originalEvent.end.toLocal();
          // Timeblocks may not span over midnight. When only the start was resized, keep the day of the end.
          final clamped = clampToSingleDay(
            updatedEvent.start.toLocal(),
            updatedEvent.end.toLocal(),
            keepEndDay: updatedEvent.end.toLocal() == oldEnd && updatedEvent.start.toLocal() != oldStart,
          );
          final newStart = clamped.start;
          final newEnd = clamped.end;

          if (!newEnd.isAfter(newStart)) {
            showError(l10n.endTimeMustBeAfterStartTime);
            return;
          }
          // Overrides replace the occurrence on their day, so they can only be moved within that day
          if (block.overrideFor != null && !DateUtils.isSameDay(newStart, block.date)) {
            showError(l10n.exceptionCannotChangeDay);
            return;
          }

          final newDate = newStart.day != oldStart.day
              ? normalizeDate(newStart)
              : normalizeDate(block.date);
          final updated = block.copyWith(
            date: newDate,
            startTime: TimeOfDay.fromDateTime(newStart),
            endTime: TimeOfDay.fromDateTime(newEnd),
          );

          await getTimeblockDb(ref).updateTimeblock(updated);

          if (context.mounted) {
            final timeStr = DateFormat.Hm().format(newStart);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  l10n.movedTimeblock(
                    project.name,
                    DateFormat.MMMd().format(newDate),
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
    final projectsAsync = ref.watch(allProjectsMapProvider);

    timeblocksAsync.whenData((blocks) async {
      _eventsController.setTimeblocks(blocks, projectsAsync.asData?.value ?? {});
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.calendar),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SegmentedButton<CalendarViewType>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.surface,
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
        data: (_) => Row(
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
