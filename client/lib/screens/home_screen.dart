import 'package:clock/clock.dart';
import 'dart:async';
import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../constants.dart';
import '../database/database.dart';
import '../database/timeblock/timeblock_dao.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../wall_time.dart';
import '../providers/projects_provider.dart';
import '../providers/recordings_provider.dart';
import '../providers/timeblocks_provider.dart';
import '../statistics/statistics.dart';
import '../widgets/description_form_field.dart';
import '../widgets/event_card_tile.dart';
import '../widgets/payment_form_field.dart';
import '../widgets/project_autocomplete_form_field.dart';
import '../widgets/recording_dialog.dart';
import '../widgets/task_list.dart';
import '../widgets/timeblock_dialog.dart';
import '../widgets/team_permission.dart';
import '../drawer.dart';
import '../home_widgets/home_widget_service.dart';

const double kHourSpacing = 100.0;
const int kTotalHours = 24;
const double blockMinVisibleHourDuration = 0.24;

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomeScreen> {
  // Starts at the current time, which the top padding of the timeline places at a quarter of the viewport
  late final ScrollController _scrollController = ScrollController(
    initialScrollOffset: _calculateTargetOffset(clock.now()),
  );
  Timer? _tickerTimer;
  Timer? _projectErrorTimer;
  DateTime _currentTime = clock.now();

  @override
  void initState() {
    super.initState();
    _currentTime = clock.now();
    // Update current time periodically
    _tickerTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        return;
      }
      final now = clock.now();
      if (now.day != _currentTime.day) {
        getRecordingDb(ref).splitOpenRecordingsSpanningMidnight(now);
      }
      setState(() {
        _currentTime = now;
      });
    });
  }

  @override
  void dispose() {
    _tickerTimer?.cancel();
    _projectErrorTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  double _calculateTargetOffset(DateTime time) {
    final fractionalHours =
        time.hour + (time.minute / 60.0) + (time.second / 3600.0);
    return fractionalHours * kHourSpacing;
  }

  void _scrollToCurrentTime() {
    _scrollController.animateTo(
      _calculateTargetOffset(_currentTime).clamp(0.0, _scrollController.position.maxScrollExtent),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final recordingsAsync = ref.watch(recordingsForDayProvider(normalizeDate(_currentTime)));
    final timeblocksAsync = ref.watch(timeblocksForDayProvider(normalizeDate(_currentTime)));
    final projectsAsync = ref.watch(allProjectsMapProvider);
    final todayRecordings = recordingsAsync.asData?.value ?? [];
    final todayBlocksRaw = timeblocksAsync.asData?.value ?? [];
    final projects = projectsAsync.asData?.value ?? {};
    final today = normalizeDate(_currentTime);
    final todayTotal = Statistics.compute(
      recordings: todayRecordings,
      timeblocks: todayBlocksRaw,
      from: today,
      to: addDays(today, 1),
      now: _currentTime,
    ).total;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.home),
        actions: [
          IconButton(
            icon: const Icon(Icons.my_location),
            tooltip: DateFormat.Hm().format(_currentTime),
            onPressed: _scrollToCurrentTime,
          ),
        ],
        bottom: _TodaySummary(total: todayTotal),
      ),
      drawer: const CategoriesDrawer(),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final viewportHeight = constraints.maxHeight;
          final topPadding = viewportHeight * 0.25;
          final bottomPadding = viewportHeight * 0.75;
          final totalTimelineHeight = kTotalHours * kHourSpacing;
          final totalContentHeight = topPadding + totalTimelineHeight + bottomPadding;

          final todayBlocks = filterOverriddenTimeblocks(todayBlocksRaw, today);
          final activeBlock = findActiveTimeblock(todayBlocks, _currentTime);
          final activeRecording = todayRecordings.where((r) =>
              r.endTime == null && !r.startDateTime.isAfter(_currentTime)).firstOrNull;

          return SingleChildScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            child: SizedBox(
              height: totalContentHeight,
              width: constraints.maxWidth,
              child: Stack(
                children: [
                  // Timeline Background grid & center spine
                  _buildTimelineBase(
                    context,
                    width: constraints.maxWidth,
                    topPadding: topPadding,
                  ),

                  // Left Side: Timeblock entries for current day
                  _TimelineList(
                    width: constraints.maxWidth,
                    topPadding: topPadding,
                    leftMargin: 10,
                    rightMargin: (constraints.maxWidth / 2) + 34, // Keep clear from center hour badges
                    getItems: () {return todayBlocks;},
                    getStartTime: (Timeblock item) {return WallTime.fromTimeOfDay(item.startTime);},
                    getEndTime: (Timeblock item) {return WallTime.fromTimeOfDay(item.endTime);},
                    getCardWidget: (Timeblock item, TileTimeSpan timeSpan) {
                      if (!projects.containsKey(item.projectHashId)) {
                        return SizedBox.shrink();
                      }
                      return _HomeTimeblockCard(
                        block: item,
                        project: projects[item.projectHashId]!,
                        date: _currentTime,
                        timeSpan: timeSpan,
                      );},
                  ),

                  // Right Side: Recording entries for current day
                  _TimelineList(
                    width: constraints.maxWidth,
                    topPadding: topPadding,
                    leftMargin: (constraints.maxWidth / 2) + 34,
                    rightMargin: 10,
                    getItems: () {return todayRecordings;},
                    getStartTime: (Recording item) {return item.startTime;},
                    getEndTime: (Recording item) {return item.endTime ?? WallTime.fromDateTime(_currentTime);},
                    getCardWidget: (Recording item, TileTimeSpan timeSpan) {
                      if (!projects.containsKey(item.projectHashId)) {
                        return SizedBox.shrink();
                      }
                      return _HomeRecordingCard(
                        recording: item,
                        currentTime: _currentTime,
                        project: projects[item.projectHashId]!,
                        timeSpan: timeSpan,
                      );},
                  ),

                  // Current Time Horizontal Indicator Line
                  _buildCurrentTimeIndicator(
                    context,
                    width: constraints.maxWidth,
                    topPadding: topPadding,
                  ),

                  // Recording Controls: Play button, Dropdown, Description
                  _buildRecordingControls(
                    context,
                    width: constraints.maxWidth,
                    topPadding: topPadding,
                    activeRecording: activeRecording,
                    activeBlock: activeBlock,
                    projects: projects
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTimelineBase(
    BuildContext context, {
    required double width,
    required double topPadding,
  }) {
    final theme = Theme.of(context);
    final centerX = width / 2;
    final spineColor = theme.colorScheme.outlineVariant.withValues(alpha: 0.6);
    final gridLineColor = theme.dividerColor.withValues(alpha: 0.2);

    final markers = <Widget>[];

    // Vertical center spine line
    markers.add(
      Positioned(
        top: topPadding,
        bottom: null,
        height: kTotalHours * kHourSpacing,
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
    );

    // Hour markers and subtle horizontal lines
    for (int hour = 0; hour <= kTotalHours; hour++) {
      final y = topPadding + (hour * kHourSpacing);
      final hourDisplay = DateTime(2026, 1, 1, hour % 24, 0);
      final hourStr = DateFormat.Hm().format(hourDisplay);

      // Subtle horizontal line across screen
      markers.add(
        Positioned(
          top: y,
          left: 0,
          right: 0,
          child: Container(
            height: 1,
            color: gridLineColor,
          ),
        ),
      );

      // Half-hour tick marker
      if (hour < kTotalHours) {
        final halfY = y + (kHourSpacing / 2);
        markers.add(
          Positioned(
            top: halfY,
            left: centerX - 8,
            width: 16,
            child: Container(
              height: 1,
              color: spineColor.withValues(alpha: 0.7),
            ),
          ),
        );
      }

      // Center hour marker badge
      markers.add(
        Positioned(
          top: y - 11,
          left: centerX - 27,
          width: 54,
          height: 22,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(11),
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
              hourStr,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }

    return Stack(children: markers);
  }

  Widget _buildCurrentTimeIndicator(
    BuildContext context, {
    required double width,
    required double topPadding,
  }) {
    final theme = Theme.of(context);
    final accentColor = theme.colorScheme.error;
    final centerX = width / 2;

    final fractionalHours = _currentTime.hour +
        (_currentTime.minute / 60.0) +
        (_currentTime.second / 3600.0);
    final y = topPadding + (fractionalHours * kHourSpacing);
    final timeStr = DateFormat.Hms().format(_currentTime);

    return Positioned(
      top: y - 12,
      left: 0,
      right: 0,
      height: 24,
      // Only shows the time: timeblocks and recordings below it stay tappable
      child: IgnorePointer(
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            // Horizontal line across the screen
            Positioned(
              left: 0,
              right: 0,
              top: 11,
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

            // Current time in the middle replacing indicator node, with same height and font size as timeline indicators (bolded) and white border
            Positioned(
              left: centerX - 28,
              top: 0,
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
                    timeStr,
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
        ),
      ),
    );
  }

  Widget _buildRecordingControls(
    BuildContext context, {
    required double width,
    required double topPadding,
    required Recording? activeRecording,
    required Timeblock? activeBlock,
    required Map<String, Project> projects,
  }) {
    return _RecordingControls(
      width: width,
      topPadding: topPadding,
      activeRecording: activeRecording,
      activeBlock: activeBlock,
      projects: projects,
      currentTime: _currentTime,
    );
  }
}

/// Tracked and planned time of today and their difference, shown below the app bar.
class _TodaySummary extends StatelessWidget implements PreferredSizeWidget {
  final StatTimes total;

  const _TodaySummary({required this.total});

  @override
  Size get preferredSize => const Size.fromHeight(32);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final color = theme.appBarTheme.foregroundColor;
    final labelStyle = theme.textTheme.bodySmall?.copyWith(color: color?.withValues(alpha: 0.7));
    final valueStyle = theme.textTheme.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w600);

    Widget entry(String label, String value) => Text.rich(
      TextSpan(children: [
        TextSpan(text: '$label ', style: labelStyle),
        TextSpan(text: value, style: valueStyle),
      ]),
    );

    return SizedBox(
      height: preferredSize.height,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          entry(l10n.planned, formatHours(l10n, total.planned)),
          Text('  ·  ', style: labelStyle),
          entry(l10n.tracked, formatHours(l10n, total.recorded)),
        ],
      ),
    );
  }
}

class _RecordingControlsData {
  Project? selectedProject;
  String? description;
  String paymentType = paymentTypeNone;
  int? payment;

  /// Called when only the project was changed
  void setFromProject(Project? project) {
    if (project == null) {
      description = null;
    }
    selectedProject = project;
    paymentType = project?.defaultPaymentType ?? paymentTypeNone;
    payment = project?.defaultPayment;
  }

  void setFromChanges(Map<String, Project> projects, Recording? recording, Timeblock? timeblock) {
    final project = recording != null
        ? projects[recording.projectHashId]
        : (selectedProject ?? (timeblock != null ? projects[timeblock.projectHashId] : null));


    description = recording != null ? recording.description : timeblock?.description;
    paymentType = recording?.paymentType ?? project?.defaultPaymentType ?? paymentTypeNone;
    payment = recording != null ? recording.payment : project?.defaultPayment;
    selectedProject = project;
  }
}

class _RecordingControls extends ConsumerStatefulWidget {
  final double width;
  final double topPadding;
  final Recording? activeRecording;
  final Timeblock? activeBlock;
  final Map<String, Project> projects;
  final DateTime currentTime;

  const _RecordingControls({
    required this.width,
    required this.topPadding,
    required this.activeRecording,
    required this.activeBlock,
    required this.projects,
    required this.currentTime,
  });

  @override
  ConsumerState<_RecordingControls> createState() => _RecordingControlsState();
}
class _RecordingControlsState extends ConsumerState<_RecordingControls> {
  bool _projectError = false;
  Timer? _projectErrorTimer;
  final _RecordingControlsData _data = _RecordingControlsData();
  /// [HomeWidgetProjectRequest.serial] of the last project request of a home screen widget that was handled
  int? _handledProjectRequest;

  /// Selects the project of the home screen widget the app was opened with (like the user picking it in the project
  /// field). Waits until the projects are loaded. While recording, the project of the recording stays.
  void _applyProjectRequest(HomeWidgetProjectRequest? request) {
    if (request == null || request.serial == _handledProjectRequest) return;
    if (widget.activeRecording != null) {
      _handledProjectRequest = request.serial;
      return;
    }
    final project = widget.projects[request.projectHashId];
    if (project == null) return;
    _handledProjectRequest = request.serial;
    _data.setFromProject(project);
    final timeblock = widget.activeBlock;
    _data.description = timeblock?.projectHashId == project.syncIdHash ? timeblock!.description : null;
    _projectError = false;
  }

  @override
  void dispose() {
    _projectErrorTimer?.cancel();
    super.dispose();
  }

  /// Whether the user is allowed to change [recording] (which can be a team recording of another member)
  Future<bool> _canEdit(Recording recording) =>
      ensureCanEdit(context, ref, table: recordingsTable, isTeam: recording.isTeam, userId: recording.userId);

  Future<void> _paymentChanged(String type, int? payment) async {
    _data.paymentType = type;
    _data.payment = payment;
    final recording = widget.activeRecording;
    if (recording == null || !await _canEdit(recording)) return;
    await getRecordingDb(ref).updateRecording(
        recording.copyWith(paymentType: type, payment: Value(payment))
    );
  }

  Future<void> _descriptionChanged(String? value) async {
    _data.description = value;
    final recording = widget.activeRecording;
    if (recording == null || !await _canEdit(recording)) return;
    await getRecordingDb(ref).updateRecording(
        recording.copyWith(description: Value(value))
    );
  }

  Future<void> _projectHashIdChanged(Project project) async {
    final recording = widget.activeRecording;
    if (recording != null && !await _canEdit(recording)) return;
    // A personal recording would be moved into the team
    if (recording != null && !recording.isTeam && (!mounted || !await ensureCanCreate(context, ref, projectHashId: project.syncIdHash, table: recordingsTable))) {
      return;
    }
    _data.setFromProject(project);
    if(widget.activeRecording != null) {
      await getRecordingDb(ref).updateRecording(
          widget.activeRecording!.copyWith(
            projectHashId: project.syncIdHash,
            description: Value(_data.description),
            paymentType: _data.paymentType,
            payment: Value(_data.payment),
          )
      );
    }
    if (!mounted) return;
    setState(() {
      _data.selectedProject = project;
      _projectError = false;
    });
  }

  @override
  void didUpdateWidget(covariant _RecordingControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    final recording = widget.activeRecording;
    final oldRecording = oldWidget.activeRecording;
    final timeblock = widget.activeBlock;
    final oldTimeblock = oldWidget.activeBlock;

    var hasChanged = false;

    if (recording != oldRecording) {
      hasChanged = true;
    }

    if (timeblock?.id != oldTimeblock?.id || timeblock?.projectHashId != oldTimeblock?.projectHashId) {
      if (timeblock != null && recording == null) {
        //setFromChanges() prefers the project set by the user.
        _data.setFromProject(widget.projects[timeblock.projectHashId]);
      }
      hasChanged = true;
    }

    if (hasChanged) {
      setState(() {
        _data.setFromChanges(widget.projects, recording, timeblock);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    _applyProjectRequest(ref.watch(homeWidgetProjectRequestProvider));
    final theme = Theme.of(context);
    final fractionalHours = widget.currentTime.hour +
        (widget.currentTime.minute / 60.0) +
        (widget.currentTime.second / 3600.0);
    final y = widget.topPadding + (fractionalHours * kHourSpacing);
    final centerX = widget.width / 2;

    final buttonColor = _data.selectedProject == null ? theme.colorScheme.primary : _data.selectedProject!.color;
    const buttonSize = 96.0;
    const topMargin = kHourSpacing * blockMinVisibleHourDuration;
    const buttonRightSpacing = 2.0;
    final controlsTop = y + topMargin;
    final isRecording = widget.activeRecording != null;

    final playButtonLeft = centerX - (buttonSize / 2);
    final controlsLeft = playButtonLeft - 8.0;
    const controlsRight = 0;
    final controlsWidth = max(220.0, widget.width - controlsLeft - controlsRight);

    const durationHeight = 32.0;
    final durationStr = isRecording
        ? formatDuration(widget.currentTime.difference(widget.activeRecording!.startDateTime), true)
        : "";

    Future<void> toggleRecording() async {
      if (_data.selectedProject == null) {
        setState(() {
          _projectError = true;
        });
        _projectErrorTimer?.cancel();
        _projectErrorTimer = Timer(const Duration(milliseconds: 1500), () {
          if (mounted) {
            setState(() {
              _projectError = false;
            });
          }
        });
        return;
      }
      if(isRecording) {
        var recording = widget.activeRecording!;
        if (!await _canEdit(recording)) return;
        await getRecordingDb(ref).stopRecording(recording, clock.now());
        _data.selectedProject = widget.projects[widget.activeBlock?.projectHashId];
        _data.setFromProject(_data.selectedProject);
      }
      else {
        if (!await ensureCanCreate(context, ref, projectHashId: _data.selectedProject!.syncIdHash, table: recordingsTable)) return;
        final now = clock.now();
        await getRecordingDb(ref).startRecording(
          projectHashId: _data.selectedProject!.syncIdHash,
          description: _data.description,
          paymentType: _data.paymentType,
          payment: _data.payment,
          now: now,
        );
      }

      setState(() {
        _projectError = false;
      });
    }

    return Positioned(
      top: controlsTop,
      left: controlsLeft,
      width: controlsWidth,
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.88),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(20),
              bottomLeft: Radius.circular(20)
            ),
            border: Border.all(
              color: theme.colorScheme.outlineVariant,
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Padding(
                    padding: EdgeInsetsGeometry.only(left: 8, right: buttonRightSpacing),
                    child: Column(
                      children: [
                        SizedBox(
                          width: buttonSize,
                          height: buttonSize,
                          child: IconButton.filled(
                            iconSize: 48,
                            style: IconButton.styleFrom(
                              backgroundColor: buttonColor,
                              foregroundColor: theme.colorScheme.onPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            icon: isRecording ? const Icon(Icons.stop) : const Icon(Icons.play_arrow),
                            onPressed: toggleRecording,
                          ),
                        ),
                        if(isRecording)
                          Container(
                            width: buttonSize,
                            height: durationHeight,
                            decoration: BoxDecoration(
                              color: buttonColor,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            margin: const EdgeInsets.symmetric(vertical: 1),
                            child: Center(
                              child: Text(
                                durationStr,
                                style: TextStyle(
                                  color: theme.colorScheme.onPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  // To the right: Project picker
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            color: _projectError
                                ? Colors.red.withValues(alpha: 0.2)
                                : Colors.transparent,
                          ),
                          child: ProjectAutocompleteFormField(
                            design: ProjectFieldDesign.textfield,
                            createTable: recordingsTable,
                            value: _data.selectedProject?.syncIdHash,
                            onChanged: _projectHashIdChanged,
                          ),
                        ),
                        DescriptionFormField(
                          initialValue: _data.description,
                          onChanged: _descriptionChanged,
                        ),
                        PaymentFormField(
                          initialValue: (_data.paymentType, _data.payment),
                          onChanged: _paymentChanged,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if(_data.selectedProject != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: TaskList(
                    projectHashId: _data.selectedProject!.syncIdHash,
                    fontSize: 14,
                    visibleOn: clock.now(),
                    showProjectSelector: true,
                    hideOldDoneTasks: true,
                    hideAssignedToOthers: true,
                  ),
                ),
            ]),
        ),
      ),
    );
  }
}

class _TimelineList<T> extends StatelessWidget {
  final double width;
  final double topPadding;
  final double leftMargin;
  final double rightMargin;
  final List<T> Function() getItems;
  final WallTime Function(T item) getStartTime;
  final WallTime Function(T item) getEndTime;
  /// Builds the card of [item]. Its timeSpan tells which part of the card corresponds to its duration
  final Widget Function(T item, TileTimeSpan timeSpan) getCardWidget;

  const _TimelineList({
    required this.width,
    required this.topPadding,
    required this.leftMargin,
    required this.rightMargin,
    required this.getItems,
    required this.getStartTime,
    required this.getEndTime,
    required this.getCardWidget,
  });

  List<List<T>> _layoutOverlappingBlocks(List<T> items) {
    if (items.isEmpty) return [];

    final clusters = <List<T>>[];
    List<T> currentCluster = [];
    int clusterEndSeconds = 0;

    for (final item in items) {
      final startTime = getStartTime(item);
      final endTime = getEndTime(item);
      final startSec = startTime.inSeconds;
      var endSec = max(endTime.inSeconds, (startSec + 3600 * blockMinVisibleHourDuration).toInt());

      if (currentCluster.isEmpty) {
        currentCluster.add(item);
        clusterEndSeconds = endSec;
      } else if (startSec < clusterEndSeconds) {
        currentCluster.add(item);
        if (endSec > clusterEndSeconds) {
          clusterEndSeconds = endSec;
        }
      } else {
        clusters.add(currentCluster);
        currentCluster = [item];
        clusterEndSeconds = endSec;
      }
    }
    if (currentCluster.isNotEmpty) {
      clusters.add(currentCluster);
    }

    return clusters;
  }

  @override
  Widget build(BuildContext context) {
    final items = getItems();
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    final availableWidth = max(40.0, width - leftMargin - rightMargin);

    final clusteredBlocks = _layoutOverlappingBlocks(items);
    final children = <Positioned>[];

    for(final cluster in clusteredBlocks) {
      final totalColumns = cluster.length;
      for(final (column, item) in cluster.indexed) {

        final startTime = getStartTime(item);
        final endTime = getEndTime(item);
        final startHours = startTime.inFractionalHours;
        final endHours = endTime.inFractionalHours;

        final startY = topPadding + (startHours * kHourSpacing);
        final endY = topPadding + (endHours * kHourSpacing);
        final blockHeight = max(blockMinVisibleHourDuration * kHourSpacing, endY - startY);

        final colWidth = (availableWidth - ((totalColumns - 1) * 4)) / totalColumns;
        final blockLeft = leftMargin + column * (colWidth + 4);

        children.add(
            Positioned(
              top: startY,
              left: blockLeft,
              width: colWidth,
              height: blockHeight,
              // Blocks only grow downwards, so they never have to be moved up at the end of the day
              child: getCardWidget(item, (top: startY, height: endY - startY, dayHeight: double.infinity)),
            )
        );
      }
    }

    return Stack(
        children: children
    );
  }
}

class _HomeTimeblockCard extends StatelessWidget {
  final Timeblock block;
  final Project project;
  final DateTime date;
  final TileTimeSpan timeSpan;

  const _HomeTimeblockCard({
    required this.block,
    required this.project,
    required this.date,
    required this.timeSpan,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () {
          TimeblockDialog.show(
            context,
            initialBlock: block,
            initialDate: date,
          );
        },
        child: EventCardTile(
          startTime: block.startDateTime,
          endTime: block.endDateTime,
          title: project.name,
          description: block.description,
          color: project.color,
          recurring: block.recurrence != recurrenceNone,
          projectHashId: block.projectHashId,
          interactive: true,
          timeSpan: timeSpan,
        ),
      ),
    );
  }
}

class _HomeRecordingCard extends StatelessWidget {
  final Recording recording;
  final DateTime currentTime;
  final Project project;
  final TileTimeSpan timeSpan;

  const _HomeRecordingCard({
    required this.recording,
    required this.currentTime,
    required this.project,
    required this.timeSpan,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () {
          RecordingDialog.show(context, recording);
        },
        child: EventCardTile(
          startTime: recording.startDateTime,
          endTime: recording.endDateTime ?? currentTime,
          color: project.color,
          title: project.name,
          description: recording.description,
          projectHashId: recording.projectHashId,
          isRecording: recording.endTime == null,
          interactive: true,
          timeSpan: timeSpan,
        ),
      ),
    );
  }
}
