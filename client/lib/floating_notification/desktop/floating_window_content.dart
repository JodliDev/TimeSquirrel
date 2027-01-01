import 'package:clock/clock.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart' as wm;

import '../../database/database.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../../methods.dart';
import '../../providers/main_window_in_tray_provider.dart';
import '../../providers/recordings_provider.dart';
import '../../theme.dart';
import '../floating_notification_provider.dart';
import 'floating_window_project.dart';
import 'project_menu.dart';

/// Size of the floating window on desktop platforms
const floatingWindowSize = Size(340, 50);

/// The app shown inside the floating window on desktop platforms.
class FloatingWindowApp extends StatelessWidget {
  /// The native floating window, used to move it
  final wm.Window? window;

  /// Shows the main window
  final VoidCallback onOpenMainWindow;

  const FloatingWindowApp({super.key, required this.window, required this.onOpenMainWindow});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: buildAppTheme(),
      darkTheme: buildAppTheme(Brightness.dark),
      home: FloatingWindowContent(window: window, onOpenMainWindow: onOpenMainWindow),
    );
  }
}

/// Shows the [floatingWindowStateProvider] in a single row:
/// a handle to move the window, the project (color, name and description), the running time, a start / stop button
/// and a button to open the main window.
/// Tapping the project opens a menu to change it.
/// If nothing is active while the main window is in the tray, it says so instead of showing a project.
class FloatingWindowContent extends ConsumerWidget {
  final wm.Window? window;
  final VoidCallback onOpenMainWindow;

  const FloatingWindowContent({super.key, required this.window, required this.onOpenMainWindow});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(floatingWindowStateProvider);
    if (state == null) {
      // The window is about to be closed if the main window is not in the tray
      return ref.watch(mainWindowInTrayProvider) ? _buildRow(context, _buildIdle(context, ref)) : const Scaffold();
    }
    return _buildRow(context, _buildActive(context, ref, state));
  }

  /// A row with the handle to move the window, [children] and a button to open the main window
  Widget _buildRow(BuildContext context, List<Widget> children) {
    final theme = Theme.of(context);
    return Scaffold(
      body: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: floatingWindowSize.width,
          height: floatingWindowSize.height,
          child: Row(
            children: [
              wm.DragToMoveArea(
                window: window,
                child: MouseRegion(
                  cursor: SystemMouseCursors.move,
                  child: SizedBox(
                    width: 28,
                    height: double.infinity,
                    child: Icon(Icons.drag_indicator,
                        color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
              ...children,
              const SizedBox(width: 4),
              // No tooltip, since it would not fit into the window
              IconButton(
                icon: Icon(Icons.open_in_full, semanticLabel: AppLocalizations.of(context)!.trayOpen),
                iconSize: 18,
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(
                  minimumSize: const Size(32, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: onOpenMainWindow,
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildIdle(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return [
      const SizedBox(width: 8),
      Expanded(
        child: _buildProjectButton(
          context,
          ref,
          selectedHashId: null,
          child: Text(
            l10n.noActiveTimeblock,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      ),
    ];
  }

  /// Shows [child] as a button that opens a menu to change the project
  Widget _buildProjectButton(BuildContext context, WidgetRef ref, {required String? selectedHashId, required Widget child}) {
    // No tooltip, since it would not fit into the window
    return Semantics(
      button: true,
      hint: AppLocalizations.of(context)!.selectProject,
      child: InkWell(
        onTap: () => _openProjectMenu(ref, selectedHashId),
        child: SizedBox(
          height: double.infinity,
          child: Row(
            children: [
              Expanded(child: child),
              Icon(Icons.arrow_drop_down, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openProjectMenu(WidgetRef ref, String? selectedHashId) async {
    final notifier = ref.read(floatingWindowProjectProvider.notifier);
    final showMenu = ref.read(showProjectMenuProvider);
    showMenu(
      window: window,
      projects: await notifier.listProjects(),
      selectedHashId: selectedHashId,
      onSelected: notifier.select,
    );
  }

  List<Widget> _buildActive(BuildContext context, WidgetRef ref, FloatingNotificationState state) {
    final theme = Theme.of(context);
    final description = state.getDescription();
    return [
      Container(
        width: 6,
        margin: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: state.project.color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: _buildProjectButton(
          context,
          ref,
          selectedHashId: state.project.syncIdHash,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                state.project.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              if (description != null && description.isNotEmpty)
                Text(
                  description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ),
      if (state.recording != null) ...[
        const SizedBox(width: 8),
        _RunningTime(recording: state.recording!),
      ],
      const SizedBox(width: 8),
      IconButton.filled(
        style: IconButton.styleFrom(
          backgroundColor: state.project.color,
          foregroundColor: theme.colorScheme.onPrimary,
        ),
        icon: Icon(state.isRecording ? Icons.stop : Icons.play_arrow),
        onPressed: () => state.toggleRecording(getRecordingDb(ref)),
      ),
    ];
  }
}

/// The time since [recording] started, updated whenever it reaches a full second.
class _RunningTime extends StatefulWidget {
  final Recording recording;

  const _RunningTime({required this.recording});

  @override
  State<_RunningTime> createState() => _RunningTimeState();
}

class _RunningTimeState extends State<_RunningTime> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _scheduleTick();
  }

  @override
  void didUpdateWidget(_RunningTime oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.recording.timerStartDateTime != widget.recording.timerStartDateTime) {
      _scheduleTick();
    }
  }

  /// Ticks right when the elapsed time reaches the next full second (instead of up to a second late)
  void _scheduleTick() {
    _timer?.cancel();
    final elapsedMs =
        clock.now().difference(widget.recording.timerStartDateTime).inMilliseconds;
    _timer = Timer(Duration(milliseconds: 1000 - elapsedMs % 1000), () {
      setState(() {});
      _scheduleTick();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = clock.now().difference(widget.recording.timerStartDateTime);
    return Text(
      formatDuration(elapsed.isNegative ? Duration.zero : elapsed, true),
      style: Theme.of(context)
          .textTheme
          .titleMedium
          ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    );
  }
}
