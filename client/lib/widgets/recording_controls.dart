import 'dart:async';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../constants.dart';
import '../database/database.dart';
import '../database/timeblock/timeblock_dao.dart';
import '../home_widgets/home_widget_service.dart';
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
/// A tab at its top right collapses it to only that tab (keeping its state).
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

class _RecordingControlsState extends ConsumerState<RecordingControls> {
  /// Lets the duration of a running recording grow and finds the timeblock that is planned now
  late final Timer _tickerTimer;
  DateTime _now = clock.now();
  bool _collapsed = false;

  @override
  void initState() {
    super.initState();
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final today = normalizeDate(_now);
    final recordings = ref.watch(recordingsForDayProvider(today)).asData?.value ?? [];
    final timeblocks = filterOverriddenTimeblocks(ref.watch(timeblocksForDayProvider(today)).asData?.value ?? [], today);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _buildCollapseTab(context),
        Flexible(
          child: Visibility(
            visible: !_collapsed,
            maintainState: true,
            child: _RecordingControlsContent(
              activeRecording: recordings.where((r) => r.endTime == null && !r.startDateTime.isAfter(_now)).firstOrNull,
              activeBlock: findActiveTimeblock(timeblocks, _now),
              projects: ref.watch(allProjectsMapProvider).asData?.value ?? {},
              currentTime: _now,
            ),
          ),
        ),
      ],
    );
  }

  /// Small tab on top of the controls that collapses and expands them
  Widget _buildCollapseTab(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 16),
      child: Material(
        color: theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.88),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
          side: BorderSide(color: theme.colorScheme.outlineVariant, width: 1.5),
        ),
        child: IconButton(
          tooltip: _collapsed ? l10n.showRecordingControls : l10n.hideRecordingControls,
          icon: Icon(_collapsed ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down),
          iconSize: 20,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 40, height: 24),
          style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
          onPressed: () => setState(() => _collapsed = !_collapsed),
        ),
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

  const _RecordingControlsContent({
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
  /// [HomeWidgetProjectRequest.serial] of the last project request of a home screen widget that was handled
  int? _handledProjectRequest;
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
    _rememberSelection(project);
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
    _applyProjectRequest(ref.watch(homeWidgetProjectRequestProvider));
    final theme = Theme.of(context);
    final buttonColor = _data.selectedProject == null ? theme.colorScheme.primary : _data.selectedProject!.color;
    const buttonSize = RecordingControls.buttonSize;
    const buttonRightSpacing = 2.0;
    final isRecording = widget.activeRecording != null;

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
                ),
              ),
          ]),
      ),
    );
  }
}
