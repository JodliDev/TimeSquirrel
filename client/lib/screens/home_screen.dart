import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../constants.dart';
import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/recordings_provider.dart';
import '../providers/timeblocks_provider.dart';
import '../widgets/event_card_tile.dart';
import '../widgets/project_dropdown_form_field.dart';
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
  final ScrollController _scrollController = ScrollController();
  Timer? _tickerTimer;
  Timer? _userScrollDebounceTimer;
  Timer? _projectErrorTimer;
  DateTime _currentTime = DateTime.now();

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
    final target = _calculateTargetOffset(_currentTime).clamp(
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

  /// Filters a list of timeblocks, removing timeblocks with
  /// [overrideDeletion] set to true, and recurring timeblocks
  /// that have an override whose `overrideFor` matches their [syncIdHash].
  List<Timeblock> _filterOverriddenTimeblocks(List<Timeblock> blocks) {
    final overrides = <String, bool>{};
    for (final block in blocks) {
      if (block.overrideFor != null) {
        overrides[block.overrideFor!] = true;
      }
    }

    return blocks.where((block) => !overrides.containsKey(block.syncIdHash) && block.overrideDeletion != true).toList();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final recordingsAsync = ref.watch(recordingsForDayProvider(normalizeDate(_currentTime)));
    final timeblocksAsync = ref.watch(timeblocksForDayProvider(normalizeDate(_currentTime)));
    final projectsAsync = ref.watch(allProjectsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.home),
        actions: [
          IconButton(
            icon: const Icon(Icons.my_location),
            tooltip: DateFormat.Hm().format(_currentTime),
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

          final todayBlocksRaw = timeblocksAsync.asData?.value ?? [];
          final todayBlocks = _filterOverriddenTimeblocks(todayBlocksRaw);
          final todayRecordings = recordingsAsync.asData?.value ?? [];
          final projects = projectsAsync.asData?.value ?? [];

          final activeBlock = _findMatchingTimeblock(todayBlocks, _currentTime);

          final activeRecording = todayRecordings.where((r) =>
              r.endTime == null &&
              (r.startTime.isBefore(_currentTime) ||
                  r.startTime.isAtSameMomentAs(_currentTime))).firstOrNull;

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
                      _TimelineList(
                        width: constraints.maxWidth,
                        topPadding: topPadding,
                        leftMargin: 10,
                        rightMargin: (constraints.maxWidth / 2) + 34, // Keep clear from center hour badges
                        getItems: () {return todayBlocks;},
                        getStartTime: (Timeblock item) {return item.startTime;},
                        getEndTime: (Timeblock item) {return item.endTime;},
                        getCardWidget: (Timeblock item) {return _HomeTimeblockCard(
                          block: item,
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
                        getEndTime: (Recording item) {return item.endTime ?? _currentTime;},
                        getCardWidget: (Recording item) {
                          final project =
                              projects.where((p) => p.id == item.projectId).firstOrNull;

                          if (project == null) {
                            return SizedBox.shrink();
                          }
                          return _HomeRecordingCard(
                            recording: item,
                            currentTime: _currentTime,
                            project: project,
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
  }) {
    return _RecordingControls(
      width: width,
      topPadding: topPadding,
      activeRecording: activeRecording,
      activeBlock: activeBlock,
      currentTime: _currentTime,
    );
  }
}

class _RecordingControls extends ConsumerStatefulWidget {
  final double width;
  final double topPadding;
  final Recording? activeRecording;
  final Timeblock? activeBlock;
  final DateTime currentTime;

  const _RecordingControls({
    required this.width,
    required this.topPadding,
    required this.activeRecording,
    required this.activeBlock,
    required this.currentTime,
  });

  @override
  ConsumerState<_RecordingControls> createState() => _RecordingControlsState();
}
class _RecordingControlsState extends ConsumerState<_RecordingControls> {
  int? _selectedProjectId;
  bool _projectError = false;
  Timer? _projectErrorTimer;
  String _description = '';

  void _descriptionChanged(String description) {
    if(widget.activeRecording != null) {
      getRecordingDb(ref).updateRecording(
          widget.activeRecording!.copyWith(description: description,)
      );
    }
    setState(() {
      _description = description;
    });
  }

  void _projectIdChanged(int projectId) {
    if(widget.activeRecording != null) {
      getRecordingDb(ref).updateRecording(
          widget.activeRecording!.copyWith(projectId: projectId,)
      );
    }
    setState(() {
      _selectedProjectId = projectId;
      _projectError = false;
    });
  }

  @override
  void didUpdateWidget(covariant _RecordingControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if(widget.activeRecording != null && widget.activeRecording?.projectId != oldWidget.activeRecording?.projectId) {
      _description = widget.activeRecording!.description;
      _selectedProjectId = widget.activeRecording!.projectId;
    }
    else if(widget.activeBlock != null && widget.activeBlock?.projectId != oldWidget.activeBlock?.projectId) {
      _selectedProjectId = widget.activeBlock!.projectId;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final fractionalHours = widget.currentTime.hour +
        (widget.currentTime.minute / 60.0) +
        (widget.currentTime.second / 3600.0);
    final y = widget.topPadding + (fractionalHours * kHourSpacing);
    final centerX = widget.width / 2;

    final buttonColor = theme.colorScheme.primary;
    const buttonSize = 96.0;
    const topMargin = kHourSpacing * blockMinVisibleHourDuration;
    const buttonRightSpacing = 8.0;
    final controlsTop = y + topMargin;
    final isRecording = widget.activeRecording != null;

    final playButtonLeft = centerX - (buttonSize / 2);
    final controlsLeft = playButtonLeft - 8.0;
    const controlsRight = 10.0;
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
        ? formatDuration(widget.currentTime.difference(widget.activeRecording!.startTime))
        : "";

    Future<void> toggleRecording() async {
      if (_selectedProjectId == null) {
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
        await getRecordingDb(ref).stopRecording(widget.activeRecording!, DateTime.now());
        _selectedProjectId = widget.activeBlock?.projectId;
      }
      else {
        final now = DateTime.now();
        await getRecordingDb(ref).startRecording(
          projectId: _selectedProjectId!,
          description: _description.trim(),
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
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: isRecording ? const Icon(Icons.stop) : const Icon(Icons.play_arrow),
                        onPressed: toggleRecording,
                      ),
                    ),
                    const SizedBox(width: buttonRightSpacing),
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
                              value: _selectedProjectId,
                              onChanged: _projectIdChanged,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            onChanged: _descriptionChanged,
                            decoration: InputDecoration(
                              labelText: l10n.titleDescription,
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
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: buttonRightSpacing),
                    ],
                  )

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
  final DateTime Function(T item) getStartTime;
  final DateTime Function(T item) getEndTime;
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
  final DateTime date;

  const _HomeTimeblockCard({
    required this.block,
    required this.date,
  });

  @override
  Widget build(BuildContext context) {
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
        child: EventCardTile(
          startTime: block.startTime,
          endTime: block.endTime,
          title: block.title,
          color: block.color,
          recurring: block.recurrence != recurrenceNone,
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
    return EventCardTile(
      startTime: recording.startTime,
      endTime: recording.endTime ?? currentTime,
      color: project.color,
      title: project.name,
      description: recording.description,
      isRecording: recording.endTime == null,
    );
  }
}
