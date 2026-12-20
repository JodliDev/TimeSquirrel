import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../constants.dart';
import '../database/database.dart';
import '../database/timeblock/timeblock_dao.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/recordings_provider.dart';
import '../providers/timeblocks_provider.dart';
import 'description_form_field.dart';
import 'payment_form_field.dart';
import 'project_autocomplete_form_field.dart';
import 'task_list.dart';
import 'team_permission.dart';

/// Play / stop button for a recording at the current time, with its project, description and payment and the tasks of
/// its project. While nothing is recorded, it is prefilled with the timeblock that is planned now.
/// It can be dragged down with the finger until only a handle at its top is left (keeping its state), and snaps to
/// collapsed or expanded when released. Pulling the list of tasks down beyond its top drags it as well.
/// Tapping the handle collapses and expands it.
/// Its list of tasks scrolls when it is higher than [taskListMaxHeight] or than the constraints allow.
class RecordingControls extends ConsumerStatefulWidget {
  /// Size of the play / stop button
  static const double buttonSize = 96;

  /// Height of the list of tasks, above which it scrolls
  static const double taskListMaxHeight = 400;

  const RecordingControls({super.key});

  @override
  ConsumerState<RecordingControls> createState() => _RecordingControlsState();
}

class _RecordingControlsState extends ConsumerState<RecordingControls> with SingleTickerProviderStateMixin {
  /// Lets the duration of a running recording grow and finds the timeblock that is planned now
  late final Timer _tickerTimer;
  DateTime _now = clock.now();

  /// How far the controls are collapsed: 0 is expanded, 1 is collapsed to only the handle
  late final AnimationController _collapse;
  final _contentKey = GlobalKey();

  /// Height of the handle at the top, which stays visible when collapsed
  static const _handleHeight = 20.0;

  /// Drags faster than this (in pixels per second) snap in their direction, slower ones to the nearer position
  static const _flingVelocity = 300.0;

  bool get _collapsed => _collapse.value > 0.5;

  @override
  void initState() {
    super.initState();
    _collapse = AnimationController(vsync: this, duration: const Duration(milliseconds: 250));
    _tickerTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          _now = clock.now();
        });
      }
    });
  }

  @override
  void dispose() {
    _tickerTimer.cancel();
    _collapse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final today = normalizeDate(_now);
    final recordings = ref.watch(recordingsForDayProvider(today)).asData?.value ?? [];
    final timeblocks = filterOverriddenTimeblocks(ref.watch(timeblocksForDayProvider(today)).asData?.value ?? [], today);

    final theme = Theme.of(context);
    final content = _RecordingControlsContent(
      key: _contentKey,
      activeRecording: recordings.where((r) => r.endTime == null && !r.startDateTime.isAfter(_now)).firstOrNull,
      activeBlock: findActiveTimeblock(timeblocks, _now),
      projects: ref.watch(allProjectsMapProvider).asData?.value ?? {},
      currentTime: _now,
      taskListPhysics: _HandOffScrollPhysics(onUserOffset: _onTaskListOffset, onRelease: _onTaskListRelease),
    );

    return GestureDetector(
      onVerticalDragUpdate: (details) => _dragBy(details.delta.dy),
      onVerticalDragEnd: (details) => _snap(details.primaryVelocity ?? 0),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.88),
          borderRadius: const BorderRadius.only(topLeft: Radius.circular(20)),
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
        child: AnimatedBuilder(
          animation: _collapse,
          child: content,
          builder: (context, content) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHandle(context),
              // Only the top part of the content stays visible, so it looks like sliding out at the bottom
              Flexible(
                child: ClipRect(
                  child: Align(
                    alignment: Alignment.topCenter,
                    heightFactor: 1 - _collapse.value,
                    child: ExcludeFocus(
                      excluding: _collapse.value == 1,
                      child: content!,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Height of the content below the handle, which is hidden when collapsed
  double get _contentHeight {
    final box = _contentKey.currentContext?.findRenderObject() as RenderBox?;
    return box != null && box.hasSize ? box.size.height : 0;
  }

  /// Moves the controls down by [dy] (up when negative), as far as they can go.
  /// Returns how much of [dy] they did not move
  double _dragBy(double dy) {
    final height = _contentHeight;
    if (dy == 0 || height <= 0) return dy;
    _collapse.stop();
    final oldValue = _collapse.value;
    _collapse.value = (oldValue + dy / height).clamp(0.0, 1.0);
    final rest = dy - (_collapse.value - oldValue) * height;
    // Without rounding errors, which would scroll the list of tasks by a tiny bit
    return rest.abs() < 1e-6 ? 0 : rest;
  }

  /// Snaps in the direction of a fast drag ([velocity] is positive downwards), otherwise to the nearer position
  void _snap(double velocity) {
    final collapse = velocity.abs() >= _flingVelocity ? velocity > 0 : _collapse.value > 0.5;
    _collapse.animateTo(collapse ? 1 : 0, curve: Curves.easeOut);
  }

  void _toggle() => _collapse.animateTo(_collapsed ? 0 : 1, curve: Curves.easeOut);

  /// A drag on the list of tasks moves the controls instead when it pulls the list down beyond its top,
  /// or while the controls are moved down already
  double _onTaskListOffset(ScrollMetrics position, double offset) {
    if (offset > 0) {
      // The list scrolls up to its top, and the controls move by the rest
      final toTop = max(0.0, position.pixels - position.minScrollExtent);
      final listPart = min(offset, toTop);
      return listPart + _dragBy(offset - listPart);
    }
    return offset < 0 && _collapse.value > 0 ? _dragBy(offset) : offset;
  }

  /// Snaps the controls when a drag on the list of tasks has moved them. Returns whether it did
  bool _onTaskListRelease(double velocity) {
    if (_collapse.value == 0) return false;
    _snap(velocity);
    return true;
  }

  /// Handle on top of the controls, which stays visible when collapsed. Tapping it collapses and expands them
  Widget _buildHandle(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: _collapsed ? l10n.showRecordingControls : l10n.hideRecordingControls,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggle,
          child: SizedBox(
            height: _handleHeight,
            child: Center(
              child: Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Scroll physics that first offers the drags of the user to [onUserOffset] (positive offsets move the content down),
/// which returns the part it did not use. [onRelease] gets the velocity when the drag ends (positive downwards) and
/// returns whether it used it, in which case the list does not fling (unless it has to settle back into its range)
class _HandOffScrollPhysics extends ScrollPhysics {
  final double Function(ScrollMetrics position, double offset) onUserOffset;
  final bool Function(double velocity) onRelease;

  const _HandOffScrollPhysics({required this.onUserOffset, required this.onRelease, super.parent});

  @override
  _HandOffScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _HandOffScrollPhysics(onUserOffset: onUserOffset, onRelease: onRelease, parent: buildParent(ancestor));

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    final rest = onUserOffset(position, offset);
    // BouncingScrollPhysics asserts that there is an offset
    return rest == 0 ? 0 : super.applyPhysicsToUserOffset(position, rest);
  }

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    // The velocity of the scroll position is positive when the content moves up.
    // A list that overscrolled (e.g. bouncing once the controls are collapsed fully) still has to settle
    if (onRelease(-velocity) && !position.outOfRange) return null;
    return super.createBallisticSimulation(position, velocity);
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

  /// Shows [recording], or else [timeblock], or else the project that was selected last ([lastSelectedHashId])
  void setFromChanges(Map<String, Project> projects, Recording? recording, Timeblock? timeblock,
      String? lastSelectedHashId) {
    final project = projects[recording?.projectHashId ?? timeblock?.projectHashId ?? lastSelectedHashId];


    description = recording != null ? recording.description : timeblock?.description;
    paymentType = recording?.paymentType ?? project?.defaultPaymentType ?? paymentTypeNone;
    payment = recording != null ? recording.payment : project?.defaultPayment;
    selectedProject = project;
  }
}

/// The [RecordingControls] for [activeRecording]. While nothing is recorded, they show the project of [activeBlock],
/// or else the project that was selected last (see [SettingsKey.lastRecordingProject]).
/// A project the user selects stays until the recording or timeblock changes.
class _RecordingControlsContent extends ConsumerStatefulWidget {
  final Recording? activeRecording;
  final Timeblock? activeBlock;
  final Map<String, Project> projects;
  final DateTime currentTime;
  final ScrollPhysics taskListPhysics;

  const _RecordingControlsContent({
    super.key,
    required this.taskListPhysics,
    required this.activeRecording,
    required this.activeBlock,
    required this.projects,
    required this.currentTime,
  });

  @override
  ConsumerState<_RecordingControlsContent> createState() => _RecordingControlsContentState();
}
class _RecordingControlsContentState extends ConsumerState<_RecordingControlsContent> {
  bool _projectError = false;
  Timer? _projectErrorTimer;
  final _RecordingControlsData _data = _RecordingControlsData();
  /// The project the user selected last, loaded from [SettingsKey.lastRecordingProject]
  String? _lastSelectedHashId;

  /// Shows the project of the current recording, or else of the current timeblock, or else the one selected last
  void _showDefaults({required Recording? recording}) {
    _data.setFromChanges(widget.projects, recording, widget.activeBlock, _lastSelectedHashId);
  }

  /// Remembers [project] as selected by the user (see [SettingsKey.lastRecordingProject])
  void _rememberSelection(Project project) {
    _lastSelectedHashId = project.syncIdHash;
    unawaited(ref.read(AppDatabase.provider).settingsDao
        .saveString(SettingsKey.lastRecordingProject, project.syncIdHash));
  }

  Future<void> _loadLastSelection() async {
    final hashId = await ref.read(AppDatabase.provider).settingsDao.loadString(SettingsKey.lastRecordingProject);
    // Unless the user selected a project in the meantime
    if (!mounted || _lastSelectedHashId != null) return;
    _lastSelectedHashId = hashId;
    if (widget.activeRecording == null && widget.activeBlock == null && _data.selectedProject == null) {
      setState(() => _showDefaults(recording: null));
    }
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
    _rememberSelection(project);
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
  void initState() {
    super.initState();
    // The entries of today may already be loaded, e.g. when switching between the views of the home screen
    _showDefaults(recording: widget.activeRecording);
    _loadLastSelection();
  }

  @override
  void didUpdateWidget(covariant _RecordingControlsContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    final recording = widget.activeRecording;
    final oldRecording = oldWidget.activeRecording;
    final timeblock = widget.activeBlock;
    final oldTimeblock = oldWidget.activeBlock;

    var hasChanged = false;

    // The project of an entry that was there before the projects were loaded
    if (recording != oldRecording || (oldWidget.projects.isEmpty && widget.projects.isNotEmpty)) {
      hasChanged = true;
    }

    if (timeblock?.id != oldTimeblock?.id || timeblock?.projectHashId != oldTimeblock?.projectHashId) {
      hasChanged = true;
    }

    if (hasChanged) {
      setState(() => _showDefaults(recording: recording));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final buttonColor = _data.selectedProject == null ? theme.colorScheme.primary : _data.selectedProject!.color;
    const buttonSize = RecordingControls.buttonSize;
    const buttonRightSpacing = 2.0;
    final isRecording = widget.activeRecording != null;

    const durationHeight = 32.0;
    final durationStr = isRecording
        ? formatDuration(widget.currentTime.difference(widget.activeRecording!.timerStartDateTime), true)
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
        _showDefaults(recording: null);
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

    return Material(
      color: Colors.transparent,
      child: Column(
          mainAxisSize: MainAxisSize.min,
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
            // Only the tasks scroll, so the controls above them stay visible. Shrinks further on small screens
            if(_data.selectedProject != null)
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: RecordingControls.taskListMaxHeight),
                  child: SingleChildScrollView(
                    physics: widget.taskListPhysics,
                    padding: const EdgeInsets.only(left: 8, right: 8, bottom: 8, top: 4),
                    child: TaskList(
                      projectHashId: _data.selectedProject!.syncIdHash,
                      fontSize: 14,
                      visibleOn: clock.now(),
                      showProjectSelector: true,
                      hideOldDoneTasks: true,
                      hideAssignedToOthers: true,
                    ),
                  ),
                ),
              ),
          ]),
    );
  }
}
