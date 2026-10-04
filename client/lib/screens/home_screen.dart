import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/projects_provider.dart';
import '../providers/recordings_provider.dart';
import '../providers/timeblocks_provider.dart';
import '../widgets/project_dropdown_form_field.dart';
import '../widgets/timeblock_dialog.dart';
import '../drawer.dart';

const double kHourSpacing = 100.0;
const int kTotalHours = 24;

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomeScreen> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _descriptionController = TextEditingController();
  Timer? _tickerTimer;
  Timer? _userScrollDebounceTimer;
  Timer? _projectErrorTimer;
  DateTime _currentTime = DateTime.now();

  int? _selectedProjectId;
  bool _projectError = false;
  bool _isUserScrolling = false;
  bool _isSnapping = false;
  bool _hasInitialScrolled = false;

  @override
  void initState() {
    super.initState();
    _currentTime = DateTime.now();
    // Update current time and scroll position periodically
    _tickerTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        _currentTime = DateTime.now();
      });
      _onTickAutoScroll();
    });
  }

  @override
  void dispose() {
    _tickerTimer?.cancel();
    _userScrollDebounceTimer?.cancel();
    _projectErrorTimer?.cancel();
    _scrollController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  double _calculateTargetOffset(DateTime time) {
    final fractionalHours =
        time.hour + (time.minute / 60.0) + (time.second / 3600.0);
    return fractionalHours * kHourSpacing;
  }

  void _onTickAutoScroll() {
    if (_isUserScrolling || _isSnapping || !_scrollController.hasClients) {
      return;
    }
    final targetOffset = _calculateTargetOffset(_currentTime);
    final clamped = targetOffset.clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    if ((_scrollController.offset - clamped).abs() > 0.5) {
      _scrollController.jumpTo(clamped);
    }
  }

  void _scrollToCurrentTime({bool animated = true}) {
    if (!_scrollController.hasClients) return;
    final target = _calculateTargetOffset(DateTime.now()).clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );

    if (animated) {
      _isSnapping = true;
      _scrollController
          .animateTo(
        target,
        duration: const Duration(milliseconds: 2400),
        curve: Curves.bounceOut,
      )
          .whenComplete(() {
        if (mounted) {
          setState(() {
            _isSnapping = false;
          });
        }
      });
    } else {
      _scrollController.jumpTo(target);
    }
  }

  void _scheduleSnapBack({Duration duration = const Duration(milliseconds: 400)}) {
    _userScrollDebounceTimer?.cancel();
    _userScrollDebounceTimer = Timer(duration, () {
      if (!mounted) return;
      _isUserScrolling = false;
      _scrollToCurrentTime(animated: true);
    });
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification is ScrollStartNotification) {
      if (notification.dragDetails != null) {
        _isUserScrolling = true;
        _isSnapping = false;
        _userScrollDebounceTimer?.cancel();
      }
    } else if (notification is ScrollUpdateNotification) {
      // User is actively scrolling (drag, pointer scroll / mouse wheel, trackpad)
      if (notification.scrollDelta != null && notification.scrollDelta != 0.0) {
        if (!_isSnapping) {
          _isUserScrolling = true;
          // If dragging, we wait until release (ScrollEndNotification).
          // If mouse wheel/trackpad without active dragDetails, debounce snap back.
          if (notification.dragDetails == null) {
            _scheduleSnapBack(duration: const Duration(milliseconds: 1000));
          } else {
            _userScrollDebounceTimer?.cancel();
          }
        }
      }
    } else if (notification is UserScrollNotification) {
      if (notification.direction != ScrollDirection.idle) {
        _isUserScrolling = true;
        _isSnapping = false;
        _userScrollDebounceTimer?.cancel();
      }
    } else if (notification is ScrollEndNotification) {
      if (_isUserScrolling) {
        // Drag or scrolling ended: schedule/trigger snap-back
        _scheduleSnapBack(duration: const Duration(milliseconds: 1000));
      }
    }
    return false;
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final timeblocksAsync = ref.watch(allTimeblocksProvider);
    final recordingsAsync = ref.watch(allRecordingsProvider);
    final projectsAsync = ref.watch(allProjectsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.home ?? 'Home'),
        actions: [
          IconButton(
            icon: const Icon(Icons.my_location),
            tooltip: DateFormat('HH:mm').format(_currentTime),
            onPressed: () {
              _isUserScrolling = false;
              _scrollToCurrentTime(animated: true);
            },
          ),
        ],
      ),
      drawer: const CategoriesDrawer(),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final viewportHeight = constraints.maxHeight;
          final topPadding = viewportHeight * 0.25;
          final bottomPadding = viewportHeight * 0.75;
          final totalTimelineHeight = kTotalHours * kHourSpacing;
          final totalContentHeight = topPadding + totalTimelineHeight + bottomPadding;

          if (!_hasInitialScrolled) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted &&
                  _scrollController.hasClients &&
                  !_hasInitialScrolled) {
                _hasInitialScrolled = true;
                _scrollToCurrentTime(animated: false);
              }
            });
          }

          final allBlocks = timeblocksAsync.asData?.value ?? [];
          final todayBlocks = getTimeblocksForDay(allBlocks, _currentTime);
          final allRecordings = recordingsAsync.asData?.value ?? [];
          final todayRecordings =
              getRecordingsForDay(allRecordings, _currentTime);
          final projects = projectsAsync.asData?.value ?? [];

          final activeBlock =
              _findMatchingTimeblock(todayBlocks, _currentTime);
          final effectiveProjectId =
              _selectedProjectId ?? activeBlock?.projectId;

          final activeRecording = todayRecordings.where((r) =>
              r.endTime == null &&
              (r.startTime.isBefore(_currentTime) ||
                  r.startTime.isAtSameMomentAs(_currentTime))).firstOrNull;
          final isRecording = activeRecording != null;

          return NotificationListener<ScrollNotification>(
            onNotification: _onScrollNotification,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                  PointerDeviceKind.stylus,
                },
              ),
              child: SingleChildScrollView(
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
                      _buildTimeblocks(
                        context,
                        width: constraints.maxWidth,
                        topPadding: topPadding,
                        blocks: todayBlocks,
                      ),

                      // Right Side: Recording entries for current day
                      _buildRecordings(
                        context,
                        width: constraints.maxWidth,
                        topPadding: topPadding,
                        recordings: todayRecordings,
                        projects: projects,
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
                        isRecording: isRecording,
                        activeRecording: activeRecording,
                        effectiveProjectId: effectiveProjectId,
                      ),
                    ],
                  ),
                ),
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
      final hourStr =
          hour == 24 ? '24:00' : DateFormat('HH:00').format(hourDisplay);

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

  Widget _buildTimeblocks(
    BuildContext context, {
    required double width,
    required double topPadding,
    required List<Timeblock> blocks,
  }) {
    if (blocks.isEmpty) {
      return const SizedBox.shrink();
    }

    final centerX = width / 2;
    final leftMargin = 10.0;
    final rightMargin = 34.0; // Keep clear from center hour badges
    final availableWidth = max(40.0, centerX - leftMargin - rightMargin);

    final positionedBlocks = _layoutOverlappingBlocks(blocks);

    return Stack(
      children: positionedBlocks.map((item) {
        final block = item.block;
        final startHours =
            block.startTime.hour + (block.startTime.minute / 60.0);
        var endHours = block.endTime.hour + (block.endTime.minute / 60.0);
        if (endHours <= startHours) {
          if (block.endTime.hour == 0 && block.endTime.minute == 0) {
            endHours = 24.0;
          } else {
            endHours = min(24.0, startHours + 0.5);
          }
        }

        final startY = topPadding + (startHours * kHourSpacing);
        final endY = topPadding + (endHours * kHourSpacing);
        final blockHeight = max(28.0, endY - startY);

        final colWidth = (availableWidth - ((item.totalColumns - 1) * 4)) / item.totalColumns;
        final blockLeft = leftMargin + item.column * (colWidth + 4);

        return Positioned(
          top: startY,
          left: blockLeft,
          width: colWidth,
          height: blockHeight,
          child: _HomeTimeblockCard(
            block: block,
            date: _currentTime,
          ),
        );
      }).toList(),
    );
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
    final timeStr = DateFormat('h:mm a').format(_currentTime);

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

  List<_PositionedTimeblock> _layoutOverlappingBlocks(List<Timeblock> blocks) {
    if (blocks.isEmpty) return [];

    final sorted = List<Timeblock>.from(blocks)
      ..sort((a, b) {
        final aStart = a.startTime.hour * 60 + a.startTime.minute;
        final bStart = b.startTime.hour * 60 + b.startTime.minute;
        if (aStart != bStart) return aStart.compareTo(bStart);
        final aEnd = a.endTime.hour * 60 + a.endTime.minute;
        final bEnd = b.endTime.hour * 60 + b.endTime.minute;
        return (bEnd - bStart).compareTo(aEnd - aStart);
      });

    final clusters = <List<Timeblock>>[];
    List<Timeblock> currentCluster = [];
    int clusterEndMinutes = 0;

    for (final b in sorted) {
      final startMin = b.startTime.hour * 60 + b.startTime.minute;
      var endMin = b.endTime.hour * 60 + b.endTime.minute;
      if (endMin <= startMin) {
        endMin = (b.endTime.hour == 0 && b.endTime.minute == 0)
            ? 24 * 60
            : startMin + 30;
      }

      if (currentCluster.isEmpty) {
        currentCluster.add(b);
        clusterEndMinutes = endMin;
      } else if (startMin < clusterEndMinutes) {
        currentCluster.add(b);
        if (endMin > clusterEndMinutes) {
          clusterEndMinutes = endMin;
        }
      } else {
        clusters.add(currentCluster);
        currentCluster = [b];
        clusterEndMinutes = endMin;
      }
    }
    if (currentCluster.isNotEmpty) {
      clusters.add(currentCluster);
    }

    final result = <_PositionedTimeblock>[];

    for (final cluster in clusters) {
      final colEndTimes = <int>[];
      final clusterPlacements = <Timeblock, int>{};

      for (final b in cluster) {
        final startMin = b.startTime.hour * 60 + b.startTime.minute;
        var endMin = b.endTime.hour * 60 + b.endTime.minute;
        if (endMin <= startMin) {
          endMin = (b.endTime.hour == 0 && b.endTime.minute == 0)
              ? 24 * 60
              : startMin + 30;
        }

        int assignedCol = -1;
        for (int i = 0; i < colEndTimes.length; i++) {
          if (colEndTimes[i] <= startMin) {
            assignedCol = i;
            colEndTimes[i] = endMin;
            break;
          }
        }
        if (assignedCol == -1) {
          assignedCol = colEndTimes.length;
          colEndTimes.add(endMin);
        }
        clusterPlacements[b] = assignedCol;
      }

      final totalCols = colEndTimes.length;
      for (final b in cluster) {
        result.add(_PositionedTimeblock(
          block: b,
          column: clusterPlacements[b] ?? 0,
          totalColumns: totalCols,
        ));
      }
    }

    return result;
  }

  Widget _buildRecordingControls(
    BuildContext context, {
    required double width,
    required double topPadding,
    required bool isRecording,
    required Recording? activeRecording,
    required int? effectiveProjectId,
  }) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final fractionalHours = _currentTime.hour +
        (_currentTime.minute / 60.0) +
        (_currentTime.second / 3600.0);
    final y = topPadding + (fractionalHours * kHourSpacing);
    final centerX = width / 2;

    const buttonSize = 96.0;
    const topMargin = 50.0;
    final controlsTop = y + topMargin;

    if (isRecording) {
      // In pause mode, project picker and description are hidden; play button in pause mode is centered
      return Positioned(
        top: controlsTop,
        left: centerX - (buttonSize / 2) - 8,
        width: buttonSize + 16,
        height: buttonSize + 16,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.95),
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
            child: SizedBox(
              width: buttonSize,
              height: buttonSize,
              child: IconButton.filled(
                iconSize: 48,
                style: IconButton.styleFrom(
                  backgroundColor: theme.colorScheme.error,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.pause),
                tooltip: 'Pause',
                onPressed: () async {
                  if (activeRecording != null) {
                    await ref.read(recordingsNotifierProvider).stopRecording(
                          activeRecording,
                          DateTime.now(),
                        );
                  }
                },
              ),
            ),
          ),
        ),
      );
    }

    final playButtonLeft = centerX - (buttonSize / 2);
    final controlsLeft = playButtonLeft - 8.0;
    final controlsRight = 10.0;
    final controlsWidth = max(220.0, width - controlsLeft - controlsRight);

    return Positioned(
      top: controlsTop,
      left: controlsLeft,
      width: controlsWidth,
      child: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.88),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.95),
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
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Play button centered horizontally over timeline
              SizedBox(
                width: buttonSize,
                height: buttonSize,
                child: IconButton.filled(
                  iconSize: 48,
                  style: IconButton.styleFrom(
                    backgroundColor: theme.colorScheme.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.play_arrow),
                  tooltip: 'Play',
                  onPressed: () async {
                    if (effectiveProjectId == null) {
                      setState(() {
                        _projectError = true;
                      });
                      _projectErrorTimer?.cancel();
                      _projectErrorTimer =
                          Timer(const Duration(milliseconds: 1500), () {
                        if (mounted) {
                          setState(() {
                            _projectError = false;
                          });
                        }
                      });
                      return;
                    }
                    final now = DateTime.now();
                    await ref.read(recordingsNotifierProvider).startRecording(
                          projectId: effectiveProjectId!,
                          description: _descriptionController.text.trim(),
                          now: now,
                        );
                    _descriptionController.clear();
                    setState(() {
                      _projectError = false;
                    });
                  },
                ),
              ),
              const SizedBox(width: 8),
              // To the right: Project picker & Description below it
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
                      child: ProjectDropdownFormField(
                        value: effectiveProjectId,
                        onChanged: (val) {
                          setState(() {
                            _selectedProjectId = val;
                            _projectError = false;
                          });
                        },
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _descriptionController,
                      decoration: InputDecoration(
                        hintText: 'Description',
                        labelText: l10n?.titleDescription ?? 'Description',
                        isDense: true,
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRecordings(
    BuildContext context, {
    required double width,
    required double topPadding,
    required List<Recording> recordings,
    required List<Project> projects,
  }) {
    if (recordings.isEmpty) {
      return const SizedBox.shrink();
    }

    final centerX = width / 2;
    final leftMargin = centerX + 34.0; // Keep clear from center hour badges
    final rightMargin = 10.0;
    final availableWidth = max(40.0, width - leftMargin - rightMargin);

    final positionedRecordings = _layoutOverlappingRecordings(recordings);

    return Stack(
      children: positionedRecordings.map((item) {
        final recording = item.recording;
        final startHours = recording.startTime.hour +
            (recording.startTime.minute / 60.0) +
            (recording.startTime.second / 3600.0);
        var endHours = recording.endTime != null
            ? (recording.endTime!.hour +
                (recording.endTime!.minute / 60.0) +
                (recording.endTime!.second / 3600.0))
            : (_currentTime.hour +
                (_currentTime.minute / 60.0) +
                (_currentTime.second / 3600.0));

        if (recording.endTime != null && endHours <= startHours) {
          if (recording.endTime!.hour == 0 && recording.endTime!.minute == 0) {
            endHours = 24.0;
          } else {
            endHours = min(24.0, startHours + 0.5);
          }
        } else if (recording.endTime == null && endHours < startHours) {
          endHours = startHours + (1.0 / 60.0);
        }

        final startY = topPadding + (startHours * kHourSpacing);
        final endY = topPadding + (endHours * kHourSpacing);
        final isActive = recording.endTime == null &&
            (recording.startTime.isBefore(_currentTime) ||
                recording.startTime.isAtSameMomentAs(_currentTime));
        final blockHeight =
            isActive ? max(195.0, endY - startY) : max(36.0, endY - startY);

        final colWidth =
            (availableWidth - ((item.totalColumns - 1) * 4)) / item.totalColumns;
        final blockLeft = leftMargin + item.column * (colWidth + 4);

        final proj =
            projects.where((p) => p.id == recording.projectId).firstOrNull;

        return Positioned(
          top: startY,
          left: blockLeft,
          width: colWidth,
          height: blockHeight,
          child: _HomeRecordingCard(
            recording: recording,
            currentTime: _currentTime,
            project: proj,
          ),
        );
      }).toList(),
    );
  }

  List<_PositionedRecording> _layoutOverlappingRecordings(
      List<Recording> recordings) {
    if (recordings.isEmpty) return [];

    final sorted = List<Recording>.from(recordings)
      ..sort((a, b) {
        final aStart = a.startTime.hour * 3600 +
            a.startTime.minute * 60 +
            a.startTime.second;
        final bStart = b.startTime.hour * 3600 +
            b.startTime.minute * 60 +
            b.startTime.second;
        if (aStart != bStart) return aStart.compareTo(bStart);
        final aEnd = a.endTime != null
            ? (a.endTime!.hour * 3600 +
                a.endTime!.minute * 60 +
                a.endTime!.second)
            : (_currentTime.hour * 3600 +
                _currentTime.minute * 60 +
                _currentTime.second);
        final bEnd = b.endTime != null
            ? (b.endTime!.hour * 3600 +
                b.endTime!.minute * 60 +
                b.endTime!.second)
            : (_currentTime.hour * 3600 +
                _currentTime.minute * 60 +
                _currentTime.second);
        return (bEnd - bStart).compareTo(aEnd - aStart);
      });

    final clusters = <List<Recording>>[];
    List<Recording> currentCluster = [];
    int clusterEndSeconds = 0;

    for (final r in sorted) {
      final startSec =
          r.startTime.hour * 3600 + r.startTime.minute * 60 + r.startTime.second;
      var endSec = r.endTime != null
          ? (r.endTime!.hour * 3600 +
              r.endTime!.minute * 60 +
              r.endTime!.second)
          : (_currentTime.hour * 3600 +
              _currentTime.minute * 60 +
              _currentTime.second);
      if (r.endTime != null && endSec <= startSec) {
        endSec = (r.endTime!.hour == 0 && r.endTime!.minute == 0)
            ? 24 * 3600
            : startSec + 1800;
      } else if (r.endTime == null && endSec < startSec) {
        endSec = startSec + 60;
      }

      if (currentCluster.isEmpty) {
        currentCluster.add(r);
        clusterEndSeconds = endSec;
      } else if (startSec < clusterEndSeconds) {
        currentCluster.add(r);
        if (endSec > clusterEndSeconds) {
          clusterEndSeconds = endSec;
        }
      } else {
        clusters.add(currentCluster);
        currentCluster = [r];
        clusterEndSeconds = endSec;
      }
    }
    if (currentCluster.isNotEmpty) {
      clusters.add(currentCluster);
    }

    final result = <_PositionedRecording>[];

    for (final cluster in clusters) {
      final colEndTimes = <int>[];
      final clusterPlacements = <Recording, int>{};

      for (final r in cluster) {
        final startSec = r.startTime.hour * 3600 +
            r.startTime.minute * 60 +
            r.startTime.second;
        var endSec = r.endTime != null
            ? (r.endTime!.hour * 3600 +
                r.endTime!.minute * 60 +
                r.endTime!.second)
            : (_currentTime.hour * 3600 +
                _currentTime.minute * 60 +
                _currentTime.second);
        if (r.endTime != null && endSec <= startSec) {
          endSec = (r.endTime!.hour == 0 && r.endTime!.minute == 0)
              ? 24 * 3600
              : startSec + 1800;
        } else if (r.endTime == null && endSec < startSec) {
          endSec = startSec + 60;
        }

        int assignedCol = -1;
        for (int i = 0; i < colEndTimes.length; i++) {
          if (colEndTimes[i] <= startSec) {
            assignedCol = i;
            colEndTimes[i] = endSec;
            break;
          }
        }
        if (assignedCol == -1) {
          assignedCol = colEndTimes.length;
          colEndTimes.add(endSec);
        }
        clusterPlacements[r] = assignedCol;
      }

      final totalCols = colEndTimes.length;
      for (final r in cluster) {
        result.add(_PositionedRecording(
          recording: r,
          column: clusterPlacements[r] ?? 0,
          totalColumns: totalCols,
        ));
      }
    }

    return result;
  }
}

class _PositionedTimeblock {
  final Timeblock block;
  final int column;
  final int totalColumns;

  _PositionedTimeblock({
    required this.block,
    required this.column,
    required this.totalColumns,
  });
}

class _HomeTimeblockCard extends StatelessWidget {
  final Timeblock block;
  final DateTime date;

  const _HomeTimeblockCard({
    required this.block,
    required this.date,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blockColor = block.color ?? theme.colorScheme.primary;
    final timeFormat = DateFormat('h:mm a');

    final startStr = timeFormat.format(
      DateTime(date.year, date.month, date.day, block.startTime.hour,
          block.startTime.minute),
    );
    final endStr = timeFormat.format(
      DateTime(date.year, date.month, date.day, block.endTime.hour,
          block.endTime.minute),
    );

    final isDarkColor = ThemeData.estimateBrightnessForColor(blockColor) ==
        Brightness.dark;
    final textColor = isDarkColor ? Colors.white : Colors.black87;
    final subtextColor = isDarkColor
        ? Colors.white.withValues(alpha: 0.85)
        : Colors.black.withValues(alpha: 0.7);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          TimeblockDialog.show(
            context,
            initialBlock: block,
            initialDate: date,
          );
        },
        child: Container(
          decoration: BoxDecoration(
            color: blockColor.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: blockColor.withValues(alpha: 1.0),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 3,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          margin: const EdgeInsets.symmetric(vertical: 1),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      block.title.isEmpty ? 'Timeblock' : block.title,
                      style: TextStyle(
                        color: textColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                  if (block.recurrence != null && block.recurrence!.isNotEmpty)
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
        ),
      ),
    );
  }
}

class _PositionedRecording {
  final Recording recording;
  final int column;
  final int totalColumns;

  _PositionedRecording({
    required this.recording,
    required this.column,
    required this.totalColumns,
  });
}

class _HomeRecordingCard extends StatelessWidget {
  final Recording recording;
  final DateTime currentTime;
  final Project? project;

  const _HomeRecordingCard({
    required this.recording,
    required this.currentTime,
    this.project,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blockColor = project?.color ?? theme.colorScheme.primary;
    final isActive = recording.endTime == null &&
        (recording.startTime.isBefore(currentTime) ||
            recording.startTime.isAtSameMomentAs(currentTime));

    final isDarkColor =
        ThemeData.estimateBrightnessForColor(blockColor) == Brightness.dark;
    final textColor = isDarkColor ? Colors.white : Colors.black87;
    final subtextColor = isDarkColor
        ? Colors.white.withValues(alpha: 0.85)
        : Colors.black.withValues(alpha: 0.7);

    final timeFormat = DateFormat('h:mm a');
    final startStr = timeFormat.format(recording.startTime);
    final endStr = recording.endTime != null
        ? timeFormat.format(recording.endTime!)
        : '';

    String formatDuration(Duration d) {
      final hours = d.inHours;
      final minutes = d.inMinutes % 60;
      final seconds = d.inSeconds % 60;
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }

    final duration = currentTime.difference(recording.startTime);
    final durationStr =
        formatDuration(duration.isNegative ? Duration.zero : duration);

    final title = project?.name ?? '';

    return Container(
      decoration: BoxDecoration(
        color: blockColor.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isActive ? Colors.white : blockColor.withValues(alpha: 1.0),
          width: isActive ? 3.0 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isActive ? 0.35 : 0.1),
            blurRadius: isActive ? 6 : 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      margin: const EdgeInsets.symmetric(vertical: 1),
      child: ClipRect(
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: isActive ? 180.0 : 0.0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment:
                  isActive ? MainAxisAlignment.spaceBetween : MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: textColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                    if (isActive)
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
                if (recording.description.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    recording.description,
                    style: TextStyle(
                      color: subtextColor,
                      fontSize: 10,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                ],
                if (isActive) ...[
                  const SizedBox(height: 80),
                  Center(
                    child: Text(
                      durationStr,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 2),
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
