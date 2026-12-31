import 'package:clock/clock.dart';
import 'dart:async';
import 'dart:math';

import 'package:drift/drift.dart' show Value;
// Kalender is built with flutter/material, whose widgets (e.g. InkWell) look for a flutter/material Material
import 'package:flutter/material.dart' as flutter_material show Material, MaterialType;
import 'package:kalender/material.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:kalender/kalender.dart';
import 'package:time_squirrel_client/widgets/task_list_sheet.dart';

import '../database/database.dart';
import '../database/timeblock/timeblock_dao.dart';
import '../floating_notification/floating_notification_provider.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../wall_time.dart';
import '../providers/projects_provider.dart';
import '../providers/calendar_time_request_provider.dart';
import '../providers/recordings_provider.dart';
import '../providers/timeblocks_provider.dart';
import 'team_screen.dart';
import '../drawer.dart';
import '../widgets/center_timeline.dart';
import '../widgets/drag_scroll_trigger.dart';
import '../widgets/event_card_tile.dart';
import '../widgets/recording_controls.dart';
import '../widgets/calendar_event.dart';
import '../widgets/recording_dialog.dart';
import '../widgets/timeblock_dialog.dart';
import '../widgets/team_permission.dart';
import '../widgets/error_dialog.dart';

enum CalendarViewType {
  day,
  week,
  month,
}

/// Shows all timeblocks in the planning tab and the recordings of this user, or (if [member] is given) the recordings
/// of a team member in the recording tab.
/// The day view of the recording tab shows the timeblocks and recordings on both sides of a [CenterTimeline].
/// The own recording tab has [RecordingControls] floating over it.
class HomeScreen extends ConsumerStatefulWidget {
  static const memberPath = 'calendar/:userId';

  /// The team member whose recordings are shown. Null for the own calendar
  final TeamMember? member;

  const HomeScreen({super.key, this.member});

  /// The location of the calendar of [member] (see [memberPath] and [TeamScreen.path])
  static String memberLocation(TeamMember member) => Uri(
        path: '${TeamScreen.path}/calendar/${member.userId}',
        queryParameters: {'label': member.userLabel},
      ).toString();

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with TickerProviderStateMixin {
  /// Below this width, the view options are shown in a drop down instead of a [SegmentedButton]
  static const _compactWidth = 600.0;

  /// Keeps short events tappable. [EventCardTile] marks the part of a tile that exceeds its duration
  static const _minimumTileHeight = 24.0;

  /// Height of a minute in the day and week views
  static const _heightPerMinute = 1.0;

  /// The scroll view of kalender never scrolls, as [_buildDayScrollView] shows it in full height.
  /// Clamping, because kalender still tries to scroll it when an entry is dragged to its top or bottom
  static const _bodyScrollPhysics = NeverScrollableScrollPhysics(parent: ClampingScrollPhysics());

  static const _bodyConfiguration = MultiDayBodyConfiguration(
    minimumTileHeight: _minimumTileHeight,
    scrollPhysics: _bodyScrollPhysics,
  );

  static const _recordingsBodyConfiguration = MultiDayBodyConfiguration(
    eventLayoutStrategy: RecordingsLayoutStrategy(),
    minimumTileHeight: _minimumTileHeight,
    scrollPhysics: _bodyScrollPhysics,
  );

  static const _centerTimelineBodyConfiguration = MultiDayBodyConfiguration(
    eventLayoutStrategy: RecordingsLayoutStrategy(centerGap: kCenterTimelineGap),
    minimumTileHeight: _minimumTileHeight,
    scrollPhysics: _bodyScrollPhysics,
  );

  /// Distance of the floating page buttons from the top corners of the calendar
  static const _pageButtonInset = 4.0;

  /// Horizontal space of a floating page button with its distance to the edge
  static const _pageButtonSpace = 32 + 2 * _pageButtonInset;

  /// How long before the current time the day and week views start when they are opened, when jumping to today and
  /// while they follow the current time (see [_scrollToNow])
  static const _nowDistanceFromTop = Duration(hours: 1);

  /// The day and week views only follow the current time while the time at their top is at most this far from where
  /// [_scrollToNow] puts it, so they stay where they are once the user scrolled away
  static const _followNowTolerance = Duration(minutes: 60);

  late final KalenderController _calendarController;
  bool _isControllerCreated = false;
  /// Scrolls the day and week views (see [_buildDayScrollView])
  late final ScrollController _dayScrollController;
  late final CalendarEventsController _eventsController;
  late final TabController _tabController;
  /// How far the [RecordingControls] are collapsed (see [RecordingControls.collapse])
  late final AnimationController _recordingControlsCollapse;
  /// Lets running recordings grow while the recordings tab is shown
  late final Timer _refreshTimer;
  /// The own home screen starts with the recording tab, the calendar of a team member with the planning tab
  /// The home screen starts with the planning tab, or the tab that was selected last (see [_restoreTab])
  bool _showRecordings = false;

  /// Values of [SettingsKey.homeTab]
  static const _planningTab = 'planning';
  static const _recordingTab = 'recording';

  /// Set in [didChangeDependencies], depending on the screen size and locale
  late CalendarViewType _currentViewType;
  late MultiDayViewConfiguration _dayConfig;
  late MultiDayViewConfiguration _weekConfig;
  late MonthViewConfiguration _monthConfig;

  @override
  void initState() {
    super.initState();
    _eventsController = CalendarEventsController()..showRecordings = _showRecordings;
    _dayScrollController = ScrollController(initialScrollOffset: _scrollOffsetOf(_topTimeFor(clock.now())));
    _tabController = TabController(length: 2, vsync: this);
    _recordingControlsCollapse = AnimationController(vsync: this, duration: const Duration(milliseconds: 250));
    _tabController.addListener(() {
      final showRecordings = _tabController.index == 1;
      if (showRecordings == _showRecordings) return;
      setState(() {
        _showRecordings = showRecordings;
      });
      _updateShownEvents();
      if (widget.member == null) {
        unawaited(ref.read(AppDatabase.provider).settingsDao
            .saveString(SettingsKey.homeTab, showRecordings ? _recordingTab : _planningTab));
      }
    });
    if (widget.member == null) {
      _restoreTab();
    }
    _refreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_eventsController.showRecordings && _eventsController.hasRunningRecording) {
        _eventsController.refresh();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The locale (for the first day of the week) and the screen size are not available in initState.
    // The configurations are recreated when the locale changes. Only the start view depends on the screen size,
    // so the controller is only created once
    final firstDayOfWeek = firstDayOfWeekOf(context);
    if (!_isControllerCreated) {
      _isControllerCreated = true;
      _createViewConfigurations(firstDayOfWeek);
      // The own home screen starts with the day view (with the center timeline in the recording tab)
      _currentViewType = widget.member == null || isCompactWidth(context) ? CalendarViewType.day : CalendarViewType.week;
      _calendarController = KalenderController(viewConfiguration: _configFor(_currentViewType));
    }
    else if (firstDayOfWeek != _weekConfig.firstDayOfWeek) {
      _createViewConfigurations(firstDayOfWeek);
      _calendarController.viewConfiguration = _configFor(_currentViewType);
    }
  }

  /// Creates the configurations of all views, with weeks starting on [firstDayOfWeek] (as [DateTime.weekday])
  void _createViewConfigurations(int firstDayOfWeek) {
    final now = clock.now();
    // Not scrolled by kalender (see [_buildDayScrollView])
    const initialTimeOfDay = KalenderTime(hour: 0, minute: 0);

    _dayConfig = MultiDayViewConfiguration.singleDay(
      firstDayOfWeek: firstDayOfWeek,
      initialHeightPerMinute: _heightPerMinute,
      initialTimeOfDay: initialTimeOfDay,
      initialDateTime: now,
      dateResolver: _resolveViewDate,
    );
    _weekConfig = MultiDayViewConfiguration.week(
      firstDayOfWeek: firstDayOfWeek,
      initialHeightPerMinute: _heightPerMinute,
      initialTimeOfDay: initialTimeOfDay,
      initialDateTime: now,
      dateResolver: _resolveViewDate,
    );
    _monthConfig = MonthViewConfiguration.singleMonth(
      firstDayOfWeek: firstDayOfWeek,
      initialDateTime: now,
      dateResolver: _resolveViewDate,
    );
  }

  ViewConfiguration _configFor(CalendarViewType viewType) {
    return switch (viewType) {
      CalendarViewType.day => _dayConfig,
      CalendarViewType.week => _weekConfig,
      CalendarViewType.month => _monthConfig,
    };
  }

  /// Selects the tab of the own home screen that was selected last (see [SettingsKey.homeTab])
  Future<void> _restoreTab() async {
    final tab = await ref.read(AppDatabase.provider).settingsDao.loadString(SettingsKey.homeTab);
    // Unless the user already switched the tab while it was loading
    if (mounted && tab == _recordingTab && _tabController.index == 0 && !_tabController.indexIsChanging) {
      _tabController.index = 1;
    }
  }

  /// Whether the day view of the recording tab with the [CenterTimeline] is shown
  bool get _showsCenterTimeline => _showRecordings && _currentViewType == CalendarViewType.day;

  /// Button to the previous or next page of the calendar, floating in the top corners of the calendar
  Widget _buildPageButton({required bool next}) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.88),
      shape: CircleBorder(side: BorderSide(color: theme.colorScheme.outlineVariant)),
      elevation: 2,
      child: IconButton(
        tooltip: next ? l10n.nextPage : l10n.previousPage,
        onPressed: next ? _calendarController.animateToNextPage : _calendarController.animateToPreviousPage,
        icon: Icon(next ? Icons.arrow_right_rounded : Icons.arrow_left_rounded, size: 28),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 32, height: 32),
        style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      ),
    );
  }

  /// The time shown at the top of the day and week views so they show [now]: [_nowDistanceFromTop] before [now], but
  /// not before the start of its day
  static DateTime _topTimeFor(DateTime now) {
    final top = now.subtract(_nowDistanceFromTop);
    final startOfDay = normalizeDate(now);
    return top.isBefore(startOfDay) ? startOfDay : top;
  }

  /// The offset of [_dayScrollController] with the time of day of [time] at the top
  static double _scrollOffsetOf(DateTime time) => (time.hour * 60 + time.minute) * _heightPerMinute;

  /// Scrolls the day or week view so its top is at [_topTimeFor] the current time.
  /// Without [follow], today is shown first. With [follow], the view is only scrolled while it shows today, the user is
  /// not scrolling and the time at its top is within [_followNowTolerance] of the target, so the calendar stays where
  /// the user scrolled to.
  Future<void> _scrollToNow({bool follow = false}) async {
    final now = clock.now();
    final top = _topTimeFor(now);
    if (follow) {
      if (!_dayScrollController.hasClients) return;
      final visibleRange = _calendarController.visibleDateTimeRange.value;
      if (now.isBefore(visibleRange.start) || !now.isBefore(visibleRange.end)) return;
      final position = _dayScrollController.position;
      if (position.isScrollingNotifier.value) return;
      final distance = (_scrollOffsetOf(top) - position.pixels).abs();
      if (distance == 0 || distance > _followNowTolerance.inMinutes * _heightPerMinute) return;
    }
    await _animateToTop(top);
  }

  /// Shows the day of [top] and scrolls the day or week view so [top] is at its top
  Future<void> _animateToTop(DateTime top) async {
    await _calendarController.animateToDate(top);
    await _animateToScrollOffset(_scrollOffsetOf(top), const Duration(milliseconds: 300));
  }

  /// Scrolls the day or week view to [offset], or as far as it can scroll
  Future<void> _animateToScrollOffset(double offset, Duration duration) async {
    if (!_dayScrollController.hasClients) return;
    final position = _dayScrollController.position;
    await position.animateTo(
      offset.clamp(position.minScrollExtent, position.maxScrollExtent),
      duration: duration,
      curve: Curves.easeInOut,
    );
  }

  /// Shows the day view at [time], as requested with [calendarTimeRequestProvider]
  Future<void> _showRequestedTime(DateTime time) async {
    if (!mounted || ref.read(calendarTimeRequestProvider) != time) return;
    ref.read(calendarTimeRequestProvider.notifier).clear();
    if (_currentViewType != CalendarViewType.day) {
      _changeViewType(CalendarViewType.day);
      // The calendar can only scroll once the day view is built
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    await _animateToTop(_topTimeFor(time));
  }

  bool isCompactWidth(BuildContext context) {
    return MediaQuery.sizeOf(context).width < _compactWidth;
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
    final today = FloatingDateTime.fromExternal(clock.now(), location: transition.location);
    final visibleRange = transition.oldViewController.floatingVisibleRange.value;
    return today.isWithin(visibleRange) ? today : kCarryFocusDate(transition);
  }

  @override
  void dispose() {
    _refreshTimer.cancel();
    _tabController.dispose();
    _recordingControlsCollapse.dispose();
    _calendarController.dispose();
    _dayScrollController.dispose();
    _eventsController.dispose();
    super.dispose();
  }


  static Widget _buildEventCardTile(KalenderEvent event, {TileTimeSpan? timeSpan, bool interactive = false}) {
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
      projectHashId: event.project.syncIdHash,
      timeSpan: timeSpan,
      interactive: interactive,
      breaks: event is RecordingCalendarEvent ? event.recording.breakIntervals.toList() : const [],
    );
  }

  /// Where [event] lies in the day column of [tileRange]. Only available inside a [MultiDayBody]
  static TileTimeSpan _timeSpanOf(BuildContext context, KalenderEvent event, KalenderDateTimeRange tileRange) {
    final heightPerMinute = KalenderScope.heightPerMinuteOf(context);
    double offsetOf(DateTime time) => time.difference(tileRange.start).inSeconds * heightPerMinute / 60;
    final start = event.start.isBefore(tileRange.start) ? tileRange.start : event.start;
    final end = event.end.isAfter(tileRange.end) ? tileRange.end : event.end;
    final top = offsetOf(start);
    return (top: top, height: offsetOf(end) - top, dayHeight: offsetOf(tileRange.end));
  }

  static Widget _buildTimeblockTile(BuildContext context, KalenderEvent event, KalenderDateTimeRange tileRange) {
    return _buildEventCardTile(event);
  }

  static Widget _buildDayTimeblockTile(BuildContext context, KalenderEvent event, KalenderDateTimeRange tileRange) {
    return _buildEventCardTile(event, timeSpan: _timeSpanOf(context, event, tileRange));
  }

  /// Next to the [CenterTimeline], timeblocks and recordings are shown alike. The own ones show their time on hover and
  /// a button to their tasks.
  Widget _buildCenterTimelineTile(BuildContext context, KalenderEvent event, KalenderDateTimeRange tileRange) {
    return _buildEventCardTile(
      event,
      timeSpan: _timeSpanOf(context, event, tileRange),
      interactive: widget.member == null,
    );
  }

  /// In the recordings tab, timeblocks are only shown faintly in the background, while recordings are drawn on top
  static Widget _buildRecordingsTabTile(BuildContext context, KalenderEvent event, KalenderDateTimeRange tileRange) {
    if (event is! TimeblockCalendarEvent) {
      return _buildEventCardTile(event, timeSpan: _timeSpanOf(context, event, tileRange));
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
    // Without the bridge, kalender uses the default (light) flutter/material theme instead of ours
    return MaterialUiCompatibilityBridge(
      child: flutter_material.Material(
        type: flutter_material.MaterialType.transparency,
        child: _buildKalender(context),
      ),
    );
  }

  /// Header of the day views: their date, centered (between the floating buttons to the previous and next day).
  /// Kalender would show the date in its timeline gutter, which is hidden next to the [CenterTimeline].
  /// It replaces the lane of the multi-day events, which are never shown: entries do not span over midnight
  Widget _buildDayHeader(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder(
      valueListenable: _calendarController.visibleDateTimeRange,
      builder: (context, range, _) {
        final isToday = DateUtils.isSameDay(range.start, clock.now());
        return Padding(
          // Leaves room for the floating page buttons
          padding: const EdgeInsets.symmetric(horizontal: _pageButtonSpace, vertical: 6),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: isToday
                  ? ShapeDecoration(
                      color: theme.colorScheme.primary,
                      shape: const StadiumBorder(),
                    )
                  : null,
              child: Text(
                DateFormat.yMMMEd().format(range.start),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: isToday ? theme.colorScheme.onPrimary : null,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Shows the [body] of the day and week views in full height and scrolls it from the outside.
  /// Unlike the scroll view of kalender, this allows empty space below the end of the day, so the current time can be
  /// at the same position until midnight (see [_scrollToNow]).
  Widget _buildDayScrollView(Widget body) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportHeight = constraints.maxHeight;
        return Stack(
          children: [
            Positioned.fill(
              child: Scrollbar(
                controller: _dayScrollController,
                child: SingleChildScrollView(
                  // Keeps the scroll position while the month view is shown
                  key: const PageStorageKey('dayScrollView'),
                  controller: _dayScrollController,
                  child: Column(
                    children: [
                      SizedBox(height: Duration.minutesPerDay * _heightPerMinute, child: body),
                      _buildSpaceBelowDay(
                        context,
                        max(0, viewportHeight - _nowDistanceFromTop.inMinutes * _heightPerMinute),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(top: 0, left: 0, right: 0, child: _buildDragScrollTrigger(viewportHeight, down: false)),
            Positioned(bottom: 0, left: 0, right: 0, child: _buildDragScrollTrigger(viewportHeight, down: true)),
          ],
        );
      },
    );
  }

  /// The empty space below the end of the day. It is not part of kalender, so it changes the page itself when swiping
  Widget _buildSpaceBelowDay(BuildContext context, double height) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // The same devices that can swipe the pages of kalender
      supportedDevices: ScrollConfiguration.of(context).dragDevices,
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity < 0) _calendarController.animateToNextPage();
        if (velocity > 0) _calendarController.animateToPreviousPage();
      },
      child: SizedBox(width: double.infinity, height: height),
    );
  }

  /// Area at the top or bottom edge of the day and week views that scrolls them while an entry is dragged over it.
  /// Replaces the ones of kalender, which are at the start and end of the day instead of the visible edges
  Widget _buildDragScrollTrigger(double viewportHeight, {required bool down}) {
    const configuration = ScrollTriggerConfiguration.defaultConfiguration();
    return DragScrollTrigger(
      height: viewportHeight / 20,
      delay: configuration.triggerDelay,
      onTrigger: () {
        if (!_dayScrollController.hasClients) return;
        final amount = viewportHeight / 2.5;
        _animateToScrollOffset(
          _dayScrollController.offset + (down ? amount : -amount),
          configuration.animationDuration,
        );
      },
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
          // No week number: the button to the previous page floats there (see [_buildPageButton]).
          // (The day views have their own header, see [_buildDayHeader])
          headerComponents: MultiDayHeaderComponents(
            weekNumberBuilder: (context, range) => const SizedBox.shrink(),
          ),
          bodyComponents: _showsCenterTimeline
              ? MultiDayBodyComponents(
                  // The hours are shown on the [CenterTimeline] instead
                  timelineWidth: (context, timeOfDayRange) => 0,
                  // Kalender paints the hour lines above the day cells, so the [CenterTimeline] is drawn over the
                  // hour lines instead of as a day cell to keep its hour badges above them.
                  // (There is only one day in this view, so it does not need to follow the days)
                  hourLines: (context, heightPerMinute, timeOfDayRange) => Stack(
                    fit: StackFit.expand,
                    children: [
                      HourLines(heightPerMinute: heightPerMinute, timeOfDayRange: timeOfDayRange),
                      CenterTimeline(timeOfDayRange: timeOfDayRange, heightPerMinute: heightPerMinute),
                    ],
                  ),
                  timeIndicator: (context, timeOfDayRange, heightPerMinute, location) => CenterTimeIndicator(
                    timeOfDayRange: timeOfDayRange,
                    heightPerMinute: heightPerMinute,
                  ),
                )
              : MultiDayBodyComponents(
                  timelineStringBuilder: (context, time) => (time.minute == 0)
                      ? time.toTimeOfDay().format(context)
                      : '',
                ),
        ),
        monthComponents: MonthComponents(
          headerComponents: MonthHeaderComponents(
            weekDayHeaderStringBuilder: (context, date) => DateFormat.E().format(date)
          )
        )
      ),
      views: [
        MultiDayViewParts(
          // Without the lane of the multi-day events, which are never shown: entries do not span over midnight
          header: _currentViewType == CalendarViewType.day
              ? _buildDayHeader(context)
              : const MultiDayHeader(configuration: MultiDayHeaderConfiguration(showTiles: false)),
          body: _buildDayScrollView(MultiDayBody(
            configuration: _showsCenterTimeline
                ? _centerTimelineBodyConfiguration
                : _showRecordings ? _recordingsBodyConfiguration : _bodyConfiguration,
            tileComponents: TileComponents(
              tileBuilder: _showsCenterTimeline
                  ? _buildCenterTimelineTile
                  : _showRecordings ? _buildRecordingsTabTile : _buildDayTimeblockTile,
              feedbackTileBuilder: _buildFeedbackTile,
              tileWhenDraggingBuilder: _buildTileWhenDragging,
              dropTargetTile: _buildDropTargetTile,
              verticalResizeHandle: _buildVerticalResizeHandle(),
              resizeHandlePositioner: _buildResizeHandles,
            ),
          )),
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
    showErrorDialog(context, message);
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
    if (!await ensureCanEdit(context, ref, table: timeblocksTable, isTeam: block.isTeam, userId: block.userId)) return;
    // Overrides replace the occurrence on their day, so they can only be moved within that day
    if (block.overrideFor != null && !DateUtils.isSameDay(range.start, block.date)) {
      _showError(AppLocalizations.of(context)!.exceptionCannotChangeDay);
      return;
    }

    final oldDay = normalizeDate(originalEvent.start.toLocal());
    final newDay = normalizeDate(range.start);
    final moved = newDay == oldDay ? block : block.withMovedOccurrence(oldDay, newDay);
    await getTimeblockDb(ref).updateTimeblock(moved.copyWith(
      startTime: TimeOfDay.fromDateTime(range.start),
      endTime: TimeOfDay.fromDateTime(range.end),
    ));
    _showMovedMessage(originalEvent.project, range.start);
  }

  /// The breaks of [recording] after its event was changed to [range] (from [startTime] to [endTime]).
  /// If the event was moved, the breaks move along. If it was resized, they keep their times. Either way, they are
  /// clamped to the new range.
  static List<RecordingBreak> _movedBreaks(
    Recording recording,
    RecordingCalendarEvent originalEvent,
    TimeInterval range,
    WallTime startTime,
    WallTime endTime,
  ) {
    if (recording.breaks.isEmpty) return recording.breaks;
    final shift = range.start.difference(originalEvent.start);
    final isMoved = !originalEvent.isRunning && range.end.difference(originalEvent.end) == shift;
    final day = normalizeDate(range.start);
    final nextDay = addDays(day, 1);
    WallTime onDay(DateTime time) {
      final moved = isMoved ? time.add(shift) : time;
      if (moved.isBefore(day)) return const WallTime(hour: 0, minute: 0);
      if (!moved.isBefore(nextDay)) return lastWallTime;
      return WallTime.fromDateTime(moved);
    }
    return RecordingBreak.normalize(
      [for (final entry in recording.breakIntervals) RecordingBreak(start: onDay(entry.start), end: onDay(entry.end))],
      startTime,
      endTime,
    );
  }

  Future<void> _changeRecording(RecordingCalendarEvent originalEvent, KalenderEvent updatedEvent) async {
    final range = _changedRange(originalEvent, updatedEvent);
    if (range == null) return;

    if (range.start.isAfter(clock.now())) {
      _showError(AppLocalizations.of(context)!.startTimeMustNotBeInFuture);
      return;
    }

    final recording = originalEvent.recording;
    if (!await ensureCanEdit(context, ref, table: recordingsTable, isTeam: recording.isTeam, userId: recording.userId)) return;
    final startTime = WallTime.fromDateTime(range.start);
    // A running recording keeps running
    final endTime = originalEvent.isRunning ? null : WallTime.fromDateTime(range.end);
    await getRecordingDb(ref).updateRecording(recording.copyWith(
      date: normalizeDate(range.start),
      startTime: startTime,
      endTime: Value(endTime),
      breaks: _movedBreaks(recording, originalEvent, range, startTime, endTime ?? WallTime.now()),
    ));
    _showMovedMessage(originalEvent.project, range.start);
  }

  KalenderCallbacks _createCallbackObj(BuildContext context) {
    return KalenderCallbacks(
      onEventTapped: (event) {
        if (event is TimeblockCalendarEvent) {
          if (_showRecordings && _showsCenterTimeline) {
            TaskListSheet.show(context, project: event.project, day: event.start.toLocal());
          } else if (!_showRecordings) {
            TimeblockDialog.show(context, initialBlock: event.timeblock, initialDate: event.start.toLocal());
          }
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
          // A new recording would be one of this user, not of the team member whose calendar is shown
          if (widget.member != null) return;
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

  /// A tab with [icon] beside [label], so the tab bar keeps the height of tabs with text only
  static Widget _buildTab(IconData icon, String label) {
    return Tab(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }

  static IconData _iconFor(CalendarViewType viewType) {
    return switch (viewType) {
      CalendarViewType.day => Icons.view_day_outlined,
      CalendarViewType.week => Icons.view_week_outlined,
      CalendarViewType.month => Icons.calendar_view_month_outlined,
    };
  }

  static String _labelFor(AppLocalizations l10n, CalendarViewType viewType) {
    return switch (viewType) {
      CalendarViewType.day => l10n.day,
      CalendarViewType.week => l10n.week,
      CalendarViewType.month => l10n.month,
    };
  }

  void _changeViewType(CalendarViewType viewType) {
    if (viewType == _currentViewType) return;
    setState(() {
      _currentViewType = viewType;
    });
    _calendarController.viewConfiguration = _configFor(_currentViewType);
    _updateShownEvents();
  }

  /// The month and year (e.g. "Dec 2026") of the shown days.
  /// A week across two months, as well as the month view with the days of the neighboring months, are named after the
  /// day in the middle of the shown range.
  Widget _buildVisibleMonth(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: _calendarController.visibleDateTimeRange,
      builder: (context, range, _) {
        final middle = range.start.add(range.end.difference(range.start) ~/ 2);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(DateFormat.yMMM().format(middle)),
        );
      },
    );
  }

  /// A [SegmentedButton] with all view options, or a single button with a drop down on small screens
  Widget _buildViewTypeSelector(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    if (isCompactWidth(context)) {
      return PopupMenuButton<CalendarViewType>(
        icon: Icon(_iconFor(_currentViewType)),
        initialValue: _currentViewType,
        onSelected: _changeViewType,
        itemBuilder: (context) => [
          for (final viewType in CalendarViewType.values)
            PopupMenuItem<CalendarViewType>(
              value: viewType,
              child: Row(
                spacing: 12,
                children: [
                  Icon(_iconFor(viewType), color: theme.textTheme.bodyMedium!.color),
                  Text(_labelFor(l10n, viewType)),
                ],
              ),
            ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SegmentedButton<CalendarViewType>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          backgroundColor: theme.colorScheme.surface,
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        segments: [
          for (final viewType in CalendarViewType.values)
            ButtonSegment<CalendarViewType>(
              value: viewType,
              label: Text(_labelFor(l10n, viewType)),
              icon: Icon(_iconFor(viewType), size: 16),
            ),
        ],
        selected: {_currentViewType},
        onSelectionChanged: (selected) {
          if (selected.isNotEmpty) {
            _changeViewType(selected.first);
          }
        },
      ),
    );
  }

  /// The [RecordingControls] floating over the recording tab, at the same place in all views.
  /// They are kept in the planning tab (hidden), so they keep their state.
  Widget _buildFloatingRecordingControls(BoxConstraints constraints) {
    // At the bottom, with the play button centered on the [CenterTimeline]
    final left = constraints.maxWidth / 2 - RecordingControls.buttonSize / 2 - 8;
    return Positioned(
      bottom: 0,
      left: left,
      width: max(220.0, constraints.maxWidth - left),
      child: Visibility(
        visible: _showRecordings,
        maintainState: true,
        child: RecordingControls(collapse: _recordingControlsCollapse),
      ),
    );
  }

  /// Button at the bottom right that expands the [RecordingControls] again, shown while they are collapsed
  Widget _buildShowRecordingControlsButton(BuildContext context) {
    final theme = Theme.of(context);
    return Positioned(
      right: 16,
      // Above the handle, which stays visible
      bottom: RecordingControls.handleHeight + 16,
      child: AnimatedBuilder(
        animation: _recordingControlsCollapse,
        builder: (context, _) => AnimatedSwitcher(
          duration: const Duration(milliseconds: 150),
          transitionBuilder: (child, animation) => ScaleTransition(scale: animation, child: child),
          child: _showRecordings && _recordingControlsCollapse.value == 1
              ? FloatingActionButton(
                  heroTag: null,
                  backgroundColor: theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.88),
                  onPressed: () => _recordingControlsCollapse.animateTo(0, curve: Curves.easeOut),
                  child: Icon(Icons.keyboard_arrow_up, color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),),
                )
              : const SizedBox.shrink(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final timeblocksAsync = ref.watch(allTimeblocksProvider);
    final projectsAsync = ref.watch(allProjectsMapProvider);
    final member = widget.member;
    final recordingsAsync = ref.watch(member == null ? ownRecordingsProvider : memberRecordingsProvider(member.userId));
    ref.listen(currentMinuteProvider, (previous, next) => _scrollToNow(follow: true));

    timeblocksAsync.whenData((blocks) async {
      _eventsController.setTimeblocks(blocks, projectsAsync.asData?.value ?? {});
    });
    recordingsAsync.whenData((recordings) {
      _eventsController.setRecordings(recordings, projectsAsync.asData?.value ?? {});
    });

    if (member == null && timeblocksAsync.hasValue) {
      final requestedTime = ref.watch(calendarTimeRequestProvider);
      if (requestedTime != null) {
        // After the calendar was built
        WidgetsBinding.instance.addPostFrameCallback((_) => _showRequestedTime(requestedTime));
      }
    }

    final tabBar = TabBar(
      controller: _tabController,
      tabs: [
        _buildTab(Icons.edit_calendar_outlined, l10n.planning),
        _buildTab(Icons.play_circle_outline, l10n.recording),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(member == null ? l10n.home : member.userLabel),
        bottom: tabBar,
        actions: [
          _buildViewTypeSelector(context),
          IconButton(
            icon: const _TodayIcon(),
            tooltip: l10n.jumpToToday,
            onPressed: () {
              _scrollToNow();
            },
          ),
          _buildVisibleMonth(context),
        ],
      ),
      // The calendar of a team member is opened from the team screen and has a back button instead
      drawer: member == null ? const CategoriesDrawer() : null,
      body: timeblocksAsync.when(
        data: (_) => LayoutBuilder(builder: (context, constraints) => Stack(children: [
          Positioned.fill(child: _buildKalenderView(context)),
          Positioned(top: _pageButtonInset, left: _pageButtonInset, child: _buildPageButton(next: false)),
          Positioned(top: _pageButtonInset, right: _pageButtonInset, child: _buildPageButton(next: true)),
          if (widget.member == null) ...[
            _buildFloatingRecordingControls(constraints),
            _buildShowRecordingControlsButton(context),
          ],
        ])),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text(l10n.errorPrefix(err.toString()))),
      ),
    );
  }
}

/// Calendar icon with the day of the month of today, for the button that jumps to today
class _TodayIcon extends ConsumerWidget {
  const _TodayIcon();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Changes at midnight
    final day = ref.watch(currentMinuteProvider.select((now) => now.value?.day)) ?? clock.now().day;
    final iconTheme = IconTheme.of(context);
    final size = iconTheme.size ?? 24;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Icon(Icons.calendar_today_outlined),
          // Below the top bar of the calendar
          Padding(
            padding: EdgeInsets.only(top: size * 0.3),
            child: Text(
              '$day',
              style: TextStyle(fontSize: size * 0.4, fontWeight: FontWeight.bold, height: 1, color: iconTheme.color),
            ),
          ),
        ],
      ),
    );
  }
}
