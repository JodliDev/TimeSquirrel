import 'dart:async';

import 'package:drift/drift.dart' show Value;
// Kalender is built with flutter/material, whose widgets (e.g. InkWell) look for a flutter/material Material
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as flutter_material show Material, MaterialType;
import 'package:kalender/material.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:kalender/kalender.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/recordings_provider.dart';
import '../providers/timeblocks_provider.dart';
import '../drawer.dart';
import '../widgets/event_card_tile.dart';
import '../widgets/calendar_event.dart';
import '../widgets/recording_dialog.dart';
import '../widgets/timeblock_dialog.dart';

enum CalendarViewType {
  day,
  week,
  month,
}

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> with SingleTickerProviderStateMixin {
  static const _recordingsBodyConfiguration = MultiDayBodyConfiguration(
    eventLayoutStrategy: RecordingsLayoutStrategy(),
  );

  late final KalenderController _calendarController;
  late final CalendarEventsController _eventsController;
  late final TabController _tabController;
  /// Lets running recordings grow while the recordings tab is shown
  late final Timer _refreshTimer;
  bool _showRecordings = false;

  CalendarViewType _currentViewType = CalendarViewType.week;
  late MultiDayViewConfiguration _dayConfig;
  late MultiDayViewConfiguration _weekConfig;
  late MonthViewConfiguration _monthConfig;

  @override
  void initState() {
    super.initState();
    _eventsController = CalendarEventsController();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      final showRecordings = _tabController.index == 1;
      if (showRecordings == _showRecordings) return;
      setState(() {
        _showRecordings = showRecordings;
      });
      _updateShownEvents();
    });
    _refreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_eventsController.showRecordings && _eventsController.hasRunningRecording) {
        _eventsController.refresh();
      }
    });

    final now = DateTime.now();
    final initialHour = now.hour > 2 ? now.hour - 1 : 0;
    final initialTimeOfDay = KalenderTime(hour: initialHour, minute: 0);

    _dayConfig = MultiDayViewConfiguration.singleDay(
      firstDayOfWeek: DateTime.monday,
      initialHeightPerMinute: 1,
      initialTimeOfDay: initialTimeOfDay,
      initialDateTime: now,
      dateResolver: _resolveViewDate,
    );
    _weekConfig = MultiDayViewConfiguration.week(
      firstDayOfWeek: DateTime.monday,
      initialHeightPerMinute: 1,
      initialTimeOfDay: initialTimeOfDay,
      initialDateTime: now,
      dateResolver: _resolveViewDate,
    );
    _monthConfig = MonthViewConfiguration.singleMonth(
      firstDayOfWeek: DateTime.monday,
      initialDateTime: now,
      dateResolver: _resolveViewDate,
    );
    _calendarController = KalenderController(viewConfiguration: _configFor(_currentViewType));
  }

  ViewConfiguration _configFor(CalendarViewType viewType) {
    return switch (viewType) {
      CalendarViewType.day => _dayConfig,
      CalendarViewType.week => _weekConfig,
      CalendarViewType.month => _monthConfig,
    };
  }

  /// Applies the current tab and view to the events that are shown
  void _updateShownEvents() {
    // Kalender only sorts events (which defines their drawing order) when they change.
    // So we change them after the layout strategy of the new tab is in place
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _eventsController.showRecordings = _showRecordings;
        // There is no room to show timeblocks in the background of recordings in the month view
        _eventsController.showTimeblocks = !_showRecordings || _currentViewType != CalendarViewType.month;
      }
    });
  }

  /// When switching views, show today if it is visible in the previous view.
  /// Otherwise keep the date the previous view focused on.
  static FloatingDateTime _resolveViewDate(ViewTransitionContext transition) {
    final today = FloatingDateTime.fromExternal(DateTime.now(), location: transition.location);
    final visibleRange = transition.oldViewController.floatingVisibleRange.value;
    return today.isWithin(visibleRange) ? today : kCarryFocusDate(transition);
  }

  @override
  void dispose() {
    _refreshTimer.cancel();
    _tabController.dispose();
    _calendarController.dispose();
    _eventsController.dispose();
    super.dispose();
  }


  static Widget _buildEventCardTile(KalenderEvent event) {
    if (event is! ProjectCalendarEvent) {
      return const SizedBox.shrink();
    }
    return EventCardTile(
      startTime: event.start,
      endTime: event.end,
      title: event.project.name,
      description: event.description,
      color: event.project.color,
      recurring: event is TimeblockCalendarEvent && event.isRecurring,
      isRecording: event is RecordingCalendarEvent && event.isRunning,
      projectId: event.project.id,
    );
  }

  static Widget _buildTimeblockTile(BuildContext context, KalenderEvent event, KalenderDateTimeRange tileRange) {
    return _buildEventCardTile(event);
  }

  /// In the recordings tab, timeblocks are only shown faintly in the background, while recordings are drawn on top
  static Widget _buildRecordingsTabTile(BuildContext context, KalenderEvent event, KalenderDateTimeRange tileRange) {
    if (event is! TimeblockCalendarEvent) {
      return _buildEventCardTile(event);
    }
    final theme = Theme.of(context);
    final color = event.project.color;
    // Taps go through to the calendar, so a recording can be added on top of the timeblock
    return IgnorePointer(
      child: Container(
        margin: const EdgeInsets.all(1),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        alignment: Alignment.topLeft,
        child: Text(
          event.project.name,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
      ),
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
    if (event is ProjectCalendarEvent) {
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
    if (!details.showStart && !details.showEnd) {
      return const SizedBox();
    }

    const handleHeight = 16.0;
    final hideStart = (handleHeight * 2) > (details.size.height / 2);

    return Stack(
      fit: StackFit.expand,
      children: [
        if (!hideStart && details.showStart)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: handleHeight,
            child: details.startResizeDetector,
          ),
        if (details.showEnd)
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

  Widget _buildKalenderView(BuildContext context) {
    return flutter_material.Material(
      type: flutter_material.MaterialType.transparency,
      child: _buildKalender(context),
    );
  }

  Widget _buildKalender(BuildContext context) {
    return KalenderView(
      eventsController: _eventsController,
      kalenderController: _calendarController,
      callbacks: _createCallbackObj(context),
      interaction: KalenderInteraction(
        allowResizing: true,
        allowRescheduling: true,
        allowHorizontalImpreciseResize: true,
      ),
      components: KalenderComponents(
        multiDayComponents: MultiDayComponents(
          bodyComponents: MultiDayBodyComponents(
            timelineStringBuilder: (context, time) => (time.minute == 0)
                ? time.toTimeOfDay().format(context)
                : '',
          ),
        ),
      ),
      views: [
        MultiDayViewParts(
          body: MultiDayBody(
            configuration: _showRecordings ? _recordingsBodyConfiguration : null,
            tileComponents: TileComponents(
              tileBuilder: _showRecordings ? _buildRecordingsTabTile : _buildTimeblockTile,
              feedbackTileBuilder: _buildFeedbackTile,
              tileWhenDraggingBuilder: _buildTileWhenDragging,
              dropTargetTile: _buildDropTargetTile,
              verticalResizeHandle: _buildVerticalResizeHandle(),
              resizeHandlePositioner: _buildResizeHandles,
            ),
          ),
        ),
        MonthViewParts(
          body: MonthBody(
            // Resizing would let entries span over multiple days
            interaction: KalenderInteraction(
              allowResizing: false,
              allowRescheduling: true,
            ),
            tileComponents: TileComponents(
              tileBuilder: _buildTimeblockTile,
              feedbackTileBuilder: _buildFeedbackTile,
              tileWhenDraggingBuilder: _buildTileWhenDragging,
              dropTargetTile: _buildDropTargetTile,
            ),
          ),
        ),
      ],
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
      ),
    );
  }

  void _showMovedMessage(Project project, DateTime start) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppLocalizations.of(context)!.movedTimeblock(
            project.name,
            DateFormat.MMMd().format(start),
            DateFormat.Hm().format(start),
          ),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// The new range of [originalEvent] after it was changed to [updatedEvent], clamped to a single day.
  /// Shows an error and returns null if the range is empty.
  ({DateTime start, DateTime end})? _changedRange(KalenderEvent originalEvent, KalenderEvent updatedEvent) {
    final oldStart = originalEvent.start.toLocal();
    final oldEnd = originalEvent.end.toLocal();
    // Entries may not span over midnight. When only the start was resized, keep the day of the end.
    final range = clampToSingleDay(
      updatedEvent.start.toLocal(),
      updatedEvent.end.toLocal(),
      keepEndDay: updatedEvent.end.toLocal() == oldEnd && updatedEvent.start.toLocal() != oldStart,
    );
    if (!range.end.isAfter(range.start)) {
      _showError(AppLocalizations.of(context)!.endTimeMustBeAfterStartTime);
      return null;
    }
    return range;
  }

  Future<void> _changeTimeblock(TimeblockCalendarEvent originalEvent, KalenderEvent updatedEvent) async {
    final range = _changedRange(originalEvent, updatedEvent);
    if (range == null) return;

    final block = originalEvent.timeblock;
    // Overrides replace the occurrence on their day, so they can only be moved within that day
    if (block.overrideFor != null && !DateUtils.isSameDay(range.start, block.date)) {
      _showError(AppLocalizations.of(context)!.exceptionCannotChangeDay);
      return;
    }

    final newDate = range.start.day != originalEvent.start.toLocal().day
        ? normalizeDate(range.start)
        : normalizeDate(block.date);
    await getTimeblockDb(ref).updateTimeblock(block.copyWith(
      date: newDate,
      startTime: TimeOfDay.fromDateTime(range.start),
      endTime: TimeOfDay.fromDateTime(range.end),
    ));
    _showMovedMessage(originalEvent.project, combineDateAndTime(newDate, TimeOfDay.fromDateTime(range.start)));
  }

  Future<void> _changeRecording(RecordingCalendarEvent originalEvent, KalenderEvent updatedEvent) async {
    final range = _changedRange(originalEvent, updatedEvent);
    if (range == null) return;

    if (range.start.isAfter(DateTime.now())) {
      _showError(AppLocalizations.of(context)!.startTimeMustNotBeInFuture);
      return;
    }

    final recording = originalEvent.recording;
    await getRecordingDb(ref).updateRecording(recording.copyWith(
      date: normalizeDate(range.start),
      startTime: TimeOfDay.fromDateTime(range.start),
      // A running recording keeps running
      endTime: Value(originalEvent.isRunning ? null : TimeOfDay.fromDateTime(range.end)),
    ));
    _showMovedMessage(originalEvent.project, range.start);
  }

  KalenderCallbacks _createCallbackObj(BuildContext context) {
    return KalenderCallbacks(
      onEventTapped: (event) {
        if (event is TimeblockCalendarEvent) {
          // In the recordings tab, only recordings are clickable
          if (_showRecordings) return;
          TimeblockDialog.show(
            context,
            initialBlock: event.timeblock,
            initialDate: event.start,
          );
        }
        else if (event is RecordingCalendarEvent) {
          RecordingDialog.show(context, event.recording);
        }
      },
      onEventChanged: (originalEvent, updatedEvent) async {
        if (originalEvent is TimeblockCalendarEvent) {
          await _changeTimeblock(originalEvent, updatedEvent);
        }
        else if (originalEvent is RecordingCalendarEvent) {
          await _changeRecording(originalEvent, updatedEvent);
        }
      },
      onTapped: (date) {
        if (_showRecordings) {
          RecordingDialog.showAdd(context, date);
        }
        else {
          TimeblockDialog.show(
            context,
            initialDate: date,
            initialStartTime: TimeOfDay.fromDateTime(date),
          );
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final timeblocksAsync = ref.watch(allTimeblocksProvider);
    final projectsAsync = ref.watch(allProjectsMapProvider);
    final recordingsAsync = ref.watch(allRecordingsProvider);

    timeblocksAsync.whenData((blocks) async {
      _eventsController.setTimeblocks(blocks, projectsAsync.asData?.value ?? {});
    });
    recordingsAsync.whenData((recordings) {
      _eventsController.setRecordings(recordings, projectsAsync.asData?.value ?? {});
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.calendar),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: l10n.timeblocks),
            Tab(text: l10n.recordings),
          ],
        ),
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
                ButtonSegment<CalendarViewType>(
                  value: CalendarViewType.month,
                  label: Text(l10n.month),
                  icon: const Icon(Icons.calendar_view_month_outlined, size: 16),
                ),
              ],
              selected: {_currentViewType},
              onSelectionChanged: (selected) {
                if (selected.isNotEmpty) {
                  setState(() {
                    _currentViewType = selected.first;
                  });
                  _calendarController.viewConfiguration = _configFor(_currentViewType);
                  _updateShownEvents();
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
              Expanded(child: _buildKalenderView(context)),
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
    );
  }
}
