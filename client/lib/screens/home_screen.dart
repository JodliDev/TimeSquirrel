import 'dart:async';
import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../constants.dart';
import '../database/database.dart';
import '../database/timeblock/timeblock_dao.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/recordings_provider.dart';
import '../providers/timeblocks_provider.dart';
import '../statistics/statistics.dart';
import '../widgets/description_form_field.dart';
import '../widgets/event_card_tile.dart';
import '../widgets/project_autocomplete_form_field.dart';
import '../widgets/recording_dialog.dart';
import '../widgets/task_list.dart';
import '../widgets/timeblock_dialog.dart';
import '../drawer.dart';

const double kHourSpacing = 100.0;
const int kTotalHours = 24;
const double blockMinVisibleHourDuration = 0.5;

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomeScreen> {
  // Starts at the current time, which the top padding of the timeline places at a quarter of the viewport
  late final ScrollController _scrollController = ScrollController(
    initialScrollOffset: _calculateTargetOffset(DateTime.now()),
  );
  Timer? _tickerTimer;
  Timer? _projectErrorTimer;
  DateTime _currentTime = DateTime.now();

  @override
  void initState() {
    super.initState();
    _currentTime = DateTime.now();
    // Update current time periodically
    _tickerTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        return;
      }
      final now = DateTime.now();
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

  Timeblock? _findMatchingTimeblock(
    List<Timeblock> blocks,
    DateTime currentTime,
  ) {
    final currentMinutes = currentTime.hour * 60 + currentTime.minute;
    for (final block in blocks) {
      final startMinutes = block.startTime.hour * 60 + block.startTime.minute;
      var endMinutes = block.endTime.hour * 60 + block.endTime.minute;
      if (endMinutes <= startMinutes) {
        endMinutes = (block.endTime.hour == 0 && block.endTime.minute == 0)
            ? 24 * 60
            : startMinutes + 30;
      }
      if (currentMinutes >= startMinutes && currentMinutes < endMinutes) {
        return block;
      }
    }
    return null;
  }

  /// Filters a list of timeblocks of [day], removing timeblocks that have [day] in their exceptionDates,
  /// and recurring timeblocks that have an override whose `overrideFor` matches their [syncIdHash].
  List<Timeblock> _filterOverriddenTimeblocks(List<Timeblock> blocks, DateTime day) {
    final overrides = <String, bool>{};
    for (final block in blocks) {
      if (block.overrideFor != null) {
        overrides[block.overrideFor!] = true;
      }
    }

    return blocks.where((block) => !overrides.containsKey(block.syncIdHash) && !block.isExceptionOn(day)).toList();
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

          final todayBlocks = _filterOverriddenTimeblocks(todayBlocksRaw, today);
          final activeBlock = _findMatchingTimeblock(todayBlocks, _currentTime);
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
                    getStartTime: (Timeblock item) {return item.startTime;},
                    getEndTime: (Timeblock item) {return item.endTime;},
                    getCardWidget: (Timeblock item) {
                      if (!projects.containsKey(item.projectId)) {
                        return SizedBox.shrink();
                      }
                      return _HomeTimeblockCard(
                        block: item,
                        project: projects[item.projectId]!,
                        date: _currentTime,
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
                    getEndTime: (Recording item) {return item.endTime ?? TimeOfDay.fromDateTime(_currentTime);},
                    getCardWidget: (Recording item) {
                      if (!projects.containsKey(item.projectId)) {
                        return SizedBox.shrink();
                      }
                      return _HomeRecordingCard(
                        recording: item,
                        currentTime: _currentTime,
                        project: projects[item.projectId]!,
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
    );
  }

  Widget _buildRecordingControls(
    BuildContext context, {
    required double width,
    required double topPadding,
    required Recording? activeRecording,
    required Timeblock? activeBlock,
    required Map<int, Project> projects,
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

class _RecordingControls extends ConsumerStatefulWidget {
  final double width;
  final double topPadding;
  final Recording? activeRecording;
  final Timeblock? activeBlock;
  final Map<int, Project> projects;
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
  Project? _selectedProject;
  bool _projectError = false;
  Timer? _projectErrorTimer;
  final _descriptionController = TextEditingController();
  // Delays saving the description of the active recording until the user stopped typing
  Timer? _descriptionTimer;

  @override
  void dispose() {
    _projectErrorTimer?.cancel();
    _descriptionTimer?.cancel();
    _descriptionController.dispose();
    super.dispose();
  }

  void _descriptionChanged(String _) {
    if (widget.activeRecording == null) return;
    _descriptionTimer?.cancel();
    _descriptionTimer = Timer(const Duration(milliseconds: 500), _saveDescription);
  }

  Future<void> _saveDescription() async {
    _descriptionTimer?.cancel();
    final recording = widget.activeRecording;
    if (recording == null) return;
    await getRecordingDb(ref).updateRecording(
        recording.copyWith(description: Value(DescriptionFormField.valueOf(_descriptionController)))
    );
  }

  void _projectIdChanged(Project project) {
    if(widget.activeRecording != null) {
      getRecordingDb(ref).updateRecording(
          widget.activeRecording!.copyWith(projectId: project.id,)
      );
    }
    setState(() {
      _selectedProject = project;
      _projectError = false;
    });
  }

  @override
  void didUpdateWidget(covariant _RecordingControls oldWidget) {
    Future<void> setProject(int id) async {
      setState(() {
        _selectedProject = widget.projects[id];
      });
    }
    super.didUpdateWidget(oldWidget);
    if(widget.activeRecording != null && widget.activeRecording?.projectId != oldWidget.activeRecording?.projectId) {
      setProject(widget.activeRecording!.projectId);
    }
    else if(widget.activeBlock != null && widget.activeBlock?.projectId != oldWidget.activeBlock?.projectId) {
      setProject(widget.activeBlock!.projectId);
    }

    // Take over descriptions changed elsewhere, unless the user is still typing
    final description = widget.activeRecording?.description ?? widget.activeBlock?.description;
    if(description == null && oldWidget.activeRecording != null) {
      _descriptionController.clear();
    }
    else if(widget.activeRecording != null
        && description != oldWidget.activeRecording?.description
        && description != DescriptionFormField.valueOf(_descriptionController)
        && _descriptionTimer?.isActive != true) {
      _descriptionController.text = description ?? '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fractionalHours = widget.currentTime.hour +
        (widget.currentTime.minute / 60.0) +
        (widget.currentTime.second / 3600.0);
    final y = widget.topPadding + (fractionalHours * kHourSpacing);
    final centerX = widget.width / 2;

    final buttonColor = _selectedProject == null ? theme.colorScheme.primary : _selectedProject!.color;
    const buttonSize = 96.0;
    const topMargin = kHourSpacing * blockMinVisibleHourDuration;
    const buttonRightSpacing = 8.0;
    final controlsTop = y + topMargin;
    final isRecording = widget.activeRecording != null;

    final playButtonLeft = centerX - (buttonSize / 2);
    final controlsLeft = playButtonLeft - 8.0;
    const controlsRight = 0;
    final controlsWidth = max(220.0, widget.width - controlsLeft - controlsRight);

    String formatDuration(Duration d) {
      if(d.isNegative) {
        return '00:00:00';
      }
      final hours = d.inHours;
      final minutes = d.inMinutes % 60;
      final seconds = d.inSeconds % 60;
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    const durationHeight = 32.0;
    final durationStr = isRecording
        ? formatDuration(widget.currentTime.difference(widget.activeRecording!.startDateTime))
        : "";

    Future<void> toggleRecording() async {
      if (_selectedProject == null) {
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
        if (_descriptionTimer?.isActive == true) {
          _descriptionTimer!.cancel();
          recording = recording.copyWith(description: Value(DescriptionFormField.valueOf(_descriptionController)));
        }
        await getRecordingDb(ref).stopRecording(recording, DateTime.now());
        _selectedProject = widget.projects[widget.activeBlock?.projectId];
      }
      else {
        final now = DateTime.now();
        await getRecordingDb(ref).startRecording(
          projectId: _selectedProject!.id,
          description: DescriptionFormField.valueOf(_descriptionController),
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
          padding: const EdgeInsets.all(8),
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
                    // Play button centered horizontally over timeline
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
                    const SizedBox(width: buttonRightSpacing),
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
                              border: _projectError
                                  ? Border.all(color: Colors.red, width: 2.0)
                                  : null,
                            ),
                            child: ProjectAutocompleteFormField(
                              value: _selectedProject?.id,
                              onChanged: _projectIdChanged,
                            ),
                          ),
                          DescriptionFormField(
                            controller: _descriptionController,
                            onChanged: _descriptionChanged,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if(isRecording)
                  Row(
                    children: [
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
                      const SizedBox(width: buttonRightSpacing),
                    ],
                  ),
                if(_selectedProject != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TaskList(
                      projectId: _selectedProject!.id,
                      fontSize: 14,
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
  final TimeOfDay Function(T item) getStartTime;
  final TimeOfDay Function(T item) getEndTime;
  final Widget Function(T item) getCardWidget;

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
    int clusterEndMinutes = 0;

    for (final item in items) {
      final startTime = getStartTime(item);
      final endTime = getEndTime(item);
      final startMin = startTime.hour * 60 + startTime.minute;
      var endMin = max(endTime.hour * 60 + endTime.minute, (startMin + 60 * blockMinVisibleHourDuration).toInt());

      if (currentCluster.isEmpty) {
        currentCluster.add(item);
        clusterEndMinutes = endMin;
      } else if (startMin < clusterEndMinutes) {
        currentCluster.add(item);
        if (endMin > clusterEndMinutes) {
          clusterEndMinutes = endMin;
        }
      } else {
        clusters.add(currentCluster);
        currentCluster = [item];
        clusterEndMinutes = endMin;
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
        final startHours = startTime.hour + (startTime.minute / 60.0);
        final endHours = endTime.hour + (endTime.minute / 60.0);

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
              child: getCardWidget(item),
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

  const _HomeTimeblockCard({
    required this.block,
    required this.project,
    required this.date,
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
          projectId: block.projectId,
          interactive: true,
        ),
      ),
    );
  }
}

class _HomeRecordingCard extends StatelessWidget {
  final Recording recording;
  final DateTime currentTime;
  final Project project;

  const _HomeRecordingCard({
    required this.recording,
    required this.currentTime,
    required this.project,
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
          projectId: recording.projectId,
          isRecording: recording.endTime == null,
          interactive: true,
        ),
      ),
    );
  }
}
