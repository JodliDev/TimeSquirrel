import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart' as wm;

import '../../database/database.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../../methods.dart';
import '../../providers/recordings_provider.dart';
import '../../theme.dart';
import '../floating_notification_provider.dart';

/// Size of the floating window on desktop platforms
const floatingWindowSize = Size(340, 64);

/// The app shown inside the floating window on desktop platforms.
class FloatingWindowApp extends StatelessWidget {
  /// The native floating window, used to move it
  final wm.Window? window;

  const FloatingWindowApp({super.key, required this.window});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: buildAppTheme(),
      darkTheme: buildAppTheme(Brightness.dark),
      home: FloatingWindowContent(window: window),
    );
  }
}

/// Shows the [floatingNotificationStateProvider] in a single row:
/// a handle to move the window, the project (color, name and description), the running time and a start / stop button.
class FloatingWindowContent extends ConsumerWidget {
  final wm.Window? window;

  const FloatingWindowContent({super.key, required this.window});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(floatingNotificationStateProvider);
    if (state == null) {
      return const Scaffold();
    }

    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final description = state.description;

    return Scaffold(
      body: Row(
        children: [
          Tooltip(
            message: l10n.moveWindow,
            child: wm.DragToMoveArea(
              window: window,
              child: MouseRegion(
                cursor: SystemMouseCursors.move,
                child: SizedBox(
                  width: 28,
                  height: double.infinity,
                  child: Icon(Icons.drag_indicator, color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            ),
          ),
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
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  state.project.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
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
          if (state.recording != null) ...[
            const SizedBox(width: 8),
            _RunningTime(recording: state.recording!),
          ],
          const SizedBox(width: 8),
          IconButton.filled(
            tooltip: state.isRecording ? l10n.stopRecording : l10n.startRecording,
            style: IconButton.styleFrom(
              backgroundColor: state.project.color,
              foregroundColor: theme.colorScheme.onPrimary,
            ),
            icon: Icon(state.isRecording ? Icons.stop : Icons.play_arrow),
            onPressed: () => state.toggleRecording(getRecordingDb(ref)),
          ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }
}

/// The time since [recording] started, updated every second.
class _RunningTime extends StatefulWidget {
  final Recording recording;

  const _RunningTime({required this.recording});

  @override
  State<_RunningTime> createState() => _RunningTimeState();
}

class _RunningTimeState extends State<_RunningTime> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = DateTime.now().difference(widget.recording.startDateTime);
    return Text(
      formatDuration(elapsed.isNegative ? Duration.zero : elapsed, true),
      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    );
  }
}
